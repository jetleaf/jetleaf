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
2. `@ResponseStatus` (on the method, the controller, or the value's class) is applied to the response.
3. If the value is `null` and no status has been set, the result is `204 No Content`.
4. A **return value handler** is selected from the value's type, in handler order.
5. **Content negotiation** picks a media type from `@Produces`, or the handler's supported types, and the request `Accept` header.
6. The handler writes the response: it may set the status from the value, copy headers, and serialize the body with a **message converter** (Jetson for JSON/XML/YAML).
7. If the handler throws, the **exception resolution** path runs instead.

## Return value handling

| Returned value | Behavior |
| --- | --- |
| Plain object, `List`, `Map` | Serialized using content negotiation; status defaults to `200 OK`. |
| `ResponseBody<T>` | Uses the embedded status, headers and body explicitly. |
| `void` / `Future<void>` / `null` | `204 No Content` if no status was set; otherwise an empty flushed body. |
| `String` | Written verbatim. In a `@Controller` it may be treated as a view name instead. |
| `PageView` | Rendered as an HTML template by the view return value handler. |
| `RedirectView`, or a `String` starting with `redirect:` | A redirect with a `Location` header and `Cache-Control: no-store`. |
| Direct response writer | Used when a handler needs full control. |

The return type is the contract. If you want JSON, return an object that serializes to JSON. A `String` is not automatically JSON: it is written as-is with the first accepted media type that is not `*/*`, or `text/plain`.

`Renderable` is not a return type; it is implemented by `@WebView` classes.

### Which handler handles what

The built-in handlers, in the order they are tried:

| Handler | Handles |
| --- | --- |
| `JsonReturnValueHandler` | Any non-null object in a `@RestController` (except `String` and `ResponseBody`), and any `Map`, `List` or `Iterable` anywhere. |
| `StringReturnValueHandler` | A non-null `String` that does not start with `redirect:`. |
| `ResponseBodyReturnValueHandler` | Any `ResponseBody`. |
| `PageViewReturnValueHandler` | Any `PageView` except `RedirectView`. |
| `RedirectReturnValueHandler` | `RedirectView`, and a `String` starting with `redirect:`. |
| `ViewNameReturnValueHandler` | A `String` in a `@Controller`/`@WebView`, or when the response is `text/html`. |
| `VoidReturnValueHandler` | A `Future<void>` method or a `null` value. |
| `XmlReturnValueHandler` | Objects when `@Produces` includes XML. |
| `YamlReturnValueHandler` | Objects when `@Produces` includes YAML. |

Order is controlled by `@Order` on the handler class, and the first `canHandle` match wins.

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

Factories and constructors:

```dart title="ResponseBody API"
ResponseBody(HttpStatus.CREATED, data, headers); // direct constructor
ResponseBody.ok(data);                          // 200 OK
ResponseBody.of(HttpStatus.CREATED, data);       // any status
ResponseBody.statusCode(202, data);              // numeric code
ResponseBody.statusText('Accepted', data);       // status by description
ResponseBody.notFound<void>();                   // 404, no body
ResponseBody.of(HttpStatus.BAD_REQUEST, {'error': 'invalid'});
```

Read it back with the public `status` field, `getBody()` and `getHeaders()`. The generic type is the body type, so keep success and error bodies the same type or use `ResponseBody<Object>`.

## Status codes

`HttpStatus` is a typed status with a name, a numeric code and a description. Common constants are available directly:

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

Use `HttpStatus.fromCode(404)` to convert a number and `HttpStatus.fromString('OK')` to convert a name. `getName()`, `getCode()`, `getDescription()` and the `is2xxSuccessful()` style checks are documented in [HTTP primitives](./http-primitives.md).

Status precedence is: a status on `ResponseBody` or `PageView`, then `@ResponseStatus`, then a status set imperatively on the response, then the handler default (`200` for a body, `204` for `void`/`null`). Note that `@ResponseStatus` is applied after the handler runs, so it overwrites a status the handler set directly.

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
  response.getHeaders().set(HttpHeaders.LOCATION, '/api/jobs/${job.id}');
  return {'jobId': job.id};
}
```

Set the status before the body is written. After the response is committed, `setStatus` throws `ResponseAlreadyCommittedException` rather than silently doing nothing.

## Media types and content negotiation

Declare what an endpoint can produce with `@Produces`:

```dart title="lib/export_controller.dart"
@GetMapping(path: '/export')
@Produces([MediaType.APPLICATION_JSON, MediaType('text', 'csv')])
Future<Object> export(@RequestParam(value: 'format', required: false) String? format) {
  return format == 'csv' ? _exporter.csv() : _exporter.json();
}
```

The negotiation resolver considers, in order:

1. The `@Produces` media types, if present; otherwise the selected handler's supported types.
2. The registered strategies. By default there is one: the `Accept` header strategy.
3. A fallback to `application/json`.

The response `Content-Type` is set from the result, with a charset from the media type, the `Accept-Charset` header, or UTF-8.

There is no automatic `406 Not Acceptable`: when nothing is compatible, negotiation falls back to JSON. `NotAcceptableException` exists but the framework never throws it.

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

## Serialization with Jetson

Controller return values are serialized by converters backed by Jetson, Jetleaf's object mapper. The default mapper:

- Serializes maps, lists, primitives and plain Dart objects using their `toJson` and `fromJson` conventions.
- Uses snake_case by default. Set `jetleaf.jetson.naming-strategy` to `snake-case`, `kebab-case` or `camel-case` to change it.
- Serializes `DateTime`, `Duration`, `Uri` and `BigInt` through built-in adapters.
- Omits null values according to mapper configuration.
- Pretty-prints by default (`jetleaf.jetson.pretty-print: true`); disable it in production if you care about payload size.

Jetson is the mapping layer, not the negotiation layer. The converter asks Jetson to turn a Dart value into JSON after the response representation has already been chosen. See the [Jetson documentation](../ecosystem/jetson.md) for naming strategies, annotations and custom serializers.

The built-in converters are:

| Converter | Media types |
| --- | --- |
| `StringHttpMessageConverter` | `text/plain`, `text/html`, `text/css` |
| `ByteArrayHttpMessageConverter` | `application/octet-stream` |
| `FormHttpMessageConverter` | `application/x-www-form-urlencoded` |
| `Jetson2HttpMessageConverter` | `application/json`, `application/vnd.api+json` |
| `Jetson2XmlHttpMessageConverter` | `application/xml`, `text/xml` |
| `Jetson2YamlHttpMessageConverter` | `application/yaml`, `application/x-yaml`, `text/yaml`, `text/x-yaml` |

The registry falls back to the Jetson JSON converter when no converter reports support for a type, so a mismatched media type can produce JSON content with an unexpected `Content-Type` instead of an error.

## Response headers

Common header constants live on `HttpHeaders`:

```dart title="lib/cache_headers.dart"
response.getHeaders()
  ..set(HttpHeaders.CACHE_CONTROL, 'public, max-age=60')
  ..set(HttpHeaders.LOCATION, '/api/articles/${article.id}')
  ..set(HttpHeaders.VARY, 'Accept');
```

`Vary` matters when the response changes with `Accept`. Without it, a cache can serve the wrong representation. `HttpHeaders` also has typed helpers such as `setContentType`, `setCacheControl` and `setETag`; see [HTTP primitives](./http-primitives.md).

## Streaming and binary responses

For binary content, return bytes or write to the response output stream:

```dart title="lib/cover_controller.dart"
@GetMapping(path: '/{id}/cover')
Future<void> cover(
  @PathVariable(value: 'id') String id,
  ServerHttpResponse response,
) async {
  final image = await _covers.load(id);
  response.getHeaders().setContentType(MediaType.APPLICATION_OCTET_STREAM);
  response.getHeaders().setContentLength(image.length);
  await response.getBody().write(image);
}
```

For large files, stream chunks instead of buffering the whole file. Always set `Content-Type`, and set `Content-Length` only when you know the size.

## Empty responses

- Return `Future<void>` or `ResponseBody<void>` when there is no body.
- A `void`/`null` return with no status set becomes `204 No Content`.
- A `204 No Content` response must not include a body. Use `ResponseBody.of(HttpStatus.NO_CONTENT)` or `@ResponseStatus`.
- For `HEAD`, write headers but no body.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| JSON looks like `"{\"a\":1}"` | Returning a JSON string as a plain `String` | Return the object or `Map`, not an encoded string |
| Wrong `Content-Type` | No `@Produces` and a default negotiation result | Declare `@Produces` or set the header |
| `500` for a request body | Unsupported request `Content-Type` | Register a converter or map the exception to `415` |
| Status is `200` for a create | No explicit status | `ResponseBody.of(HttpStatus.CREATED, value)` |
| `@ResponseStatus` ignored | The return value sets its own status | Check the precedence order |
| Headers missing | Set after the body was written | Set status and headers first |
| `500` after writing | A status was set after commit | Set it before writing |
| Binary response is corrupt | No `Content-Type` or wrong encoding | Write bytes and set the media type |
