---
title: Security configuration reference
description: Every DSL method, config object default and pod seam; there are no environment properties.
---

# Security configuration reference

Security in Jetleaf is configured in Dart, through the `HttpSecurity` DSL and
through pods you register in a `@Configuration()` class. This page is the
lookup: each DSL method with the configurer it drives and its default, the
defaults of every policy object, the auto-configured pods, and the seams you can
replace. The narrative guides are
[The HttpSecurity DSL](../jetleaf-web-security/http-security-dsl.md) and
[Security auto-configuration](../jetleaf-web-security/auto-configuration.md).

## No environment properties

Jetleaf Security reads no environment properties. There is no
`jetleaf.security.*` or `jetleaf.webSecurity.*` key in `application.yaml`,
`application.properties` or on the command line, and nothing in
`jetleaf_security` or `jetleaf_web_security` injects an `Environment` or a
`@Value`. Configuration is Dart code: a DSL call, a policy object, or a pod.

The identifiers that look like property keys are not properties:

| Identifier | What it is |
| --- | --- |
| `jetleaf.security.passwordEncoder` | A pod name, used for logging and override reconciliation |
| `jetleaf.webSecurity.securityFilterChain` | A pod name |
| `jetleaf.security.csrf.token` | A session attribute key |
| `jetleaf.security.requestCache.savedRequest` | A request attribute key |

This differs from the data layer, which does read property families such as
`jetleaf.data.ddl-auto` (see
[Data configuration reference](../../data/configuration.md)). If you need a
value to vary by environment, read it yourself in Dart and branch on it, or
register a different pod per profile.

## HttpSecurity method table

`HttpSecurity` registers fifteen built-in configurers in its constructor, so a
method you never call keeps its configurer's default. Methods that replace a
configurer with a fresh one are marked **replace**; methods that mutate the
already-registered configurer are marked **mutate**.

| Method | Configurer | Order | Default when not called |
| --- | --- | --- | --- |
| `securityMatcher` | `SecurityFilterChainBuilder` (direct) | n/a | Matches every request |
| `order` | `SecurityFilterChainBuilder` (direct) | n/a | `0` |
| `cors` | `CorsConfigurer` (replace) | `100` | Disabled; no `CorsFilter` |
| `headers` | `HeadersConfigurer` (mutate) | `200` | Enabled with `SecurityHeadersConfig` defaults |
| `rateLimit` | `RateLimitConfigurer` (mutate) | `300` | Disabled; no `RateLimitingFilter` |
| `csrf` | `CsrfConfigurer` (replace) | `400` | Enabled with `CsrfConfiguration` defaults |
| `requestCache` | `RequestCacheConfigurer` (replace) | `450` | Enabled; `HttpSessionRequestCache` |
| `rememberMe` | `RememberMeConfigurer` (replace) | `470` | Disabled |
| `sessionManagement` | `SessionManagementConfigurer` (mutate) | `500` | `SessionCreationPolicy.ifRequired`; unlimited sessions |
| `anonymous` | `AnonymousConfigurer` (replace) | `510` | Enabled; principal `anonymousUser` |
| `oauth2ResourceServer` | `OAuth2ResourceServerConfigurer` (replace) | `590` | Contributes nothing |
| `authenticationManager` | `AuthenticationManagerConfigurer` (mutate) | `600` | None; falls back to a shared manager |
| `formLogin` | `FormLoginConfigurer` (replace) | `620` | Enabled; `/login` page and processing URL |
| `httpBasic` | `HttpBasicConfigurer` (replace) | `630` | Enabled; realm `Jetleaf` |
| `logout` | `LogoutConfigurer` (replace) | `640` | Enabled; `POST /logout` |
| `exceptionHandling` | `ExceptionHandlingConfigurer` (mutate) | `700` | Bearer entry point; `JsonAccessDeniedHandler` |
| `authorizeHttpRequests` | `AuthorizeHttpRequestsConfigurer` (mutate) | `800` | No rules; a deny-all terminal is appended |
| `roleHierarchy` | `SecurityFilterChainBuilder` (direct) | n/a | None |
| `addFilter`, `addFilterBefore`, `addFilterAfter` | `SecurityFilterChainBuilder` (direct) | n/a | No custom filters |
| `addConfigurer`, `replaceConfigurer`, `removeConfigurer` | The configurer list | n/a | The fifteen built-ins |

The order values are `SecurityConfigurerOrders` constants. Lower runs first.
`securityMatcher`, `order`, `roleHierarchy` and the `addFilter*` methods write
straight to the chain builder instead of going through a configurer.

Two behaviors are easy to miss:

- `csrf` takes a required callback, but its configurer is registered whether or
  not you call it, so CSRF is on by default. Call `csrf((c) => c.disable())` to
  turn it off.
- With no `authorizeHttpRequests` rule, the builder appends a deny-all terminal,
  so every request is rejected. Always add at least one rule.

:::caution
A bare `HttpSecurity().build()` is not permissive. CSRF, headers, request cache,
anonymous, form login, Basic, logout, session management and authorization all
run; only the parts that need an `AuthenticationManager` stay inert. Because no
authorization rule exists, the deny-all terminal rejects every request.
:::

## Policy object defaults

Each policy object is immutable and carries its defaults in its constructor.
Override a field through the matching DSL configurer or by passing your own
object.

### CORS

`CorsConfiguration` is validated when the `CorsFilter` is built:
`allowedOrigins: ['*']` together with `allowCredentials: true` throws
`IllegalArgumentException`, because a browser rejects a wildcard origin on a
credentialed request.

| Field | Type | Default |
| --- | --- | --- |
| `allowedOrigins` | `List<String>` | `['*']` |
| `allowedOriginPatterns` | `List<String>` | `[]` |
| `allowedMethods` | `List<String>` | `['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS']` |
| `allowedHeaders` | `List<String>` | `['Authorization', 'Content-Type', 'X-XSRF-TOKEN']` |
| `exposedHeaders` | `List<String>` | `[]` |
| `allowCredentials` | `bool` | `false` |
| `maxAgeSeconds` | `int?` | `3600` |
| `originMatcher` | `CorsOriginMatcher` | `DefaultCorsOriginMatcher()` |

`DefaultCorsOriginMatcher` accepts an origin when `allowedOrigins` contains `*`,
contains the origin verbatim, or when an `allowedOriginPatterns` entry matches
with `*` (any sequence) and `?` (one character). See
[CORS](../jetleaf-web-security/cors.md).

### CSRF

`CsrfConfiguration` drives the double-submit cookie. The cookie is written on
safe requests and must be echoed in the header (or the parameter) on unsafe
ones.

| Field | Type | Default |
| --- | --- | --- |
| `enabled` | `bool` | `true` |
| `cookieName` | `String` | `'XSRF-TOKEN'` |
| `headerName` | `String` | `'X-XSRF-TOKEN'` |
| `parameterName` | `String` | `'_csrf'` |
| `ignoringRequestPaths` | `List<String>` | `[]` |
| `ignoringRequestMatchers` | `List<RequestMatcher>` | `[]` |
| `secure` | `bool` | `false` (the flag is written only when the request is HTTPS) |
| `cookiePath` | `String` | `'/'` |
| `cookieDomain` | `String?` | `null` (host-only) |
| `cookieSameSite` | `String?` | `'Lax'` |
| `cookieHttpOnly` | `bool` | `false` |
| `cookieMaxAge` | `Duration` | `Duration(seconds: -1)` (session cookie) |

`cookieHttpOnly` defaults to `false` because a JavaScript double-submit client
must read the cookie. `CsrfConfiguration.disabled()` is the same object with
`enabled: false`. See [CSRF](../jetleaf-web-security/csrf.md).

### Headers

`SecurityHeadersConfig` maps one field per response header; a `null` field
omits that header. HSTS is written only when the request is HTTPS.

| Field | Header | Default |
| --- | --- | --- |
| `strictTransportSecurity` | `Strict-Transport-Security` | `'max-age=31536000; includeSubDomains'` |
| `contentTypeOptions` | `X-Content-Type-Options` | `'nosniff'` |
| `frameOptions` | `X-Frame-Options` | `'DENY'` |
| `referrerPolicy` | `Referrer-Policy` | `'no-referrer'` |
| `contentSecurityPolicy` | `Content-Security-Policy` | `null` (omitted) |
| `permissionsPolicy` | `Permissions-Policy` | `null` (omitted) |
| `cacheControl` | `Cache-Control` | `'no-cache, no-store, max-age=0, must-revalidate'` |
| `pragma` | `Pragma` | `'no-cache'` |
| `expires` | `Expires` | `'0'` |

See [Security headers](../jetleaf-web-security/security-headers.md).

### Rate limit

`RateLimitConfig` describes one token bucket per client key. `validate()` runs
when the filter is constructed, so an invalid value fails at startup.

| Field | Type | Default |
| --- | --- | --- |
| `capacity` | `int` | `60` (maximum burst) |
| `refillTokens` | `int` | `60` |
| `refillPeriod` | `Duration` | `Duration(minutes: 1)` |
| `keyExtractor` | `ClientKeyExtractor?` | `null` (uses `TrustedProxyClientKeyResolver`) |
| `trustedProxies` | `Set<String>` | `{}` |
| `maxBuckets` | `int` | `10000` |

With an empty `trustedProxies`, a client-supplied `X-Forwarded-For` can never
choose its own bucket. The default store is a per-isolate
`InMemoryRateLimitStore(maxBuckets: maxBuckets)`. See
[Rate limiting](../jetleaf-web-security/rate-limiting.md) and
[Abuse prevention](../concepts/abuse-prevention.md).

### Session

`SessionCreationPolicy` has four values. `ifRequired` is the default.

| Value | Effect |
| --- | --- |
| `always` | Session-backed repository plus an eager `SessionCreationFilter` |
| `ifRequired` | Session-backed repository; a session is created only when needed |
| `never` | Session-backed repository that never creates a session |
| `stateless` | Null context repository and a no-op session strategy |

`maximumSessions(int)` caps concurrent sessions per principal. The builder default
is `-1`, and any value of zero or less means unlimited. The cap is applied by
`HttpSecurity.sessionManagement` after the callback returns. See
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md).

## Auto-configuration pods

Three auto-configuration classes register the default pods. Every factory
method is guarded by `@ConditionalOnMissingPod`, so declaring a pod of the same
contract replaces the default. A generated AOT registry writes every factory
method eagerly, so a second mechanism, `SecurityPodOverridePostProcessor`,
removes a listed default when your definition is also present. See
[which pods can be overridden and how](#extension-points).

### jetleaf_security

`SecurityAutoConfiguration` registers the web-agnostic pods.

| Pod name | Contract | Default |
| --- | --- | --- |
| `jetleaf.security.authenticationTrustResolver` | `AuthenticationTrustResolver` | `AuthenticationTrustResolverImpl` |
| `jetleaf.security.passwordEncoder` | `PasswordEncoder` | `PasswordEncoderFactories.createDelegatingPasswordEncoder()` |
| `jetleaf.security.roleHierarchy` | `RoleHierarchy` | an empty `RoleHierarchy` |
| `jetleaf.security.authenticationEventPublisher` | `AuthenticationEventPublisher` | `BusAuthenticationEventPublisher` |
| `jetleaf.security.aclRepository` | `AclRepository` | `InMemoryAclRepository` |
| `jetleaf.security.aclService` | `AclService` | `InMemoryAclService` |
| `jetleaf.security.aclCache` | `AclCache` | `NoOpAclCache` |
| `jetleaf.security.aclAuditor` | `AclAuditor` | `NoOpAclAuditor` |
| `jetleaf.security.podOverridePostProcessor` | `SecurityPodOverridePostProcessor` | the processor over the list below |

### jetleaf_web_security

`WebSecurityAutoConfiguration` registers the request-side pods.

| Pod name | Contract | Default |
| --- | --- | --- |
| `jetleaf.webSecurity.securityContextRepository` | `SecurityContextRepository` | `NullSecurityContextRepository` |
| `jetleaf.webSecurity.securityFilterChain` | `SecurityFilterChain` | a baseline `HttpSecurity` chain |
| `jetleaf.webSecurity.filterChainProxy` | `FilterChainProxy` | a proxy over every chain |
| `jetleaf.webSecurity.authenticationEntryPoint` | `AuthenticationEntryPoint` | `DelegatingAuthenticationEntryPoint` |
| `jetleaf.webSecurity.accessDeniedHandler` | `AccessDeniedHandler` | `JsonAccessDeniedHandler` |
| `jetleaf.webSecurity.exceptionResolver` | `SecurityExceptionResolver` | a resolver over the entry point and denial handler |
| `jetleaf.webSecurity.podOverridePostProcessor` | `SecurityPodOverridePostProcessor` | the processor over the list below |

The default chain calls `formLogin()` and `httpBasic()`, shares the entry point,
denial handler, context repository and trust resolver, and adds one rule:
`anyRequest().authenticated()` when an `AuthenticationManager` pod exists,
`anyRequest().permitAll()` otherwise.

The default entry point chooses a challenge per request: an HTML `Accept` header
redirects to `/login`, an `Authorization: Basic` header gets a Basic challenge,
and everything else gets a Bearer challenge.

### Method security

`MethodSecurityAutoConfiguration` registers the interceptors and their
strategy pods. They enforce nothing unless `@EnableMethodSecurity` applies.

| Pod name | Contract | Default |
| --- | --- | --- |
| `jetleaf.security.methodSecurityEnablementPostProcessor` | `MethodSecurityEnablementPodFactoryPostProcessor` | the pruning processor |
| `jetleaf.security.methodSecurityMetadataSource` | `MethodSecurityMetadataSource` | `EnablementAwareMethodSecurityMetadataSource` |
| `jetleaf.security.methodSecurityExpressionHandler` | `MethodSecurityExpressionHandler` | `MethodSecurityExpressionHandler.DEFAULT_HANDLER` |
| `jetleaf.security.methodSecurityPermissionEvaluator` | `PermissionEvaluator` | `DenyAllPermissionEvaluator` |
| `jetleaf.security.methodSecurityArgumentResolver` | `MethodSecurityArgumentResolver` | `DefaultMethodSecurityArgumentResolver` |
| `jetleaf.security.authorizationManagerBeforeMethodInterceptor` | `MethodBeforeInterceptor` | `AuthorizationManagerBeforeMethodInterceptor` |
| `jetleaf.security.authorizationManagerAfterMethodInterceptor` | `AfterReturningInterceptor` | `AuthorizationManagerAfterMethodInterceptor` |

## Extension points

There are two override mechanisms, and they do not cover the same pods. Declare a
`@Pod()` of the contract type, then run `jl build`.

- **Condition only.** `@ConditionalOnMissingPod` sees your definition at
  registration time. This covers `RoleHierarchy`, the method-security metadata
  source, expression handler, argument resolver and both interceptors.
- **Condition plus post-processor.** For the contracts in a
  `SecurityPodOverridePostProcessor` list, the default is also removed after all
  definitions load, which covers the window where the eager AOT registry leaves
  both present. `SecurityAutoConfiguration` lists trust resolver, password
  encoder, event publisher, ACL repository, ACL service, ACL cache, ACL auditor
  and permission evaluator. `WebSecurityAutoConfiguration` lists filter chain,
  filter chain proxy, entry point, access denied handler, context repository and
  exception resolver.

A contract in neither list is protected only by the condition; if you see two
definitions, check the generated registry.

Beyond pods, the chain exposes these seams:

| Seam | Default | Replace by |
| --- | --- | --- |
| `SecurityConfigurer<SecurityFilterChainBuilder>` | fifteen built-ins | `addConfigurer`, `replaceConfigurer`, `removeConfigurer<T>` |
| `ObjectPostProcessor<Object>` | `ObjectPostProcessorImpl` | Constructor argument or `updateObjectPostProcessor` |
| `SharedObjects` | an empty bag | `setSharedObject<T>` |
| `CorsOriginMatcher` | `DefaultCorsOriginMatcher` | `cors((c) => c.originMatcher(...))` |
| `CsrfTokenRepository` | cookie repository from the config | `csrf((c) => c.tokenRepository(...))` |
| `CsrfTokenRequestHandler` | masked default | `csrf((c) => c.requestHandler(...))` |
| `HeaderWriter` | writers derived from the config | `headers(..., writers: [...])` |
| `RateLimitStore` | `InMemoryRateLimitStore` | Construct `RateLimitingFilter(store: ...)` and add it |
| `ClientKeyExtractor` | the trusted-proxy resolver | `RateLimitConfig(keyExtractor: ...)` |
| `AuthenticationManager`, `AuthenticationConverter` | a shared manager, or none | `authenticationManager(manager, converters: ...)` |
| `AuthenticationEntryPoint` | delegating entry point | Pod, or `exceptionHandling` |
| `AccessDeniedHandler` | `JsonAccessDeniedHandler` | Pod, or `exceptionHandling` |
| `SecurityContextRepository` | `NullSecurityContextRepository` | Pod |
| `PermissionEvaluator` | `DenyAllPermissionEvaluator` | Pod |

The full filter slots and anchor types are in the
[filter order reference](./filter-order.md); the annotations that enable method
security are in the [annotations reference](./annotations.md).

## A fully overridden configuration

The example below sets every major area explicitly. It is a stateful API chain,
so CSRF stays enabled and the session policy is `ifRequired`.

```dart title="lib/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain appChain(
    AuthenticationManager authenticationManager,
    RoleHierarchy roleHierarchy,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..order(10)
            ..cors((cors) => cors.configuration(const CorsConfiguration(
                  allowedOrigins: ['https://app.example.com'],
                  allowedMethods: [
                    'GET',
                    'POST',
                    'PUT',
                    'DELETE',
                    'OPTIONS',
                  ],
                  allowedHeaders: [
                    'Authorization',
                    'Content-Type',
                    'X-APP-CSRF',
                  ],
                  exposedHeaders: ['X-Request-Id'],
                  allowCredentials: true,
                  maxAgeSeconds: 600,
                )))
            ..csrf((csrf) {
              csrf.cookieName('APP-CSRF');
              csrf.headerName('X-APP-CSRF');
              csrf.ignoringRequestMatchers(['/webhooks/']);
            })
            ..headers(const SecurityHeadersConfig(
              frameOptions: 'SAMEORIGIN',
              contentSecurityPolicy: "default-src 'self'",
            ))
            ..rateLimit(const RateLimitConfig(
              capacity: 120,
              refillTokens: 120,
              refillPeriod: Duration(minutes: 1),
              trustedProxies: {'10.0.0.1'},
              maxBuckets: 20000,
            ))
            ..sessionManagement((session) {
              session.sessionCreationPolicy(SessionCreationPolicy.ifRequired);
              session.maximumSessions(1);
            })
            ..authenticationManager(authenticationManager)
            ..roleHierarchy(roleHierarchy)
            ..exceptionHandling((exceptions) {
              exceptions.authenticationEntryPoint(
                const BearerAuthenticationEntryPoint(),
              );
              exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
            })
            ..authorizeHttpRequests((auth) {
              auth.requestMatchers(['/api/public/**']).permitAll();
              auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
              auth.anyRequest().authenticated();
            }))
          .build();
}
```

Every value above is a real field of the policy object or method of the
configurer. Omitting any one returns that line to its default in the tables on
this page.

## A default chain

This chain calls nothing, so every configurer keeps its default, and the
policy tables above describe exactly what it installs.

```dart title="lib/security/default_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class DefaultChainConfig {
  @Pod()
  SecurityFilterChain defaultChain() => HttpSecurity().build();
}
```

| Area | What the bare chain installs |
| --- | --- |
| CORS | Nothing; `cors` was never called |
| Headers | `SecurityHeadersConfig` defaults |
| Rate limiting | Nothing; `rateLimit` was never called |
| CSRF | Enabled, `XSRF-TOKEN` / `X-XSRF-TOKEN` / `_csrf` |
| Request cache | `HttpSessionRequestCache` |
| Remember-me | Nothing |
| Session | `ifRequired`, unlimited |
| Anonymous | Enabled |
| Authentication manager | None |
| OAuth2 resource server | Nothing |
| Form login | Enabled at `/login` |
| HTTP Basic | Enabled, realm `Jetleaf` |
| Logout | Enabled at `POST /logout` |
| Exception handling | Bearer entry point, JSON denial handler |
| Authorization | Deny-all terminal |

To make it permissive, add `..authorizeHttpRequests((auth) => auth.anyRequest().permitAll())`.
To make it enforce identity, register an `AuthenticationManager` and use
`authenticated()`.
