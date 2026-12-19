---
title: Request handling
description: Bind path variables, query parameters, headers, cookies, request bodies, sessions, and multipart uploads to controller parameters.
---

# Request handling

Jetleaf resolves controller method parameters from the HTTP request with annotation-driven resolvers. Each parameter is extracted, converted to its declared Dart type, and passed to the handler.

## How a parameter is resolved

For each handler parameter, in declaration order, the resolver manager asks each registered resolver whether it can handle the parameter and uses the first match. A resolver is matched from the parameter's direct annotations and its Dart type. The resolver extracts a raw value from the request, and the conversion service converts it to the declared type.

Required-ness comes from the annotation, not from Dart nullability. `RequestParameter.required` defaults to `true`; set `required: false` or a `defaultValue` to make a value optional, and make the Dart type nullable so the `null` can be passed.

There is no model binder. Customization happens through a `Converter` for a custom type, a custom `RequestParameter` annotation paired with a `Resolver` through `@ResolvedBy`, or `WebConfigurer.addArgumentResolvers` for a custom `MethodArgumentResolver`. The built-in resolvers are in `annotation/resolvers.dart`.

## Supported parameter annotations

| Annotation | Source | Example | Fields |
| --- | --- | --- | --- |
| `@PathVariable` | URI template variables | `@PathVariable(value: 'id') String id` | `value`, `required`, `defaultValue` |
| `@RequestParam` | Query string and form parameters | `@RequestParam(value: 'filter') String filter` | `value`, `required`, `defaultValue` |
| `@RequestHeader` | Request headers | `@RequestHeader(value: 'X-Trace-Id') String traceId` | `value`, `required`, `defaultValue` |
| `@CookieValue` | Cookies | `@CookieValue(value: 'session_id') String sessionId` | `value`, `required`, `defaultValue` |
| `@RequestBody` | Deserialized request body | `@RequestBody() CreateUser draft` | none |
| `@RequestPart` | Multipart part (file or field) | `@RequestPart(value: 'logo') MultipartFile? logo` | `value`, `required`, `contentType`, `maxSize` |
| `@MatrixVariable` | Path segment matrix variables | `@MatrixVariable(value: 'color') String color` | `value`, `pathVar`, `required`, `defaultValue` |
| `@RequestAttribute` | Request attributes | `@RequestAttribute(value: 'traceId') String traceId` | `value`, `required`, `defaultValue` |
| `@SessionAttribute` | Session attributes | `@SessionAttribute(value: 'user') User user` | `value`, `required`, `defaultValue` |

All of these constructors take named arguments. `@SessionAttribute` is currently declared with `@Target({TargetKind.method})`, so the analyzer rejects it on a parameter until that target is widened; prefer reading the session from an injected `ServerHttpRequest`.

Handlers can also declare a `ServerHttpRequest`, `ServerHttpResponse`, `WebRequest`, `View` context or `PageView` parameter, which the framework resolvers supply directly.

## Path variables

```dart title="lib/user_controller.dart"
@GetMapping(path: '/{id}')
Future<User> getUser(@PathVariable(value: 'id') String id) => _users.findById(id);
```

The annotation's `value` names the path placeholder. If omitted, the parameter name is used. Path values are always strings in the URI and are converted to the declared type (`int`, `UUID`, custom types with a converter) when possible. A missing path variable throws `PathVariableException`, which is a `400 Bad Request`.

Matrix parameters stay in the path segment, so `/users/42;color=red` gives `id == "42;color=red"` unless you parse it yourself or use `@MatrixVariable`.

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

- Required by default. A missing required parameter throws `InvalidArgumentException`; `required: false` yields `defaultValue` or `null`.
- Use `defaultValue` to supply a fallback.
- Query parameter names are case-sensitive.
- The resolver reads the first value only. A `List<T>` parameter receives a one-element list, and comma-separated values are not split. To read repeated values, inject `ServerHttpRequest` and call `getParameterValues(name)`.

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

Header names are matched case-insensitively. `getFirst` splits a comma-separated header value and returns the first token, so a multi-valued header bound to a `String` keeps only the first value. Cookie names are case-sensitive. Use `required: false` with a nullable type for optional values.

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
Future<ResponseBody<User>> create(@RequestBody() CreateUser draft) async {
  final user = await _users.create(draft.name, draft.email);
  return ResponseBody.of(HttpStatus.CREATED, user);
}
```

- A malformed body throws `HttpMessageNotReadableException`, a `400 Bad Request`.
- A body that no converter can read throws `HttpMediaTypeNotSupportedException`, whose default status is `500`. Map it to `415` in a controller advice if you want that response.
- `@Validated` does not, by itself, validate a web parameter: `jetleaf_web` does not depend on `jetleaf_validation`. If your application installs a validation interceptor, map `ConstraintViolationException` in advice to produce a `400` or `422`.
- Use `Map<String, dynamic>` or `List<dynamic>` for unstructured payloads.

A nullable `@RequestBody` is still required. The resolver always reads and converts the body, so an absent body fails instead of producing `null`. To accept an optional payload, read the raw request body yourself.

## Multipart uploads

Add `@RequestPart` parameters to accept multipart form data. `MultipartFile` represents an uploaded file and `Part` represents any part.

```dart title="lib/upload_controller.dart"
@PostMapping(path: '/upload')
Future<ResponseBody<Map<String, Object>>> upload(
  @RequestPart(value: 'logo') MultipartFile logo,
  @RequestPart(value: 'caption', required: false) String? caption,
) async {
  final filename = logo.getOriginalFilename();
  final bytes = await logo.getInputStream().readAll();
  return ResponseBody.of(HttpStatus.CREATED, {
    'filename': filename,
    'size': bytes.length,
    'caption': caption,
  });
}
```

`@RequestPart` can bind these parameter types:

| Type | Value |
| --- | --- |
| `MultipartFile` | An uploaded file part. |
| `Part` | Any part, file or field. |
| `Uint8List` | The raw bytes of the part. |
| `String` | The raw bytes decoded with `String.fromCharCodes`. |
| Other | Delegated to a message converter, which reads the whole request, not the named part. |

`@RequestPart.maxSize` overrides the global per-file limit for that parameter. `@RequestPart.contentType` is declared but not currently enforced.

`MultipartFile` exposes `getName()`, `getOriginalFilename()`, `isEmpty()`, `getSize()`, `transferTo(OutputStream)` and, from `InputStreamSource`, `getInputStream()`. There is no `getBytes()` or `getContentType()` on `MultipartFile`; use the input stream, which can be read only once.

Multipart parsing runs only for `POST` requests whose content type starts with `multipart/`. See [Multipart uploads](./multipart.md) for limits and the full API.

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
    @RequestParam(value: 'tag', required: false) String? tag,
    @RequestHeader(value: 'Accept-Language', required: false) String? language,
    @CookieValue(value: 'session_id', required: false) String? sessionId,
  ) {
    return _search.run(category, query, page, tag, language, sessionId);
  }
}
```

```bash title="terminal"
curl 'http://localhost:8080/api/search/books?q=dart&page=2&tag=aot' \
  -H 'Accept-Language: en' \
  --cookie 'session_id=abc123'
```

| Parameter | Value | Why |
| --- | --- | --- |
| `category` | `books` | Path segment. |
| `query` | `dart` | Query parameter. |
| `page` | `2` | Converted from the string to `int`. |
| `tag` | `aot` | First query value; a repeated `tag` is ignored. |
| `language` | `en` | Header, matched case-insensitively. |
| `sessionId` | `abc123` | Cookie. |

Without the query string, the optional values are `null` and `page` is `0` from its default.

## Optional values and defaults

- Parameters are required by default.
- `required: false` returns `defaultValue` or `null`. Make the Dart type nullable so the value can be passed.
- `defaultValue` supplies a fallback and makes the parameter optional.
- A missing required parameter throws, usually `InvalidArgumentException`.
- Multi-value parameters are not bound through annotations: use `ServerHttpRequest.getParameterValues`.

## Status mapping

The defaults matter when you interpret an error response:

| Failure | Exception | Default status |
| --- | --- | --- |
| Missing path variable | `PathVariableException` | `400` |
| Malformed request body | `HttpMessageNotReadableException` | `400` |
| Missing query, header, cookie, matrix, request attribute or session attribute | `InvalidArgumentException` | `500` |
| Conversion failure | `InvalidArgumentException` | `500` |
| Missing required multipart part | `MultipartException` | `500` |
| Upload limit exceeded | `MaxUploadSizeExceededException` | `500` |
| Unsupported request media type | `HttpMediaTypeNotSupportedException` | `500` |

Map the ones you care about to `400` or `415` in a `@RestControllerAdvice`.

## Matrix variables

Matrix variables live inside a path segment, after a semicolon:

```dart title="lib/user_controller.dart"
@GetMapping(path: '/users/{id}')
User user(
  @PathVariable(value: 'id') String id,
  @MatrixVariable(value: 'color', pathVar: 'id') String? color,
) => _users.find(id, color);
```

```bash title="terminal"
curl 'http://localhost:8080/users/42;color=red'
```

`pathVar` selects the path-variable segment to parse. When it is omitted, the resolver parses the query string if present, otherwise the request path, so a URL with a query string can hide matrix variables.

## Testing the binding

Assert over HTTP instead of calling the controller directly. That is the only way to catch a wrong annotation name or a missing default.

```dart title="test/search_test.dart"
final request = await client.getUrl(
  base.resolve('/api/search/books?q=dart&page=2&tag=aot'),
);
final response = await request.close();

expect(response.statusCode, 200);
```

## Content negotiation for request bodies

The message converter registry selects an `HttpMessageConverter` that can read the declared parameter type from the request `Content-Type`. Jetson-based converters handle JSON by default; XML and YAML converters handle their media types.

`consumes` on a mapping does not reject a request. It only supplies a default `Content-Type` header when the request has none, so validate the body's media type in the converter or in an advice.

## Binding a group of values

For JSON payloads, declare a DTO with `@RequestBody`. For query parameters there is no `@ModelAttribute` equivalent: declare the parameters you need, or inject `ServerHttpRequest` and read them from it.

## Parameter conversion

Jetleaf converts incoming strings to the declared parameter type using the conversion service. Built-in conversions include:

- `String`, `int`, `double`, `num`, `bool`
- `DateTime`, `Duration`, `Uri`
- Enums by exact name (case-sensitive)
- Collections from collections, and a single value wrapped into a one-element collection
- `Map` from a `key=value,key2=value2` string
- Custom types with a registered `Converter`

If conversion fails, the resolver throws an `InvalidArgumentException`, which is `500` unless you map it in advice.

## Accessing the raw request

For advanced cases, inject `ServerHttpRequest` and `ServerHttpResponse` directly into the handler:

```dart title="lib/debug_controller.dart"
@GetMapping(path: '/debug')
Map<String, Object?> debug(ServerHttpRequest request, ServerHttpResponse response) {
  response.getHeaders().set(HttpHeaders.CACHE_CONTROL, 'no-store');
  final headers = request.getHeaders();
  return {
    'method': request.getMethod().toString(),
    'uri': request.getRequestURI().toString(),
    'headers': {
      for (final name in headers.getHeaderNames()) name: headers.getFirst(name),
    },
  };
}
```

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `500` on an optional parameter | Missing value and no `required: false` / `defaultValue` | Add one and make the type nullable |
| Wrong value bound | Annotation names a different key | Check `value:` against the URL or header |
| Body is `null` | No body or no `Content-Type` | Send a body with the right type |
| `500` for a body | Unsupported `Content-Type` | Register a converter or map the exception to `415` |
| Only one list value | The resolver reads the first query value | Use `getParameterValues` on the raw request |
| Validation ignored | `@Validated` is not wired into the web pipeline | Install a validation interceptor and map violations in advice |
| Header missing | Name mismatch | Header names are case-insensitive, but the name must match |
| Cookie missing | Name mismatch | Cookie names are case-sensitive |
