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

- `chain.next(request, response)` passes control downstream and completes only when the rest of the chain and dispatch are done.
- Not calling it short-circuits the request.
- Code after `await chain.next(...)` runs after the response has been produced, which is where timing and logging belong. If a downstream exception escapes, that code is skipped unless you wrap the call in `try`/`finally`.
- A filter that writes the response and returns without calling `next` ends the request.
- `OncePerRequestFilter` marks the request for the duration of the call and removes the marker in `finally`, so it guarantees one execution while the first call is still on the stack, not across a later re-dispatch.

To reject a request:

```dart title="lib/auth_filter.dart"
if (request.getHeaders().getFirst(HttpHeaders.AUTHORIZATION) == null) {
  response.setStatus(HttpStatus.UNAUTHORIZED);
  response.getHeaders().setContentType(MediaType.APPLICATION_JSON);
  await response.getBody().writeString('{"error":"Unauthorized"}');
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
- `postHandle` runs after the handler adapter has written the response, which may already be committed. It is skipped when the handler throws.
- `afterCompletion` runs after the exchange, including on failure. Use it for cleanup.

## Ordering

Filters and interceptors are sorted by `AnnotationAwareOrderComparator`. Lower order values run first on the way in and last on the way out.

The comparator groups items before sorting: `PriorityOrdered` first, then `Ordered`, then everything else. A numeric `@Order(n)` on a class that does not implement `Ordered` only sorts it within the last group, so a plain `@Order(10)` filter still runs after every `Ordered` filter. To place a filter numerically relative to framework filters, implement `Ordered` and override `getOrder()`.

Interceptors follow the same grouping, and the dispatcher runs their `postHandle` and `afterCompletion` hooks in reverse order.

Framework filters such as CORS and CSRF declare their own ordering:

| Order value | Filter | Purpose |
| --- | --- | --- |
| `Ordered.HIGHEST_PRECEDENCE` | `CorsFilter` | Pre-flight handling and CORS headers. |
| `Ordered.HIGHEST_PRECEDENCE + 1` | `CsrfFilter` | CSRF token generation and verification. |
| Declared by the chain | Security filter chain | When `jetleaf_security` is active. |
| User-defined | Your filters | Choose an order relative to the filters above. |

Because lower order values run first, CORS processes a request before CSRF.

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
    registry.configureFor('/api/**', const CorsConfiguration(
      allowedOrigins: ['https://app.example.com'],
      allowedMethods: ['GET', 'POST', 'PUT', 'DELETE'],
      allowCredentials: true,
    ));
  }

  // The remaining hooks are abstract on WebConfigurer, so a concrete
  // subclass must implement them even when it does nothing.
  @override
  void addContentNegotiationStrategy(List<ContentNegotiationStrategy> strategies) {}

  @override
  void addHandlerMappings(List<HandlerMapping> mappings) {}

  @override
  void addHandlerAdapters(List<HandlerAdapter> adapters) {}

  @override
  void addExceptionResolvers(List<ExceptionResolver> resolvers) {}

  @override
  void configurePathPatternParser(PathPatternParser parser) {}

  @override
  void configurePathPatternRegistry(PathPatternParserRegistry registry) {}
}
```

`WebConfigurer` is the supported extension point for the web subsystem. Its hooks are:

| Hook | Purpose | Abstract |
| --- | --- | --- |
| `addArgumentResolvers(List<MethodArgumentResolver>)` | Custom method argument resolvers. | No |
| `addReturnValueHandlers(List<ReturnValueHandler>)` | Custom return value handlers. | No |
| `addInterceptors(List<HandlerInterceptor>)` | Global interceptors. | No |
| `addViews(RouterBuilder)` | Programmatic view routes. | No |
| `configureCorsRegistry(CorsConfigurationRegistry)` | Path-scoped CORS rules. | No |
| `addFilters(List<Filter>)` | Global filters. | Yes |
| `addHandlerMappings(List<HandlerMapping>)` | Handler mappings. | Yes |
| `addHandlerAdapters(List<HandlerAdapter>)` | Handler adapters. | Yes |
| `addExceptionResolvers(List<ExceptionResolver>)` | Exception resolvers. | Yes |
| `addContentNegotiationStrategy(List<ContentNegotiationStrategy>)` | Negotiation strategies. | Yes |
| `configureMessageRegistry(HttpMessageConverterRegistry)` | Message converters. | Yes |
| `configurePathPatternParser(PathPatternParser)` | Path matching rules. | Yes |
| `configurePathPatternRegistry(PathPatternParserRegistry)` | Replace the global parser. | Yes |

Register it as a pod (here via `@Configuration`); the framework finds it with `WebUtils.findWebConfigurer` and calls each hook during startup.

## CORS

CORS can be configured globally through properties, per route through `WebConfigurer`, or per controller with `@CrossOrigin`.

```yaml title="resources/application.yaml"
jetleaf:
  web:
    cors:
      enabled: true
      allowed-origins:
        - https://app.example.com
        - https://admin.example.com
      allowed-methods:
        - GET
        - POST
        - PUT
        - PATCH
        - DELETE
        - OPTIONS
      allowed-headers:
        - Authorization
        - Content-Type
        - X-Requested-With
      exposed-headers:
        - X-Request-Id
      allow-credentials: true
      max-age: 3600
```

The list-valued properties are read as `List<String>`, so use YAML sequences, not one comma-separated string. Setting only `enabled: true` has no effect: when no other CORS property is set, the configuration manager builds no configuration and the filter passes the request through unchanged.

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

CORS is disabled by default. Enable it deliberately, and never combine `allowCredentials: true` with a wildcard origin. When CORS is enabled and a configuration matches, the CORS filter answers pre-flight `OPTIONS` requests (those carrying `Origin` and `Access-Control-Request-Method`) directly with `204 No Content` and the appropriate `Access-Control-*` headers; otherwise the request continues down the chain.

`@CrossOrigin` is processed after routing by `WebUtils.handleCors`, separately from the CORS filter. In the current implementation it writes the `Access-Control-*` values to the request headers rather than the response, so rely on the filter or `CorsConfigurationRegistry` when a browser must receive them. `CorsConfiguration` fields are final: construct it with named arguments (`allowedOrigins`, `allowedMethods`, `allowedHeaders`, `exposedHeaders`, `allowCredentials`, `maxAgeSeconds`) instead of assigning them in a cascade.

## CSRF protection

CSRF protection generates a token for safe requests (`GET`, `HEAD`, `OPTIONS`, `TRACE`) and requires a matching token for every other method (`POST`, `PUT`, `PATCH`, `DELETE`, `CONNECT`, ...). A missing or mismatched token makes the filter throw `ForbiddenException`, which the exception resolvers turn into `403 Forbidden`.

```yaml title="resources/application.yaml"
jetleaf:
  web:
    csrf:
      enabled: true
      header-name: X-CSRF-TOKEN
      parameter-name: _csrf
      token-attribute-name: _csrf
```

Only `enabled` is currently read from these properties. The header, parameter and attribute names are declared constants, but the filter uses the built-in defaults: header `X-CSRF-TOKEN`, parameter `_csrf`, request attribute `_csrf`.

The token is stored as a request attribute, so a view can read it and embed it in a form:

```dart title="lib/form_controller.dart"
final token = request.getAttribute('_csrf') as CsrfToken?;
final value = token?.getToken();
```

Clients echo it back in the header or the form field.

The default `RequestAttributeCsrfTokenRepository` keeps the token only in the current request's attribute map. A later state-changing request starts with no stored token, so validation fails. For a real browser session, register a session- or cookie-backed `CsrfTokenRepository` pod; the repository contract is `generateToken(request)`, `saveToken(token, request, response)` and `loadToken(request)`.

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
