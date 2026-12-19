---
title: HTTP primitives
description: "The building blocks used across jetleaf_web: HttpHeaders and its builder, MediaType, HttpStatus, HttpMethod, cookies, sessions, message bodies and the header value objects."
sidebar_position: 2
---

# HTTP primitives

Every page in this section uses the same small set of types: headers, media types, statuses, methods, cookies, sessions and message bodies. They live under `lib/src/http/` and are re-exported from `package:jetleaf_web/jetleaf_web.dart`. This page explains the parts you will actually touch.

## `HttpHeaders`

`HttpHeaders` is a case-insensitive map from header name to a list of values, plus typed accessors for the headers the framework cares about.

```dart title="lib/headers.dart"
final headers = HttpHeaders()
  ..setContentType(MediaType.APPLICATION_JSON)
  ..set(HttpHeaders.CACHE_CONTROL, 'no-store')
  ..setBearerAuth(token)
  ..add(HttpHeaders.VARY, HttpHeaders.ACCEPT);

final contentType = headers.getContentType(); // MediaType?
final firstTrace = headers.getFirst('X-Trace-Id'); // String?
```

- Standard names are `static const String` fields such as `ACCEPT`, `AUTHORIZATION`, `CONTENT_TYPE`, `CONTENT_LENGTH`, `CACHE_CONTROL`, `ETAG`, `LOCATION`, `VARY`, `COOKIE`, `SET_COOKIE`, `ORIGIN` and the `ACCESS_CONTROL_*` family.
- Map operations: `get(name)` (all values), `getFirst(name)`, `getOrEmpty(name)`, `getValuesAsList(name)`, `add(name, value)`, `addAll(name, values)`, `set(name, value)`, `setAll(map)`, `put`, `putIfAbsent`, `remove(name)`, `containsHeader(name)`, `containsHeaderValue(name, value)`, `getHeaderNames()`, `forEach(...)`, `clear()`.
- Typed accessors include `getContentType` / `setContentType`, `getContentLength` / `setContentLength`, `getAccept` / `setAccept`, `getAcceptLanguage`, `getCacheControl` / `setCacheControl`, `getETag` / `setETag`, `getRange` / `setRange`, `getVary` / `setVary`, `getLocation` / `setLocation`, `getOrigin`, `setBasicAuth` and `setBearerAuth`.
- `set` takes a `String?`. For a media type use `setContentType(MediaType.APPLICATION_JSON)`, not `set(CONTENT_TYPE, MediaType.APPLICATION_JSON)`.
- `HttpHeaders.fromMap(map)` copies a map into a case-insensitive store. `HttpHeaders.EMPTY` is a shared read-only instance, and `ReadOnlyHttpHeaders` rejects mutation.
- `HttpHeaderBuilder` (concrete: `DefaultHttpHeaderBuilder`) builds headers fluently: `DefaultHttpHeaderBuilder()..contentType(...)..accept(...)..eTag(...)`.

## `MediaType`

`MediaType` is an immutable `type/subtype` pair with optional parameters.

```dart
const json = MediaType('application', 'json');
final parsed = MediaType.parse('text/html; charset=utf-8');

parsed.getType();      // "text"
parsed.getSubtype();   // "html"
parsed.getMimeType();  // "text/html"
parsed.getCharset();   // "utf-8"
parsed.includes(MediaType.TEXT_HTML); // true
```

Common constants are `APPLICATION_JSON`, `APPLICATION_XML`, `APPLICATION_YAML`, `TEXT_PLAIN`, `TEXT_HTML`, `TEXT_XML`, `MULTIPART_FORM_DATA`, `APPLICATION_OCTET_STREAM`, `APPLICATION_FORM_URLENCODED`, `APPLICATION_PDF` and `ALL` (`*/*`). `withParameters(map)` and `withCharset(charset)` return copies. `isCompatibleWith(other)` ignores parameters and wildcards; `includes(other)` respects wildcards.

## `HttpStatus`

`HttpStatus` is a typed status with a symbolic name, a numeric code and a description. Constants cover the standard codes (`OK`, `CREATED`, `ACCEPTED`, `NO_CONTENT`, `BAD_REQUEST`, `UNAUTHORIZED`, `FORBIDDEN`, `NOT_FOUND`, `METHOD_NOT_ALLOWED`, `NOT_ACCEPTABLE`, `CONFLICT`, `UNPROCESSABLE_ENTITY`, `TOO_MANY_REQUESTS`, `INTERNAL_SERVER_ERROR`, `BAD_GATEWAY`, `SERVICE_UNAVAILABLE`, `GATEWAY_TIMEOUT`, ...).

```dart
final status = HttpStatus.fromCode(404); // resolves the NOT_FOUND constant
status.getCode();        // 404
status.getName();        // "NOT_FOUND"
status.getDescription(); // human-readable text

if (status.is4xxClientError()) {
  // ...
}
```

`fromString('OK')` resolves by name. `fromCode` synthesises a status for an unknown numeric code rather than failing. Range checks are `is1xxInformational`, `is2xxSuccessful`, `is3xxRedirection`, `is4xxClientError`, `is5xxServerError` and `is6xxConnectionError`.

## `HttpMethod`

`HttpMethod` is a value type over the method name: `GET`, `POST`, `PUT`, `DELETE`, `PATCH`, `HEAD`, `OPTIONS`, `TRACE` and `CONNECT`. `FROM('get')` uppercases a raw string, `valueOf('GET')` expects an already uppercased name, `matches('get')` compares case-insensitively and `getMethods()` returns all constants.

## Cookies

`HttpCookie(name, [value])` is a request cookie with `getName()` and `getValue()`. `ResponseCookie` is the `Set-Cookie` variant and carries the attributes:

```dart
final cookie = ResponseCookie(
  name: 'session_id',
  value: session.getId(),
  path: '/',
  httpOnly: true,
  secure: true,
  sameSite: 'Lax',
  maxAge: const Duration(hours: 1),
);
```

`ResponseCookie` also exposes `getDomain()`, `getPath()`, `getMaxAge()`, `isSecure()`, `isHttpOnly()`, `isPartitioned()`, `getSameSite()`, `copyWith(...)`, and `ResponseCookie.fromCookie(...)` / `fromHttpCookie(...)`.

`HttpCookies` is the request's cookie collection: `get(name)`, `getAll()`, `contains(name)`, `addCookie(cookie)`, `removeCookie(name)`, `clear()`, `toCookies()`, `toRequestHeader()` and `toResponseHeaders()`.

## Sessions

`ServerHttpRequest.getSession([create = true])` returns an `HttpSession?`. The session API is `getId()`, `getCreationTime()`, `getLastAccessedTime()`, `isNew()`, `touch()`, `getMaxInactiveInterval()` / `setMaxInactiveInterval(Duration)`, `getAttribute(name)` / `setAttribute(name, value)` / `removeAttribute(name)`, `getAttributeNames()`, `isExpired()`, `invalidate()` and `isValid()`. New sessions default to a 30-minute inactivity timeout, and `HttpSession.create()` makes one directly.

Caveat: the I/O request implementation ignores `create` and wraps the native `dart:io` session in a new `HttpSession` on every call. The wrapper keeps its own attribute map, so attributes set through one call are not visible through the next. Read the session once per request and keep the reference.

## Message bodies

The message hierarchy mirrors HTTP itself:

| Type | Role |
| --- | --- |
| `HttpMessage` | `getHeaders()` / `setHeaders(...)`. |
| `HttpInputMessage` | Adds `getBody()` returning an `InputStream` (requests, client responses). |
| `HttpOutputMessage` | Adds `getBody()` returning an `OutputStream` (responses). |
| `HttpBody<T>` | Immutable body plus optional headers: `getBody()`, `getHeaders()`. |
| `ResponseBody<T>` | `HttpBody` plus `status`; factories `ok`, `of`, `statusCode`, `statusText` and `notFound`. |

Read a request body once: `final text = await request.getBody().readAsString();`. Write a response body with `await response.getBody().writeString(...)` and flush when you are done.

## Header value objects

- `ETag` models an entity tag: `ETag.create(raw)`, `ETag.parse(source)`, `compare(other, strong)`, `isWildcard()`, `getFormattedTag()`. Combine it with `HttpHeaders.setETag`.
- `CacheControl` builds `Cache-Control` values: `CacheControl.empty()`, `.maxAge(Duration)`, `.noCache()`, `.noStore()`, then chained modifiers such as `cachePublic()`, `mustRevalidate()` and `immutable()`. Pass it to `HttpHeaders.setCacheControl`.
- `ContentDisposition` parses and builds `Content-Disposition`: `ContentDisposition.parse(value)`, `.attachment()`, `.inline()`, `.formData()`, `builder(type)`, with `getDispositionType()`, `getParamName()`, `getFileName()` and `getFileNameCharset()`.
- `HttpRange` models a byte range: `HttpRange.parseRanges(header, contentLength)`, `parse(header)`, `formatRangeHeader(ranges)`, `merge(ranges)`, and on an instance `getStart()`, `getEnd()`, `getLength()`, `getContentRange(contentLength)` and `isValid(contentLength)`.

## `UriBuilder`

`UriBuilder.build(template, variables, queryParams)` expands `{name}` placeholders and merges query parameters (query parameters win on duplicate keys). `SimpleUriBuilder` is the default implementation, used by the REST client and by `RouterBuilder`.

```dart
final uri = const SimpleUriBuilder().build(
  '/api/users/{id}/orders',
  {'id': '42'},
  {'status': 'open'},
); // /api/users/42/orders?status=open
```

## `WebRequest`

`WebRequest` bundles a `ServerHttpRequest` and a `ServerHttpResponse` for one exchange and records timing: `getRequest()`, `getResponse()`, `getRequestedAt()`, `getCompletedAt()` and `getDuration()`. It is handy in filters and interceptors that need both sides of the exchange.
