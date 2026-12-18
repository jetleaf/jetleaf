---
title: Web overview
description: How jetleaf_web turns annotated Dart classes into routed HTTP handlers, binds requests, writes responses and resolves errors.
sidebar_position: 1
---

# Web overview

`jetleaf_web` is the HTTP server and web layer. Annotated Dart classes become
routes. The module binds request data to method parameters, negotiates content
types, serializes responses with Jetson, and resolves exceptions through
controller advice.

The module is optional. A CLI application never imports it. It is also built for
AOT: routes, handlers and message converters are generated at build time, so the
server does no reflection when it starts.

## What you will learn

- How to declare a controller and start the server.
- What the web module provides and where each part is documented.
- How one request moves from the socket to a handler and back.
- Which server settings have defaults you should know.

## Prerequisites

- Dart 3.9 or newer.
- A Jetleaf project with `jetleaf` and `jetleaf_web`.
- [Your first application](../getting-started/first-application.md) if you have
  not built one yet.

## Your first endpoint

Add the package:

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_web: ^2.1.2
```

A controller is a class with `@RestController`. Its methods are handlers when
they carry a mapping annotation.

```dart title="lib/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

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

Start the server and call it:

```bash title="terminal"
dart run bin/main.dart
curl http://localhost:8080/api/greetings/Ada
```

```text title="response"
{"message":"Hello, Ada!"}
```

`@RestController('/api/greetings')` sets the base path. `@GetMapping` adds
`/{name}`, and `@PathVariable` names the parameter that receives it. The returned
map is serialized as JSON because `@RestController` writes the return value to
the response body.

## What the module provides

| Capability | Where to read |
| --- | --- |
| Controllers, mappings and routing | [Controllers](./controllers.md) |
| Path variables, query parameters, headers, cookies, bodies, multipart, content negotiation | [Request handling](./request-handling.md) |
| Return types, `ResponseBody`, status codes, headers | [Responses](./responses.md) |
| Filters, interceptors, CORS, CSRF | [Middleware](./middleware.md) |
| Exception advice, exception resolvers, error responses | [Error handling](./error-handling.md) |
| Outbound HTTP calls with `RestClient` | [REST client](./rest-client.md) |
| Server-rendered views and JTL templates | [Views and templates](./views-and-templates.md) |
| File uploads | [Multipart](./request-handling.md) |

## How a request flows

1. **Filters** run around the whole request. CORS, CSRF and the security filter
   chain live here when those modules are present.
2. The **dispatcher** matches the method and path against registered routes.
3. **Interceptors** run before the handler and can short-circuit the request.
4. **Argument resolvers** fill the method parameters from the path, query
   string, headers, cookies and body.
5. The **controller method** runs and returns a value.
6. **Return value handlers** write the response, choosing a representation
   through content negotiation.
7. If a step throws, **exception resolvers** find a matching
   `@ExceptionHandler` in controller advice or a built-in resolver and write an
   error response.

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
| `jetleaf.web.multipart.max.upload.size.per.file` | 10 MB | Per-file multipart limit, in bytes. |

Override any setting from the command line:

```bash title="terminal"
dart run bin/main.dart --server.port=9090 --jetleaf.web.csrf.enabled=false
```

## Context path

`server.context-path` is applied once to every route. A controller mapped to
`/api/users` with a method mapped to `/{id}` serves
`GET {context-path}/api/users/{id}`. A controller annotated with
`@RestController('/admin', true)` sets `ignoreContextPath: true` and is served
outside the context path.

## Content negotiation

By default the module negotiates the representation from the request `Accept`
header and the value the handler returns. Jetson is the default JSON mapper, and
XML and YAML converters ship with the module. Narrow the offered types with
`produces`:

```dart title="lib/report_controller.dart"
@GetMapping(
  path: '/report',
  produces: [MediaType.APPLICATION_JSON, MediaType('application', 'xml')],
)
Report getReport() => Report.current();
```

If no converter can write the negotiated type, the server responds with
`406 Not Acceptable`.

## Summary

- `@RestController` maps a class, mapping annotations map methods.
- Parameters are bound by annotation, not by position.
- The default port is 8080 and the default host is `localhost`.
- CORS and CSRF are opt-in.
- The web layer is request/response. For streaming transports, see the SSE and
  WebSocket packages in the ecosystem.

## Next

- [Controllers](./controllers.md)
- [Request handling](./request-handling.md)
- [Error handling](./error-handling.md)
