---
title: The HttpSecurity DSL
description: The builder, configurers, shared objects, object post-processing and every DSL method with its defaults.
---

# The HttpSecurity DSL

`HttpSecurity` is the fluent entry point for assembling a
`SecurityFilterChain` in code. It collects settings from callbacks, orders the
configurers that translate them into filters, and builds a chain you publish as
a Pod. This page is for developers who configure a chain directly, write a
configurer, or need to know what a chain does when a method is never called.

## The builder model

`HttpSecurity` implements `SecurityBuilder<SecurityFilterChain>`. It holds three
things:

- A `SecurityFilterChainBuilder` for settings the DSL writes directly, such as
  the request matcher, role hierarchy, custom filters and chain order.
- A `SharedObjects` bag of collaborators that every configurer can read.
- A list of `SecurityConfigurer<SecurityFilterChainBuilder>` instances.

Every DSL method returns the same `HttpSecurity` instance, so you assemble a
chain with a cascade (`..`) and finish with `build()`. The instance is mutable
while you assemble it. `build()` returns a `SecurityFilterChain` that is a
snapshot: its fields are final and its `filters` list is sorted by filter order
and made unmodifiable.

You normally expose the chain as a `@Pod()` method on a `@Configuration` class
and mark that class with `@EnableWebSecurity()`.

```dart title="lib/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
@EnableWebSecurity()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..csrf((csrf) => csrf.disable())
        ..sessionManagement((session) {
          session.sessionCreationPolicy(SessionCreationPolicy.stateless);
        })
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/api/public/**']).permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

`@EnableWebSecurity()` is a marker; the infrastructure and the overridable
defaults come from `WebSecurityAutoConfiguration`. If you register your own
`SecurityFilterChain` Pod, the auto-configured default chain steps aside.

## Configurers

### SecurityConfigurer

A `SecurityConfigurer<O>` is one unit of configuration. `O` is the object it
configures, usually `SecurityFilterChainBuilder`. It has three members:

| Member | Purpose | Default |
| --- | --- | --- |
| `obtainOrder()` | Position in the configuration sequence; lower runs first. | `0` |
| `init(SharedObjects)` | Read collaborators before anything is configured. | Does nothing. |
| `configure(O)` | Apply this configurer's settings to the object. | Required. |

A custom configurer that does not override `obtainOrder()` has order `0`, so it
runs before every built-in configurer.

`HttpSecurity` registers sixteen built-in configurers in its constructor. A
custom configurer uses the same contract, so it can be registered beside them
or in place of one.

```dart title="lib/security/internal_only_configurer.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Component()
class InternalOnlyConfigurer
    extends SecurityConfigurer<SecurityFilterChainBuilder> {
  const InternalOnlyConfigurer();

  @override
  int obtainOrder() => SecurityConfigurerOrders.AUTHORIZE_REQUESTS - 1;

  @override
  void configure(SecurityFilterChainBuilder builder) {
    builder.addAuthorizationRule(AuthorizationRule(
      matcher: PathPatternMatcher('/internal/**'),
      manager: const DenyAllAuthorizationManager(),
    ));
  }
}
```

The configurer runs before the DSL's authorization configurer, so its deny-all
rule is registered first and wins for `/internal/**` under first-match
semantics. `InternalOnlyConfigurer` is application code; `SecurityConfigurer`,
`SecurityFilterChainBuilder`, `AuthorizationRule` and the managers are Jetleaf
API.

### init and configure

The two phases are separate on purpose. `build()` runs `init` for every
configurer before `configure` runs for any of them, so a configurer can
publish a collaborator in `init` and a later configurer can read it in its own
`init`. The phase contract:

- `init` receives the shared object bag. The default does nothing.
- `configure` receives the object under construction. It may run more than once
  when the same `HttpSecurity` is built again, so it must be idempotent.
- A configurer must not depend on another configurer's `configure` side effects
  during `init`; collaborators are exchanged through `SharedObjects`.

### SecurityConfigurerOrders

`SecurityConfigurerOrders` is the canonical order table for the built-in
configurers. The gaps leave room for your own values.

| Constant | Value | Configurer that uses it |
| --- | --- | --- |
| `CORS` | 100 | `CorsConfigurer` |
| `HEADERS` | 200 | `HeadersConfigurer` |
| `RATE_LIMIT` | 300 | `RateLimitConfigurer` |
| `CSRF` | 400 | `CsrfConfigurer` |
| `REQUEST_CACHE` | 450 | `RequestCacheConfigurer` |
| `REMEMBER_ME` | 470 | `RememberMeConfigurer` |
| `SESSION_MANAGEMENT` | 500 | `SessionManagementConfigurer` |
| `ANONYMOUS` | 510 | `AnonymousConfigurer` |
| `OAUTH2_RESOURCE_SERVER` | 590 | `OAuth2ResourceServerConfigurer` |
| `AUTHENTICATION_MANAGER` | 600 | `AuthenticationManagerConfigurer` |
| `FORM_LOGIN` | 620 | `FormLoginConfigurer` |
| `HTTP_BASIC` | 630 | `HttpBasicConfigurer` |
| `LOGOUT` | 640 | `LogoutConfigurer` |
| `OAUTH2_LOGIN` | 650 | `OAuth2LoginConfigurer` |
| `EXCEPTION_HANDLING` | 700 | `ExceptionHandlingConfigurer` |
| `AUTHORIZE_REQUESTS` | 800 | `AuthorizeHttpRequestsConfigurer` |

The order matters across features. `OAUTH2_RESOURCE_SERVER` runs before
`AUTHENTICATION_MANAGER`, so an explicitly supplied manager replaces the one the
resource-server configurer would install. `ANONYMOUS` runs after
`SESSION_MANAGEMENT`, so the context policy is fixed before the synthetic
principal is installed. `OAUTH2_LOGIN` runs after the other login configurers,
so the entry point it installs wins when the application asked for an OAuth2
login.

## SharedObjects

`SharedObjects` is a type-keyed bag. Values are looked up by the contract you
need, not by implementation, and a lookup also finds a value stored under a
subtype of the requested type.

| Member | Behavior |
| --- | --- |
| `put<T>(object)` | Stores `object` under its static type `T`; replaces an existing value for the same `T`. |
| `get<T>()` | Returns the exact-type match first, then the first stored value assignable to `T`, or `null`. |
| `require<T>()` | Like `get`, but throws `IllegalStateException` when nothing matches. |
| `contains<T>()` | Whether any stored value is assignable to `T`. |
| `obtainEntries()` | Unmodifiable snapshot of the stored values keyed by type. |

On the DSL, `setSharedObject<T>(object)` publishes a value, `getSharedObject<T>()`
reads one back, and `obtainSharedObjects()` exposes the bag. The same bag is
passed to every configurer's `init` and to the final builder.

```dart title="lib/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..setSharedObject<AuthenticationEntryPoint>(
          const BearerAuthenticationEntryPoint(realm: 'App'),
        )
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Shared objects can outrank DSL values. When the chain resolves its entry point,
a shared `AuthenticationEntryPoint` wins over a shared
`AuthenticationEntryPointResolver`, which wins over the value set through
`exceptionHandling`, which wins over the `BearerAuthenticationEntryPoint`
default. The bag is mutable while you configure the chain; do not mutate it once
the first build has started.

## ObjectPostProcessor

Every security object the chain builder constructs passes through an
`ObjectPostProcessor` immediately after construction. The processor can return
the same instance, a decorator, or a different implementation of the same
contract. This is how an application customizes a filter or manager without
forking the builder.

The contract:

- `postProcess` is called exactly once per constructed object, per build.
- The returned value replaces the original everywhere downstream.
- The result must satisfy the requested contract. The builder throws
  `IllegalArgumentException` when it does not.
- Objects the application supplies itself, such as custom filters and shared
  Pods, are not post-processed again.

The default is `ObjectPostProcessorImpl<Object>`, which returns every object
unchanged. Pass a processor to the `HttpSecurity` constructor or install one
with `updateObjectPostProcessor`.

```dart title="lib/security/recording_post_processor.dart"
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

final class RecordingPostProcessor implements ObjectPostProcessor<Object> {
  RecordingPostProcessor(this.types);

  final List<Type> types;

  @override
  Object postProcess(Object object) {
    types.add(object.runtimeType);
    return object;
  }
}
```

```dart title="lib/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import './security/recording_post_processor.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain appChain() {
    final constructed = <Type>[];
    final chain = (HttpSecurity(
      objectPostProcessor: RecordingPostProcessor(constructed),
    )..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
        .build();
    // `constructed` holds the runtime types of every post-processed object,
    // including each filter and the SecurityFilterChain itself.
    return chain;
  }
}
```

## The DSL methods

Two families of methods exist, and they behave differently when called twice:

| Family | Effect |
| --- | --- |
| `csrf`, `cors`, `formLogin`, `httpBasic`, `logout`, `rememberMe`, `requestCache`, `anonymous`, `oauth2ResourceServer`, `oauth2Login` | Registers a fresh configurer. Settings from an earlier call in the same family are dropped. |
| `headers`, `rateLimit`, `sessionManagement`, `authenticationManager`, `authorizeHttpRequests`, `exceptionHandling` | Mutates the already-registered configurer. Repeated calls accumulate or keep the last value. |

Every callback has the type `Configurer<T>`, which is
`void Function(T configurer)`. The callback returns nothing, so a callback that
sets more than one value needs a block body.

:::caution
An arrow callback holds one expression, and its value is discarded because
`Configurer<T>` returns `void`:

```dart
HttpSecurity()..formLogin((form) => form.loginPage('/signin'))
```

Use a block as soon as you need a second call:

```dart
HttpSecurity()
  ..formLogin((form) {
    form.loginPage('/signin');
    form.loginProcessingUrl('/signin');
  })
```
:::

### matcher, order

- `securityMatcher(RequestMatcher matcher)` scopes the chain to the requests the
  matcher accepts. Without it the chain matches every request.
- `order(int order)` sets the chain's selection order when several chains are
  registered. Lower values are considered first. The default is `0`.

```dart title="lib/security/api_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiChainConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..order(10)
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`FilterChainProxy` selects among chains; see
[The security filter chain](./filter-chain.md) for how a matcher and an order
decide which chain handles a request.

### csrf, cors, headers, rateLimit

- `csrf(Configurer<CsrfConfigurer> configure)` is required and replaces the CSRF
  configurer. The fresh configurer inherits the CSRF exemptions registered by
  `formLogin` and `logout`, so replacing it does not reopen their endpoints.
- `cors([Configurer<CorsConfigurer>? configure])` enables CORS. With no callback
  it uses the default `CorsConfiguration`; with one it hands you a configurer
  that is already enabled.
- `headers(SecurityHeadersConfig? config, {List<HeaderWriter>? writers})`
  mutates the registered headers configurer. Passing `null` removes the headers
  filter; passing `writers` replaces the writers derived from `config`.
- `rateLimit(RateLimitConfig config)` enables token-bucket rate limiting. It is
  disabled until you call it.

```dart title="lib/security/api_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiChainConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..csrf((csrf) => csrf.disable())
        ..cors((cors) => cors.configuration(const CorsConfiguration(
              allowedOrigins: ['https://app.example.com'],
              allowCredentials: true,
            )))
        ..headers(const SecurityHeadersConfig(
          contentSecurityPolicy: "default-src 'none'",
        ))
        ..rateLimit(const RateLimitConfig(
          capacity: 120,
          refillTokens: 120,
          refillPeriod: Duration(minutes: 1),
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The policy defaults are:

| Policy | Default |
| --- | --- |
| `CsrfConfiguration` | Enabled; `XSRF-TOKEN` cookie, `X-XSRF-TOKEN` header, `_csrf` parameter, `SameSite=Lax`, `HttpOnly=false`, path `/`, session cookie, `Secure` only on HTTPS. |
| `CorsConfiguration` | `allowedOrigins: ['*']`, methods `GET POST PUT PATCH DELETE OPTIONS`, headers `Authorization Content-Type X-XSRF-TOKEN`, `maxAgeSeconds: 3600`, no credentials. |
| `SecurityHeadersConfig` | HSTS `max-age=31536000; includeSubDomains`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, no-store cache headers. |
| `RateLimitConfig` | Capacity `60`, `60` tokens per minute, `maxBuckets: 10000`. |

`CorsConfiguration.validate()` rejects `allowedOrigins: ['*']` together with
`allowCredentials: true`, because a browser rejects a wildcard origin on a
credentialed request. `CorsFilter` calls it at construction, so the mistake fails
at startup. See [Abuse prevention](../concepts/abuse-prevention.md) for the rate
limiter and [Browser security](../concepts/browser-security.md) for the header
and cookie policies.

### sessionManagement

`sessionManagement(Configurer<SessionManagementConfigurer> configure)` mutates
the registered session configurer. The callback receives the configurer itself,
so `maximumSessions(int)` is collected there and applied to the chain builder by
`HttpSecurity` when the callback returns.

`SessionCreationPolicy` decides the context repository and the session strategy:

| Policy | Effect |
| --- | --- |
| `always` | Session-backed repository plus an eager `SessionCreationFilter`. |
| `ifRequired` | Session-backed repository, session created only when needed. The default. |
| `never` | Session-backed repository that never creates a session. |
| `stateless` | Null context repository and a no-op session strategy. |

```dart title="lib/security/session_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class SessionChainConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..sessionManagement((session) {
          session.sessionCreationPolicy(SessionCreationPolicy.ifRequired);
          session.maximumSessions(1);
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`maximumSessions` counts concurrent sessions per principal; a value of zero or
less means unlimited. The oldest session beyond the cap is expired and
terminated on its next request. Session state itself is covered in
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md).

### authenticationManager

`authenticationManager` takes an `AuthenticationManager` and an optional
list of `AuthenticationConverter`s, and mutates the registered configurer. The
manager verifies credentials; the converters extract them from the request.

If you never call it, the chain uses an `AuthenticationManager` published as a
shared object, if one exists. Without either, no authentication filter is
installed. The default converters are the bearer-token converter and, unless
the Basic configurer owns the `Authorization: Basic` header, the Basic
converter.

```dart title="lib/security/api_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiChainConfig {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..authenticationManager(manager)
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

### authorizeHttpRequests

`authorizeHttpRequests` mutates the registered
`AuthorizeHttpRequestsConfigurer`. Rules from several callbacks accumulate in
call order.

Each matcher call returns an `AuthorizedUrl`; a terminal such as `permitAll()`,
`authenticated()`, `hasRole(...)` or `denyAll()` appends one rule per matcher and
returns the configurer again. The first matching rule wins, and a request that
matches nothing is denied. The full matcher and terminal reference is in
[URL authorization rules](./authorization-rules.md).

```dart title="lib/security/authorization_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class AuthorizationConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/api/public/**']).permitAll();
          auth.requestMatcher('/api/admin/**', method: 'GET').hasRole('ADMIN');
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

### formLogin, httpBasic, logout, rememberMe, requestCache, anonymous

Each of these replaces its configurer with a fresh one. `formLogin`, `httpBasic`,
`logout`, `requestCache` and `anonymous` take an optional callback; `rememberMe`
requires one and enables remember-me before the callback runs.

The defaults are active, not empty:

| Method | Default configuration |
| --- | --- |
| `formLogin` | Enabled; login page and processing URL `/login`, success `/`, failure `/login?error`, generated login page, `permitAll` off. |
| `httpBasic` | Enabled; realm `Jetleaf`. |
| `logout` | Enabled; `POST /logout`, success `/login?logout`, session invalidated, security context cleared, CSRF cookie expired. |
| `rememberMe` | Disabled until called; then 14-day token, parameter and cookie `remember-me`. |
| `requestCache` | Enabled; `HttpSessionRequestCache`, published to shared objects. |
| `anonymous` | Enabled; principal `anonymousUser`, key `jetleafAnonymousAuthenticationToken`. |

```dart title="lib/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..formLogin((form) {
          form.loginPage('/signin');
          form.loginProcessingUrl('/signin');
          form.defaultSuccessUrl('/dashboard');
        })
        ..httpBasic((basic) => basic.realm('Admin'))
        ..logout((logout) {
          logout.logoutUrl('/signout');
          logout.logoutSuccessUrl('/signin?logout');
          logout.deleteCookies(['APP_SESSION']);
        })
        ..requestCache((cache) => cache.requestCache(const NullRequestCache()))
        ..anonymous((anonymous) => anonymous.disable())
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/signin').permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

With anonymous authentication disabled and `anyRequest().authenticated()`, a
request without a real principal has nothing for the authorization filter to
accept, so it is rejected. Leave anonymous enabled when downstream code expects a
non-null principal.

`rememberMe` needs either a key and a `UserDetailsService`, or a custom
`RememberMeServices`; otherwise the build throws `IllegalStateException` instead
of installing a filter that can never authenticate. Its services are published
to shared objects so form login can issue the cookie.

### oauth2ResourceServer

`oauth2ResourceServer(Configurer<OAuth2ResourceServerConfigurer> configure)`
replaces the configurer with a fresh one, so repeated calls do not accumulate.
The configurer accepts a JWT verification family (`jwtTokenProvider`,
`resourceServer`, `jwtDecoder`, `jwkSetUri`), an opaque-token introspector
(`opaqueToken`), or both. It installs one `ProviderManager` with the matching
providers and converters. With no verification family configured it contributes
nothing.

```dart title="lib/security/resource_server_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ResourceServerConfig {
  @Pod()
  SecurityFilterChain resourceChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..oauth2ResourceServer((rs) {
          rs.jwkSetUri(
            Uri.parse('https://issuer.example.com/jwks'),
            issuer: 'https://issuer.example.com',
          );
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The configurer exposes `scopeAuthorityPrefix`, which defaults to `SCOPE_`. See
[OAuth2 resource server](../jetleaf-security/oauth2-resource-server.md) for
token validation itself.

### oauth2Login

`oauth2Login([Configurer<OAuth2LoginConfigurer>? configure])` replaces the
configurer with a fresh, enabled one, so repeated calls do not accumulate. The
`OAuth2LoginConfigurer` installs `OAuth2AuthorizationRequestRedirectFilter` and
`OAuth2LoginAuthenticationFilter`, permits their endpoints, and exempts the
callback from CSRF. It uses `SecurityConfigurerOrders.OAUTH2_LOGIN` (`650`); the
filters run at `OAuth2FilterOrders.AUTHORIZATION_REQUEST`
(`AUTHENTICATION - 5`) and `OAuth2FilterOrders.LOGIN` (`AUTHENTICATION - 3`).

An `OAuth2ClientRegistrationRepository` is required, either through the
callback or as a shared object. Without one, `build()` throws
`IllegalStateException`.

| Setting | Default |
| --- | --- |
| Authorization request endpoint | `/oauth2/authorization/{registrationId}` |
| Callback endpoint | `/login/oauth2/code/{registrationId}` |
| Pending authorization requests | `HttpSessionOAuth2AuthorizationRequestRepository` |
| State records (PKCE verifier, nonce) | `HttpSessionOAuth2AuthorizationStateStore` over the request |
| Authorized clients | `HttpSessionOAuth2AuthorizedClientRepository` over the request |
| Token response client | `DefaultOAuth2AccessTokenResponseClient` |
| ID-token policy | `DefaultOAuth2IdTokenValidator.forRegistration` |
| Authorities mapper | `SimpleOAuth2UserAuthoritiesMapper` |
| Success handler | `SavedRequestAwareAuthenticationSuccessHandler` |
| Failure handler | `SimpleUrlAuthenticationFailureHandler('/login?error')` |
| Session strategy | Derived from the chain's `SessionCreationPolicy` |
| PKCE | On |

```dart title="lib/security/oauth2_login_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class OAuth2LoginConfig {
  @Pod()
  SecurityFilterChain appChain(
    OAuth2ClientRegistrationRepository registrations,
  ) =>
      (HttpSecurity()
            ..oauth2Login((oauth2) {
              oauth2.clientRegistrationRepository(registrations);
              oauth2.defaultRegistrationId('google');
            })
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

The configurer's setters are `clientRegistrationRepository`,
`authorizedClientRepository`, `authorizationRequestRepository`,
`authorizationStateStore`, `accessTokenResponseClient`, `idTokenValidator`,
`userAuthoritiesMapper`, `successHandler`, `failureHandler`,
`sessionAuthenticationStrategy`, `authorizationRequestBaseUri`,
`redirectionEndpointBaseUri`, `scopes`, `pkce`, `loginPage` and
`defaultRegistrationId`. See [Social login with OAuth2 and OIDC](../integration/social-login.md)
for the full flow.

### roleHierarchy

`roleHierarchy(RoleHierarchy hierarchy)` writes the hierarchy on the chain
builder. When rules are built, authority and expression managers receive it
directly and other managers are wrapped so the authentication they see carries
the implied authorities. Anonymous and remember-me tokens are passed through
unwrapped so the trust resolver still recognizes them.

```dart title="lib/security/authorization_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class AuthorizationConfig {
  @Pod()
  SecurityFilterChain appChain(RoleHierarchy hierarchy) => (HttpSecurity()
        ..roleHierarchy(hierarchy)
        ..authorizeHttpRequests((auth) => auth.anyRequest().hasRole('ADMIN')))
      .build();
}
```

### exceptionHandling

`exceptionHandling(Configurer<ExceptionHandlingConfigurer> configure)` mutates
the registered configurer. The callback can set an `AuthenticationEntryPoint`
(401 responses) and an `AccessDeniedHandler` (403 responses). Non-null values
from repeated calls accumulate; each call only replaces what it sets.

```dart title="lib/security/exception_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ExceptionChainConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..exceptionHandling((exceptions) {
          exceptions.authenticationEntryPoint(
            const LoginUrlAuthenticationEntryPoint('/login'),
          );
          exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Resolution order at build time: a shared entry point, then a shared resolver,
then the DSL entry point, then `BearerAuthenticationEntryPoint`. For the denial
handler: a shared handler, then the DSL handler, then `JsonAccessDeniedHandler`.
The security context involved is described in
[Security context](../jetleaf-security/security-context.md).

### addFilter*

Three methods splice a custom `SecurityFilter` into the chain:

- `addFilter(SecurityFilter filter)` lets the filter's own `order` place it.
- `addFilterBefore(SecurityFilter filter, Type anchor)` places it immediately
  before a built-in filter type.
- `addFilterAfter(SecurityFilter filter, Type anchor)` places it immediately
  after one.

The anchor must be a built-in type from `SecurityFilterOrders.BY_TYPE`, such as
`AuthorizationFilter`, `CsrfFilter` or `AuthenticationFilter`. An unknown type
throws `IllegalArgumentException`. Custom filters are appended as supplied and
are not post-processed. Their order is covered in
[Filter ordering](./filter-ordering.md).

```dart title="lib/security/request_id_filter.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

final class RequestIdFilter extends SecurityFilter {
  const RequestIdFilter();

  @override
  int get order => SecurityFilterOrders.AUTHORIZATION - 10;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) {
    final id = request.getHeaders().getFirst('X-Request-Id') ?? 'none';
    response.getHeaders().set('X-Request-Id', id);
    return chain.next(request, response);
  }
}
```

```dart title="lib/security/api_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import './request_id_filter.dart';

@Configuration()
class ApiChainConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..addFilterBefore(const RequestIdFilter(), AuthorizationFilter)
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

## Adding and replacing configurers

The configurer list is part of the public surface:

- `addConfigurer(configurer)` appends one. It runs according to its own order.
- `replaceConfigurer(configurer)` removes every registered configurer with the
  same runtime type and adds the replacement.
- `removeConfigurer<T>()` removes every configurer of type `T`. Use it before
  `addConfigurer` when the replacement is a different runtime type.
- `obtainConfigurers()` returns an unmodifiable view of the current list.

Calls act immediately on the list. Registering the same family twice leaves two
configurers of that type, and both run at build, so do not mix a replacement
with a later DSL call for the same family unless you intend that.

```dart title="lib/security/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import './internal_only_configurer.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain appChain(InternalOnlyConfigurer internalOnly) =>
      (HttpSecurity()
            ..addConfigurer(internalOnly)
            ..removeConfigurer<RateLimitConfigurer>()
            ..replaceConfigurer(CsrfConfigurer()..disable())
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

The chain above registers the custom rule configurer, drops rate limiting, and
swaps the built-in CSRF configurer for a disabled one. Replacing by runtime type
means a subclass does not replace its parent.

## build()

`build()` is the only step that produces a chain. It runs five steps:

1. Sort the configurers by `obtainOrder()`.
2. Run `init(sharedObjects)` on every configurer.
3. Copy the chain builder. Direct settings such as the request matcher, role
   hierarchy, chain order, session registry, maximum sessions and custom filters
   are copied; feature configuration is not, because the configurers reapply it.
4. Run `configure(builder)` on every configurer against the copy.
5. Call `builder.build(sharedObjects:, objectPostProcessor:)` and return the
   resulting `SecurityFilterChain`.

Because each build starts from a copy, calling `build()` twice yields
equivalent chains instead of duplicated filters or rules.

```dart title="lib/security/build_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain appChain() {
    final http = HttpSecurity()
      ..authorizeHttpRequests((auth) {
        auth.anyRequest().permitAll();
      });

    // Both builds carry the same filters and rules; the second is returned.
    http.build();
    return http.build();
  }
}
```

Failures surface from `build()` or from the call that sets them:

| Error | Cause |
| --- | --- |
| `IllegalStateException` | A DSL method targets a configurer type you removed, or remember-me has no key and `UserDetailsService`. |
| `IllegalArgumentException` | An `addFilterBefore` or `addFilterAfter` anchor is not a built-in filter type. |
| `IllegalArgumentException` | The object post-processor returned a value that does not satisfy the requested contract. |

## Defaults when unconfigured

Every built-in configurer is registered when you construct `HttpSecurity`, and
most of them are active with defaults. A missing DSL call usually means "keep
the default", not "turn the feature off".

| Area | Default without any DSL call |
| --- | --- |
| CSRF | Enabled, with the cookie/header/parameter names above. |
| CORS | Disabled; no `CorsFilter` until `cors` is called. |
| Response headers | Enabled with `SecurityHeadersConfig` defaults. |
| Rate limiting | Disabled; no `RateLimitingFilter` until `rateLimit` is called. |
| Session policy | `ifRequired`. |
| Request cache | Enabled with `HttpSessionRequestCache`, published to shared objects. |
| Remember-me | Disabled. |
| Anonymous | Enabled. |
| Authentication manager | None; no authentication filter unless a shared manager exists. |
| OAuth2 resource server | Contributes nothing. |
| OAuth2 login | Disabled until `oauth2Login` is called. |
| Form login | Enabled with the `/login` page and processing URL. |
| HTTP Basic | Enabled with realm `Jetleaf`. |
| Logout | Enabled at `POST /logout`. |
| Exception handling | Bearer entry point and JSON denial handler, unless overridden. |
| Authorization | No rules. The builder appends a deny-all terminal, so every request is rejected. |

```dart title="lib/security/default_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain defaultChain() => HttpSecurity().build();
}
```

:::warning
The chain above is not permissive. It registers CSRF, headers, request cache,
anonymous authentication, form login, HTTP Basic, logout, session management,
exception translation and authorization; the parts that need an authentication
manager stay inert without one. Because no authorization rule exists, the
authorization filter denies every request. Always add at least one
`authorizeHttpRequests` rule, even if it is `anyRequest().permitAll()`. The
auto-configured chain does this: it permits every request when no
`AuthenticationManager` is available and requires authentication when one is.
:::

For the filters this DSL produces and the order they run in, continue with
[The security filter chain](./filter-chain.md) and
[Filter ordering](./filter-ordering.md). For the identity and decision
contracts the chain delegates to, see [Authentication](../authentication.md)
and [Authorization](../authorization.md).
