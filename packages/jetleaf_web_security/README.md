<div align="center">

# jetleaf_web_security

**HTTP security for Jetleaf: the filter chain, the `HttpSecurity` DSL, CSRF, CORS, headers, rate limiting, login and session handling.**

[![pub package](https://img.shields.io/pub/v/jetleaf_web_security.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_web_security)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_web_security` is the HTTP-bound half of Jetleaf security. It runs an
ordered filter chain before a request reaches a controller, builds that chain
from a fluent DSL, and supplies the request-scoped pieces: CSRF, CORS, response
headers, rate limiting, form login, HTTP Basic, logout, remember-me, request
caching, session management, firewall validation, exception translation and
entry points.

It depends on `jetleaf_web` for the HTTP request/response model and on
`jetleaf_security` for the identity, authorization, JWT, OAuth2 and
password-hashing contracts. It does not re-export the generic layer; import both
when you need both.

## Features

- **Filter chain** — `SecurityFilter`, `SecurityFilterChain` and
  `FilterChainProxy` form the ordered pipeline: the proxy selects the first
  matching chain and runs its filters; `SecurityFilterOrders` defines the
  canonical slots.
- **HTTP security DSL** — `HttpSecurity` collects settings through fluent
  callbacks, and the configurers turn them into filters.
- **CSRF** — `CsrfFilter` with double-submit cookie or session storage, masked
  tokens, a token signer and configurable request handlers.
- **CORS** — `CorsFilter` and the immutable `CorsConfiguration`.
- **Security headers** — `SecurityHeadersFilter`, `SecurityHeadersConfig`, HSTS,
  CSP with a per-response nonce and pluggable `HeaderWriter`s.
- **Rate limiting** — `RateLimitingFilter` with bounded token buckets,
  `RateLimitConfig` and pluggable `RateLimitStore`s.
- **Form login** — `FormLoginConfigurer`, `UsernamePasswordAuthenticationFilter`,
  a generated login page and success/failure handlers.
- **HTTP Basic** — `HttpBasicConfigurer`, `BasicAuthenticationFilter`,
  `BasicAuthenticationConverter` and `BasicAuthenticationEntryPoint`.
- **Logout** — `LogoutFilter` and `LogoutConfigurer`.
- **Remember-me** — `RememberMeAuthenticationFilter`, `RememberMeServices` and
  `RememberMeConfigurer`.
- **Request cache** — `RequestCache`, `HttpSessionRequestCache`,
  `RequestCacheAwareFilter` and `RequestCacheConfigurer`.
- **Session management** — `SessionCreationPolicy`, `SessionManagementConfigurer`,
  `SessionManagementFilter`, the context repositories and session strategies.
- **Firewall** — `SecurityRequestFirewall` rejects ambiguous request paths before
  matching.
- **Exception translation** — `ExceptionTranslationFilter`,
  `SecurityExceptionResolver`, `AuthenticationEntryPoint` and
  `AccessDeniedHandler` implementations.
- **Web annotations** — `@EnableWebSecurity`.
- **Auto-configuration** — `WebSecurityAutoConfiguration` registers overridable
  defaults for the context repository, filter chain, proxy, entry point, denial
  handler and exception resolver.

## Install

```yaml
dependencies:
  jetleaf_web: ^2.1.2
  jetleaf_security: ^1.0.3
  jetleaf_web_security: ^1.0.0

dev_dependencies:
  jetleaf_tools: ^1.3.0
```

```sh
dart pub get
```

`jetleaf_web_security` declares `jetleaf_web` and `jetleaf_security` as its
dependencies; an application that uses their types imports them directly.

```dart
import 'package:jetleaf_web_security/annotation.dart';    // @EnableWebSecurity
import 'package:jetleaf_web_security/authentication.dart'; // remember-me, session strategies, X.509 extractor
import 'package:jetleaf_web_security/authorization.dart'; // request context, entry points, denied handlers
import 'package:jetleaf_web_security/config.dart';         // HttpSecurity DSL and policy objects
import 'package:jetleaf_web_security/core.dart';           // context repositories
import 'package:jetleaf_web_security/filter.dart';         // filters, matchers, chains
```

Generic contracts such as `AuthenticationManager`, `UserDetailsService`,
`PasswordEncoder` and `AuthorizationManager` come from
`package:jetleaf_security/...`.

## Quick Start

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_web_security/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@EnableWebSecurity()
@EnableMethodSecurity(securedEnabled: true)
@JetleafApplicationStarter()
final class WebSecurityApplication {
  const WebSecurityApplication();
}

@Configuration()
final class SecurityConfiguration {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();

  @Pod()
  UserDetailsService userDetailsService(PasswordEncoder encoder) =>
      InMemoryUserDetailsManager([
        SecurityUser.withRoles(
          username: 'alice',
          password: encoder.encode('s3cret'),
          roles: ['ADMIN'],
        ),
      ]);

  @Pod()
  AuthenticationManager authenticationManager(
    UserDetailsService users,
    PasswordEncoder encoder,
  ) =>
      ProviderManager([
        DaoAuthenticationProvider(
          userDetailsService: users,
          passwordEncoder: encoder,
        ),
      ]);

  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..csrf((csrf) => csrf.disable())
        ..sessionManagement((session) =>
            session.sessionCreationPolicy(SessionCreationPolicy.stateless))
        ..authenticationManager(manager)
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/api/auth/**']).permitAll();
          auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
          auth.anyRequest().authenticated();
        }))
      .build();
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(const WebSecurityApplication(), args);
  if (context != null) await context.close();
}
```

`WebSecurityAutoConfiguration` supplies overridable defaults. Contribute one or
more `SecurityFilterChain` pods; `FilterChainProxy` discovers them and dispatches
to the first matching chain, so set `order(...)` when chains can overlap.

## The Filter Chain

A `SecurityFilterChain` holds a `RequestMatcher` and an ordered list of
`SecurityFilter`s. `FilterChainProxy` is itself a filter: it validates the
request target with `SecurityRequestFirewall`, selects the first matching chain,
and denies a request that matches none.

Built-in filters occupy fixed slots from `SecurityFilterOrders`, in this order:

| Slot | Filter |
|:---|:---|
| `REQUEST_FIREWALL` | `SecurityRequestFirewall` |
| `CORS` | `CorsFilter` |
| `RATE_LIMITING` | `RateLimitingFilter` |
| `HEADERS` | `SecurityHeadersFilter` |
| `CSRF` | `CsrfFilter` |
| `SECURITY_CONTEXT_HOLDER` | `SecurityContextHolderFilter` |
| `EXCEPTION_TRANSLATION` | `ExceptionTranslationFilter` |
| `AUTHENTICATION` | `AuthenticationFilter` |
| `ANONYMOUS` | `AnonymousAuthenticationFilter` |
| `SESSION_MANAGEMENT` | `SessionManagementFilter` |
| `AUTHORIZATION` | `AuthorizationFilter` |

The form-login, HTTP Basic, logout, remember-me and request-cache filters have
their own adjacent constants (`REQUEST_CACHE_AWARE`, `LOGOUT`, `LOGIN_PAGE`,
`FORM_LOGIN`, `BASIC`, `REMEMBER_ME`) defined alongside these slots.

`addFilter`, `addFilterBefore(filter, Type)` and `addFilterAfter(filter, Type)`
place a custom filter in the chain.

## The HttpSecurity DSL

`HttpSecurity` is a builder. The configuration methods return the receiver, and
`build()` materializes an immutable `SecurityFilterChain`.

```dart
final chain = (HttpSecurity()
      ..securityMatcher(PathPatternMatcher('/api/**'))
      ..order(0)
      ..csrf((csrf) => csrf.disable())
      ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
    .build();
```

| Method | Effect |
|:---|:---|
| `securityMatcher(RequestMatcher)` | Scopes the chain; without it the chain matches every request. |
| `order(int)` | Selection order among chains; lower runs first. |
| `csrf(callback)` | Configures CSRF (enabled by default). |
| `cors([callback])` | Enables CORS; the callback can replace the policy. |
| `headers(SecurityHeadersConfig?, {writers})` | Configures response headers; `null` disables them. |
| `rateLimit(RateLimitConfig)` | Enables token-bucket rate limiting. |
| `sessionManagement(callback)` | Sets the session creation policy and concurrency cap. |
| `authenticationManager(manager, {converters})` | Installs the authentication filter and credential converters. |
| `oauth2ResourceServer(callback)` | Configures bearer JWT and/or opaque-token verification. |
| `formLogin([callback])` | Configures form-based login. |
| `httpBasic([callback])` | Configures HTTP Basic. |
| `logout([callback])` | Configures logout. |
| `rememberMe(callback)` | Configures remember-me. |
| `requestCache([callback])` | Configures request caching. |
| `anonymous([callback])` | Configures the anonymous principal. |
| `authorizeHttpRequests(callback)` | Registers URL authorization rules. |
| `exceptionHandling(callback)` | Sets the entry point and access-denied handler. |
| `roleHierarchy(RoleHierarchy)` | Applies role implication to authority checks. |
| `addFilter`, `addFilterBefore`, `addFilterAfter` | Positions custom filters. |
| `addConfigurer`, `replaceConfigurer`, `removeConfigurer` | Extends or replaces the configurer set. |
| `build()` | Produces the `SecurityFilterChain`. |

## Authorization Rules

`authorizeHttpRequests` registers rules that are evaluated first-match-wins:

```dart
..authorizeHttpRequests((auth) {
  auth.requestMatchers(['/health', '/api/auth/**']).permitAll();
  auth.requestMatcher('/api/admin/**', method: 'GET').hasRole('ADMIN');
  auth.requestMatchers(['/api/manager/**']).hasAnyRole(['ADMIN', 'MANAGER']);
  auth.requestMatcher('/api/reports/**').hasAuthority('REPORT_READ');
  auth.anyRequest().authenticated();
})
```

Terminals are `permitAll()`, `denyAll()`, `authenticated()`, `hasRole()`,
`hasAnyRole()`, `hasAuthority()`, `hasAnyAuthority()` and `access(...)`.
`hasRole` prepends `ROLE_`; `hasAuthority` uses the value verbatim. A request that
matches no rule is denied unless the authorization filter is built with
`defaultPermit: true`, which requires a terminal `anyRequest()` rule as the last
one.

## CSRF

CSRF is on by default. A stateless bearer-token API disables it; a
cookie-authenticated browser app keeps it and echoes the token in a header.

```dart
..csrf((csrf) {
  csrf.cookieName('XSRF-TOKEN');
  csrf.headerName('X-XSRF-TOKEN');
  csrf.ignoringRequestMatchers(['/webhooks/']);
})
```

`CsrfTokenRepository` decides where the expected token lives
(`CookieCsrfTokenRepository`, `SessionCsrfTokenRepository`), and
`CsrfTokenRequestHandler` decides how a submitted token is resolved.

## CORS

```dart
..cors((cors) => cors.configuration(const CorsConfiguration(
      allowedOrigins: ['https://app.example.com'],
      allowedMethods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
      allowedHeaders: ['Authorization', 'Content-Type', 'X-XSRF-TOKEN'],
      allowCredentials: true,
      maxAgeSeconds: 3600,
    )))
```

`allowedOrigins: ['*']` cannot be combined with `allowCredentials: true`; use
`allowedOriginPatterns` for wildcard origins with credentials.

## Security Headers

```dart
..headers(const SecurityHeadersConfig(
  strictTransportSecurity: 'max-age=31536000; includeSubDomains',
  contentSecurityPolicy: "default-src 'self'",
))
```

`SecurityHeadersConfig` also controls `X-Content-Type-Options`,
`X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, `Cache-Control`,
`Pragma` and `Expires`. Pass `writers:` to replace the default writers with your
own `HeaderWriter`s; `ContentSecurityPolicyHeaderWriter` injects a per-response
nonce.

HSTS is written only when the request URI scheme is `https`. Behind a
TLS-terminating proxy that sees `http`, terminate TLS in the server or expose the
original scheme.

## Rate Limiting

```dart
..rateLimit(const RateLimitConfig(
  capacity: 120,
  refillTokens: 120,
  refillPeriod: Duration(minutes: 1),
  trustedProxies: {'127.0.0.1'},
))
```

`capacity` is the burst size, `refillTokens` is added every `refillPeriod`, and
`trustedProxies` lists the addresses allowed to set `X-Forwarded-For`. Supply a
`keyExtractor` to choose the client key yourself. The DSL uses an
`InMemoryRateLimitStore`; to share buckets across instances, construct a
`RateLimitingFilter(config: config, store: myStore)` and add it with
`addFilter`.

## Login, Basic, Logout and Remember-Me

Each configurer is a DSL method; its callback receives the configurer, whose
methods return `void`. The `appChain` below is a `@Pod` method of a
`@Configuration` class.

```dart
@Pod()
SecurityFilterChain appChain(
  AuthenticationManager manager,
  UserDetailsService users,
) =>
    (HttpSecurity()
          ..securityMatcher(PathPatternMatcher('/**'))
          ..order(10)
          ..authenticationManager(manager)
          ..formLogin((form) {
            form.loginPage('/login');
            form.loginProcessingUrl('/login');
            form.defaultSuccessUrl('/home');
            form.permitAll();
          })
          ..httpBasic((basic) => basic.realm('orders'))
          ..logout((logout) {
            logout.logoutUrl('/logout');
            logout.logoutSuccessUrl('/login');
            logout.deleteCookies(['JSESSIONID']);
          })
          ..rememberMe((remember) {
            remember.key('a-long-random-remember-me-key');
            remember.tokenValidity(const Duration(days: 14));
            remember.userDetailsService(users);
          })
          ..requestCache((cache) =>
              cache.requestCache(const HttpSessionRequestCache()))
          ..anonymous((anonymous) => anonymous.key('anonymous-key'))
          ..authorizeHttpRequests((auth) {
            auth.requestMatchers(['/login', '/assets/**']).permitAll();
            auth.anyRequest().authenticated();
          }))
        .build();
```

`rememberMe` requires a key and a `UserDetailsService` unless you supply a
custom `RememberMeServices`. Form login and logout register their processing
URLs as CSRF-exempt.

## Request Cache

After an unauthenticated request is rejected, the request cache stores it and
replays it once the user logs in. `HttpSessionRequestCache` is the session-backed
default; `RequestCacheAwareFilter` performs the replay.

```dart
..requestCache((cache) => cache.requestCache(const HttpSessionRequestCache()))
```

## Session Management

```dart
..sessionManagement((session) {
  session.sessionCreationPolicy(SessionCreationPolicy.ifRequired);
  session.maximumSessions(1);
})
```

| Policy | Context repository | Behaviour |
|:---|:---|:---|
| `stateless` | `NullSecurityContextRepository` | Never creates or reads a session; an inbound session cookie is ignored |
| `never` | `HttpSessionSecurityContextRepository` (no creation) | Reads an existing session only |
| `ifRequired` | `HttpSessionSecurityContextRepository` | Creates a session only when one is required (default for stateful apps) |
| `always` | `HttpSessionSecurityContextRepository` + `SessionCreationFilter` | Ensures a session on every request |

`maximumSessions(n)` caps concurrent sessions per principal; when the cap is
reached the oldest session is expired. On successful authentication,
`SessionFixationProtectionStrategy` (which delegates to
`ChangeSessionIdAuthenticationStrategy`) moves session state to a new
identifier: it copies the attributes, invalidates the old session, requests a
fresh one and restores the attributes. When the transport cannot issue a
different identifier it expires the configured cookie instead of pretending the
identifier was rotated.

`SecurityContextRepository` is the load/save strategy. `core.dart` provides
`HttpSessionSecurityContextRepository`, `NullSecurityContextRepository` and the
lazy `DeferredSecurityContext`.

## Firewall

`SecurityRequestFirewall` runs before every other security filter and before
chain matching. It rejects a request path containing `//`, `.`/`..` segments,
`;`, a raw backslash, control characters, a malformed percent escape or an
encoded form of any of these (`%2e`, `%2f`, `%5c`, `%3b`, `%00`, `%25`). A
rejected request gets `400 Bad Request` and the chain is not called. Only the
path is validated; the query string is data, not routing.

## Exception Translation and Entry Points

`ExceptionTranslationFilter` converts security failures into responses: an
`AuthenticationException` is delegated to an `AuthenticationEntryPoint` (401),
and an `AccessDeniedException` to an `AccessDeniedHandler` (403).

```dart
..exceptionHandling((exceptions) {
  exceptions.authenticationEntryPoint(
    const BearerAuthenticationEntryPoint(realm: 'demo-api'),
  );
  exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
})
```

Entry points include `BearerAuthenticationEntryPoint`,
`BasicAuthenticationEntryPoint`, `LoginUrlAuthenticationEntryPoint` and
`DelegatingAuthenticationEntryPoint`, which picks one from the request.
`SecurityExceptionResolver` plugs the same translation into the web exception
pipeline.

## Web Annotations

`@EnableWebSecurity({bool debug = false})` marks a configuration class as the
entry point for web security. `debug: true` enables verbose filter-chain
diagnostics. Method-level annotations such as `@PreAuthorize` come from
`@EnableMethodSecurity` in `jetleaf_security`.

## Examples

The `@Pod()` methods below are members of a `@Configuration` class.

### Multiple chains

```dart
@Pod()
SecurityFilterChain healthChain() => (HttpSecurity()
      ..securityMatcher(PathPatternMatcher('/health/**'))
      ..order(-1)
      ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
    .build();

@Pod()
SecurityFilterChain apiChain(AuthenticationManager manager) => (HttpSecurity()
      ..securityMatcher(PathPatternMatcher('/api/**'))
      ..order(0)
      ..csrf((csrf) => csrf.disable())
      ..authenticationManager(manager)
      ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
    .build();
```

### Protection filters

```dart
final chain = (HttpSecurity()
      ..csrf((csrf) {
        csrf.cookieName('XSRF-TOKEN');
        csrf.headerName('X-XSRF-TOKEN');
        csrf.ignoringRequestMatchers(['/webhooks/']);
      })
      ..cors((cors) => cors.configuration(const CorsConfiguration(
            allowedOrigins: ['https://app.example.com'],
            allowedMethods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
            allowedHeaders: ['Authorization', 'Content-Type', 'X-XSRF-TOKEN'],
            allowCredentials: true,
            maxAgeSeconds: 3600,
          )))
      ..headers(const SecurityHeadersConfig(
        strictTransportSecurity: 'max-age=31536000; includeSubDomains',
        contentSecurityPolicy: "default-src 'self'",
      ))
      ..rateLimit(const RateLimitConfig(
        capacity: 120,
        refillTokens: 120,
        refillPeriod: Duration(minutes: 1),
        trustedProxies: {'127.0.0.1'},
      ))
      ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
    .build();
```

### Bearer resource server

```dart
..oauth2ResourceServer((rs) {
  rs.jwkSetUri(
    Uri.parse('https://issuer.example.com/jwks'),
    issuer: 'https://issuer.example.com',
    audience: 'orders-api',
  );
  // Or, for opaque tokens:
  // rs.opaqueToken(introspector);
})
```

### Custom filter

```dart
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

final class RequestIdFilter extends SecurityFilter {
  @override
  int get order => SecurityFilterOrders.AUTHENTICATION - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    request.setAttribute('requestId', id);
    response.getHeaders().set('X-Request-Id', id);
    await chain.next(request, response);
  }
}

// In the DSL:
..addFilterBefore(RequestIdFilter(), AuthenticationFilter)
```

## Caveats and Limitations

- **Unknown requests are denied.** With no matching chain, `FilterChainProxy`
  returns 403; add a fallback `AnyRequestMatcher` chain for different handling.
- **No authentication filter means 401.** Pass an `AuthenticationManager` to the
  chain and include a provider for the token type you send.
- **CSRF is on by default.** Disable it for a bearer-token API; keep it for a
  cookie-authenticated browser app.
- **Stateless chains lose sessions.** Under `SessionCreationPolicy.stateless`
  the context repository is `NullSecurityContextRepository`; use `ifRequired` or
  `always` for session-backed authentication.
- **Opaque tokens need an introspector.** `opaqueToken(...)` only applies when you
  supply an `OpaqueTokenIntrospector`.
- **Name collision with `jetleaf_web`.** `jetleaf_web` also exports `CsrfToken`
  and `CsrfTokenRepository`. When importing both, hide the web copies:

  ```dart
  import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfToken, CsrfTokenRepository;
  import 'package:jetleaf_web_security/filter.dart';
  ```

- **Missing AOT registrar.** When no port is bound or pod lookups fail, the
  generated registrar is missing; run `jl build` (or `jl dev` + `jl run`), or
  pass `registerGeneratedArtifacts` in the entrypoint.

## Testing

```sh
dart analyze
dart test
```

The example under `example/` starts a real `IoWebServer` with three security
chains and checks them with HTTP requests. Run it with:

```sh
cd example
dart run jetleaf_tools:jl build
dart run lib/main.dart
dart test
```

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Security documentation | [jetleaf.hapnium.com/docs/security](https://jetleaf.hapnium.com/docs/security) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
