---
title: Responses and serialization
description: "How a handler return value becomes an HTTP response: return value handlers, status and headers, content negotiation, Jetson conversion, and direct writes."
sidebar_position: 4
---

# Responses and serialization

A handler does not write a response by itself. It returns a value. The response subsystem then decides what that value means: which status to use, which headers to set, which media type to negotiate, which converter writes the bytes, and what to do when none can.

Understanding that chain explains why a `String`, a `Map` and a `ResponseBody<String>` behave differently even though they are all Dart objects.

## The response pipeline

1. The handler returns a value, or throws.
2. A **return value handler** is selected from the value's type.
3. The **status** is determined: an explicit status in the value, a status set on the response, `@ResponseStatus`, or the default.
4. **Headers** are applied from the value, from annotations, or from direct writes.
5. **Content negotiation** chooses a media type from the request `Accept` header, the mapping's `produces`, and what the converters can write.
6. A **message converter** serializes the value, usually through Jetson.
7. If no converter can write the negotiated type, the result is `406 Not Acceptable`.
8. If the handler threw, the **exception resolution** path runs instead.

## Return value handling

| Returned value | Behavior |
| --- | --- |
| Plain object, `List`, `Map` | Serialized using content negotiation; status defaults to `200 OK`. |
| `ResponseBody<T>` | Uses the embedded status, headers and body explicitly. |
| `void` / `Future<void>` | Sends an empty body. Status defaults to `200`, or whatever was set on the response. |
| `String` | Text or HTML depending on the negotiated media type. Use `ResponseBody` when you need a JSON string. |
| `PageView`, `Renderable` | Rendered as HTML by the view return value handler. |
| Direct response writer | Used when a handler needs full control. |

The return type is the contract. If you want JSON, return an object that serializes to JSON, or a `ResponseBody` with an explicit media type. A `String` is not automatically JSON.

## `ResponseBody<T>`

`ResponseBody<T>` gives explicit control over status, body and headers:

```dart title="lib/article_controller.dart"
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

```dart title="ResponseBody factories"
ResponseBody.ok(data);                        // 200 OK
ResponseBody.of(HttpStatus.CREATED, data);     // any status
ResponseBody.statusCode(202, data);            // numeric code
ResponseBody.notFound<void>();                 // 404, no body
ResponseBody.of(HttpStatus.BAD_REQUEST, {'error': 'invalid'});
```

Headers are the last argument:

```dart title="lib/etag_controller.dart"
final headers = HttpHeaders()..set(HttpHeaders.ETAG, '"42"');

return ResponseBody.ok(article, headers);
```

## Status codes

`HttpStatus` is a typed status with a numeric code and a description. Common constants are available directly:

```dart title="HttpStatus constants"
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

Use `HttpStatus.fromCode(404)` to convert a number. Prefer constants over magic numbers.

Status precedence is: an explicit status on `ResponseBody`, then a status set directly on the response, then `@ResponseStatus`, then the default for the return type.

### `@ResponseStatus`

```dart title="lib/article_controller.dart"
@DeleteMapping(path: '/{id}')
@ResponseStatus(HttpStatus.NO_CONTENT)
Future<void> delete(@PathVariable(value: 'id') String id) => _articles.delete(id);
```

It can be placed on a method or on the controller class, where it becomes the default for every handler.

### Setting the status imperatively

```dart title="lib/job_controller.dart"
@PostMapping(path: '/jobs')
Future<Map<String, Object>> submit(
  @RequestBody() JobRequest request,
  ServerHttpResponse response,
) async {
  final job = await _jobs.submit(request);
  response.setStatus(HttpStatus.ACCEPTED);
  response.getHeaders().set(HttpHeaders.LOCATION, '/api/jobs/\${job.id}');
  return {'jobId': job.id};
}
```

Set the status before the body is written. A status set after the first byte has no effect.

## Media types and content negotiation

Declare what an endpoint can produce:

```dart title="lib/export_controller.dart"
@GetMapping(
  path: '/export',
  produces: [MediaType.APPLICATION_JSON, MediaType('text', 'csv')],
)
Future<Object> export(@RequestParam(required: false) String format) {
  return format == 'csv' ? _exporter.csv() : _exporter.json();
}
```

The request `Accept` header is matched against the offered media types. A matching converter serializes the response. If none exists, the response is `406 Not Acceptable`.

Media type constants live on `MediaType`:

```dart title="MediaType constants"
MediaType.APPLICATION_JSON
MediaType.APPLICATION_XML
MediaType.TEXT_PLAIN
MediaType.TEXT_HTML
MediaType.MULTIPART_FORM_DATA
MediaType.APPLICATION_OCTET_STREAM
MediaType('application', 'yaml')
```

A request body with an unsupported `Content-Type` is a different failure: `415 Unsupported Media Type`.

## Serialization with Jetson

Controller return values are serialized by converters backed by Jetson, Jetleaf's object mapper. The default mapper:

- Serializes maps, lists, primitives and plain Dart objects using their `toJson` and `fromJson` conventions.
- Applies a naming strategy (camelCase by default; snake_case and kebab-case are available).
- Serializes `DateTime`, `Duration`, `Uri` and `BigInt` through built-in adapters.
- Omits null values according to mapper configuration.

Jetson is the mapping layer, not the negotiation layer. The converter asks Jetson to turn a Dart value into JSON after the response representation has already been chosen. See the [Jetson documentation](../ecosystem/jetson.md) for naming strategies, annotations and custom serializers.

## Response headers

Common header constants live on `HttpHeaders`:

```dart title="lib/cache_headers.dart"
response.getHeaders()
  ..set(HttpHeaders.CACHE_CONTROL, 'public, max-age=60')
  ..set(HttpHeaders.LOCATION, '/api/articles/\${article.id}')
  ..set(HttpHeaders.VARY, 'Accept');
```

`Vary` matters when the response changes with `Accept`. Without it, a cache can serve the wrong representation.

## Streaming and binary responses

For binary content, return bytes or write to the response output stream:

```dart title="lib/cover_controller.dart"
@GetMapping(path: '/{id}/cover')
Future<void> cover(
  @PathVariable(value: 'id') String id,
  ServerHttpResponse response,
) async {
  final image = await _covers.load(id);
  response.getHeaders().set(HttpHeaders.CONTENT_TYPE, MediaType.APPLICATION_OCTET_STREAM);
  response.getHeaders().set(HttpHeaders.CONTENT_LENGTH, image.length.toString());
  response.getBody().write(image);
}
```

For large files, stream chunks instead of buffering the whole file. Always set `Content-Type`, and set `Content-Length` only when you know the size.

## Empty responses

- Return `Future<void>` or `ResponseBody<void>` when there is no body.
- A `204 No Content` response must not include a body. Use `ResponseBody.of(HttpStatus.NO_CONTENT)` or `@ResponseStatus`.
- Returning `null` serializes as an empty body.
- For `HEAD`, write headers but no body.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| JSON looks like `"{\\"a\\":1}"` | Returning a JSON string as a plain `String` | Return the object, or a `ResponseBody` with the JSON media type |
| `406 Not Acceptable` | The client accepts a type no converter can write | Add a converter or narrow `produces` |
| `415 Unsupported Media Type` | The request `Content-Type` has no readable converter | Send JSON or register a converter |
| Status is `200` for a create | No explicit status | `ResponseBody.of(HttpStatus.CREATED, value)` |
| Headers missing | Set after the body was written | Set status and headers first |
| Binary response is corrupt | No `Content-Type` or wrong encoding | Write bytes and set the media type |

## Related documentation

- [Controllers](./controllers.md)
- [Request handling](./request-handling.md)
- [Error handling](./error-handling.md)
- [Views and templates](./views-and-templates.md)
- [Jetson](../ecosystem/jetson.md)
