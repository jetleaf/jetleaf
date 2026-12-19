---
title: Authorization
description: Filter chains, URL rules, protection filters, sessions, custom filters, entry points and the security context.
---

# Filter chains

A `SecurityFilterChain` defines which URLs it secures, the filters it contains, and the authorization rules. Declare each chain as a `@Pod`; the framework's `FilterChainProxy` discovers all of them and selects the first matching chain by order.

```dart
@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain publicChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/health/**'))
        ..order(-1)
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();

  @Pod()
  SecurityFilterChain apiChain(
    AuthenticationManager manager,
    RoleHierarchy hierarchy,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..order(0)
            ..csrf((csrf) => csrf.disable())
            ..cors((cors) => cors.configuration(const CorsConfiguration(
                  allowedOrigins: ['https://app.example.com'],
                  allowedMethods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
                  allowedHeaders: ['Authorization', 'Content-Type'],
                  allowCredentials: true,
                  maxAgeSeconds: 3600,
                )))
            ..headers(const SecurityHeadersConfig(
              strictTransportSecurity: 'max-age=31536000; includeSubDomains',
              contentSecurityPolicy: "default-src 'self'",
            ))
            ..sessionManagement(
              (session) => session
                  .sessionCreationPolicy(SessionCreationPolicy.stateless),
            )
            ..roleHierarchy(hierarchy)
            ..authenticationManager(manager)
            ..addFilterBefore(AuditFilter(), AuthenticationFilter)
            ..authorizeHttpRequests((auth) => auth
                .requestMatchers(['/api/public/**']).permitAll()
                .requestMatcher('/api/admin/**').hasRole('ADMIN')
                .anyRequest().authenticated()))
          .build();
}
```

## Authorization rules

Rules are evaluated first-match-wins. Terminals include:

| Terminal | Allows the request when |
| --- | --- |
| `permitAll()` | Always. |
| `denyAll()` | Never. |
| `authenticated()` | The caller is authenticated. |
| `hasRole('ADMIN')` | The caller has `ROLE_ADMIN`. `hasRole` adds the `ROLE_` prefix. |
| `hasAnyRole([...])` | The caller has any of the prefixed roles. |
| `hasAuthority('REPORT_READ')` | The caller has the exact authority string. |
| `hasAnyAuthority([...])` | The caller has any of the exact authority strings. |
| `access('...')` | An expression evaluates to true. |

Scope rules with `requestMatcher(path, {method: 'GET'})` or `requestMatchers([...])`. Configure `..roleHierarchy(RoleHierarchy('ROLE_ADMIN > ROLE_MODERATOR > ROLE_USER'))` to let higher roles satisfy lower-role checks.

## Protection filters

- **CSRF** is enabled on stateful browser chains. Keep it on for cookie authentication; disable it only on token-only APIs with `csrf((csrf) => csrf.disable())`. With double-submit cookies, clients must send the CSRF cookie value in the configured header.
- **CORS** is added when configured through `cors(...)` with a `CorsConfiguration`.
- **Security headers** are set with `headers(SecurityHeadersConfig(...))`.
- **Rate limiting** for filter-chain requests uses `RateLimitConfig(capacity, refillTokens, refillPeriod, trustedProxies)`. For per-method quotas, see [Caching and rate limiting](../ecosystem/resource.md).

## Sessions

```dart
..sessionManagement((session) =>
    session.sessionCreationPolicy(SessionCreationPolicy.ifRequired))
```

| Policy | Context storage | Behavior |
| --- | --- | --- |
| `stateless` | `NullSecurityContextRepository` | Never reads or writes a session. Use for bearer-token APIs. |
| `never` | Session-backed, no creation | Reads an existing session only. |
| `ifRequired` | Session-backed | Creates a session when the security context changes. |
| `always` | Session-backed | Always creates a session. |

Stateful policies add session-fixation protection: successful login migrates attributes to a fresh session, invalidates the old one, and issues a new `JSESSIONID` cookie.

## Custom filters

Extend `SecurityFilter` and override `order` and `doFilter`, then place it with `addFilterBefore`/`addFilterAfter`:

```dart
final class ApiKeyAuthenticationFilter extends SecurityFilter {
  ApiKeyAuthenticationFilter(this.authenticationManager);

  final AuthenticationManager authenticationManager;

  @override
  int get order => -55;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final key = request.getHeaders().getFirst('X-Api-Key');
    if (key != null && key.isNotEmpty) {
      final result = await authenticationManager.authenticate(
        ApiKeyAuthenticationToken.unauthenticated(
          key,
          details: request.getOrigin(),
        ),
      );
      SecurityContextHolder.getContext().authentication = result;
    }
    await chain.next(request, response);
  }
}
```

Place it before `AuthenticationFilter`:

```dart
..addFilterBefore(ApiKeyAuthenticationFilter(manager), AuthenticationFilter)
```

## Entry points and access denied handling

Customize error responses per chain:

```dart
..exceptionHandling((exceptions) {
  exceptions.authenticationEntryPoint(
    const BearerAuthenticationEntryPoint(realm: 'orders-api'),
  );
  exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
})
```

The default web error handling is described in [Error handling](../web/error-handling.md).

## Security context

The active identity lives in a zone-local context accessible through `SecurityContextHolder`:

```dart
final auth = SecurityContextHolder.getContext().authentication;
if (auth == null || !auth.isAuthenticated) {
  throw InsufficientAuthenticationException();
}

final username = auth.name;
final authorities = auth.authorities;
```

`SecurityContextHolderFilter` loads, binds, saves, and clears the context for each request. In background work started outside a request, bind the context explicitly with `SecurityContextHolder.runWithContext(...)`.
