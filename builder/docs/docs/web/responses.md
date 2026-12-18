---
title: Responses and serialization
description: Control status codes, headers, content types, and serialization with ResponseBody, HttpStatus, @Produces, and content negotiation.
---

# Responses and serialization

`@RestController` handlers return Dart objects. Jetleaf selects a return value handler, serializes the object with a matching `HttpMessageConverter`, and writes the response. You can influence every part of that response — status, headers, content type, or raw bytes — through return types and annotations.

## Return value handling

| Returned value | Behavior |
| --- | --- |
| Plain object, `List`, `Map` | Serialized using content negotiation; status defaults to `200 OK`. |
| `ResponseBody<T>` | Uses the embedded status, headers, and body explicitly. |
| `void` / `Future<void>` | Sends an empty body. Status defaults to `200` (or the status set on the response). |
| `String` | As text/plain or HTML depending on negotiated media type (or `ResponseBody` for JSON strings). |
| `PageView`, `Renderable` view | Rendered as HTML by the view return value handler. |
| `HttpResponse` / response writer | Written directly when a handler needs full control. |

For `POST` endpoints that create resources, return `201 Created` either with `@ResponseStatus(HttpStatus.CREATED)` or `ResponseBody.of(HttpStatus.CREATED, created)`.

## `ResponseBody<T>`

`ResponseBody<T>` gives you explicit control over status, body, and headers:

```dart
@GetMapping(path: '/{id}')
Future<ResponseBody<Article>> get(@PathVariable(value: 'id') String id) async {
  final article = await _articles.findById(id);
  if (article == null) {
    return ResponseBody.notFound();
  }
  return ResponseBody.ok(article);
}
```

Convenience factories:

```dart
ResponseBody.ok(data)                        // 200 OK
ResponseBody.of(HttpStatus.CREATED, data)    // any status
ResponseBody.statusCode(202, data)           // numeric code
ResponseBody.notFound<void>()                // 404 with no body
ResponseBody.of(HttpStatus.BAD_REQUEST, {'error': 'invalid'})
```

You can attach headers as the last argument:

```dart
final headers = HttpHeaders()..set(HttpHeaders.ETAG, '"42"');
return ResponseBody.ok(article, headers);
```

## HTTP status

`HttpStatus` is a typed status with a numeric code and description. Common constants are available directly:

```dart
HttpStatus.OK
HttpStatus.CREATED
HttpStatus.ACCEPTED
HttpStatus.NO_CONTENT
HttpStatus.BAD_REQUEST
HttpStatus.UNAUTHORIZED
HttpStatus.FORBIDDEN
HttpStatus.NOT_FOUND
HttpStatus.CONFLICT
HttpStatus.UNPROCESSABLE_ENTITY
HttpStatus.TOO_MANY_REQUESTS
HttpStatus.INTERNAL_SERVER_ERROR
HttpStatus.SERVICE_UNAVAILABLE
```

Convert to and from numbers with `HttpStatus.fromCode(404)`. Prefer constants over magic numbers.

### Setting the status with `@ResponseStatus`

```dart
@DeleteMapping(path: '/{id}')
@ResponseStatus(HttpStatus.NO_CONTENT)
Future<void> delete(@PathVariable(value: 'id') String id) => _articles.delete(id);
```

`@ResponseStatus` can be placed on a method or on the controller class (default for all handlers).

### Advancing the status in a handler

Inject `ServerHttpResponse` when you need to set the status or headers imperatively:

```dart
@PostMapping(path: '/jobs')
Future<Map<String, Object>> submit(@RequestBody() JobRequest request, ServerHttpResponse response) async {
  final job = await _jobs.submit(request);
  response.setStatus(HttpStatus.ACCEPTED);
  response.getHeaders().set(HttpHeaders.LOCATION, '/api/jobs/${job.id}');
  return {'jobId': job.id};
}
```

## Content types and `@Produces`

Pick the response media types the endpoint can produce:

```dart
@GetMapping(path: '/export')
@Produces([MediaType.APPLICATION_JSON, MediaType('text', 'csv')])
Future<Object> export(@RequestParam(required: false) String format) {
  return format == 'csv' ? _exporter.csv() : _exporter.json();
}
```

The request `Accept` header is matched against the offered media types. If a matching converter exists, the response is serialized accordingly; otherwise `406 Not Acceptable` is returned. `produces` can also be declared on `@GetMapping` and other mappings directly.

Media type constants live on `MediaType`:

```dart
MediaType.APPLICATION_JSON
MediaType.APPLICATION_XML
MediaType.TEXT_PLAIN
MediaType.TEXT_HTML
MediaType.MULTIPART_FORM_DATA
MediaType.APPLICATION_OCTET_STREAM
MediaType('application', 'yaml')
```

## Serialization with Jetson

Controller return values are serialized by converters backed by Jetson, Jetleaf's object mapper. The default mapper:

- Serializes maps, lists, primitives, and plain Dart objects using their `toJson`/`fromJson` conventions.
- Uses naming strategies (camelCase by default; snake_case or kebab-case available).
- Serializes `DateTime`, `Duration`, `Uri`, and `BigInt` through built-in adapters.
- Omits null values according to mapper configuration.

See the [Jetson guide](../ecosystem/jetson.md) for custom converters, naming strategies, and XML/YAML configuration.

## Response headers

Common header constants live on `HttpHeaders`:

```dart
response.getHeaders()
  ..set(HttpHeaders.CACHE_CONTROL, 'public, max-age=60')
  ..set(HttpHeaders.LOCATION, '/api/articles/${article.id}')
  ..set(HttpHeaders.VARY, 'Accept');
```

For JSON APIs, emit an `ETag` and honor conditional requests in the handler or in a filter.

## Streaming and binary responses

For binary content, return bytes or write to the response output stream:

```dart
@GetMapping(path: '/{id}/cover')
Future<void> cover(@PathVariable(value: 'id') String id, ServerHttpResponse response) async {
  final image = await _covers.load(id);
  response.getHeaders().set(HttpHeaders.CONTENT_TYPE, MediaType.APPLICATION_OCTET_STREAM);
  response.getHeaders().set(HttpHeaders.CONTENT_LENGTH, image.length.toString());
  response.getBody().write(image);
}
```

For large files, stream chunks with `response.getBody().write(...)` rather than buffering the whole file in memory.

## Empty responses

- Return `Future<void>` or `ResponseBody<void>` for endpoints that do not produce a body.
- A `204 No Content` response must not include a body; set the status with `ResponseBody.of(HttpStatus.NO_CONTENT)` or `@ResponseStatus`.
- Returning `null` serializes as an empty body.

## Next steps

- [Request handling](./request-handling.md)
- [Error handling](./error-handling.md)
- [Jetson](../ecosystem/jetson.md)
