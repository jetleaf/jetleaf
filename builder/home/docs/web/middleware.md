---
title: Middleware
description: Cross-cutting request processing with Filters, OncePerRequestFilter, HandlerInterceptors, CORS, CSRF, and WebConfigurer.
---

# Middleware

Cross-cutting concerns — authentication, tracing, logging, header hygiene, CORS, CSRF — run in Jetleaf's filter chain and interceptor pipeline. Filters wrap the entire request; interceptors run around the matched handler method.

## Filters vs interceptors

| | `Filter` | `HandlerInterceptor` |
| --- | --- | --- |
| Scope | Every request, including unmatched routes and static resources. | Only requests matched to a handler method. |
| When | Before and after the full downstream chain. | Before handler, after handler, and after completion. |
| Typical use | Authentication, tracing, CORS, CSRF, compression, logging. | Per-handler authorization, metrics, model population. |
| Registration | As a pod implementing `Filter` or via `WebConfigurer.addFilters`. | As a pod or via `WebConfigurer.addInterceptors`. |

## Writing a filter

Implement `Filter` (or extend `OncePerRequestFilter` to guarantee a single execution per request):

```dart
@Service()
@Order(10)
class RequestIdFilter extends OncePerRequestFilter {
  @override
  Future<void> doFilterInternal(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final id = request.getHeaders().getFirst('X-Request-Id') ?? _newId();
    request.setAttribute('requestId', id);
    response.getHeaders().set('X-Request-Id', id);
    await chain.next(request, response);
  }
}
```

- `chain.next(request, response)` passes control downstream. Not calling it short-circuits the request.
- Work after `await chain.next(...)` runs after the response has been produced (useful for timing and logging).
- To reject a request, set a status or write a response body and return without calling `next`:

```dart
if (request.getHeaders().getFirst(HttpHeaders.AUTHORIZATION) == null) {
  response.setStatus(HttpStatus.UNAUTHORIZED);
  response.getHeaders().set(HttpHeaders.CONTENT_TYPE, MediaType.APPLICATION_JSON);
  response.getBody().writeString('{"error":"Unauthorized"}');
  return;
}
```

## Ordering

Filters and interceptors are sorted by `@Order(n)` (or `Ordered`). Lower values run first on the way in and last on the way out. Framework filters such as CORS and CSRF declare their own ordering:

| Order | Filter | Purpose |
| --- | --- | --- |
| Highest precedence | `CsrfFilter` | CSRF token generation and verification. |
| Early | `CorsFilter` | Pre-flight handling and CORS headers. |
| High | Security chain proxy | When `jetleaf_security` is active. |
| User-defined | Your filters | Choose orders to sit relative to security filters when needed. |

With `jetleaf_security`, register user filters relative to named security filters using `HttpSecurity.addFilterBefore(filter, AuthenticationFilter)` or `addFilterAfter`.

## Interceptors

```dart
@Service()
class TimingInterceptor implements HandlerInterceptor {
  @override
  Future<bool> preHandle(ServerHttpRequest request, ServerHttpResponse response, HandlerMethod handler) async {
    request.setAttribute('startedAt', DateTime.now());
    return true; // false aborts the handler
  }

  @override
  Future<void> postHandle(ServerHttpRequest request, ServerHttpResponse response, HandlerMethod handler) async {
    final started = request.getAttribute('startedAt') as DateTime?;
    if (started != null) {
      response.getHeaders().set('X-Elapsed-Ms', DateTime.now().difference(started).inMilliseconds.toString());
    }
  }

  @override
  Future<void> afterCompletion(ServerHttpRequest request, ServerHttpResponse response, HandlerMethod handler) async {
    // runs even when the handler threw
  }
}
```

## WebConfigurer

For programmatic registration or to customize framework components, register a `WebConfigurer` pod:

```dart
@Configuration()
class WebConfig extends WebConfigurer {
  @override
  void addFilters(List<Filter> filters) {
    filters.add(RequestIdFilter());
  }

  @override
  void addInterceptors(List<HandlerInterceptor> interceptors) {
    interceptors.add(TimingInterceptor());
  }

  @override
  void configureMessageRegistry(HttpMessageConverterRegistry registry) {
    registry.add(MyCustomConverter());
  }

  @override
  void configureCorsRegistry(CorsConfigurationRegistry registry) {
    registry.configureFor('/api/**', CorsConfiguration()
      ..allowedOrigins = ['https://app.example.com']
      ..allowedMethods = ['GET', 'POST', 'PUT', 'DELETE']
      ..allowCredentials = true);
  }
}
```

`WebConfigurer` also offers hooks for argument resolvers, return value handlers, handler mappings, and exception resolvers.

## CORS

CORS can be configured globally through properties, per route through `WebConfigurer`, or per controller with `@CrossOrigin`.

### Property-based CORS

```yaml title="resources/application.yaml"
jetleaf:
  web:
    cors:
      enabled: true
      allowed-origins: "https://app.example.com,https://admin.example.com"
      allowed-methods: "GET,POST,PUT,PATCH,DELETE,OPTIONS"
      allowed-headers: "Authorization,Content-Type,X-Requested-With"
      exposed-headers: "X-Request-Id"
      allow-credentials: true
      max-age: 3600
```

### Per-controller CORS

```dart
@RestController('/api/public')
@CrossOrigin(
  origins: ['https://app.example.com'],
  methods: [HttpMethod.GET, HttpMethod.POST],
  allowedHeaders: ['Content-Type', 'Authorization'],
  exposedHeaders: ['X-Request-Id'],
  allowCredentials: true,
  maxAge: 3600,
)
class PublicController {}
```

The CORS filter answers pre-flight `OPTIONS` requests (those carrying `Origin` and `Access-Control-Request-Method`) directly with `204 No Content` and the appropriate `Access-Control-*` headers.

## CSRF protection

CSRF protection generates a token for safe requests (`GET`, `HEAD`, `OPTIONS`, `TRACE`) and requires a matching token for state-changing requests (`POST`, `PUT`, `PATCH`, `DELETE`). Mismatched or missing tokens receive `403 Forbidden`.

Enable it explicitly:

```yaml title="resources/application.yaml"
jetleaf:
  web:
    csrf:
      enabled: true
      header-name: X-CSRF-TOKEN
      parameter-name: _csrf
      token-attribute-name: _csrf
```

The token is stored as a request attribute so templates can embed it in forms:

```dart
final token = request.getAttribute('_csrf') as CsrfToken?;
```

Clients echo it back in the `X-CSRF-TOKEN` header or the `_csrf` form field. Stateless token APIs that do not use cookie authentication usually disable CSRF, since an ambient credential does not exist for a cross-site attacker to ride.

## Next steps

- [Error handling](./error-handling.md)
- [Security](../ecosystem/security.md)
- [Authentication guide](../guides/authentication.md)
