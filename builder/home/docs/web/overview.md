---
title: Web overview
description: "The HTTP server and web layer: controllers, routing, request binding, responses and error handling."
---

# Web overview

`jetleaf_web` is the HTTP server and web layer. Annotated Dart classes become routes. The module binds request data to method parameters, negotiates content types, serializes responses with Jetson, and resolves exceptions through controller advice. Routes and handlers are generated at build time, so the server does no reflection.

## Add the package

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_web: ^2.1.2
```

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
```

## Your first endpoint

```dart
@RestController('/api/greetings')
class GreetingController {
  @GetMapping(path: '/{name}')
  Map<String, String> greet(@PathVariable(value: 'name') String name) {
    return {'message': 'Hello, $name!'};
  }
}

@JetleafApplicationStarter()
class GreetingApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(GreetingApplication(), args);
}
```

Start the app and request it:

```bash
curl http://localhost:8080/api/greetings/Ada
# {"message":"Hello, Ada!"}
```

## What the web module provides

| Capability | Where to read |
| --- | --- |
| Controllers, mappings, and routing | [Controllers](./controllers.md) |
| Path variables, query params, headers, cookies, bodies, multipart, content negotiation | [Request handling](./request-handling.md) |
| Return types, `ResponseBody`, status codes, headers | [Responses](./responses.md) |
| Filters, interceptors, CORS, CSRF | [Middleware](./middleware.md) |
| Exception advice, exception resolvers, error responses | [Error handling](./error-handling.md) |
| Outbound HTTP calls with `RestClient` | [REST client](./rest-client.md) |
| Server-rendered views and JTL templates | [Views and templates](./views-and-templates.md) |

## How a request flows

```mermaid
flowchart LR
    C["Client"] --> F["Filter chain<br/>CORS, CSRF, security, custom"]
    F --> D["Dispatcher<br/>matches route"]
    D --> I["HandlerInterceptor.preHandle"]
    I --> B["Argument resolvers<br/>@PathVariable, @RequestBody, ..."]
    B --> H["Controller method"]
    H --> R["Return value handlers<br/>serialize JSON / render view"]
    R --> P["HandlerInterceptor.postHandle"]
    P --> S["Response"]
    H -. "throws" .-> E["Exception resolvers / @ExceptionHandler"]
    E --> S
```

1. **Filters** run in order around the whole request. CORS and CSRF protection live here, as does the security filter chain when `jetleaf_security` is present.
2. The **dispatcher** matches the request method and path against registered routes. Routes come from `@RestController`, `@Controller`, `@WebView`, and programmatic `Router` registrations.
3. **Interceptors** run before the handler and can short-circuit the request.
4. **Argument resolvers** populate controller method parameters from the path, query string, headers, cookies, and body.
5. The **controller method** executes and returns a value.
6. **Return value handlers** write the response, choosing a representation through content negotiation.
7. If any step throws, **exception resolvers** find a matching `@ExceptionHandler` in controller advice or a built-in resolver and write an error response.

## Server configuration

Web server settings come from configuration properties:

```yaml title="resources/application.yaml"
server:
  port: 8080
  context-path: /

jetleaf:
  web:
    cors:
      enabled: true
    csrf:
      enabled: false
```

| Property | Default | Description |
| --- | --- | --- |
| `server.port` | `8080` | TCP port the HTTP server listens on. |
| `server.host` | `localhost` | Bind address. Use `0.0.0.0` inside a container. |
| `server.context-path` | `/` | Prefix prepended to every mapped route. |
| `jetleaf.web.cors.enabled` | `false` | Enable the built-in CORS filter. |
| `jetleaf.web.csrf.enabled` | `false` | Enable CSRF token enforcement. |
| `jetleaf.web.multipart.max.upload.size` | 50 MB | Whole-request multipart limit, in bytes. |
| `jetleaf.web.multipart.max.upload.size.per.file` | 10 MB | Per-file multipart upload limit, in bytes. |

Override any setting from the command line:

```bash
dart run bin/main.dart --server.port=9090 --jetleaf.web.csrf.enabled=false
```

See the [configuration reference](../reference/configuration-properties.md) for the complete list.

## Context path

`server.context-path` is applied once to every route. A controller mapped to `/api/users` and a method mapped to `/{id}` serves `GET {context-path}/api/users/{id}`. A controller annotated with `@RestController('/admin', true)` sets `ignoreContextPath: true` and is served outside the context path.

## Content negotiation

By default `jetleaf_web` negotiates the response representation from the request `Accept` header and the value the handler returns. Jetson is the default JSON mapper, and XML and YAML converters ship with the module. Control the offered media types with `@Produces` or the `produces` argument on mapping annotations:

```dart
@GetMapping(path: '/report', produces: [MediaType.APPLICATION_JSON, MediaType('application', 'xml')])
Report getReport() => Report.current();
```

If no converter can write the negotiated type, Jetleaf responds with `406 Not Acceptable`.

## Production checklist

- Register the generated AOT registrar in `bin/main.dart` (`aotRegistrar: registerGeneratedArtifacts`).
- Generate the production manifest with `jl build` before `dart compile exe`.
- Set `server.port` through the environment in container platforms.
- Enable CSRF protection for cookie-authenticated browser sessions. Disable it for token APIs.
- Use `@RestControllerAdvice` to standardize error payloads.
- Add an `ExceptionResolver` or advice for every domain exception that should map to a 4xx status.

## Next steps

- [Controllers](./controllers.md)
- [Request handling](./request-handling.md)
- [Build a blog API](../guides/build-a-blog-api.md)
