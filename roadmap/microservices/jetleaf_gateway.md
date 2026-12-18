# `jetleaf_gateway`

> **Application-level API gateway with route predicates, filters and streaming proxy**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_gateway`  
> Depends on: `jetleaf_web`, `jetleaf_reactor`, `jetleaf_resilience`, `jetleaf_loadbalancer`, `jetleaf_security`  
> Benchmark: Spring Cloud Gateway

---

## 1. Executive Summary & Core Philosophy

### 1.1 Objective

A single entry point for client traffic that routes requests to downstream services, applies cross-cutting policy (auth, rate limit, retry, circuit breaking, header and path rewriting) and streams bodies without buffering.

In scope: declarative and programmatic routes, built-in predicates and filters, streaming proxy, per-route metrics, WebSocket upgrade in a later phase.

The gateway is an application, not an appliance. It shares the server's request context, security context, Pod container and observability, so a route can call the same `AuthService` or `RateLimiter` as any other handler.

### 1.2 Separation of Concerns & DRY Principles

```
┌──────────────────────────────────────────────────────────────────────┐
│                            CLIENT TRAFFIC                            │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                     JETLEAF WEB SERVER CONTEXT                       │
│        Request · Response · TLS · Connection management              │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                   GATEWAY HANDLER MAPPING                            │
│      RouteDefinitionLocator → ordered predicates → first match        │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                       FILTER CHAIN                                   │
│  Global filters + route filters: pre (ascending) → proxy → post      │
│  Auth │ RateLimit │ CircuitBreaker │ Retry │ Rewrite │ Headers        │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                  STREAMING PROXY CLIENT → DOWNSTREAM                 │
│   lb:// resolution │ connection pool │ backpressure │ no buffering   │
└──────────────────────────────────────────────────────────────────────┘
```

Predicates decide **whether** a route matches; filters decide **what happens** to a matched request. Neither knows how a socket is opened, and the proxy knows nothing about routes. A filter that needs a breaker or a rate limiter receives the same named instance the rest of the application uses.

### 1.3 Non-Goals

- Replacing a production edge (Envoy, NGINX, a cloud load balancer).
- Service mesh functionality (mTLS between every hop, sidecars).
- Response caching.
- Protocol translation beyond HTTP proxying (gRPC transcoding, SOAP).
- Buffering arbitrarily large bodies to make retries easy.

---

## 2. Package File Structure (`packages/jetleaf_gateway`)

```text
packages/jetleaf_gateway/
├── pubspec.yaml
├── lib/
│   ├── jetleaf_gateway.dart
│   └── src/
│       ├── core/          # RouteDefinition, GatewayRequest/Response, FilterChain
│       │   ├── route_definition.dart
│       │   ├── gateway_request.dart
│       │   ├── gateway_response.dart
│       │   └── filter_chain.dart
│       ├── predicate/     # Path, Method, Header, Query, Host, Weight, Time
│       │   └── path_route_predicate.dart
│       ├── filter/        # StripPrefix, RewritePath, headers, Retry, ...
│       │   ├── strip_prefix_filter.dart
│       │   ├── rewrite_path_filter.dart
│       │   ├── retry_filter.dart
│       │   ├── circuit_breaker_filter.dart
│       │   ├── rate_limit_filter.dart
│       │   └── auth_filter.dart
│       ├── locator/       # RouteDefinitionLocator, config and annotation locators
│       │   └── config_route_definition_locator.dart
│       ├── proxy/         # Streaming proxy client
│       │   ├── proxy_client.dart
│       │   └── http_proxy_client.dart
│       ├── handler/       # GatewayHandlerMapping, GatewayWebHandler
│       │   └── gateway_handler_mapping.dart
│       ├── config/        # GatewayProperties
│       │   └── gateway_properties.dart
│       ├── metrics/       # Per-route metrics
│       │   └── gateway_metrics.dart
│       └── health/        # Route health
│           └── route_health_indicator.dart
└── test/
    ├── predicate/
    │   └── path_predicate_test.dart
    ├── filter/
    │   ├── filter_order_test.dart
    │   └── rewrite_path_test.dart
    ├── proxy/
    │   └── streaming_proxy_test.dart
    └── integration/
        └── gateway_roundtrip_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Route Model

```dart
final class RouteDefinition {
  final String id;
  final Uri uri;                       // http(s):// or lb://service-id
  final List<RoutePredicate> predicates;
  final List<GatewayFilter> filters;
  final Map<String, Object?> metadata;

  const RouteDefinition({required this.id, required this.uri, this.predicates = const [], this.filters = const [], this.metadata = const {}});
}

final class GatewayRequest {
  final String method;
  final Uri uri;
  final Map<String, List<String>> headers;
  final Stream<List<int>> body;
  const GatewayRequest({required this.method, required this.uri, required this.headers, required this.body});
}
```

`RouteDefinition` is immutable and comparable by `id`; a reload replaces the list atomically. `GatewayRequest.body` is a single-subscription stream: a filter that reads it must either consume it or replace it with a replayable stream.

### 3.2 Response & Configuration Classes

```dart
final class GatewayResponse {
  final int statusCode;
  final Map<String, List<String>> headers;
  final Stream<List<int>> body;
  const GatewayResponse({required this.statusCode, required this.headers, required this.body});
}

final class GatewayHttpClientProperties {
  final Duration connectTimeout;
  final Duration responseTimeout;
  final int maxBufferBytes;
  final bool followRedirects;

  const GatewayHttpClientProperties({this.connectTimeout = const Duration(seconds: 2), this.responseTimeout = const Duration(seconds: 10), this.maxBufferBytes = 1048576, this.followRedirects = false});
}

// GatewayProperties(enabled, httpClient, routes, defaultFilters) mirrors the YAML below.
```

### 3.3 Exceptions

```dart
sealed class GatewayException implements Exception {
  final String message;
  const GatewayException(this.message);
  @override
  String toString() => '$runtimeType: $message';
}

final class RouteNotFoundException extends GatewayException {
  const RouteNotFoundException() : super('No route matched the request.');
}

final class UpstreamUnavailableException extends GatewayException {
  final Uri uri;
  const UpstreamUnavailableException(this.uri) : super('Upstream is unavailable.');
}

final class RequestBodyTooLargeException extends GatewayException {
  final int limit;
  const RequestBodyTooLargeException(this.limit)
      : super('Request body exceeds $limit bytes.');
}
```

---

## 4. Abstraction Hierarchy

```dart
abstract interface class RoutePredicate {
  bool matches(GatewayRequest request);
}

abstract interface class GatewayFilter {
  Future<void> apply(GatewayRequest request, GatewayResponse response, FilterChain chain);
}

abstract interface class FilterChain {
  Future<void> proceed(GatewayRequest request, GatewayResponse response);
}

abstract interface class RouteDefinitionLocator {
  Future<List<RouteDefinition>> getRoutes();
}

/// Applies to every route, after the route's own filters are ordered.
abstract interface class GlobalFilter implements GatewayFilter {
  int get order;
}

/// Creates a predicate from its short configuration form, e.g. `Path=/api/**`.
abstract interface class RoutePredicateFactory {
  String get name;
  RoutePredicate create(String configuration);
}

abstract interface class GatewayFilterFactory {
  String get name;
  GatewayFilter create(String configuration);
}

/// Sends a prepared request upstream and streams the response back.
abstract interface class ProxyClient {
  Future<GatewayResponse> forward(GatewayRequest request, Uri target);
  Future<void> dispose();
}
```

Filters and predicates are ordered by an explicit `order` value; `GlobalFilter` exposes it directly, and route filters derive it from their position in the route definition. Ties break by registration order, which is stable.

---

## 5. Route Matching & Streaming Proxy Engines

### 5.1 Route Matching

```dart
RouteDefinition? match(GatewayRequest request) {
  for (final route in _orderedRoutes) {
    if (route.predicates.every((predicate) => predicate.matches(request))) {
      return route;
    }
  }
  return null;
}
```

Routes are matched in order; the first match wins, and a documented tie-break by route order applies. Predicates within a route are ANDed. The matcher keeps the declared order even when it indexes path prefixes for speed: the index only narrows candidates, it never reorders them. A route with no predicates matches everything and is therefore required to be last, which is validated at startup.

### 5.2 Filter Chain

The chain is an index over the ordered filter list. Each filter's `apply` calls `chain.proceed`, which advances the index; when the list is exhausted the proxy forwards the request. Because each `apply` awaits `proceed` and then continues, pre-filters run in ascending order and post-filters unwind in descending order. A filter that never calls `proceed` short-circuits the route, which is how auth rejections and rate limits stop a request without special casing.

### 5.3 Target Resolution

A `lb://service-id` target is resolved through `jetleaf_loadbalancer` at request time, so instance changes are picked up without a route reload. A direct `http(s)://` target bypasses discovery. Resolution failure maps to `503`, never to a connection to an arbitrary host.

### 5.4 Streaming Proxy

1. Strip hop-by-hop headers, rewrite `Host`, and append `X-Forwarded-For/Proto/Host`.
2. Open or reuse a pooled connection with `connect-timeout`.
3. Stream the request body chunk by chunk; apply backpressure by awaiting each write.
4. Stream the response status, headers and body back to the client without collecting it.
5. Enforce `max-buffer-bytes` on any filter that needs to inspect a body; exceeding it is `413`, never silent truncation.
6. A response that has started cannot be retried; retries are only possible before the first byte is sent.

Because the request body is single-subscription, `RetryFilter` refuses to retry a request whose body has been consumed, and only retries idempotent methods with bounded attempts and backoff.

### 5.5 Built-In Filter Semantics

- `StripPrefix=n` removes `n` leading path segments; fewer segments is a `400`.
- `RewritePath` applies a named-group regex and substitutes `${group}` references.
- Header filters add, set or remove request or response headers; they run in declaration order.
- `AuthFilter` validates tokens through `jetleaf_security` and returns the standard `401`/`403` envelopes.
- `RateLimitFilter` uses `jetleaf_resource` per route and per client key.
- `CircuitBreakerFilter` uses `jetleaf_resilience`; an open circuit returns `503` with `Retry-After`.
- `RequestSizeFilter` rejects oversized requests before the body is read, using `Content-Length` when present.

### 5.6 Behavioural Rules

1. Routes are matched in order; the first match wins, with a documented tie-break by route order.
2. Pre-filters run in ascending order, post-filters in descending order (the `FilterChain` contract).
3. `lb://` targets are resolved through `jetleaf_loadbalancer`; direct `http(s)://` targets bypass discovery.
4. Request and response bodies are streamed with backpressure via `jetleaf_reactor`; buffering is limited to `max-buffer-bytes`.
5. Hop-by-hop headers (`Connection`, `Transfer-Encoding`, ...) are stripped; `Host` is rewritten to the target.
6. `AuthFilter` validates tokens through `jetleaf_security` and rejects with the standard `401`/`403` envelopes.
7. `RateLimitFilter` uses `jetleaf_resource` per route and per client key.
8. `CircuitBreakerFilter` uses `jetleaf_resilience`; an open circuit returns `503` with `Retry-After`.
9. `RetryFilter` retries idempotent methods only, with bounded attempts and backoff.
10. Body limit violations return `413`; upstream timeouts return `504`.
11. Every route records count, latency, status and error metrics and creates a tracing span with `http.route` and `peer.service`.
12. WebSocket upgrade proxying is a later phase.

---

## 6. Backend & Transport Architecture

**HTTP client.** One pooled client per route group, with separate connect, response and idle timeouts. Keep-alive is on by default; connection acquisition is bounded by the pool, not by an unbounded queue. HTTP/2 is used when the upstream negotiates it, with one stream per request.

**Backpressure.** The proxy awaits each socket write and each response chunk. A slow client therefore slows the upstream read rather than growing an in-memory buffer. `max-buffer-bytes` is the hard ceiling for filters that must inspect a body (rewrites, retries).

**Isolates.** Jetleaf serves each isolate independently; the gateway holds no cross-request mutable state beyond the connection pool and the route list. A route reload swaps an immutable list, so in-flight requests keep the definition they started with.

**WebSockets.** The upgrade is a later phase: it requires hijacking the connection and proxying frames in both directions. The route model already carries the metadata needed, but the streaming proxy only speaks HTTP for now.

**Observability.** Server spans wrap the inbound request and a client span wraps each upstream call, linked by `traceparent`. Metrics are labelled by route id and status class only, keeping cardinality bounded.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Web server | Reuses `jetleaf_web` request/response context |
| Reactor | Streaming proxy and backpressure |
| Load balancer | `lb://` resolution |
| Resilience | Circuit breaker, rate limit, retry |
| Security | Auth filter and route-level authorization |
| Tracing | Server span + client span per proxied call |
| Actuator | Route list, per-route metrics, upstream health |

```yaml
jetleaf:
  gateway:
    enabled: true
    http-client:
      connect-timeout: 2s
      response-timeout: 10s
      max-buffer-bytes: 1048576
    routes:
      - id: user-service
        uri: lb://user-service
        predicates:
          - Path=/api/users/**
        filters:
          - StripPrefix=2
          - AddRequestHeader=X-Gateway, jetleaf
          - CircuitBreaker=payment-service
          - RateLimit=100/m
      - id: orders
        uri: http://orders.internal:8080
        predicates:
          - Path=/api/orders/**
          - Method=GET,POST
        filters:
          - RewritePath=/api/orders/(?<segment>.*), /${segment}
    default-filters:
      - AddResponseHeader=X-Response-Time, ${responseTime}
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class GatewayConfig {
  @Pod()
  GlobalFilter tenantRoutingFilter() => TenantRoutingFilter();

  @Pod()
  RoutePredicateFactory canaryPredicate() => CanaryHeaderPredicate();
}
```

Every factory is discovered by its `name`, so `Canary=beta` in YAML resolves to `canaryPredicate()` without a code change. Global filters apply to all routes; route filters remain scoped and ordered by declaration.

---

## 9. Verification & Testing Strategy

1. **Predicate matching**: path patterns (`/api/**`, variables), method sets, header and query presence, host, weight distribution, and time windows.
2. **Filter order**: pre-filters ascending, post-filters descending, global and route filters interleaved by `order`.
3. **Path rewriting**: `StripPrefix` with too few segments returns `400`; regex groups substitute correctly.
4. **Streaming**: a 100 MB response passes through with resident memory bounded by `max-buffer-bytes`; a slow client applies backpressure.
5. **Auth**: missing, malformed and expired tokens produce the standard `401`; an authenticated but unauthorized principal gets `403`.
6. **Rate limit and circuit breaker**: per-key limits, `503` with `Retry-After` on an open circuit.
7. **Retry**: only idempotent methods retry; a consumed body is never replayed; attempts are bounded.
8. **Header hygiene**: hop-by-hop headers are removed in both directions, `Host` is rewritten, and forwarded headers are appended.
9. **Timeout mapping**: connect failure is `502`, upstream timeout is `504`, body limit is `413`.

### 9.1 Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Route model + path/method predicates + proxy | Requests reach a real upstream |
| 2 | Core filters (strip/rewrite/headers) | Filter-order tests green |
| 3 | Auth, rate limit, circuit breaker, retry | Policy tests green |
| 4 | Streaming, metrics, tracing, websockets | Slow-client memory test green |

### 9.2 Risks

- **Buffering defeats streaming** → bounded buffers and stress tests.
- **Duplicating a mesh** → document when to use Envoy instead.
- **Latency overhead** → benchmark against a direct upstream.
- **Auth gaps** → routes are default-deny unless explicitly public.
