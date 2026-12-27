<div align="center">

# jetleaf_web

**The HTTP server, routing, and request-processing layer of the Jetleaf framework.**

[![pub package](https://img.shields.io/pub/v/jetleaf_web.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_web)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_web` turns a Jetleaf application into a web application. It supplies an embedded `dart:io` HTTP server, annotation-driven controllers, a routing DSL, request/response abstractions, content negotiation, JSON/XML/YAML message converters, multipart parsing, sessions, CSRF and CORS filters, centralized exception handling, and template rendering through `jtl`.

## Features

- **Embedded HTTP server** — `IoWebServer` binds `server.host` and `server.port` (defaults `localhost:8080`) on `dart:io`, with optional SSL/TLS through an `IoWebServerSecurityContextFactory`.
- **Annotation-driven controllers** — `@Controller`, `@RestController`, `@ControllerAdvice`, `@RestControllerAdvice`, `@RequestMapping`, and the `@GetMapping` / `@PostMapping` / `@PutMapping` / `@PatchMapping` / `@DeleteMapping` shortcuts.
- **Parameter binding** — `@PathVariable`, `@RequestParam`, `@RequestHeader`, `@RequestBody`, `@RequestPart`, `@MatrixVariable`, `@CookieValue`, `@RequestAttribute`, and `@SessionAttribute`.
- **Routing DSL** — `RouterBuilder` with `route`, `group`, `child`, `and`, and `build`, plus `get` / `post` / `put` / `delete` helpers and `GET` / `POST` route constants.
- **HTTP primitives** — `HttpMethod`, `HttpStatus`, `HttpHeaders`, `MediaType`, `HttpCookie`, `HttpCookies`, `HttpSession`, `CacheControl`, `ETag`, `HttpRange`, `ContentDisposition`, `HttpBody`, and `ResponseBody`.
- **Content negotiation** — Accept-header negotiation with `AcceptHeaderNegotiationStrategy` and `DefaultContentNegotiationResolver`.
- **Message converters** — JSON, XML and YAML through Jetson (`Jetson2HttpMessageConverter`, `Jetson2XmlHttpMessageConverter`, `Jetson2YamlHttpMessageConverter`), form data (`FormHttpMessageConverter`), strings and byte arrays.
- **Multipart uploads** — `MultipartParser`, `IoMultipartRequest`, `IoPart`, and `MultipartFile`.
- **Exception handling** — `@ExceptionHandler` methods on advice classes, `ControllerExceptionHandler`, `RestControllerExceptionHandler`, `HtmlExceptionResolver`, and `RestExceptionResolver`.
- **Filters and interceptors** — `Filter`, `FilterManager`, `HandlerInterceptor`, `HandlerInterceptorManager`, `CorsFilter`, and `CsrfFilter`.
- **Sessions** — `HttpSession` with attribute storage, cookie handling, and invalidation.
- **Views and templates** — `View`, `ViewContext`, `Renderable`, `ErrorPage`, and `jtl` integration.
- **Outbound REST client** — request/response abstractions and an IO-backed executor in `rest.dart` and `io.dart`.

## Installation

```yaml
dependencies:
  jetleaf_core: ^2.1.0
  jetleaf_web: ^2.1.2
  jetson: ^2.1.1
  jtl: ^2.1.0
```

```sh
dart pub get
```

Import the whole surface with `package:jetleaf_web/jetleaf_web.dart`, or one barrel at a time:

| Import | Contents |
|:---|:---|
| `annotation.dart` | Request mapping, parameter, and resolver annotations |
| `http.dart` | HTTP methods, statuses, headers, media types, sessions, cookies, bodies |
| `server.dart` | Dispatcher, handler mapping/adapter, argument and return-value handling, converters, filters, multipart, routing, request/response interfaces |
| `io.dart` | `dart:io` server, request, response, multipart, encoding, and REST client implementations |
| `rest.dart` | Outbound REST client abstractions |
| `config.dart` | Auto-configuration classes |
| `context.dart` | `ServerContext`, `WebApplicationContext`, `ServerWebApplicationContext` |
| `converter.dart` | HTTP message converters and registry |
| `cors.dart` / `csrf.dart` | CORS and CSRF support |
| `exception.dart` | Web exceptions and resolvers |
| `path.dart` | Path pattern parsing and matching |
| `web.dart` | Views, error pages, events, URI builder, web configurer |
| `jtl.dart` / `jetson.dart` | Re-exports of the template and JSON engines |

## Quick Start

The routing DSL builds a `RouterSpec` without starting a server:

```dart
import 'package:jetleaf_web/jetleaf_web.dart';

void main() {
  final router = RouterBuilder()
    ..route(GET('/health'), (req) => {'status': 'UP'})
    ..group('/api/v1', RouterBuilder()
      ..route(GET('/users'), (req) => ['Alice', 'Bob'])
      ..route(POST('/users'), (req) => {'created': true})
      ..route(GET('/users/{id}'), (req) => {'id': 'USR-101'}));

  final spec = router.build();
  for (final route in spec.routes) {
    print('${route.method} ${route.path}');
  }
  // GET /health
  // GET /api/v1/users
  // POST /api/v1/users
  // GET /api/v1/users/{id}
}
```

A web application starts the server through `ServerWebApplicationContext`, which `JetleafApplication` creates when `jetleaf_web` is on the classpath:

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/context.dart';

@JetleafApplicationStarter()
class MyApplication {}

void main(List<String> args) async {
  final context = await JetleafApplication.run(MyApplication(), args);
  if (context == null) return;

  final server = (context as ServerWebApplicationContext).getWebServer();
  print('Listening on ${server.getUri()}');

  await JetleafApplication.exit(context, []);
}
```

## Core Concepts

### Controllers and mappings

A `@RestController` is a `@Controller` whose return values are written as the response body. The class-level value is the base path; method-level mappings append to it. `@RequestMapping` carries `path`, a required `method`, and `consumes` / `produces` media types. The shorthand annotations fix the method.

### Handler pipeline

```
HTTP request
  → Filter chain (CORS, CSRF, custom filters)
  → ServerDispatcher
  → HandlerMapping (route match)
  → HandlerAdapter (argument resolution, invocation)
  → ReturnValueHandler (ResponseBody, JSON, XML, YAML, string, void, view, redirect)
  → HTTP message converter
  → ServerHttpResponse
```

### Arguments and return values

`MethodArgumentResolver` implementations read the request into method parameters. `ReturnValueHandler` implementations turn the method result into a response. A method on a `@RestController` that returns a plain object is serialized by the JSON handler; a method that returns `ResponseBody<T>` controls status and headers explicitly.

### Server request and response

Handlers receive `ServerHttpRequest` and can write to `ServerHttpResponse`. `HttpHeaders`, `HttpStatus`, and `MediaType` are shared with the `dart:io` implementation.

## Examples

### REST controller

```dart
import 'package:jetleaf_web/jetleaf_web.dart';

class Product {
  final String id;
  final String name;
  Product(this.id, this.name);
}

class ProductService {
  final _items = <String, Product>{};

  List<Product> all() => _items.values.toList();
  Product? find(String id) => _items[id];
  Product save(Product product) => _items[product.id] = product;
  List<Product> search(String query, {int page = 1, String? tenant}) =>
      all().where((p) => p.name.contains(query)).toList();
}

@RestController('/api/products')
class ProductController {
  final ProductService _service;

  ProductController(this._service);

  @GetMapping()
  List<Product> list() => _service.all();

  @GetMapping(path: '/{id}')
  ResponseBody<Product> getById(@PathVariable(value: 'id') String id) {
    final product = _service.find(id);
    if (product == null) {
      return ResponseBody.of(HttpStatus.NOT_FOUND);
    }
    return ResponseBody.ok(product);
  }

  @PostMapping()
  ResponseBody<Product> create(@RequestBody() Product product) =>
      ResponseBody.of(HttpStatus.CREATED, _service.save(product));

  @GetMapping(path: '/search')
  List<Product> search(
    @RequestParam(value: 'q') String query,
    @RequestParam(value: 'page', required: false, defaultValue: '1') int page,
    @RequestHeader(value: 'x-tenant', required: false) String? tenant,
  ) => _service.search(query, page: page, tenant: tenant);
}
```

### Exception advice

```dart
@RestControllerAdvice()
class ApiExceptionHandler {
  @ExceptionHandler([ClassType<NotFoundException>()])
  ResponseBody<Map<String, Object?>> notFound(NotFoundException ex) =>
      ResponseBody.of(HttpStatus.NOT_FOUND, {
        'error': 'not_found',
        'message': ex.message,
      });

  @ExceptionHandler([ClassType<Exception>()])
  ResponseBody<Map<String, Object?>> fallback(Exception ex) =>
      ResponseBody.of(HttpStatus.INTERNAL_SERVER_ERROR, {
        'error': 'internal_error',
      });
}
```

`ClassType<T>()` comes from `jetleaf_core`. A handler may take the exception as a parameter and returns the response value; returning `null` lets the next resolver try.

### HTTP headers, status and URI building

```dart
import 'package:jetleaf_web/jetleaf_web.dart';

final headers = HttpHeaders()
  ..setContentType(MediaType.APPLICATION_JSON)
  ..setAccept([MediaType.APPLICATION_JSON, MediaType.TEXT_HTML])
  ..set('X-Request-Trace', 'trace-99238');

final uri = const SimpleUriBuilder().build(
  '/api/v1/users/{userId}/orders/{orderId}',
  {'userId': 'USR-891', 'orderId': 'ORD-4492'},
  {'expand': 'items,customer'},
);
// /api/v1/users/USR-891/orders/ORD-4492?expand=items%2Ccustomer
```

### Multipart upload

```dart
import 'dart:io';

import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/api/files')
class FileController {
  final MultipartResolver _multipart;

  FileController(this._multipart);

  @PostMapping(path: '/upload')
  Future<ResponseBody<Map<String, Object?>>> upload(ServerHttpRequest request) async {
    if (!_multipart.isMultipart(request)) {
      return ResponseBody.of(HttpStatus.BAD_REQUEST, {'error': 'not multipart'});
    }

    final multipart = await _multipart.resolveMultipart(request);
    try {
      final avatar = multipart.getFile('avatar');
      if (avatar != null && !avatar.isEmpty()) {
        await avatar.transferTo(
          File('uploads/${avatar.getOriginalFilename()}').openWrite(),
        );
      }
      return ResponseBody.ok({'saved': avatar?.getOriginalFilename()});
    } finally {
      await _multipart.cleanupMultipart(multipart);
    }
  }
}
```

## Content Negotiation and Environment Properties

The web stack registers a global Jetson mapper. Two optional properties configure it:

| Property | Type | Default | Meaning |
|:---|:---|:---|:---|
| `jetleaf.jetson.naming-strategy` | String | `snake-case` | Field-name strategy for the global mapper: `snake-case`, `kebab-case`, or `camel-case` / `none` / `identity` (no transformation). An unknown value throws with the supported list. |
| `jetleaf.jetson.pretty-print` | bool | `true` | Pretty-prints JSON written by the global mapper. |

Server binding is configured with `server.host` and `server.port` (defaults `localhost` and `8080`); `server.context-path` sets the application context path.

## Caveats and Limitations

- **AOT needs a generated registry.** Controllers, converters, and request DTOs are resolved through the registry synthesized by `jetleaf_tools` (`jl build`). Running without it in a compiled binary produces lookup failures. Development runs generate it on demand.
- **`@GetMapping(path: ...)`, not positional.** The shorthand annotations accept only named arguments (`path`, `consumes`, `produces`). `@PathVariable(value: 'id')` is also named; `@PathVariable()` uses the parameter name.
- **`@RestController` implies a response body, but return types still matter.** A `String` return is handled by the string handler; a `ResponseBody` return controls status explicitly. Returning `null` from a `ResponseBody` handler produces `204 No Content` when no status was set.
- **Browser `Accept` headers.** As of 2.1.2 the `@RestController` response handler advertises JSON media types only, so a browser's HTML-preferring `Accept` header no longer turns a normal response into a 500. Error responses also fall back to JSON.
- **`@ComponentScan` restricts mapping.** When any `@ComponentScan` declares usable package roots, controllers outside them are not mapped. With no declared roots, mapping is unrestricted.
- **Multipart streams must be consumed.** Read or drain every part; otherwise the underlying request stream stays open.
- **Template caching in `jtl` keys on template location.** Re-rendering the same location with different attributes can return the first cached output; use distinct locations or clear the cache.

## Testing

```sh
dart test
```

Test bootstrap entries call `ensureTestAotRegistered()` from `test/test_helpers.dart` so the warm test VM has the registrar loaded. HTTP integration tests start the application on port `0` and read the chosen port from `ServerWebApplicationContext.getWebServer().getUri()`.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Web documentation | [jetleaf.hapnium.com/docs/web](https://jetleaf.hapnium.com/docs/web) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
