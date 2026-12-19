---
title: Web overview
description: "The architecture of jetleaf_web: the HTTP server, dispatcher, handler mapping and adapters, argument resolution, message conversion, filters, interceptors, exception resolution, views and the REST client."
sidebar_position: 1
---

# Web overview

`jetleaf_web` is the package that gives a Jetleaf application an HTTP server and a web programming model. It is not the framework itself, and a CLI application never imports it. When it is present, `ApplicationType` resolves to `WEB` and the application context starts a server as part of its lifecycle.

The package is more than a router. It owns a server runtime, a dispatch pipeline, a handler model, argument resolution, message conversion, response rendering, a filter and interceptor chain, exception resolution, multipart parsing, server-rendered views and an outbound REST client. This page explains how those responsibilities fit together. Each one has a dedicated page for its API.

## Where the package fits

Jetleaf is the framework. `jetleaf_web` is one package in it, alongside `jetleaf_core`, `jetleaf_data`, `jetleaf_security` and the rest. A Jetleaf application is assembled from packages, and the web package plugs into the same application context, environment, event bus and lifecycle as everything else.

That relationship matters:

- The server is a component of the application context, not a separate process.
- Web configuration comes from the same environment and profiles as the rest of the app.
- Web components are pods with the same scopes and lifecycle hooks.
- Server startup and shutdown follow the context lifecycle.
- The server publishes lifecycle events (`ServerStartingEvent`, `ServerStartedEvent`, `ServerStoppingEvent`, `ServerStoppedEvent`) on the application event bus; the dispatcher publishes `HttpUpgradedEvent` for protocol upgrades.

## Architecture at a glance

The web subsystem is a pipeline. Each part has one job.

| Responsibility | What it does |
| --- | --- |
| Server runtime | Binds a socket, accepts connections, turns them into Jetleaf requests and responses, and stops on context shutdown. |
| Dispatcher | Receives a request, runs the chain, and finds a handler. |
| Handler mapping | Decides which registered handler matches the method and path. |
| Handler adapters | Invoke different handler styles: annotated controllers, framework handlers, route DSL handlers and web views. |
| Argument resolution | Turns request data into handler method arguments. |
| Message conversion | Reads request bodies and writes response bodies for supported media types. |
| Content negotiation | Chooses a response representation from what the client accepts and what the handler can produce. |
| Return value handling | Turns a handler's return value into a response: body, view, redirect, status or nothing. |
| Filters | Wrap the entire request, before and after the dispatcher. |
| Interceptors | Run inside the dispatcher around a matched handler. |
| Exception resolution | Maps thrown exceptions to an error response. |
| Views | Render server-side HTML through JTL. |
| Multipart | Parses file uploads and form parts. |
| REST client | Makes outbound HTTP calls with the same configuration model. |

The shared vocabulary of every layer - `HttpHeaders`, `MediaType`, `HttpStatus`, `HttpMethod`, cookies, sessions and message bodies - lives in the `http/` library and is covered in [HTTP primitives](./http-primitives.md).

## The HTTP server

The server runtime is built around `WebServer` and `WebServerFactory`. The default implementation, `IoWebServer` through `IoWebServerFactory`, binds `server.host` and `server.port` from the environment and serves requests through the `ServerDispatcher`. After startup it exposes its bound URI through `getUri()` (it returns `null` before `start()`), which is how tests start an app on port 0 and discover the chosen port.

The server participates in the application lifecycle. It starts during context startup, and on shutdown it publishes a stopping event, closes the underlying `HttpServer` with `force: true`, runs an optional shutdown callback, and publishes a stopped event. Because the close is forced, in-flight requests are not drained; finish critical work before the context closes if that matters to you.

Web-specific infrastructure is registered by auto-configuration. `ServerContext`, the dispatcher, the multipart resolver, the message converters, the handler mapping and the server factory are pods, and each can be replaced with your own definition when the defaults are wrong.

### HTTPS

Register an `IoWebServerSecurityContextFactory` pod to serve HTTPS. The factory returns a `dart:io` `SecurityContext` and decides whether to request a client certificate for mutual TLS:

```dart title="lib/tls_config.dart"
@Configuration()
class TlsConfig {
  @Pod()
  IoWebServerSecurityContextFactory tls() => FileSecurityContextFactory();
}

class FileSecurityContextFactory implements IoWebServerSecurityContextFactory {
  @override
  SecurityContext createContext() {
    final context = SecurityContext()
      ..useCertificateChain('certificates/server.pem')
      ..usePrivateKey(
        'certificates/server.key',
        password: Platform.environment['TLS_KEY_PASSWORD'],
      );
    return context;
  }

  @override
  bool shouldRequestClientCertificate() => false;
}
```

When the factory is present, the server binds with `HttpServer.bindSecure` and `getUri()` reports `https`.

### Protocol upgrades

A request that asks for a protocol upgrade (for example `Upgrade: websocket`) does not go through handler mapping. The dispatcher publishes `HttpUpgradedEvent(request, response)` on the event bus and returns, so a listener can take over the connection. `jetleaf_web` does not implement WebSocket itself; an extension or your own event listener does.

![Request pipeline: filters, dispatcher, argument binding, controller, response, with an exception branch](/img/diagrams/web-request.svg)

*Filters wrap the exchange, the dispatcher resolves the handler, and a thrown exception leaves the pipeline for the resolvers.*

## Request processing, step by step

1. The server accepts the connection and builds a `ServerHttpRequest` and `ServerHttpResponse`.
2. The filter chain runs. Filters see the request before any handler exists and the response after the handler finishes.
3. The dispatcher asks the handler mapping for a handler that matches the HTTP method and path.
4. Interceptors run before the handler. They can inspect metadata, add attributes, or stop the request.
5. The handler adapter invokes the handler. It resolves method arguments first.
6. Argument resolvers read the request and convert each value to the declared parameter type.
7. For a request body, a message converter reads the body according to the `Content-Type`.
8. The handler method runs and returns a value.
9. A return value handler writes the response, possibly negotiating a representation and serializing with Jetson.
10. Interceptors run after the handler, then the filters unwind.
11. If anything throws, an exception resolver finds a matching handler and writes an error response instead.

The order is the architecture. A filter can change the request before routing; an interceptor cannot, because routing has already happened. An argument resolver sees one handler parameter; a filter sees the whole exchange.

## Handler mapping and adapters

Controllers are discovered as pods and their mapping annotations are registered in the route registry. `RouteRegistryHandlerMapping` matches an incoming method and path against those registrations. Literal segments win over placeholders, and patterns with fewer wildcards win over less specific ones. Registering the same method and path twice does not fail: the later handler replaces the earlier one, so keep routes unique.

A match produces a handler, and an adapter invokes it. The adapter set is what lets one dispatcher serve different handler styles:

- Annotated controller handlers, from `@RestController` and `@Controller`.
- Framework handlers, such as built-in error and resource handlers.
- Route DSL handlers registered programmatically.
- Web view handlers, from `@WebView`.

The adapter is chosen by handler type, not by URL. That is why a controller and a programmatic route can share the same filter chain and content negotiation.

## Method argument resolution

A handler method declares what it needs, and the resolver turns that declaration into a value. Which resolver runs is determined by the parameter's annotations and its Dart type:

- `@PathVariable` reads a URI template variable.
- `@RequestParam` reads the query string or form data.
- `@RequestHeader` reads a header, case-insensitively.
- `@CookieValue` reads a cookie.
- `@RequestBody` deserializes the body.
- `@RequestPart` reads a multipart part.
- `@MatrixVariable` and `@RequestAttribute` read their respective stores. `@SessionAttribute` reads the session, but is currently declared method-target only.
- A parameter of a server request or response type receives the raw objects.

Conversion happens after extraction. The conversion service turns the string form into the declared type, including enums, dates, durations and collections. A missing path variable or a malformed body becomes `400 Bad Request`; most other binding failures (`InvalidArgumentException` from a missing query, header, cookie or from a failed conversion) become `500` unless advice maps them.

Customization happens at the edges: a DTO with validation constraints for complex bodies, a `Converter` for a custom type, or your own resolver registration where the framework exposes it.

## Message conversion and content negotiation

Request and response bodies are not strings. They are Dart objects in a particular media type. `HttpMessageConverter` implementations do that translation, and a registry selects one that can read the declared parameter type from the request `Content-Type`, or write the return type for the negotiated response type.

Jetson supplies the default JSON mapping. The web package registers Jetson-based JSON, XML and YAML converters. That is Jetson's role in the web layer: the dispatcher decides which representation is wanted, and the converter uses Jetson to produce or parse the bytes.

Content negotiation chooses the representation. The strategy considers the client's `Accept` header, the media types declared through `@Produces` (or the handler's supported types), and falls back to JSON when nothing matches. There is no automatic `406 Not Acceptable`. If a request body's `Content-Type` has no readable converter, the framework throws `HttpMediaTypeNotSupportedException`, whose default status is `500`; map it to `415` in advice if that is what your API should return.

## Return value handling

A handler's return type chooses the response path:

| Return | Result |
| --- | --- |
| A plain object from `@RestController` | Serialized body, `200 OK`. |
| `ResponseBody<T>` | Explicit status, headers and body. |
| `String` in a view controller | A view name. |
| `PageView` | A template plus model attributes, rendered as HTML. |
| `void` / `null` | `204 No Content`, or whatever the handler already committed. |
| `"redirect:/path"` or `RedirectView` | A redirect with a `Location` header. |

`@ResponseStatus` sets a default status for a handler that returns normally. An explicit status in `ResponseBody` wins.

## Filters and interceptors

Both can run code around a request, and they are not interchangeable.

- A **filter** is part of the outer chain. It runs for every request, before routing, and can wrap the request and response. CORS, CSRF and security filters live here. Use a filter for concerns that apply to the exchange itself: authentication, headers, compression, logging, request wrapping.
- An **interceptor** runs inside the dispatcher around a matched handler. It has access to handler metadata and can use that to make decisions per route. Use an interceptor for route-aware concerns: authorization on a specific controller, timing a handler, adding model data.

`OncePerRequestFilter` is the usual base for a filter that must not run twice on a forwarded request. `HandlerInterceptor` is the abstract class for the dispatcher-level hooks. `WebConfigurer` registers both, along with CORS and other web customizations.

## Exception handling

Exceptions from filters, argument resolution, conversion or the handler travel to the exception resolution layer. The built-in resolvers try controller advice first - `@RestControllerAdvice` for REST handlers, `@ControllerAdvice` for view handlers - using `@ExceptionHandler` methods that name the exception types they handle. If no advice matches, default handlers produce a status and an error page or body.

This is where a domain exception becomes an HTTP response. A `NotFoundException` thrown by a service can become a `404` with a stable JSON shape, in one place, for every endpoint.

```dart title="lib/api_exception_handler.dart"
@RestControllerAdvice()
class ApiExceptionHandler {
  @ExceptionHandler([ClassType<NotFoundException>()])
  ResponseBody<Map<String, Object?>> notFound(NotFoundException ex) =>
      ResponseBody.of(HttpStatus.NOT_FOUND, {
        'error': 'not_found',
        'message': ex.message,
      });
}
```

## Views and templates

`@Controller` handlers can return views instead of bodies. A view name is resolved to a template, and `PageView` carries the template path plus model attributes. JTL renders the HTML. `@WebView` maps a route directly to a view class, and `RenderableView` can return HTML without a template.

Views are a separate return path from serialization. The same dispatcher and filter chain serve both.

## Multipart

`IoMultipartResolver` parses multipart requests into parts. `@RequestPart` binds a file as `MultipartFile` or a field as a plain part. Size limits, memory thresholds, buffering and the temporary directory are configuration properties, and parsing only happens for `POST` requests whose content type starts with `multipart/`.

## REST client

The outbound side uses `RestClient`. `RestConfig` controls connection timeout, idle timeout, user agent, connection limits, automatic decompression and the encoding decoder. Requests use URL templates, and response extractors convert the reply. Interceptors apply cross-cutting behavior such as headers and logging. It is the same kind of client you would write by hand, but configured and injectable like the rest of the framework.

## Configuration

Web settings come from the environment like any other property:

```yaml title="resources/application.yaml"
server:
  host: localhost
  port: 8080
  context-path: /

jetleaf:
  web:
    cors:
      enabled: false
    csrf:
      enabled: false
    multipart:
      max.upload.size: 52428800
      max.upload.size.per.file: 10485760
```

| Property | Default | Meaning |
| --- | --- | --- |
| `server.host` | `localhost` | Bind address. |
| `server.port` | `8080` | TCP port. |
| `server.context-path` | `/` (web environment) | Prefix for every route. `ServerContext.SERVER_CONTEXT_PATH` itself is `""`; the standard web environment supplies `/`. |
| `jetleaf.web.cors.enabled` | `false` | Enable the CORS filter. |
| `jetleaf.web.csrf.enabled` | `false` | Enable CSRF enforcement. |
| `jetleaf.web.multipart.max.upload.size` | 50 MB | Whole multipart request. |
| `jetleaf.web.multipart.max.upload.size.per.file` | 10 MB | One file part. |

CORS and CSRF are opt-in because their correct configuration depends on the deployment. Enable CORS deliberately for browser clients, and CSRF for cookie-based sessions. The multipart page lists the remaining upload properties, and middleware covers the CORS and CSRF keys in detail.

## AOT and generated infrastructure

`jetleaf_web` is designed to work in AOT builds. `jl build` scans the application and writes registries for pods, routes, handler methods, annotations and type hierarchies, plus interception proxies for annotated components. The entry point imports the generated registrar:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/_jetleaf/main.dart';

void main(List<String> args) async {
  await JetleafApplication.run(
    MyApplication(),
    args,
    aotRegistrar: registerGeneratedArtifacts,
  );
}
```

This is why a change to a controller annotation requires a rebuild: the route and the handler metadata are generated, not discovered by reflection. When a web behavior is missing at runtime, check the generated registry and the proxy for that component before changing the annotation.
