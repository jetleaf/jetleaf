---
title: Authorization
description: Filter chains, URL rules, protection filters, sessions, custom filters, entry points and the security context.
---

# Authorization

Authorization decides what an authenticated caller may do. It runs at two levels: URL rules inside a security filter chain, and method annotations inside the container. This page covers the chain. For service-level checks see [Method security](./method-security.md).

## Filter chains

A `SecurityFilterChain` defines which URLs it secures, the filters it contains, and the authorization rules. Declare each chain as a `@Pod`; the framework's `FilterChainProxy` discovers all of them and selects the first matching chain by order.

```dart title="lib/web_security_config.dart"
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

## How a request is authorized

1. `FilterChainProxy` selects the first chain whose `securityMatcher` accepts the request, by `order`.
2. Authentication filters populate the `SecurityContext`.
3. The authorization filter evaluates the rules, first match wins.
4. If the rule needs authentication and there is none, the entry point writes `401`.
5. If the caller is authenticated but denied, the access-denied handler writes `403`.
6. The request proceeds to the dispatcher.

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
- **Rate limiting** for filter-chain requests uses `RateLimitConfig(capacity: 60, refillTokens: 60, refillPeriod: Duration(minutes: 1), trustedProxies: {...})`. The constructor is all named; `maxBuckets` (10000) and a custom `keyExtractor` are also available. For per-method quotas, see [Rate limiting](../ecosystem/rate-limiting.md).

## Sessions

```dart title="lib/web_security_config.dart"
..sessionManagement((session) =>
    session.sessionCreationPolicy(SessionCreationPolicy.ifRequired))
```

| Policy | Context storage | Behavior |
| --- | --- | --- |
| `stateless` | `NullSecurityContextRepository` | Never reads or writes a session. Use for bearer-token APIs. |
| `never` | Session-backed, no creation | Uses an existing session (reads it and writes the context back), but never creates one. |
| `ifRequired` | Session-backed | Creates a session when a non-empty security context must be saved. |
| `always` | Session-backed | Currently behaves like `ifRequired`: the builder gives both `allowSessionCreation: true`, and the repository only creates a session when it saves a non-empty context. |

Non-stateless policies add session-fixation protection on any successful authentication: when a session already exists, its attributes are migrated to a fresh session, the old session is invalidated, and a new `JSESSIONID` cookie is issued (`HttpOnly`, `SameSite=Lax`, path `/`, without `Secure`). It is a no-op when there is no existing session.

## Custom filters

Extend `SecurityFilter` and override `order` and `doFilter`, then place it with `addFilterBefore`/`addFilterAfter`:

```dart title="lib/api_key_authentication_filter.dart"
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

```dart title="lib/web_security_config.dart"
..addFilterBefore(ApiKeyAuthenticationFilter(manager), AuthenticationFilter)
```

## Entry points and access denied handling

Customize error responses per chain:

```dart title="lib/web_security_config.dart"
..exceptionHandling((exceptions) {
  exceptions.authenticationEntryPoint(
    const BearerAuthenticationEntryPoint(realm: 'orders-api'),
  );
  exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
})
```

The default web error handling is described in [Error handling](../web/error-handling.md).

## `401` versus `403`

- `401 Unauthorized` means there is no valid authentication. The entry point writes it, usually with a `WWW-Authenticate` header.
- `403 Forbidden` means the identity is known and the rule denied it. The access-denied handler writes it.

If you see a `403` where you expected `401`, the caller is authenticated but lacks the authority. Check `hasRole` versus `hasAuthority` before changing the chain.

## Security context

The active identity lives in a zone-local context accessible through `SecurityContextHolder`:

```dart title="lib/report_service.dart"
final auth = SecurityContextHolder.getContext().authentication;
if (auth == null || !auth.isAuthenticated) {
  throw InsufficientAuthenticationException();
}

final username = auth.name;
final authorities = auth.authorities;
```

`SecurityContextHolderFilter` loads, binds, saves, and clears the context for each request. In background work started outside a request, bind the context explicitly with `SecurityContextHolder.runWithContext(...)`.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Every API request is 401 | No provider, or the wrong chain matched | Check the manager and the chain order |
| A valid admin gets 403 | `hasAuthority('ADMIN')` instead of `hasRole('ADMIN')` | Use the right terminal |
| Public route is blocked | The protected chain has a lower order | Give the public chain a lower order |
| Browser preflight fails | CORS is not configured or ordered | Add `cors(...)` and the right order |
| 403 on a token API | CSRF is enabled | Disable it, or send the token |
| Session survives logout | The session was not invalidated | Check the logout handling |
| Authentication is null in background work | No context bound outside a request | Use `SecurityContextHolder.runWithContext` |
| Role hierarchy is ignored | It was not passed to the chain | Add `..roleHierarchy(...)` |

For the error response itself see [Error handling](../web/error-handling.md), and for the filters around this chain see [Middleware](../web/middleware.md).
