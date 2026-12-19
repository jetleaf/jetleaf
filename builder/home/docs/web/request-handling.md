---
title: Request handling
description: Bind path variables, query parameters, headers, cookies, request bodies, and multipart uploads to controller parameters.
---

# Request handling

Jetleaf resolves controller method parameters from the HTTP request using annotation-driven resolvers. Parameters are extracted, validated, and converted to the declared Dart type before the handler is invoked.

## How a parameter is resolved

For each handler parameter, the resolver context chooses a resolver from the parameter's annotation and Dart type. The resolver extracts a raw value from the request, the conversion service converts it to the declared type, and validation runs when the parameter is marked `@Validated`.

Nullability is part of the contract. A required parameter that is missing, or a value that cannot be converted, raises a binding exception. The exception resolver turns that into `400 Bad Request`. Optional parameters must be nullable.

There are three customization points: a `Converter` for a custom type, a validated DTO for a complex body, and `WebConfigurer` where the framework exposes resolver registration.

## Supported parameter annotations

| Annotation | Source | Example |
| --- | --- | --- |
| `@PathVariable` | URI template variables | `@PathVariable(value: 'id') String id` |
| `@RequestParam` | Query string and form parameters | `@RequestParam(value: 'filter') String filter` |
| `@RequestHeader` | Request headers | `@RequestHeader(value: 'X-Trace-Id') String traceId` |
| `@CookieValue` | Cookies | `@CookieValue(value: 'session_id') String sessionId` |
| `@RequestBody` | Deserialized request body | `@RequestBody() CreateUser draft` |
| `@RequestPart` | Multipart part (file or field) | `@RequestPart(value: 'logo') MultipartFile? logo` |
| `@MatrixVariable` | Path segment matrix variables | `@MatrixVariable('color') String color` |
| `@SessionAttribute` | Session attributes | `@SessionAttribute('user') User user` |
| `@RequestAttribute` | Request attributes | `@RequestAttribute('traceId') String traceId` |

## Path variables

```dart title="lib/user_controller.dart"
@GetMapping(path: '/{id}')
Future<User> getUser(@PathVariable(value: 'id') String id) => _users.findById(id);
```

The annotation's `value` names the path placeholder. If omitted, the parameter name is used. Path values are always strings in the URI and are converted to the declared type (`int`, `UUID`, custom types with a converter) when possible; a failed conversion yields `400 Bad Request`.

## Query parameters

```dart title="lib/task_controller.dart"
@GetMapping()
Future<List<Task>> list(
  @RequestParam(value: 'status', required: false) String? status,
  @RequestParam(value: 'limit', required: false, defaultValue: '20') int limit,
) {
  return _tasks.list(status: status, limit: limit);
}
```

- Required by default. A missing required parameter produces `400 Bad Request` unless the parameter is nullable and `required: false` is set.
- Use `defaultValue` to supply a fallback.
- Query parameter names are case-sensitive.
- Repeated parameters can bind to `List<String>` or `Set<String>`.

## Request headers and cookies

```dart title="lib/session_controller.dart"
@GetMapping(path: '/me')
Future<User> me(
  @RequestHeader(value: 'Authorization') String authorization,
  @CookieValue(value: 'session_id', required: false) String? sessionId,
) {
  return _auth.resolve(authorization, sessionId);
}
```

Header names are matched case-insensitively. Use `required: false` with a nullable type for optional headers.

## Request bodies

`@RequestBody` deserializes the request body into the parameter type. With `jetleaf_web`, Jetson converts JSON (and XML or YAML when configured) using the declared type:

```dart title="lib/user_controller.dart"
class CreateUser {
  @NotBlank()
  final String name;

  @Email()
  final String email;

  const CreateUser({required this.name, required this.email});
}

@PostMapping(path: '/')
Future<ResponseBody<User>> create(
  @RequestBody() @Validated() CreateUser draft,
) async {
  final user = await _users.create(draft.name, draft.email);
  return ResponseBody.of(HttpStatus.CREATED, user);
}
```

- A malformed body produces `400 Bad Request`.
- An unsupported `Content-Type` produces `415 Unsupported Media Type`.
- When `jetleaf_validation` is installed, constraints on a `@Validated()` DTO parameter are evaluated before the method body runs; violations produce a `ConstraintViolationException` handled by the default resolver as `400`.
- Use `Map<String, dynamic>` or `List<dynamic>` for unstructured payloads.

To make a body optional, declare it nullable:

```dart title="lib/preview_controller.dart"
@PostMapping(path: '/preview')
Map<String, dynamic> preview(@RequestBody() Map<String, dynamic>? payload) =>
    {'received': payload != null};
```

## Multipart uploads

Add `@RequestPart` parameters to accept multipart form data. `MultipartFile` represents an uploaded file, and `Part` represents a generic part.

```dart title="lib/upload_controller.dart"
@PostMapping(path: '/upload', consumes: [MediaType.MULTIPART_FORM_DATA])
Future<ResponseBody<Map<String, Object>>> upload(
  @RequestPart(value: 'logo') MultipartFile? logo,
  @RequestPart(value: 'metadata') Map<String, dynamic>? metadata,
) async {
  final filename = logo?.getOriginalFilename() ?? 'none';
  final bytes = await logo?.getBytes() ?? Uint8List(0);
  return ResponseBody.of(HttpStatus.CREATED, {
    'filename': filename,
    'size': bytes.length,
    'metadata': metadata,
  });
}
```

`MultipartFile` exposes:

```dart
String getOriginalFilename();
int getSize();
Future<Uint8List> getBytes();
Future<void> transferTo(OutputStream output);
String getContentType(); // optional metadata
```

`Part` exposes `getBytes()` and `getSize()` for non-file parts. Multipart parsing only runs when the request has `Content-Type: multipart/form-data`; configure size limits with `jetleaf.web.multipart.*` properties.

## A complete binding example

One handler that uses several sources at once:

```dart title="lib/search_controller.dart"
@RestController('/api/search')
class SearchController {
  final SearchService _search;

  SearchController(this._search);

  @GetMapping(path: '/{category}')
  Future<SearchResult> search(
    @PathVariable(value: 'category') String category,
    @RequestParam(value: 'q', required: false) String? query,
    @RequestParam(value: 'page', required: false, defaultValue: '0') int page,
    @RequestParam(value: 'tag', required: false) List<String>? tags,
    @RequestHeader(value: 'Accept-Language', required: false) String? language,
    @CookieValue(value: 'session_id', required: false) String? sessionId,
  ) {
    return _search.run(category, query, page, tags, language, sessionId);
  }
}
```

```bash title="terminal"
curl 'http://localhost:8080/api/search/books?q=dart&page=2&tag=aot&tag=web' \
  -H 'Accept-Language: en' \
  --cookie 'session_id=abc123'
```

| Parameter | Value | Why |
| --- | --- | --- |
| `category` | `books` | Path segment. |
| `query` | `dart` | Query parameter. |
| `page` | `2` | Converted from the string to `int`. |
| `tags` | `[aot, web]` | Repeated parameter bound to a list. |
| `language` | `en` | Header, matched case-insensitively. |
| `sessionId` | `abc123` | Cookie. |

Without the query string, the optional values are `null` and `page` is `0` from its default.

## Optional values and defaults

- Parameters are required by default.
- `required: false` must be paired with a nullable Dart type, or binding fails.
- `defaultValue` supplies a fallback and makes the parameter optional.
- A missing required parameter fails the request with `400 Bad Request`.
- Repeated query parameters bind to `List<T>` or `Set<T>`. Comma-separated values do too.

## Matrix variables

Matrix variables live inside a path segment, after a semicolon:

```dart title="lib/user_controller.dart"
@GetMapping(path: '/users/{id}')
User user(
  @PathVariable(value: 'id') String id,
  @MatrixVariable('color') String? color,
) => _users.find(id, color);
```

```bash title="terminal"
curl 'http://localhost:8080/users/42;color=red'
```

## Testing the binding

Assert over HTTP instead of calling the controller directly. That is the only way to catch a wrong annotation name or a missing default.

```dart title="test/search_test.dart"
final request = await client.getUrl(
  base.resolve('/api/search/books?q=dart&page=2&tag=aot&tag=web'),
);
final response = await request.close();

expect(response.statusCode, 200);
```

## Content negotiation for request bodies

`@PostMapping(consumes: [MediaType.APPLICATION_JSON])` (or a list) restricts accepted media types. The converter registry selects an `HttpMessageConverter` that can read the declared parameter type from the request content type. Jetson-based converters handle JSON by default; XML and YAML converters can be configured with the appropriate media types.

## Binding to a request object

When many parameters are involved, group them into a plain object and bind it with `@RequestBody` for JSON or with query parameters using a model binder. Prefer explicit parameters for small endpoints and a DTO with validation constraints for complex forms.

## Parameter conversion

Jetleaf converts incoming strings to the declared parameter type using the conversion service. Built-in conversions include:

- `String`, `int`, `double`, `num`, `bool`
- `DateTime`, `Duration`, `Uri`
- Enums by name (case-insensitive)
- `List<T>` and `Set<T>` for repeated parameters or comma-separated values
- Custom types with a registered `Converter`

If conversion fails, the resolver throws a binding exception that maps to `400 Bad Request`.

## Accessing the raw request

For advanced cases, inject `ServerHttpRequest` and `ServerHttpResponse` directly into the handler:

```dart title="lib/debug_controller.dart"
@GetMapping(path: '/debug')
Map<String, Object?> debug(ServerHttpRequest request, ServerHttpResponse response) {
  response.getHeaders().set(HttpHeaders.CACHE_CONTROL, 'no-store');
  return {
    'method': request.getMethod().name,
    'uri': request.getRequestURI().toString(),
    'headers': request.getHeaders().toSingleValueMap(),
  };
}
```

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `400` on an optional parameter | Non-nullable type with `required: false` | Make the Dart type nullable |
| Wrong value bound | Annotation names a different key | Check `value:` against the URL or header |
| Body is `null` | No body or no `Content-Type` | Send a body with the right type |
| `415` for a body | Unsupported `Content-Type` | Send JSON or register a converter |
| Empty list | Query key does not match | Check the repeated parameter name |
| Validation ignored | `@Validated` missing on the body | Add it to the parameter |
| Header missing | Case or name mismatch | Header names are case-insensitive, names are not |

## Related documentation

- [Web overview](./overview.md)
- [Controllers](./controllers.md)
- [Responses](./responses.md)
- [Multipart](./multipart.md)
- [Validation](../ecosystem/validation.md)
