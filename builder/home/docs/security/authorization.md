---
title: Authorization
description: Filter chains, URL rules, protection filters, sessions, custom filters, entry points and the security context.
---

# Authorization

Authorization decides what an authenticated caller may do. It runs at two levels: URL rules inside a security filter chain, and method annotations inside the container. This page covers the chain. For service-level checks see [Method security](./method-security.md).

## Filter chains

A `SecurityFilterChain` defines which URLs it secures, the filters it contains, and the authorization rules. Declare each chain as a `@Pod`; `SecurityAutoConfiguration` collects them and builds the `FilterChainProxy`, which sorts them by `order` and selects the first matching chain. Both the matcher and the order are optional: the matcher defaults to `AnyRequestMatcher` and the order to `0`.

If no chain matches a request, the proxy passes it through unsecured. That is deliberate, but it means a typo in a matcher silently removes protection.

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

## The `HttpSecurity` DSL

| Method | Purpose |
| --- | --- |
| `securityMatcher(RequestMatcher)` | Which requests this chain handles. |
| `order(int)` | Chain selection order; lower runs first. |
| `csrf((c) => ...)` | CSRF configuration (`disable()`, `cookieName`, `headerName`, `ignoringRequestMatchers`). |
| `cors([(c) => ...])` | Enables CORS; with no callback it uses the default `CorsConfiguration`. |
| `rateLimit(RateLimitConfig)` | Adds the token-bucket filter. |
| `headers(SecurityHeadersConfig?)` | Customises headers; `headers(null)` disables the filter. |
| `sessionManagement((s) => ...)` | Session creation policy. |
| `authenticationManager(manager, {converters})` | Adds the authentication filter with optional custom converters. |
| `authorizeHttpRequests((a) => ...)` | URL authorization rules. |
| `roleHierarchy(RoleHierarchy)` | Role expansion. |
| `exceptionHandling((e) => ...)` | Entry point and access-denied handler. |
| `addFilter`, `addFilterBefore`, `addFilterAfter` | Custom filters. |
| `build()` | Produces the `SecurityFilterChain`. |

Defaults when you do not configure them: session policy `ifRequired`, matcher `AnyRequestMatcher`, order `0`, entry point `BearerAuthenticationEntryPoint(realm: 'Jetleaf')`, access-denied handler `JsonAccessDeniedHandler`, headers enabled (HSTS, `nosniff`, `DENY`, `no-referrer`), CSRF enabled, CORS and rate limiting off, and no `AuthenticationFilter` unless an authentication manager is supplied.

## How a request is authorized

1. `FilterChainProxy` selects the first chain whose `securityMatcher` accepts the request, by ascending `order`. If none matches, the request passes through unsecured.
2. Authentication filters populate the `SecurityContext`.
3. The authorization filter evaluates the rules, first match wins. If no rule matches, access is denied by default.
4. If the rule needs authentication and the caller is absent, anonymous or remember-me, the entry point writes `401`.
5. If the caller is authenticated but denied, the access-denied handler writes `403`.
6. The request proceeds to the dispatcher.

## Authorization rules

Rules are evaluated first-match-wins. Terminals include:

| Terminal | Allows the request when |
| --- | --- |
| `permitAll()` | Always. |
| `denyAll()` | Never. |
| `authenticated()` | The caller is authenticated and is neither anonymous nor remember-me. |
| `hasRole('ADMIN')` | The caller has `ROLE_ADMIN`. `hasRole` adds the `ROLE_` prefix unless it is already present. |
| `hasAnyRole([...])` | The caller has any of the prefixed roles. |
| `hasAuthority('REPORT_READ')` | The caller has the exact authority string. |
| `hasAnyAuthority([...])` | The caller has any of the exact authority strings. |
| `access('...')` | An expression evaluates to true. |

Scope rules with `requestMatcher(path, {method: 'GET'})` or `requestMatchers([...])`. Configure `..roleHierarchy(RoleHierarchy('ROLE_ADMIN > ROLE_MODERATOR > ROLE_USER'))` to let higher roles satisfy lower-role checks. The hierarchy is applied to `hasRole`, `hasAuthority` and `access(...)`, but not to `hasAnyRole` or `hasAnyAuthority`, whose composed managers are not rewritten.

The DSL only exposes `authenticated()`, but the underlying `AuthenticatedAuthorizationManager` also has `fullyAuthenticated()` and `rememberMe()` factories; use `access(...)` or a custom rule for those. Add `anyRequest()` at the end of a rule list, because an unmatched request is denied.

Each `requestMatchers(['/a', '/b'])` call with a terminal appends one rule per pattern, in order, and the filter evaluates the list first-match-wins. `hasAnyRole` and `hasAnyAuthority` are built with `AuthorizationManagers.anyOf`, a short-circuiting combinator; `AuthorizationManagers.allOf` is available for custom managers. An empty `anyOf` denies and an empty `allOf` grants.

## Protection filters

- **CSRF** is enabled by default on every chain. Keep it on for cookie authentication; disable it explicitly on token-only APIs with `csrf((csrf) => csrf.disable())`. With double-submit cookies, clients must send the CSRF cookie value in the configured header.
- **CORS** is added when configured through `cors(...)` with a `CorsConfiguration`.
- **Security headers** are set with `headers(SecurityHeadersConfig(...))`.
- **Rate limiting** for filter-chain requests uses `RateLimitConfig(capacity: 60, refillTokens: 60, refillPeriod: Duration(minutes: 1), trustedProxies: {...})`. The constructor is all named; `maxBuckets` (10000) and a custom `keyExtractor` are also available. For per-method quotas, see [Rate limiting](../ecosystem/rate-limiting.md).

The filters inside a chain run in this order (lower first):

| Order | Filter | Job |
| --- | --- | --- |
| `-110` | `SecurityRequestFirewall` | Rejects ambiguous request targets before anything else. |
| `-100` | `CorsFilter` | Preflight and CORS headers, when configured. |
| `-95` | `RateLimitingFilter` | Token bucket per client, when configured. |
| `-80` | `SecurityHeadersFilter` | Writes the configured security headers. |
| `-70` | `CsrfFilter` | Issues and validates the double-submit token. |
| `-65` | `ExceptionTranslationFilter` | Turns security exceptions into 401/403. |
| `-60` | `SecurityContextHolderFilter` | Loads, binds, saves and clears the context. |
| `-50` | `AuthenticationFilter` | Bearer/Basic (or custom) authentication. |
| `-40` | `AnonymousAuthenticationFilter` | Installs an anonymous principal. |
| `0` | `AuthorizationFilter` | Applies the URL rules. |

Custom filters placed with `addFilterBefore`/`addFilterAfter` land next to their anchor. The order constants live in `SecurityFilterOrders`.

### Request firewall

`SecurityRequestFirewall` runs first and answers `400 Bad Request` for any path containing `//`, `.` or `..` segments, `;`, `%2e` or `%00`. Because it rejects `;`, matrix variables cannot be used behind the default security chain.

### Security headers

`SecurityHeadersConfig` fields and defaults:

| Field | Default |
| --- | --- |
| `strictTransportSecurity` | `max-age=31536000; includeSubDomains` |
| `contentTypeOptions` | `nosniff` |
| `frameOptions` | `DENY` |
| `referrerPolicy` | `no-referrer` |
| `contentSecurityPolicy` | `null` (omitted) |
| `permissionsPolicy` | `null` (omitted) |

A `null` value omits that header. HSTS is on by default, which is only correct when the site is served over HTTPS.

`SecurityHeadersFilter([config, writers])` accepts a custom list of `HeaderWriter`s. `StaticHeaderWriter(name, value, {overwrite = true})` adds one header; supplying writers replaces the default set entirely.

### CSRF settings

`CsrfConfiguration` defaults to enabled, cookie `XSRF-TOKEN`, header `X-XSRF-TOKEN`, `secure: false` and no ignored paths. The `CsrfConfigurer` can set the cookie and header names and ignored matchers, but not `secure`, even though the configuration supports it; construct the configuration directly to set it. `ignoringRequestPaths` is segment-aware, so `/api/webhook` does not exempt `/api/webhook_secret`. `CsrfConfiguration.disabled()` turns protection off. Safe methods (`GET`, `HEAD`, `OPTIONS`, `TRACE`) receive the cookie; unsafe methods must echo it in the header, and the two are compared in constant time.

### CORS settings

`CorsConfiguration` defaults to `allowedOrigins: ['*']`, `allowedMethods: [GET, POST, PUT, PATCH, DELETE, OPTIONS]`, `allowedHeaders: [Authorization, Content-Type, X-XSRF-TOKEN]`, `allowCredentials: false` and `maxAgeSeconds: 3600`. With credentials, a wildcard origin is echoed back as the concrete origin instead of `*`.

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

Non-stateless policies add session-fixation protection on any successful authentication, including under `never`: when a session already exists, its attributes are migrated to a fresh session, the old session is invalidated, and a new `JSESSIONID` cookie is issued (`HttpOnly`, `SameSite=Lax`, path `/`, without `Secure`). It is a no-op when there is no existing session, so `never` can still result in a session being created at login.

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

`ApiKeyAuthenticationToken` is application code, not part of `jetleaf_security`; [Authentication](./authentication.md#tokens) shows a complete token implementation. Anchors must be known filter types (`CorsFilter`, `RateLimitingFilter`, `SecurityHeadersFilter`, `CsrfFilter`, `ExceptionTranslationFilter`, `SecurityContextHolderFilter`, `AuthenticationFilter`, `AnonymousAuthenticationFilter`, `AuthorizationFilter`); an unknown anchor throws `IllegalArgumentException`.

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

A `403` can also come from CSRF validation (which runs before authentication and writes its own denial) or from a method-security check. If you see a `403` where you expected `401`, first rule out CSRF, then check `hasRole` versus `hasAuthority` before changing the chain.

## Security context

The active identity lives in a zone-local context accessible through `SecurityContextHolder`:

```dart title="lib/report_service.dart"
final auth = SecurityContextHolder.getContext().authentication;
const trustResolver = AuthenticationTrustResolverImpl();
if (auth == null || !auth.isAuthenticated || trustResolver.isAnonymous(auth)) {
  throw InsufficientAuthenticationException();
}

final username = auth.name;
final authorities = auth.authorities;
```

The anonymous check matters: `AnonymousAuthenticationFilter` installs a token whose `isAuthenticated` is `true`, so checking only that flag lets anonymous callers through.

`SecurityContextHolderFilter` loads, binds, saves, and clears the context for each request.

`SecurityContextHolder` exposes `getContext()`, `hasContext()`, `runWithContext(fn, [context])`, `setContext(context)`, `clearContext()` and `createEmptyContext()`. `getContext()` never returns `null`: outside a bound scope it returns a fresh empty context, so it is `authentication` that is null. `setContext` throws `IllegalStateException` outside a scope; `clearContext` is a no-op there.

In background work started outside a request, bind the context explicitly. Work started inside the scope inherits it across `await`:

```dart
await SecurityContextHolder.runWithContext(() async {
  SecurityContextHolder.setContext(SecurityContext(auth));
  await doWork();
});
```

## The context repository

The context repository is the storage contract behind the session policy:

```dart
abstract interface class SecurityContextRepository {
  DeferredSecurityContext loadDeferredContext(ServerHttpRequest request);
  Future<void> saveContext(SecurityContext context, ServerHttpRequest request, ServerHttpResponse response);
}
```

`DeferredSecurityContext` runs its loader at most once and turns a `null` result into an empty context. `HttpSessionSecurityContextRepository` stores the context under `JETLEAF_SECURITY_CONTEXT`, loads it only when a `JSESSIONID` cookie is present, and treats anonymous authentication as empty. `NullSecurityContextRepository` loads an empty context and saves nothing. The current `HttpSecurity` builder selects between those two from the session policy; it has no DSL hook for a custom repository, so a different store (Redis, for example) requires replacing the filter chain assembly.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Every API request is 401 | No provider, or the wrong chain matched | Check the manager and the chain order |
| A valid admin gets 403 | `hasAuthority('ADMIN')` instead of `hasRole('ADMIN')` | Use the right terminal |
| Public route is blocked | The protected chain has a lower order | Give the public chain a lower order |
| Browser preflight fails | CORS is not configured or ordered | Add `cors(...)` and the right order |
| 403 on a token API | CSRF is enabled | Disable it, or send the token |
| Session survives logout | `jetleaf_security` has no logout handler | Invalidate the session and clear the context in your logout endpoint |
| Authentication is null in background work | No context bound outside a request | Use `SecurityContextHolder.runWithContext` |
| Role hierarchy is ignored | It was not passed to the chain, or the rule uses `hasAnyRole` | Add `..roleHierarchy(...)`; for `hasAnyRole`, use a single `hasRole` or `access(...)` |
| Protected URL is open | No chain matched, so the request passed through | Check the matchers and order |

For the error response itself see [Error handling](../web/error-handling.md), and for the filters around this chain see [Middleware](../web/middleware.md).
