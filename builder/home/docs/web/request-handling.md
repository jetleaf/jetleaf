---
title: Request handling
description: Bind path variables, query parameters, headers, cookies, request bodies, and multipart uploads to controller parameters.
---

# Request handling

Jetleaf resolves controller method parameters from the HTTP request using annotation-driven resolvers. Parameters are extracted, validated, and converted to the declared Dart type before the handler is invoked.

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

```dart
@GetMapping(path: '/{id}')
Future<User> getUser(@PathVariable(value: 'id') String id) => _users.findById(id);
```

The annotation's `value` names the path placeholder. If omitted, the parameter name is used. Path values are always strings in the URI and are converted to the declared type (`int`, `UUID`, custom types with a converter) when possible; a failed conversion yields `400 Bad Request`.

## Query parameters

```dart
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

```dart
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

```dart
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

```dart
@PostMapping(path: '/preview')
Map<String, dynamic> preview(@RequestBody() Map<String, dynamic>? payload) =>
    {'received': payload != null};
```

## Multipart uploads

Add `@RequestPart` parameters to accept multipart form data. `MultipartFile` represents an uploaded file, and `Part` represents a generic part.

```dart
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

```dart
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

## Next steps

- [Responses](./responses.md)
- [Validation](../ecosystem/validation.md)
- [Error handling](./error-handling.md)
