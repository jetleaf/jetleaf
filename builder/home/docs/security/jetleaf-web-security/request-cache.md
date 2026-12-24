---
title: Request cache
description: Saving an interrupted request before a login challenge and replaying it after success.
---

# Request cache

When an unauthenticated browser asks for a protected page, the security chain
cannot serve it. It sends the browser to a login page instead. The request cache
remembers the page that was interrupted, so a successful login can send the user
back to it. This page covers the cache contract, its two implementations, the
filter that exposes a saved request, and how form login consumes it.

## The interrupted-request problem

A request for `/orders?page=2` is interrupted by the authentication challenge,
not completed. The challenge writes a redirect. The browser then asks for
`/login` and posts credentials, which are different requests that carry none of
the original URL. Without storage, the success path can only send the user to a
fixed default.

The cache closes that gap: the entry point stores a snapshot before redirecting,
and the success path reads it after authentication.

```mermaid
flowchart LR
  A[GET /orders?page=2] --> B[Entry point saves snapshot]
  B --> C[Redirect to /login]
  C --> D[POST credentials]
  D -->|success| E[Read saved snapshot]
  E --> F[Redirect to /orders?page=2]
```

The diagram shows one interrupted request and its redirect after a successful
login.

The entry point is where saving happens:

```dart title="lib/security/login_entry_point_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/authorization.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class LoginEntryPointConfig {
  @Pod()
  RequestCache requestCache() => const HttpSessionRequestCache();

  @Pod()
  AuthenticationEntryPoint loginEntryPoint(RequestCache requestCache) =>
      LoginUrlAuthenticationEntryPoint('/login', requestCache: requestCache);
}
```

`LoginUrlAuthenticationEntryPoint.commence` calls
`requestCache.saveRequest(request, response)` before it redirects to the login
page. Its `requestCache` defaults to `NullRequestCache`, so an entry point built
without one stores nothing.

After a challenge, the configured cache holds a snapshot of the interrupted
request.

## RequestCache and SavedRequest

`RequestCache` is the contract between the component that starts a login flow
and the component that finishes it:

| Member | Purpose |
| --- | --- |
| `saveRequest(request, response)` | Records the current request. It must not fail when no storage is available; it does nothing instead. |
| `obtainRequest(request)` | Returns the snapshot for the current user, or `null`. |
| `removeRequest(request)` | Drops the snapshot once it has been replayed. |

`RequestCache.SAVED_REQUEST_ATTRIBUTE` is the request attribute under which
`RequestCacheAwareFilter` exposes a saved request to later filters and
handlers. Its value is `'jetleaf.security.requestCache.savedRequest'`.

`SavedRequest` is the snapshot itself. It keeps three pieces of the original
request:

| Field | Content |
| --- | --- |
| `method` | The HTTP method, such as `GET` or `POST`. |
| `requestUri` | The path plus query string. |
| `parameters` | A deep, unmodifiable copy of the parameter map. |

It deliberately does not keep the body, which may already have been consumed
and may contain secrets. `obtainParameterValues(name)` returns the values for
one parameter, and `obtainRedirectUrl()` returns `requestUri`. Two snapshots of
the same request are equal by value, because equality compares the method, URI
and parameters.

A cache holds one snapshot per user. With the session-backed cache the storage
is a single session attribute, so each save overwrites the previous one: only
the last saved request is replayed.

A component reads the exposed snapshot like this:

```dart title="lib/security/saved_request_success_handler.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
final class SavedRequestSuccessHandler implements AuthenticationSuccessHandler {
  SavedRequestSuccessHandler(this._requestCache);

  final RequestCache _requestCache;

  @override
  Future<void> onAuthenticationSuccess(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication authentication,
  ) async {
    final saved = request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE);
    if (saved is SavedRequest) {
      await _requestCache.removeRequest(request);
      final target = await response.encodeRedirectUrl(saved.obtainRedirectUrl());
      await response.sendRedirect(target);
      return;
    }
    await response.sendRedirect(await response.encodeRedirectUrl('/'));
  }
}
```

`removeRequest` clears the entry, so a later login does not replay it again.
`obtainRedirectUrl` already includes the query string; read
`obtainParameterValues` when you need the parameters separately.

After a successful login the user is redirected to the saved URI once, and the
cache entry is gone.

## HttpSessionRequestCache

`HttpSessionRequestCache` is the default implementation and the only one that
persists a snapshot across requests. It stores the `SavedRequest` under
`sessionAttributeName` (default `JETLEAF_SAVED_REQUEST`) in the request's
session.

| Behavior | Detail |
| --- | --- |
| Saving | Asks for a session with `getSession(createSession)`. With the default `createSession: true` it may create one. |
| Reading and removing | Always call `getSession(false)`; they never create a session. |
| No session | `obtainRequest` returns `null` and `removeRequest` does nothing. |
| Wrong stored type | Any value that is not a `SavedRequest` is ignored. |

The cache is session-backed, so it survives the redirect to the login page only
when the client returns the same session cookie. It is per application instance;
it is not shared between nodes.

```dart title="lib/security/request_cache_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class RequestCacheConfig {
  @Pod()
  RequestCache requestCache() => const HttpSessionRequestCache(
        sessionAttributeName: 'INTERRUPTED_REQUEST',
        createSession: false,
      );
}
```

With `createSession: false`, an interrupted request is saved only when a
session already exists, for example because the security context repository
created one. This avoids starting a session for every anonymous challenge.

The snapshot now lives in the session under `INTERRUPTED_REQUEST`.

## NullRequestCache

`NullRequestCache` stores nothing. Every operation completes without side
effects, and `obtainRequest` always returns `null`. Use it for stateless APIs
and tests.

Both the request cache configurer and the auto-configured login entry point use
`HttpSessionRequestCache` unless you say otherwise, so a stateless API should
disable caching explicitly.

```dart title="lib/security/stateless_api_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class StatelessApiConfig {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..authenticationManager(manager)
        ..sessionManagement((session) =>
            session.sessionCreationPolicy(SessionCreationPolicy.stateless))
        ..requestCache((cache) => cache.requestCache(const NullRequestCache()))
        ..csrf((csrf) => csrf.disable())
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`SessionCreationPolicy.stateless` installs a null context repository and a
no-op session strategy, so nothing else creates a session. Setting
`NullRequestCache` makes the intent explicit and keeps the cache filter inert.

:::warning
A stateless chain that keeps the default session cache can still create a
session during a challenge, because `HttpSessionRequestCache.saveRequest` asks
for one by default. Set `NullRequestCache`, or `createSession: false`, when the
API must not use sessions.
:::

The chain stores no saved requests and creates no session from the cache.

## RequestCacheAwareFilter

`RequestCacheAwareFilter` is the bridge between the cache and the rest of the
chain. It runs at `AuthenticationFilterOrders.REQUEST_CACHE_AWARE`, after the
authentication mechanisms and before anonymous authentication.

For each request it calls `obtainRequest`. If the result is a `SavedRequest`, it
sets `RequestCache.SAVED_REQUEST_ATTRIBUTE` on the request. It always calls
`chain.next(request, response)`, so it never terminates the chain.

The attribute holds a `SavedRequest`, not a replaced request. The web request
contract has no wrapper hook here, so the original method, URI and body are not
replayed; consumers read the snapshot instead. A later filter can read the
attribute:

```dart title="lib/security/saved_request_reader.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
final class SavedRequestReader extends SecurityFilter {
  @override
  int get order => AuthenticationFilterOrders.REQUEST_CACHE_AWARE + 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final saved = request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE);
    if (saved is SavedRequest) {
      request.setAttribute('app.replayTarget', saved.obtainRedirectUrl());
    }
    await chain.next(request, response);
  }
}

@Configuration()
class SavedRequestReaderConfig {
  @Pod()
  SecurityFilterChain browserChain(
    AuthenticationManager manager,
    SavedRequestReader reader,
  ) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..addFilterAfter(reader, RequestCacheAwareFilter)
        ..formLogin()
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`addFilterAfter` looks the anchor up in `SecurityFilterOrders.BY_TYPE`, so
`RequestCacheAwareFilter` is a valid anchor. The reader runs immediately after
it and sees the attribute it wrote.

Downstream handlers can read `app.replayTarget` without depending on the cache
implementation.

## Configuring

`RequestCacheConfigurer` is registered on every `HttpSecurity` by default.
`HttpSecurity.requestCache([configure])` replaces it with a fresh one, so
repeated calls do not accumulate settings.

| Setting | Default | Set through |
| --- | --- | --- |
| Filter enabled | `true` | `disable()` removes `RequestCacheAwareFilter`. |
| Cache | `HttpSessionRequestCache()` | `requestCache(cache)`. |
| Shared object | The cache, published as `RequestCache` | `init` publishes it for other configurers. |

During `init`, a `RequestCache` already present in `SharedObjects` wins over the
configurer's own value. The cache is then published back, and form login and
entry points read it from there.

```dart title="lib/security/http_security_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class HttpSecurityConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..requestCache((cache) => cache.requestCache(
              const HttpSessionRequestCache(createSession: false),
            ))
        ..formLogin()
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The configurer contributes `RequestCacheAwareFilter` with this cache, and form
login receives the same instance through `SharedObjects`.

:::caution
`disable()` removes the filter but `init` still publishes the cache to shared
objects, so form login and entry points can continue to save requests. To stop
storage, set `NullRequestCache` instead of only disabling the filter.
:::

The chain has one request-cache filter backed by the cache you chose.

## Interaction with form login

`FormLoginConfigurer` reads the shared `RequestCache` during `init`, keeping its
own `NullRequestCache` when none was published. It passes that cache to two
places:

- `SavedRequestAwareAuthenticationSuccessHandler`, the default success
  handler, together with `defaultSuccessUrl`.
- `LoginUrlAuthenticationEntryPoint`, which becomes the chain's entry point.

One login round trip then works like this:

1. The entry point saves the interrupted request and redirects to the login
   page.
2. On the next request, `RequestCacheAwareFilter` sets
   `RequestCache.SAVED_REQUEST_ATTRIBUTE`.
3. After authentication, the success handler reads the attribute, removes it
   and the cache entry, and redirects to `SavedRequest.obtainRedirectUrl()`.
4. Without a saved request, it redirects to the default target URL.

The replay is a redirect, not a re-issue of the original request. A saved
`POST` is followed by the browser as a `GET`, without its body, and the snapshot
keeps only the method, URI and parameters.

Only the last saved request is replayed. If the user visits another protected
URL before logging in, the newer snapshot overwrites the older one in the
session.

```dart title="lib/security/form_login_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class FormLoginConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..requestCache((cache) => cache.requestCache(
              const HttpSessionRequestCache(),
            ))
        ..formLogin((form) {
          form.defaultSuccessUrl('/dashboard');
          form.permitAll();
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

A challenge saves the request, and after login the browser returns to it. When
there is nothing saved, the user goes to `/dashboard`.

For the login flow that consumes this cache, see [Form login](./form-login.md).
For where the filter sits in the chain, see [Filter chain](./filter-chain.md)
and [Filter ordering](./filter-ordering.md). For how a session carries the
snapshot between requests, see
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md).
