---
title: Middleware
description: "Cross-cutting request processing: the filter chain, once-per-request semantics, interceptor lifecycle, ordering, CORS, CSRF and WebConfigurer."
sidebar_position: 5
---

# Middleware

Authentication, tracing, logging, header hygiene, CORS and CSRF all need to run around a request. Jetleaf gives them two places to live: a **filter chain** that wraps the entire exchange, and an **interceptor pipeline** that runs around the matched handler.

They look similar in code and are not interchangeable. A filter runs before Jetleaf knows which handler will serve the request. An interceptor runs after routing, with the handler's metadata available. Choosing the wrong one is usually why a concern seems to run at the wrong time.

## Where they sit

The server receives a request and starts the filter chain. Each filter may modify the request or response, and then passes control downstream. At the end of the chain is the dispatcher, which matches a handler, runs interceptors, invokes the handler, and writes a response. On the way back, the same chain unwinds in reverse.

That gives an onion:

```text
filter A
  filter B
    dispatcher
      interceptor 1
        handler
      interceptor 1 (after)
    dispatcher
  filter B (after)
filter A (after)
```

Anything a filter adds to the request is visible to routing. Anything an interceptor adds is visible only after routing has already chosen the handler.

## Filters versus interceptors

| | `Filter` | `HandlerInterceptor` |
| --- | --- | --- |
| Scope | Every request, including unmatched routes and static resources. | Only requests matched to a handler method. |
| When | Before and after the full downstream chain. | Before the handler, after the handler, and after completion. |
| Typical use | Authentication, tracing, CORS, CSRF, compression, logging. | Per-handler authorization, metrics, model population. |
| Registration | A pod implementing `Filter`, or `WebConfigurer.addFilters`. | A pod, or `WebConfigurer.addInterceptors`. |

## Writing a filter

Implement `Filter`, or extend `OncePerRequestFilter` to guarantee one execution per request even when the request is forwarded internally.

```dart title="lib/request_id_filter.dart"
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

- `chain.next(request, response)` passes control downstream.
- Not calling it short-circuits the request.
- Code after `await chain.next(...)` runs after the response has been produced, which is where timing and logging belong.
- A filter that writes the response and returns without calling `next` ends the request.

To reject a request:

```dart title="lib/auth_filter.dart"
if (request.getHeaders().getFirst(HttpHeaders.AUTHORIZATION) == null) {
  response.setStatus(HttpStatus.UNAUTHORIZED);
  response.getHeaders().set(HttpHeaders.CONTENT_TYPE, MediaType.APPLICATION_JSON);
  response.getBody().writeString('{"error":"Unauthorized"}');
  return;
}
```

Set the status and headers before writing the body. Once the body is written, the response is committed.

## Interceptors

An interceptor has three hooks:

```dart title="lib/timing_interceptor.dart"
@Service()
class TimingInterceptor implements HandlerInterceptor {
  @override
  Future<bool> preHandle(
    ServerHttpRequest request,
    ServerHttpResponse response,
    HandlerMethod handler,
  ) async {
    request.setAttribute('startedAt', DateTime.now());
    return true; // false aborts the handler
  }

  @override
  Future<void> postHandle(
    ServerHttpRequest request,
    ServerHttpResponse response,
    HandlerMethod handler,
  ) async {
    final started = request.getAttribute('startedAt') as DateTime?;
    if (started != null) {
      response.getHeaders().set(
        'X-Elapsed-Ms',
        DateTime.now().difference(started).inMilliseconds.toString(),
      );
    }
  }

  @override
  Future<void> afterCompletion(
    ServerHttpRequest request,
    ServerHttpResponse response,
    HandlerMethod handler,
  ) async {
    // Runs even when the handler threw.
  }
}
```

- `preHandle` returns a `bool`. `false` stops the chain and skips the handler.
- `postHandle` runs after the handler returns normally, before the response is rendered.
- `afterCompletion` runs after the exchange, including on failure. Use it for cleanup.

## Ordering

Filters and interceptors are sorted by `@Order(n)` or the `Ordered` interface. Lower values run first on the way in and last on the way out.

Framework filters such as CORS and CSRF declare their own ordering:

| Precedence | Filter | Purpose |
| --- | --- | --- |
| Highest | `CsrfFilter` | CSRF token generation and verification. |
| Early | `CorsFilter` | Pre-flight handling and CORS headers. |
| High | Security chain proxy | When `jetleaf_security` is active. |
| User-defined | Your filters | Choose an order relative to the security filters when needed. |

With `jetleaf_security`, register user filters relative to named security filters using `HttpSecurity.addFilterBefore(filter, AuthenticationFilter)` or `addFilterAfter`.

## WebConfigurer

For programmatic registration or to customize framework components, register a `WebConfigurer` pod:

```dart title="lib/web_config.dart"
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

`WebConfigurer` also offers hooks for argument resolvers, return value handlers, handler mappings and exception resolvers. It is the supported extension point for the web subsystem.

## CORS

CORS can be configured globally through properties, per route through `WebConfigurer`, or per controller with `@CrossOrigin`.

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

```dart title="lib/public_controller.dart"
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

CORS is disabled by default. Enable it deliberately, and never combine `allowCredentials: true` with a wildcard origin. The CORS filter answers pre-flight `OPTIONS` requests (those carrying `Origin` and `Access-Control-Request-Method`) directly with `204 No Content` and the appropriate `Access-Control-*` headers.

## CSRF protection

CSRF protection generates a token for safe requests (`GET`, `HEAD`, `OPTIONS`, `TRACE`) and requires a matching token for state-changing requests (`POST`, `PUT`, `PATCH`, `DELETE`). A missing or mismatched token receives `403 Forbidden`.

```yaml title="resources/application.yaml"
jetleaf:
  web:
    csrf:
      enabled: true
      header-name: X-CSRF-TOKEN
      parameter-name: _csrf
      token-attribute-name: _csrf
```

The token is stored as a request attribute, so a view can read it and embed it in a form:

```dart title="lib/form_controller.dart"
final token = request.getAttribute('_csrf') as CsrfToken?;
```

Clients echo it back in the header or the form field.

CSRF is disabled by default. Enable it for cookie-authenticated browser sessions. Stateless token APIs usually disable it, because there is no ambient credential for a cross-site attacker to ride.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Filter runs twice | A forward re-entered the chain | Extend `OncePerRequestFilter` |
| Interceptor never runs | Route did not match | Check the mapping and the path |
| Headers missing | Written after the body | Set status and headers first |
| CORS blocked in the browser | Origin or credentials misconfigured | Check `allowed-origins` and `allow-credentials` |
| CSRF 403 on an API | CSRF enabled for a token API | Disable it or send the token |
| Auth filter order wrong | Filter sorted after security | Use `@Order` or `addFilterBefore` |

## Related documentation

- [Web overview](./overview.md)
- [Controllers](./controllers.md)
- [Error handling](./error-handling.md)
- [Security](../ecosystem/security.md)
- [Configuration properties](../reference/configuration-properties.md)
