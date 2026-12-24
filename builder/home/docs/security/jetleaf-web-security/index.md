---
title: The jetleaf_web_security package
description: "The HTTP security layer: filter chains, the HttpSecurity DSL, browser protections and web authentication."
---

# The jetleaf_web_security package

`jetleaf_web_security` is the HTTP enforcement layer of Jetleaf Security. It
turns the generic identity and decision model into an ordered pipeline of web
filters, and it gives you a fluent DSL to build that pipeline. This page is the
map of the package: what it owns, how a request flows through it, and which page
to read for each part.

## What the package owns

Security in Jetleaf is split across three packages, and the split is deliberate:

| Package | Owns |
| --- | --- |
| `jetleaf_security` | The generic engine: identity and authentication contracts, authorization managers, JWT and OAuth2 verification, password hashing, method security, ACL. |
| `jetleaf_web` | The HTTP model: `ServerHttpRequest`, `ServerHttpResponse`, the `Filter` and `FilterChain` contracts, the router and the controller layer. |
| `jetleaf_web_security` | HTTP enforcement: the security filter chain, the `HttpSecurity` DSL, CORS, CSRF, response headers, rate limiting, form login, HTTP Basic, logout, remember-me, sessions, entry points and denial handlers. |

The generic package decides *who* a caller is and *whether* they may do
something. This package decides *when* those decisions run for an HTTP request,
what request data they see, and what response a failure produces. It never
re-exports the generic layer; import both when you need both.

The public surface is seven barrels:

| Barrel | Key exports |
| --- | --- |
| `jetleaf_web_security.dart` | Everything below. |
| `annotation.dart` | `EnableWebSecurity`. |
| `authentication.dart` | `RememberMeServices`, session authentication strategies, `X509CertificateExtractor`. |
| `authorization.dart` | `RequestAuthorizationContext`, `RequestPredicate`, the matcher-delegating manager, entry points and `AccessDeniedHandler`. |
| `config.dart` | `HttpSecurity`, the configurers, the policy objects, `WebSecurityAutoConfiguration`. |
| `core.dart` | `SecurityContextRepository` and its session and null implementations. |
| `filter.dart` | The filter pipeline, `FilterChainProxy`, `SecurityFilterOrders`, the CSRF model and the protection filters. |

## The filter pipeline at a glance

The chain is a `jetleaf_web` filter. `FilterChainProxy` implements the web
`Filter` contract, so `FilterManager` discovers it like any other web filter and
places it in the HTTP pipeline. Its own position comes from
`SecurityFilterOrders.CHAIN_PROXY`, an external web-filter order that is
separate from the slots inside a chain.

For each request the proxy selects the first matching `SecurityFilterChain`,
then hands the request to that chain. The chain runs its `SecurityFilter`
instances sorted by `SecurityFilterOrders`, so configuration order never affects
execution order. If no chain matches, the proxy denies the request rather than
letting it through unsecured.

```mermaid
flowchart LR
  P[FilterChainProxy] --> F[Request firewall]
  F --> C[CORS, rate limit, headers, CSRF]
  C --> H[Context holder]
  H --> E[Exception translation]
  E --> A[Authentication family]
  A --> N[Anonymous and session policy]
  N --> Z[Authorization]
  Z --> W[Controller]
```

Figure: the order a request passes through inside one security chain, from the
proxy to the controller.

The order table leaves gaps between slots, so a custom filter can be inserted
with `addFilterBefore` or `addFilterAfter` without colliding with a built-in one.
Two values anchor the sequence: the request firewall runs first, because an
ambiguous path must be rejected before a matcher or router interprets it, and
authorization runs last, because it needs a fully established identity and
context. The full table and the two order domains are covered in
[Filter ordering](./filter-ordering.md); chain selection and the firewall are in
[The security filter chain](./filter-chain.md) and
[Request firewall](./request-firewall.md).

## The HttpSecurity DSL map

`HttpSecurity` is a mutable builder. Every DSL method returns the same instance,
so you assemble a chain with a cascade (`..`) and finish with `build()`.
`build()` returns an immutable `SecurityFilterChain` snapshot: filters are
sorted and the list is unmodifiable. Each method either writes a setting
directly on the chain builder or registers a `SecurityConfigurer` that
translates the setting into filters.

| DSL method | Configurer | What it contributes |
| --- | --- | --- |
| `securityMatcher`, `order` | None (chain builder) | The chain's scope and selection order. |
| `cors` | `CorsConfigurer` | `CorsFilter`. |
| `headers` | `HeadersConfigurer` | `SecurityHeadersFilter` and header writers. |
| `rateLimit` | `RateLimitConfigurer` | `RateLimitingFilter`. |
| `csrf` | `CsrfConfigurer` | `CsrfFilter`, token repository and request handler. |
| `requestCache` | `RequestCacheConfigurer` | `RequestCacheAwareFilter`. |
| `rememberMe` | `RememberMeConfigurer` | `RememberMeAuthenticationFilter` and services. |
| `sessionManagement` | `SessionManagementConfigurer` | Session policy, strategy and concurrency limits. |
| `anonymous` | `AnonymousConfigurer` | `AnonymousAuthenticationFilter`. |
| `oauth2ResourceServer` | `OAuth2ResourceServerConfigurer` | Resource-server authentication and converters. |
| `authenticationManager` | `AuthenticationManagerConfigurer` | `AuthenticationFilter` and its converters. |
| `formLogin` | `FormLoginConfigurer` | `UsernamePasswordAuthenticationFilter` and the login page. |
| `httpBasic` | `HttpBasicConfigurer` | `BasicAuthenticationFilter`. |
| `logout` | `LogoutConfigurer` | `LogoutFilter` and handlers. |
| `exceptionHandling` | `ExceptionHandlingConfigurer` | `ExceptionTranslationFilter`, entry point, denial handler. |
| `authorizeHttpRequests` | `AuthorizeHttpRequestsConfigurer` | `AuthorizationFilter` and its rules. |
| `addFilter`, `addFilterBefore`, `addFilterAfter` | None (chain builder) | A custom `SecurityFilter` at a chosen position. |

A method you never call usually keeps an active default rather than disabling
the feature. CSRF, headers, anonymous authentication, form login, HTTP Basic and
logout are enabled out of the box; CORS, rate limiting and remember-me are not.
The complete method reference, defaults and build steps are in
[The HttpSecurity DSL](./http-security-dsl.md).

## Pods and auto-configuration

`@EnableWebSecurity()` marks a configuration class as the web security entry
point, but it is a marker only: the infrastructure comes from
`WebSecurityAutoConfiguration`. That class registers overridable pods, each
guarded by `@ConditionalOnMissingPod`, so a pod you declare wins.

| Pod | Default |
| --- | --- |
| `securityContextRepository` | `NullSecurityContextRepository`. |
| `securityFilterChain` | A baseline `HttpSecurity` chain. |
| `filterChainProxy` | `FilterChainProxy` over every chain. |
| `authenticationEntryPoint` | `DelegatingAuthenticationEntryPoint`. |
| `accessDeniedHandler` | `JsonAccessDeniedHandler`. |
| `exceptionResolver` | `SecurityExceptionResolver`. |
| `podOverridePostProcessor` | `SecurityPodOverridePostProcessor`. |

The default chain is functional, not empty: it applies form login and HTTP
Basic, and it permits every request when no `AuthenticationManager` exists and
requires authentication when one does. Declaring your own `SecurityFilterChain`
pod removes it as a whole, so add a fallback chain if unmatched requests should
not be denied. A post-processor reconciles definitions that survive registration
order. [Security auto-configuration](./auto-configuration.md) covers the
mechanism, and [Web security annotations](./web-annotations.md) covers the
annotations.

## Relationship to jetleaf_security and jetleaf_web

The boundary follows one rule: *generic contracts live in `jetleaf_security`,
HTTP adapters live here.*

- `jetleaf_security` defines `Authentication`, `AuthenticationManager`,
  `AuthorizationManager`, `SecurityContext`, the password encoder, the trust
  resolver and the role hierarchy. This package implements the request-bound
  adapters: `RequestAuthorizationContext`, session context repositories,
  cookie-based remember-me, session fixation strategies and the certificate
  extractor. The parent [Authentication](../authentication.md) and
  [Authorization](../authorization.md) pages describe the contracts, and
  [Security context](../jetleaf-security/security-context.md) describes the
  holder.
- `jetleaf_web` defines the request and response objects and the filter
  contracts this package builds on. The overall picture is in the
  [Security overview](../overview.md).

Both `jetleaf_web` and `jetleaf_web_security` also define a `CsrfToken` (and a
`CsrfTokenRepository` and a `CsrfFilter`), and they are different classes. The
web copy is the web layer's own CSRF model; the security copy is the one the
security filter uses, with `token`, `headerName` and `parameterName` fields. An
unqualified `CsrfToken` after importing both barrels is ambiguous. Hide the copy
you do not mean:

```dart title="lib/csrf_imports.dart"
// Keep the security CSRF types and hide the web ones with the same names.
import 'package:jetleaf_web/jetleaf_web.dart'
    hide CsrfFilter, CsrfToken, CsrfTokenRepository;
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

CsrfToken? activeToken(ServerHttpRequest request) {
  final value = request.getAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME);
  return value is CsrfToken ? value : null;
}
```

A prefixed import works too when you need both: `as web`, then `web.CsrfToken`.
[CSRF protection](./csrf.md) explains the full collision.

## Minimal setup

A secured application needs an entry point and a chain. The chain below scopes
security to `/api/**`, disables CSRF for a stateless API, and lets the public
routes through while requiring authentication elsewhere.

```dart title="lib/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..csrf((csrf) => csrf.disable())
            ..authenticationManager(manager)
            ..authorizeHttpRequests((auth) {
              auth.requestMatchers(['/api/public/**']).permitAll();
              auth.anyRequest().authenticated();
            }))
          .build();
}
```

The `AuthenticationManager` is a constructor parameter because the container
injects it. The auto-configuration does not register one by default, so declare
it as a pod unless another part of the application does. Without a manager the
authentication filter is not installed, and only the permit-all rule would ever
succeed.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/web_security_config.dart';

@JetleafApplicationStarter()
class SecuredApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(SecuredApplication(), args);
}
```

With these two files, `/api/public/status` is reachable anonymously, any other
`/api/**` request must authenticate, and paths outside `/api/**` are handled by
whatever other chains you register (or denied by the proxy when none match).

## Reading order

Start with the pipeline, then the DSL, then the protections you need:

1. Pipeline: [The security filter chain](./filter-chain.md),
   [Filter ordering](./filter-ordering.md),
   [Request firewall](./request-firewall.md),
   [Custom filters](./custom-filters.md).
2. Configuration: [The HttpSecurity DSL](./http-security-dsl.md),
   [URL authorization rules](./authorization-rules.md),
   [Security auto-configuration](./auto-configuration.md),
   [Web security annotations](./web-annotations.md).
3. Browser protections: [CORS](./cors.md), [CSRF](./csrf.md),
   [Security headers](./security-headers.md), [Rate limiting](./rate-limiting.md).
4. Request state: [Context holder filter](./context-holder-filter.md),
   [Exception translation](./exception-translation.md),
   [Session management](./session-management.md), [Request cache](./request-cache.md).
5. Authentication mechanisms: [Form login](./form-login.md),
   [HTTP Basic](./http-basic.md), [Logout](./logout.md),
   [Anonymous authentication](./anonymous-authentication.md),
   [Remember-me](./remember-me-filter.md).

For the concepts behind these pages, read
[Security fundamentals](../concepts/security-fundamentals.md),
[Threat model](../concepts/threat-model.md),
[Browser security](../concepts/browser-security.md),
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md),
[Access control models](../concepts/access-control-models.md) and
[Abuse prevention](../concepts/abuse-prevention.md).
