---
title: Controllers and routing
description: Declare REST controllers, web controllers, and request mappings with annotations or programmatically.
---

# Controllers and routing

Controllers are classes annotated with `@Controller` or `@RestController`. Methods annotated with `@GetMapping`, `@PostMapping`, `@PutMapping`, `@PatchMapping`, `@DeleteMapping`, or the general `@RequestMapping` become request handlers.

## `@RestController` vs `@Controller`

| Annotation | Return values | Typical use |
| --- | --- | --- |
| `@RestController` | Serialized directly to the response body (`ResponseBodyReturnValueHandler`). | JSON/XML/YAML APIs. |
| `@Controller` | View controllers whose handlers return view names or `Renderable` views rendered as HTML. | Server-rendered HTML pages. |

Both accept an optional base path and an optional `ignoreContextPath` flag:

```dart
@RestController('/api/users')
class UserController {}

@RestController('/internal', true)
class InternalController {}
```

When no base path is given, class-level `@RequestMapping(path: ...)` can be used instead.

## Mapping annotations

```dart
@RestController('/api/articles')
class ArticleController {
  final ArticleService _articles;

  ArticleController(this._articles);

  @GetMapping()
  Future<List<Article>> list(@RequestParam(required: false) String? tag) {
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
| `path` | Path pattern relative to the controller base path. Required for method mappings except root mappings, where the base path applies. |
| `consumes` | Accepted request media types. A request with a different `Content-Type` is rejected with `415 Unsupported Media Type`. |
| `produces` | Offered response media types for content negotiation. |

`@RequestMapping(method: HttpMethod.ANY, path: ...)` handles any method when needed.

## Path patterns

Path patterns support literal segments and `{variable}` placeholders:

```text
/api/articles
/api/articles/{id}
/api/articles/{articleId}/comments/{commentId}
```

- Placeholder names must match a `@PathVariable(value: 'name')` parameter (or the parameter name when `value` is omitted and the name is available in metadata).
- Literal segments take precedence over placeholders, and more specific patterns win over less specific ones when several routes match.
- Registering two handlers for the same method and path fails at startup.
- Trailing slashes are normalized. Query strings are not part of path matching.

### Regex path variables

A placeholder may include a regular expression to constrain the segment:

```dart
@GetMapping(path: '/{id:[0-9]+}')
Article getByNumericId(@PathVariable(value: 'id') String id) => _articles.findById(id);
```

If the segment does not match, the route does not match and Jetleaf responds with `404`.

## Mapping annotations on the class

`@RequestMapping` can also be placed on the class to define a base path:

```dart
@RestController()
@RequestMapping(path: '/api/orders', method: HttpMethod.GET)
class OrderController {
  @GetMapping(path: '/{id}')
  Order get(@PathVariable(value: 'id') String id) => Order.empty();
}
```

Method-level paths are appended to the class-level path. Method-level mappings override the class method for their specific endpoints.

## Status codes with `@ResponseStatus`

Annotate a handler or a controller with `@ResponseStatus(HttpStatus.ACCEPTED)` to set the HTTP status when the method returns normally:

```dart
@PostMapping(path: '/import')
@ResponseStatus(HttpStatus.ACCEPTED)
Future<ImportJob> startImport(@RequestBody() ImportRequest request) {
  return _importer.enqueue(request);
}
```

`@ResponseStatus` sets the default status; returning a `ResponseBody` with an explicit status takes precedence.

## CORS per controller

`@CrossOrigin` configures CORS for one controller or method without touching global configuration:

```dart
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

Global CORS is covered in [Middleware](./middleware.md#cors).

## Validation on request bodies

Add `jetleaf_validation` constraints to DTOs and annotate the body parameter with `@Validated()` to validate request bodies before the controller method runs:

```dart
class CreateArticle {
  @NotBlank()
  String title;

  @Size(min: 1, max: 5000)
  String body;

  CreateArticle({required this.title, required this.body});
}

@PostMapping(path: '/')
Future<Article> create(
  @RequestBody() @Validated() CreateArticle draft,
) {
  return _articles.create(draft.title, draft.body);
}
```

A validation failure throws `ConstraintViolationException`, which is reported by the built-in exception resolver as `400 Bad Request`. See [Validation](../ecosystem/validation.md).

## Programmatic routes

For cases where annotations are not enough, such as dynamic route registration from data, register routes through the router:

```dart
@Service()
class HealthRoutes {
  final RouterRegistry _routes;

  HealthRoutes(this._routes) {
    _routes.add(RouterBuilder()..get('/healthz', (request) {
      return ResponseBody.ok({'status': 'UP'});
    }));
  }
}
```

`RouterBuilder` exposes `get`, `post`, `put`, `patch`, `delete`, `getX`, `postX`, and so on; `group(prefix, router)` nests routes under a prefix and `and(other)` combines routers. Programmatic routes participate in the same filter chain, interceptors, and content negotiation as annotated controllers.

## Error handling

Exceptions thrown from handler methods are resolved by controller advice and exception resolvers. A handler can also return a `ResponseBody` with an error status directly:

```dart
@GetMapping(path: '/{id}')
Future<ResponseBody<Article>> get(@PathVariable(value: 'id') String id) async {
  final article = await _articles.findById(id);
  if (article == null) {
    return ResponseBody.of(HttpStatus.NOT_FOUND, {'error': 'Article not found'});
  }
  return ResponseBody.ok(article);
}
```

Prefer throwing an `HttpException` (for example `NotFoundException`) and handling it centrally so every endpoint produces a consistent error shape. See [Error handling](./error-handling.md).

## Next steps

- [Request handling](./request-handling.md)
- [Responses](./responses.md)
- [Error handling](./error-handling.md)
