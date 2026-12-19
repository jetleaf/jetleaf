---
title: Controllers and routing
description: Declare REST controllers, web controllers, and request mappings with annotations or programmatically.
---

# Controllers and routing

Controllers are classes annotated with `@Controller` or `@RestController`. Methods annotated with `@GetMapping`, `@PostMapping`, `@PutMapping`, `@PatchMapping`, `@DeleteMapping`, or the general `@RequestMapping` become request handlers.

## How controllers are registered

A controller is a pod. Component scanning finds the stereotype annotation, and the generated AOT metadata records its class, mappings and handler methods. At startup the route registry is populated from that metadata.

Three consequences follow:

- A controller that is not scanned is not a controller, even if it has mapping annotations. Check the component-scan roots and the generated registry.
- Registering the same HTTP method and path twice does not fail. The later registration replaces the earlier handler for that pattern and method, and the winner depends on registration order. Keep paths unique.
- Because routes are generated, adding or renaming a mapping usually requires `jl build`. In development `jl dev` rebuilds; a stale build is the usual reason a new route returns `404`.

Different methods on the same path coexist: `GET /api/users` and `POST /api/users` are separate entries.

## `@RestController` vs `@Controller`

| Annotation | Return values | Typical use |
| --- | --- | --- |
| `@RestController` | Handled by the configured return-value handlers: JSON for objects, maps and lists; text for `String`; `ResponseBody` for an explicit status and headers. | JSON/XML/YAML APIs. |
| `@Controller` | `String` values are treated as view names and rendered as HTML; `PageView` renders a template. | Server-rendered HTML pages. |

Both accept an optional base path and an optional `ignoreContextPath` flag:

```dart title="lib/user_controller.dart"
@RestController('/api/users')
class UserController {}

@RestController('/internal', true)
class InternalController {}
```

When no base path is given, class-level `@RequestMapping(path: ...)` can be used instead.

## Mapping annotations

```dart title="lib/article_controller.dart"
@RestController('/api/articles')
class ArticleController {
  final ArticleService _articles;

  ArticleController(this._articles);

  @GetMapping()
  Future<List<Article>> list(@RequestParam(value: 'tag', required: false) String? tag) {
    return _articles.findByTag(tag);
  }

  @GetMapping(path: '/{id}')
  Future<Article> get(@PathVariable(value: 'id') String id) {
    return _articles.findById(id);
  }

  @PostMapping(path: '/', consumes: [MediaType.APPLICATION_JSON])
  Future<ResponseBody<Article>> create(@RequestBody() Article article) async {
    final saved = await _articles.save(article);
    return ResponseBody.of(HttpStatus.CREATED, saved);
  }

  @PutMapping(path: '/{id}')
  Future<Article> replace(@PathVariable(value: 'id') String id, @RequestBody() Article article) {
    return _articles.replace(id, article);
  }

  @PatchMapping(path: '/{id}')
  Future<Article> update(@PathVariable(value: 'id') String id, @RequestBody() Map<String, dynamic> changes) {
    return _articles.patch(id, changes);
  }

  @DeleteMapping(path: '/{id}')
  Future<void> delete(@PathVariable(value: 'id') String id) {
    return _articles.delete(id);
  }
}
```

Each shorthand extends `RequestMapping` and fixes `method` (`HttpMethod.GET`, `POST`, `PUT`, `PATCH`, `DELETE`). Common options:

| Option | Meaning |
| --- | --- |
| `path` | Path pattern relative to the controller base path. Optional: `@GetMapping()` maps the base path itself. |
| `consumes` | Declared request media types. This does not reject requests; it only supplies a default `Content-Type` when the request has none. |
| `produces` | Declared response media types. This does not drive negotiation either; use the separate `@Produces` annotation for that. |

`RequestMapping.method` is required, and there is no `HttpMethod.ANY`. To handle several methods, declare one mapping per method or use a programmatic route.

## Handler method shape

A handler method can declare:

- Any supported request parameter annotation: `@PathVariable`, `@RequestParam`, `@RequestHeader`, `@CookieValue`, `@RequestBody`, `@RequestPart`, `@MatrixVariable`, `@RequestAttribute`, `@SessionAttribute` (declared method-target only for now).
- `ServerHttpRequest`, `ServerHttpResponse`, `WebRequest`, a `View` context or a `PageView` directly.

It can return:

- A plain object, `Map` or `List` for JSON serialization (in a `@RestController`).
- `ResponseBody<T>` for an explicit status and headers.
- `void` or `Future<void>` when it writes the response itself; with nothing written the result is `204 No Content`.
- A `String`, which is written verbatim for a REST controller, or treated as a view name in a `@Controller`.
- `PageView` (rendered as a template) in a `@Controller`.
- `"redirect:/path"` or a `RedirectView` for a redirect.

The adapter picks the return value handler from the return type. A method that returns `String` in a REST controller writes text, not JSON. Return a `Map` or an object when you mean JSON.

`Renderable` is not a controller return type. It is the contract implemented by `@WebView` classes, covered in [Views and templates](./views-and-templates.md).

## Path patterns

Path patterns support literal segments, `{variable}` placeholders, regex placeholders and wildcards:

```text
/api/articles
/api/articles/{id}
/api/articles/{id:[0-9]+}
/api/articles/{articleId}/comments/{commentId}
/api/files/**
/api/files/*
```

- `*` matches one segment; `**` matches one or more segments (not zero).
- Variable names must match `[a-zA-Z_][a-zA-Z0-9_]*`, must start with `/`, and the pattern may not contain `//` or nested braces. The maximum is 256 segments by default.
- Placeholder names must match a `@PathVariable(value: 'name')` parameter, or the parameter name when `value` is omitted and metadata supplies it.
- Trailing slashes are normalized away (except the root). Query strings are not part of path matching.
- Matrix parameters are not stripped: `/users/42;color=red` yields `id == "42;color=red"`.

### Matching precedence

When several patterns match, `PathPatternParser.matchBest` ranks them by:

1. Fewer wildcard segments (so `*` and `**` lose to literal or variable segments).
2. Higher specificity score: literal `10000`, variable `100`, `*` `50`, `**` `1`.
3. Static patterns are compared by exact string equality before patterned ones.

A regex placeholder is a variable segment, so it does not outrank a plain placeholder. Ties are not a stable contract: do not rely on registration order or on regex specificity. Make patterns unambiguous instead.

```text
GET /api/articles/latest

/api/articles/latest   <- matched
/api/articles/{id}     <- not invoked (literal outranks variable)
```

You can tune matching with `WebConfigurer.configurePathPatternParser`: `caseInsensitive`, `optionalTrailingSlash` and `strict`. `strict` is currently stored but not applied, and case-insensitive matching does not affect exact static routes.

### Regex path variables

A placeholder may include a regular expression to constrain the segment:

```dart title="lib/article_controller.dart"
@GetMapping(path: '/{id:[0-9]+}')
Article getByNumericId(@PathVariable(value: 'id') String id) => _articles.findById(id);
```

The regex is anchored at both ends. If the segment does not match, the route does not match and Jetleaf responds with `404`.

## Mapping annotations on the class

`@RequestMapping` can also be placed on the class to define a base path:

```dart title="lib/order_controller.dart"
@RestController()
@RequestMapping(path: '/api/orders', method: HttpMethod.GET)
class OrderController {
  @GetMapping(path: '/{id}')
  Order get(@PathVariable(value: 'id') String id) => Order.empty();
}
```

Method-level paths are concatenated to the class-level path. A method-level mapping whose HTTP method differs from the class-level method is a startup error (`BadRequestException`), not an override. Class-level `consumes` and `produces` are inherited only when the method-level lists are empty.

Paths are concatenated literally, not joined with a separator. Start every mapping path with `/`.

## `@Produces`

`@Produces([MediaType.APPLICATION_XML])` on a class or method declares the response media types used by content negotiation, and is what enables the XML and YAML return value handlers. It is separate from `RequestMapping.produces`.

## Status codes with `@ResponseStatus`

Annotate a handler or a controller with `@ResponseStatus(HttpStatus.ACCEPTED)` to set the HTTP status when the method returns normally:

```dart title="lib/import_controller.dart"
@PostMapping(path: '/import')
@ResponseStatus(HttpStatus.ACCEPTED)
Future<ImportJob> startImport(@RequestBody() ImportRequest request) {
  return _importer.enqueue(request);
}
```

`@ResponseStatus` is applied before the return value handler runs, so it overwrites a status the handler set imperatively. A `ResponseBody` with an explicit status, or a `PageView` status, still wins.

## CORS per controller

`@CrossOrigin` configures CORS metadata for one controller or method:

```dart title="lib/public_controller.dart"
@RestController('/api/public')
@CrossOrigin(
  origins: ['https://app.example.com'],
  methods: [HttpMethod.GET, HttpMethod.POST],
  allowedHeaders: ['Content-Type', 'Authorization'],
  allowCredentials: true,
  maxAge: 3600,
)
class PublicController {}
```

Fields are `origins`, `methods` (`List<HttpMethod>`), `allowedHeaders`, `exposedHeaders`, `allowCredentials` and `maxAge` (default 1800 seconds). The dispatcher applies the annotation after routing, and the current implementation writes the `Access-Control-*` values to the request headers rather than the response. Use the CORS filter for headers a browser must receive. See [Middleware](./middleware.md#cors).

## Validation on request bodies

`jetleaf_web` does not depend on `jetleaf_validation` and does not validate arguments itself. `@Validated()` on a parameter is not enough: validation happens only if your application installs the validation interceptor (AOP), and `ConstraintViolationException` is not an `HttpException`, so without advice it becomes `500`.

If you use validation, add constraints to the DTO and map violations in a `@RestControllerAdvice`:

```dart title="lib/article_controller.dart"
class CreateArticle {
  @NotBlank()
  String title;

  @Size(min: 1, max: 5000)
  String body;

  CreateArticle({required this.title, required this.body});
}

@PostMapping(path: '/')
Future<Article> create(@RequestBody() CreateArticle draft) {
  return _articles.create(draft.title, draft.body);
}
```

```dart title="lib/api_exception_handler.dart"
@ExceptionHandler([ClassType<ConstraintViolationException>()])
ResponseBody<Map<String, Object>> invalid(ConstraintViolationException ex) =>
    ResponseBody.of(HttpStatus.UNPROCESSABLE_ENTITY, {
      'error': 'validation_failed',
      'violations': ex.report.getViolations().map((v) => v.getMessage()).toList(),
    });
```

See [Validation](../ecosystem/validation.md).

## Programmatic routes

For cases where annotations are not enough, such as dynamic route registration from data, implement `RouterRegistrar` (a pod) and register routes into the `RouterRegistry` it receives:

```dart title="lib/health_routes.dart"
@Service()
class HealthRoutes implements RouterRegistrar {
  @override
  void register(RouterRegistry registry) {
    registry.add(get('/healthz', (request) {
      return ResponseBody.ok({'status': 'UP'});
    }));
  }
}
```

The routing API is:

- `RouterBuilder([pathPrefix, ignoreContextPath])` with `route(Route, handler)`, `routeX(Route, (request, response) => ...)`, `child`, `childX`, `and(other)`, `group(prefix, router)`, `noContextPath(bool)` and `build()`.
- Top-level DSL helpers `get`, `post`, `put`, `patch`, `delete` (and the `X` variants) that create a `RouterBuilder` with one route. Route classes are `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `OPTIONS` and `HEAD`.

`RouterBuilder` ignores the application context path by default, unlike controller annotations. Call `noContextPath(false)` to include it.

Programmatic routes participate in the same filter chain, interceptors and content negotiation as annotated controllers. You can also register a `RouterBuilder` pod, or add routes through `WebConfigurer.addViews(RouterBuilder)`.

## Error handling

Exceptions thrown from handler methods are resolved by controller advice and exception resolvers. A handler can also return a `ResponseBody` with an error status directly:

```dart title="lib/article_controller.dart"
@GetMapping(path: '/{id}')
Future<ResponseBody<Object>> get(@PathVariable(value: 'id') String id) async {
  final article = await _articles.findById(id);
  if (article == null) {
    return ResponseBody.of(HttpStatus.NOT_FOUND, {'error': 'Article not found'});
  }
  return ResponseBody.ok(article);
}
```

Use `ResponseBody<Object>` (or a shared error DTO) when success and error bodies have different types. Prefer throwing an `HttpException` (for example `NotFoundException`) and handling it centrally so every endpoint produces a consistent error shape. See [Error handling](./error-handling.md).

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| `404` for a new route | Stale generated registry | Run `jl build` |
| `404` for a known path with the wrong method | The route registry matches the method exactly | Use the declared method |
| `405 Method Not Allowed` | A custom mapping returned a handler for another method | Align the mapping or use the right method |
| `500` for a conversion failure | `InvalidArgumentException` is not an `HttpException` | Map it in advice |
| `500` for a body | Unsupported `Content-Type` (`HttpMediaTypeNotSupportedException`) | Register a converter or map it to `415` |
| `500` for a missing query/header/cookie | `InvalidArgumentException` | Use `required: false` or map it in advice |
| Handler never runs | A filter short-circuited the request | Check filter order and logs |
| Wrong route wins | Patterns overlap and tie | Make the patterns unambiguous |
