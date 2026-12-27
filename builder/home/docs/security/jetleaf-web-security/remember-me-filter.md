---
title: Remember-me in the filter chain
description: The remember-me filter and configurer that restore an identity from a cookie, and how rules should treat it.
---

# Remember-me in the filter chain

Remember-me lets a browser come back to your application without signing in
again, by presenting a cookie that was issued at an earlier login. This page
explains the filter that restores that identity, the configurer that builds it,
the cookie it uses, and how authorization rules should treat a remembered
principal.

## RememberMeAuthenticationFilter

`RememberMeAuthenticationFilter` is a `SecurityFilter` that restores an
identity from a remember-me cookie when the request has none. It runs at
`AuthenticationFilterOrders.REMEMBER_ME`, which is
`SecurityFilterOrders.REMEMBER_ME` (`-46`): after the interactive
authentication filters and before anonymous authentication (`-40`). A real
login therefore always wins over a remembered one.

The filter's constructor takes:

| Argument | Required | Default | Meaning |
| --- | --- | --- | --- |
| `rememberMeServices` | yes | none | The mechanism that reads, rotates and clears the cookie. |
| `sessionAuthenticationStrategy` | no | `NullAuthenticatedSessionStrategy()` | Session policy applied after a successful auto-login. |

For each request, `doFilter` does the following:

1. It reads the current authentication from the security context.
2. If that authentication is missing or not authenticated, it calls
   `rememberMeServices.autoLogin(request, response)`.
3. When a remembered authentication is returned, it stores it in the context
   and runs the session strategy.
4. If `autoLogin` throws an `AuthenticationException`, it calls
   `rememberMeServices.loginFail(...)` and clears the context.
5. It always calls `chain.next(request, response)`.

The filter never replaces an authentication that is already authenticated. A
malformed, expired or tampered cookie does not stop the request: the built-in
services clear the cookie and return `null`, so the chain continues as an
anonymous request.

`RememberMeServices` is a web-layer contract: it is defined in
`jetleaf_web_security` because it reads and writes HTTP cookies. The token it
produces, `RememberMeAuthenticationToken`, the `RememberMeAuthentication`
marker and `PersistentTokenRepository` stay in `jetleaf_security`.

You can add the filter to a chain directly when you want to control its
services yourself:

```dart title="lib/security/remember_me_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class RememberMeChainConfig {
  @Pod()
  RememberMeServices rememberMeServices(UserDetailsService users) =>
      TokenBasedRememberMeServices('a-long-random-key', users);

  @Pod()
  SecurityFilterChain appChain(RememberMeServices services) =>
      (HttpSecurity()
        ..addFilter(RememberMeAuthenticationFilter(
          rememberMeServices: services,
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The filter order table is in [Filter ordering](./filter-ordering.md), and the
chain model it runs inside is in [The security filter chain](./filter-chain.md).

## Configurer options

`RememberMeConfigurer` is a `SecurityConfigurer<SecurityFilterChainBuilder>`.
Every `HttpSecurity` registers one in its constructor, disabled. Calling
`rememberMe(callback)` replaces it with a fresh, enabled one and then runs your
callback, so settings from an earlier call do not accumulate.

The callback receives the configurer, and these are its options:

| Method | Default | Effect |
| --- | --- | --- |
| `key(String)` | none | Signing secret. Required unless you supply custom services. |
| `tokenValidity(Duration)` | 14 days | Cookie lifetime. |
| `parameter(String)` | `'remember-me'` | Request parameter that asks to be remembered. |
| `cookieName(String)` | `'remember-me'` | Name of the remember-me cookie. |
| `userDetailsService(UserDetailsService)` | shared object | Store used to reload the remembered user. |
| `tokenRepository(PersistentTokenRepository)` | shared object | Switches to persistent server-side tokens. |
| `rememberMeServices(RememberMeServices)` | shared object | Replaces the built-in services entirely. |
| `enable()` / `disable()` | disabled | Turns the configurer on or off. |

### Key, validity, parameter and cookie name

`key` must be a long, random and stable secret. `tokenValidity` decides how
long a cookie stays valid. `parameter` is the field a login form reads, and
`cookieName` is the cookie written to the browser.

```dart title="lib/security/remember_me_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class RememberMeConfig {
  @Pod()
  SecurityFilterChain browserChain(
    AuthenticationManager manager,
    UserDetailsService users,
  ) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin()
        ..rememberMe((remember) {
          remember.key('a-long-random-key');
          remember.userDetailsService(users);
          remember.tokenValidity(const Duration(days: 30));
          remember.parameter('remember-me');
          remember.cookieName('APP_REMEMBER');
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The form-login checkbox uses `formLogin.rememberMeParameter`, which also
defaults to `'remember-me'`. Keep it equal to `rememberMe.parameter` when you
rename one, or the checkbox and the cookie will disagree. See
[Form login](./form-login.md).

### User details service

The configurer reloads a remembered user through a `UserDetailsService`. If you
do not call `userDetailsService(...)`, it looks for a `UserDetailsService` in
the chain's shared objects, so a pod of that type is enough. Without one, and
without custom services, `build()` throws `IllegalStateException`.

### Token repository

Supplying a `PersistentTokenRepository` switches the built-in services from
signed cookies to server-side series/token records:

- With a repository, `PersistentTokenBasedRememberMeServices` is used, and the
  token is rotated on every auto-login.
- Without one, `TokenBasedRememberMeServices` signs the cookie with the user's
  password hash and the key, so changing a password invalidates outstanding
  cookies.

`InMemoryTokenRepositoryImpl` is the bundled repository. It loses its records
on restart, so every user is signed out. Implement `PersistentTokenRepository`
over your own store for durable tokens.

```dart title="lib/security/persistent_remember_me.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class PersistentRememberMeConfig {
  @Pod()
  PersistentTokenRepository tokenRepository() => InMemoryTokenRepositoryImpl();

  @Pod()
  SecurityFilterChain browserChain(
    AuthenticationManager manager,
    UserDetailsService users,
    PersistentTokenRepository tokens,
  ) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin()
        ..rememberMe((remember) {
          remember.key('a-long-random-key');
          remember.userDetailsService(users);
          remember.tokenRepository(tokens);
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

### Services

`rememberMeServices(services)` replaces the built-in construction. The
configurer also reads a `RememberMeServices` from shared objects when you do not
set one explicitly. Whatever services are resolved are published back to shared
objects, so form login can issue the cookie on success and logout can clear it.

The two built-in implementations share `AbstractRememberMeServices`, which owns
cookie encoding, expiry and cancellation. Subclass it when you want a different
token meaning but the same cookie behavior.

### Enable and disable

Remember-me is off until enabled. The configurer registered by the constructor
adds no filter while disabled. `HttpSecurity.rememberMe(...)` enables it before
your callback runs, so call `remember.disable()` inside the callback to turn it
back off:

```dart title="lib/security/toggle_remember_me.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ToggleRememberMeConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..rememberMe((remember) {
          remember.key('a-long-random-key');
          remember.disable();
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();
}
```

The DSL method reference is in [The HttpSecurity DSL](./http-security-dsl.md).

## Trust semantics in rules

A remembered identity is authenticated, but it is not equivalent to a fresh
login. `RememberMeAuthenticationToken` implements the `RememberMeAuthentication`
marker, and `AuthenticationTrustResolverImpl` classifies it as remember-me:

| Question | Remembered principal |
| --- | --- |
| `isAuthenticated()` | `true` |
| `isAnonymous(...)` | `false` |
| `isRememberMe(...)` | `true` |
| `isFullyAuthenticated(...)` | `false` |

The URL rule terminal `authenticated()` installs
`AuthenticatedAuthorizationManager.authenticated()`, whose `allowRememberMe`
flag is `true`. It therefore accepts a remembered principal. There is no
`fullyAuthenticated()` terminal on the DSL; to require a direct sign-in, use
`access('isFullyAuthenticated()')`, or build
`AuthenticatedAuthorizationManager.fullyAuthenticated()` yourself. The
`rememberMe()` factory is the opposite: it accepts only remembered principals.

```dart title="lib/security/remember_me_rules.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class RememberMeRulesConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..authorizeHttpRequests((auth) {
          // A remembered identity is enough for ordinary pages.
          auth.requestMatcher('/account/**').authenticated();
          // Changing a password needs a fresh, interactive login.
          auth.requestMatcher('/account/password/**')
              .access('isFullyAuthenticated()');
          // This page is only for identities restored from a cookie.
          auth.requestMatcher('/device/**').access('isRememberMe()');
          auth.anyRequest().denyAll();
        }))
      .build();
}
```

:::caution
`authenticated()` accepts remember-me principals. If a rule guards a sensitive
action, require `isFullyAuthenticated()` instead of assuming `authenticated()`
means a recent password entry.
:::

The authorization filter also treats a remembered caller as authenticated, so a
denied remembered request becomes a `403` (`AccessDeniedException`) rather than
a `401` challenge. The terminals are described in
[URL authorization rules](./authorization-rules.md), and the expression
functions in
[The security expression language](../jetleaf-security/expression-language.md).

## Cookie attributes

`AbstractRememberMeServices` writes the cookie with these attributes:

| Attribute | Value |
| --- | --- |
| Name | `cookieName`, default `remember-me` |
| Value | Base64url token parts without padding, joined with `:` |
| `Max-Age` | `tokenValidity`, default 14 days |
| `Path` | `cookiePath`, default `/` |
| `Domain` | `cookieDomain`, omitted by default |
| `Secure` | Set when the request is HTTPS or `secureCookie` is `true` |
| `HttpOnly` | `httpOnly`, default `true` |
| `SameSite` | `sameSite`, default `Lax` |

Cancelling the cookie writes the same name and attributes with an empty value
and `Max-Age=0`. The persistent services rotate the token before writing the
new cookie, so a copied cookie stops working after its first use.

Configure the cookie policy when you construct the services yourself:

```dart title="lib/security/remember_me_cookie.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class RememberMeCookieConfig {
  @Pod()
  RememberMeServices rememberMeServices(UserDetailsService users) =>
      TokenBasedRememberMeServices(
        'a-long-random-key',
        users,
        cookieName: 'APP_REMEMBER',
        parameter: 'remember-me',
        tokenValidity: const Duration(days: 30),
        cookiePath: '/',
        secureCookie: true,
        httpOnly: true,
        sameSite: 'Lax',
      );
}
```

`Secure` is added automatically on HTTPS even when `secureCookie` is `false`.
For the meaning of each cookie attribute, see
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md) and
[Browser security](../concepts/browser-security.md).

## Failure table

| Symptom | Cause | Fix |
| --- | --- | --- |
| `IllegalStateException: rememberMe requires a key and a UserDetailsService, or a custom RememberMeServices` | Remember-me is enabled without a key, a user store or custom services. | Call `key` and `userDetailsService`, register a `UserDetailsService` pod, or pass custom services. |
| No cookie after a successful login. | The request has no remember-me parameter, or its value is `false` or `off`. | Send the parameter with another value, and keep the form checkbox name equal to `parameter`. |
| A returning request is still anonymous. | The cookie is malformed, expired, tampered with, or its user no longer exists. | Sign in again; the services clear the bad cookie. |
| A remembered user is denied by a rule. | The rule requires a fully authenticated principal. | Use `authenticated()`, or an expression that accepts remember-me. |
| A copied cookie stops working after one request. | Persistent tokens rotate on every use. | Expected. The browser receives the new cookie; sign in again if it was lost. |
| Everyone is signed out after a restart. | `InMemoryTokenRepositoryImpl` lost its records. | Use a durable `PersistentTokenRepository`. |
| Every cookie is invalid after a password change. | `TokenBasedRememberMeServices` signs with the password hash. | Expected. A persistent token repository is not bound to the password. |

When a cookie must be revoked immediately, call `loginFail` on the services. It
expires the cookie on the response:

```dart title="lib/security/remember_me_revocation.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Service()
class RememberMeRevocation {
  RememberMeRevocation(this._rememberMe);

  final RememberMeServices _rememberMe;

  Future<void> revoke(ServerHttpRequest request, ServerHttpResponse response) =>
      _rememberMe.loginFail(request, response);
}
```

The identity side of the token is described in
[The authentication model](../jetleaf-security/authentication-model.md) and
[Users and authorities](../jetleaf-security/users-and-authorities.md).
