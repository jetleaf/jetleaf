---
title: REST client
description: Make outbound HTTP calls with the injected RestClient, fluent RequestSpec API, response extractors, and interceptors.
---

# REST client

`jetleaf_web` includes a non-blocking HTTP client for calling other services: `RestClient`. An auto-configured `RestClient` pod backed by `DefaultRestClient` is available for injection whenever `jetleaf_web` is on the classpath and no other `RestClient` pod exists.

```dart title="lib/user_directory.dart"
import 'dart:convert';

@Service()
class UserDirectory {
  final RestClient _client;

  UserDirectory(this._client);

  Future<DirectoryUser> lookup(String id) async {
    final user = await _client
        .get()
        .uri('https://directory.internal/api/users/{id}', variables: {'id': id})
        .execute((response) async {
          final text = await response.getBody().readAsString();
          return DirectoryUser.fromJson(jsonDecode(text));
        });
    return user!;
  }
}
```

## The client stack

`RestClient` is the interface. `DefaultRestClient` is the auto-configured implementation, built from `RestConfig`. Interceptors wrap each request, and the transport performs the HTTP exchange and returns a `RestHttpResponse`.

The package has two layers. `rest/` holds the interfaces and value types: `RestClient`, `RequestSpec`, `RestHttpRequest`, `RestHttpResponse`, `ResponseExtractor`, `RestInterceptor` and `RestExecutor`. `io_rest/` holds the `dart:io` implementation: `DefaultRestClient`, `DefaultRestExecutor`, `IoRestHttpRequest`, `IoRestHttpResponse` and `RestConfig`.

Because the client is a pod, every layer is replaceable: register your own `RestClient`, your own `RestConfig`, or your own interceptors. Register a custom client with `@Primary` when more than one exists.

## Request flow

Every call follows the same fluent chain:

1. Choose the HTTP method — `get()`, `post()`, `put()`, `patch()`, `delete()`, `head()`, `options()`, or `method(HttpMethod)`.
2. Set the target with `url(...)` or `uri(template, variables: ..., query: ...)`.
3. Optionally set `header(...)`, `headers(...)`, `headerBuilder(...)`, or `body(...)`.
4. Execute with an extractor: `execute(...)`, `stream(...)`, or `exchange(...)`.

```dart title="lib/user_directory.dart"
final created = await _client
    .post()
    .uri('https://directory.internal/api/users')
    .header(HttpHeaders.CONTENT_TYPE, 'application/json')
    .body(jsonEncode({'name': 'Ada', 'email': 'ada@example.com'}))
    .execute((response) async {
      final text = await response.getBody().readAsString();
      return DirectoryUser.fromJson(jsonDecode(text));
    });
```

`body(Object)` accepts anything, but only `String`, `List<int>`, `Uint8List` and `Stream<List<int>>` are written as-is. Any other object, including a `Map`, is sent as its `toString()`. Encode structured bodies yourself with `jsonEncode` and set `Content-Type`.

### URL templates

`uri(template, variables: ..., query: ...)` expands `{name}` placeholders and appends query parameters:

```dart title="lib/task_client.dart"
final tasks = await _client
    .get()
    .uri(
      'https://tasks.internal/api/projects/{project}/tasks',
      variables: {'project': 'jetleaf'},
      query: {'status': 'open', 'limit': '50'},
    )
    .execute((response) async {
      final text = await response.getBody().readAsString();
      return jsonDecode(text) as List<Object?>;
    });
```

Use `url('https://...')` for a fully formed URL. `withHeaders`, `withMappedHeaders`, `withHeaderBuilder`, `uriBuilder`, and `withInterceptors` configure a client instance; `DefaultRestClient` also picks up default configuration when managed by Jetleaf.

## Responses and extractors

`execute` receives a `RestHttpResponse` and returns whatever your extractor returns. A `ResponseExtractor<T>` is `Future<T> Function(RestHttpResponse)`. `exchange` returns a `ResponseBody<T>` so you can inspect the status and headers while decoding the body with the same extractor. `stream` also takes an extractor and returns a single-element `Stream` of the extracted value; it is not a raw chunk stream.

```dart title="lib/user_directory.dart"
final response = await _client
    .get()
    .uri('https://directory.internal/api/users/{id}', variables: {'id': id})
    .exchange((res) async {
      final text = await res.getBody().readAsString();
      return DirectoryUser.fromJson(jsonDecode(text));
    });

if (response.status == HttpStatus.OK) {
  print(response.getBody()?.email);
}
```

`RestHttpResponse` implements `HttpInputMessage` and exposes:

| Member | Purpose |
| --- | --- |
| `getStatus()` | The typed `HttpStatus`; use `getStatus().getCode()` for the number. |
| `getHeaders()` | Response `HttpHeaders`. |
| `setHeaders(...)` | Replaces the headers. On the I/O implementation this is a no-op. |
| `getBody()` | The body as an `InputStream`; `await getBody().readAsString()` for text. |

There is no built-in JSON helper: read the body and decode it with `jsonDecode`. `ResponseBody` from `exchange` has a public `status` field and `getBody()` / `getHeaders()` accessors.

## Choosing an extractor

The three extractors serve different needs:

- `execute(extractor)` returns whatever the extractor returns. Use it when the body is the only thing you care about.
- `exchange(extractor)` returns a `ResponseBody<T>` with the status, headers and decoded body. Use it when the status changes the meaning of the body.
- `stream(extractor)` returns a single-element `Stream` of the extracted value. For a large or incremental body, read `response.getBody()` directly instead.

If a non-2xx response is already exceptional for your caller, `execute` plus a throw is simpler. If the caller must branch on `404` versus `500`, `exchange` keeps that information.

## Errors and non-2xx responses

The client returns every HTTP response rather than throwing on 4xx/5xx, so you decide how to map failures. For a consistent service client, wrap calls and translate non-2xx statuses into domain errors:

```dart title="lib/inventory_client.dart"
final result = await _client
    .get()
    .uri('https://inventory.internal/api/stock/{sku}', variables: {'sku': sku})
    .exchange((res) async {
      final text = await res.getBody().readAsString();
      return StockLevel.fromJson(jsonDecode(text));
    });

if (result.status != HttpStatus.OK) {
  throw ServiceUnavailableException('Inventory service returned ${result.status.getCode()}');
}
return result.getBody()!;
```

Network failures throw exceptions from the transport layer. Combine the client with [`@Retryable`](../ecosystem/retry.md) for transient faults and with a circuit-breaker pattern in the calling service for sustained failures.

## Retries and failure policy

Retry only idempotent calls: `GET`, `HEAD`, `PUT` and `DELETE`. Retrying a `POST` can create the resource twice unless the server supports an idempotency key.

The client returns `5xx` responses instead of throwing, so a plain `@Retryable` will not see them. Make the service throw a retryable exception for the statuses you want to retry, then annotate the method:

```dart title="lib/inventory_client.dart"
@Retryable(
  maxAttempts: 3,
  backoff: Backoff(delay: 300, multiplier: 2.0),
  retryFor: [TimeoutException, SocketException, UpstreamUnavailableException],
)
Future<StockLevel> stockFor(String sku) async {
  final result = await _client
      .get()
      .uri('https://inventory.internal/api/stock/{sku}', variables: {'sku': sku})
      .exchange((res) async {
        final text = await res.getBody().readAsString();
        return StockLevel.fromJson(jsonDecode(text));
      });

  if (result.status != HttpStatus.OK) {
    throw UpstreamUnavailableException(result.status.getCode());
  }
  return result.getBody()!;
}
```

A circuit breaker belongs in the calling service, not inside the HTTP client.

## Interceptors and default headers

Register interceptors on a `RestClient` to add auth tokens, tracing headers, or logging to every request:

```dart title="lib/internal_client_config.dart"
@Configuration()
class InternalClientConfig {
  @Pod(value: 'directoryClient')
  RestClient directoryClient(RestConfig config) {
    return DefaultRestClient(config)
      ..withMappedHeaders({
        'Accept': 'application/json',
        'X-Client': 'orders-service',
      })
      ..withInterceptors([
        AuthHeaderInterceptor(() => _tokens.current()),
        TraceHeaderInterceptor(),
      ]);
  }
}
```

An interceptor implements `RestInterceptor`, with three hooks:

```dart
Future<void> beforeExecution(RestHttpRequest request);
Future<void> aroundExecution(RestHttpRequest request);
Future<void> afterExecution(RestHttpResponse response);
```

All `beforeExecution` hooks run first, then the body is written, then all `aroundExecution` hooks, then the request executes (unless an interceptor already produced a response), then all `afterExecution` hooks, and finally the extractor runs.

`withInterceptors(...)` and `withHeaders(...)` replace the current configuration, while `withMappedHeaders(...)` and `withHeaderBuilder(...)` add to it.

## Low-level configuration

`RestConfig` controls connection behavior:

```dart title="lib/rest_config.dart"
const RestConfig(
  connectionTimeout: Duration(seconds: 10),
  idleTimeout: Duration(seconds: 30),
  autoUncompress: true,
  userAgent: 'OrdersService/1.0',
  maxConnectionsPerHost: 8,
  encodingDecoder: BasicEncodingDecoder(),
)
```

| Option | Default | Description |
| --- | --- | --- |
| `connectionTimeout` | system default | Maximum time to establish a connection. |
| `idleTimeout` | system default | Idle connection lifetime. |
| `autoUncompress` | `true` | Decompress gzip/deflate responses. |
| `userAgent` | HTTP client default | `User-Agent` header sent with requests. |
| `maxConnectionsPerHost` | `6` | Parallel connection cap per host. |
| `encodingDecoder` | required | Decodes response bodies from bytes. `BasicEncodingDecoder` handles UTF-8/ASCII/latin-1; `Base64EncodingDecoder` is the other built-in. |

When you only need the auto-configured client, inject `RestClient`. Register your own `RestClient` pod (with `@Primary` if multiple) to customize defaults.

## Testing service clients

Because `RestClient` is injected through constructors, tests can substitute a fake implementation or point a real `DefaultRestClient` at a local `HttpServer`. For end-to-end tests against the same process, start the application on an ephemeral port and call it with `RestClient`.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `null` after `execute` | The extractor returned `null` for an empty body | Handle null or throw |
| Retry never happens | A `5xx` was returned, not thrown | Throw a retryable exception on `5xx` |
| Duplicate `POST` | A non-idempotent call was retried | Retry only idempotent calls |
| Calls hang | No connection timeout in `RestConfig` | Set `connectionTimeout` |
| Headers missing | They were set on another client instance | Configure default headers or interceptors |
| Tests hit the network | No fake or local server | Inject a fake `RestClient` |
