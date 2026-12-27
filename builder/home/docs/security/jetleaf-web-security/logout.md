---
title: Logout
description: The logout filter and its handlers for session, context, CSRF, remember-me and cookies.
---

# Logout

Logout ends an identity. This page explains the filter that handles it, the
handlers that clean up each piece of state, and what changes when the
application has no session at all.

## The default URL

`LogoutFilter` matches `POST /logout` by default. The matcher is
`PathPatternMatcher('/logout', method: 'POST')`, and `LogoutConfigurer` starts
with the same URL and method. A `GET /logout` is not a logout: it passes down the
chain like any other request.

The method is `POST` so a cross-site link or image cannot log you out. A `GET`
that mutates state would also be reachable by any page the user visits.

`HttpSecurity.logout` registers the configured logout URL as a CSRF-exempt path.
The exemption is keyed on the path, not on the POST-only matcher, and it is kept
on the DSL so a later `csrf(...)` call does not lose it. You do not need an
authorization rule for the endpoint either: the logout filter runs before
`AuthorizationFilter`.

The smallest chain that accepts a logout:

```dart title="lib/security/logout_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class LogoutConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..logout()
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`POST /logout` now runs the default handlers and redirects to `/login?logout`.
`HttpSecurity` already registers a `LogoutConfigurer` when it is created, so the
filter exists without the call; calling `logout()` replaces it with a fresh one
and registers the CSRF exemption. That replacement is why the callback always
starts from the defaults.

## LogoutFilter

`LogoutFilter` is a `SecurityFilter` in the `SecurityFilterOrders.LOGOUT` slot.
It runs immediately after the security context is bound and before any
authentication filter, so a session-backed context is already available when it
reads the current `Authentication`. It captures that value once, before the
first handler runs, and passes the same value to every handler and to the
success handler.

When the request matches, the filter:

1. runs every `LogoutHandler` in registration order,
2. runs the `LogoutSuccessHandler` once,
3. returns without calling the rest of the chain.

A non-matching request goes straight to `chain.next(...)`. The filter never
writes the final response itself; that is the success handler's job.

You can build a chain around the filter directly:

```dart title="lib/security/logout_chain.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/core.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class LogoutChainConfig {
  @Pod()
  SecurityFilterChain logoutChain() => SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/logout', method: 'POST'),
        filters: [
          SecurityContextHolderFilter(
            contextRepository: HttpSessionSecurityContextRepository(),
          ),
          LogoutFilter(
            logoutHandlers: [SecurityContextLogoutHandler()],
            logoutSuccessHandler:
                SimpleUrlLogoutSuccessHandler('/login?logout'),
          ),
        ],
      );
}
```

The context filter must run before `LogoutFilter` for a handler to see the
stored identity. In a chain built with `HttpSecurity`, the builder inserts both
in the right order for you.

## Handlers

A `LogoutHandler` performs one cleanup step:

```dart title="jetleaf_web_security/lib/src/filter/authentication/logout_filter.dart"
Future<void> logout(
  ServerHttpRequest request,
  ServerHttpResponse response,
  Authentication? authentication,
);
```

Handlers run in order, receive the authentication captured before any of them
ran, and must not write the final response. An error from one handler stops the
remaining ones and propagates out of the filter.

### Session invalidation

`SecurityContextLogoutHandler` calls `request.getSession(false)?.invalidate()`.
The `false` matters: it never creates a session just to destroy it. When there is
no session the step is a no-op.

Invalidating the session deletes the server-side record, so every later request
that presents the old session identifier fails. Deleting the browser cookie
alone does not do that: the record stays alive, and a copied cookie still
authenticates.

### Context clearing

The same handler calls `SecurityContextHolder.clearContext()`. This clears the
context bound to the current zone, so the rest of the request cannot see the
identity. It does not, by itself, delete anything stored in a session or a token.

Invalidation runs first, then clearing. If invalidation throws, the context is
not cleared, so handle the failure when you need both steps to complete.

### CSRF clearing

`CsrfLogoutHandler` expires the CSRF cookie and removes it from the request's
cookie collection. The default cookie name is `XSRF-TOKEN`; set `cookieName` to
match a different CSRF configuration. It does nothing when the cookie is absent.

The default handler is built for the double-submit cookie model. With
`SessionCsrfTokenRepository` the expected token lives in the session instead,
so session invalidation is what removes it. If you disable session invalidation,
clear that repository yourself with `CsrfTokenRepository.clearToken`. The
[CSRF protection](./csrf.md) page covers the repositories and the renamed-cookie
case.

### Remember-me clearing

`RememberMeLogoutHandler` delegates to `RememberMeServices.logout`. The base
implementation expires the remember-me cookie, then calls `onLogout` with the
captured authentication when it is not `null`.
`PersistentTokenBasedRememberMeServices` deletes every
stored token of that user, so a stolen cookie stops working. With token-based
services there is no server-side record to delete: the cookie is only cleared,
and a copy remains valid until it expires or the password changes.

`LogoutConfigurer` adds this handler only when a `RememberMeServices` object is
published to the chain's shared objects.

### Cookie deletion

`CookieClearingLogoutHandler` writes one `Set-Cookie` per name, with an empty
value and `Max-Age=0`. The path defaults to `/` so the browser matches the
cookie it stored. Use it for application cookies that are not tied to the
session, such as a theme or a locale cookie, and for cookies whose name the
session invalidation does not cover.

One configuration that sets each built-in option, plus an application handler:

```dart title="lib/security/logout_handlers.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import 'logout_audit.dart';

@Configuration()
class LogoutHandlersConfig {
  @Pod()
  SecurityFilterChain browserChain(AuditLogoutHandler audit) =>
      (HttpSecurity()
            ..logout((logout) {
              logout.invalidateHttpSession();
              logout.clearAuthentication();
              logout.clearCsrf();
              logout.deleteCookies(['APP_SESSION', 'theme']);
              logout.addLogoutHandler(audit);
            })
            ..authorizeHttpRequests(
                (auth) => auth.anyRequest().authenticated()))
          .build();
}
```

The application handler is an ordinary pod:

```dart title="lib/security/logout_audit.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Service()
final class LogoutAudit {
  final List<String> _entries = [];

  void record(String principal) => _entries.add(principal);

  List<String> get entries => List.unmodifiable(_entries);
}

@Component()
final class AuditLogoutHandler implements LogoutHandler {
  AuditLogoutHandler(this._audit);

  final LogoutAudit _audit;

  @override
  Future<void> logout(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication? authentication,
  ) async {
    _audit.record(authentication?.obtainName() ?? 'anonymous');
  }
}
```

:::warning
Expiring a cookie is not a logout on its own. The server-side session or token
record must be invalidated too, or anyone who copied the cookie keeps access.
:::

## Success handling

After every handler has run, the `LogoutSuccessHandler` writes the response. It
runs once per matching request and must produce a complete response when it does
not continue the chain.

`SimpleUrlLogoutSuccessHandler` is the default, with `/login?logout`. It encodes
the target with `ServerHttpResponse.encodeRedirectUrl` and then calls
`sendRedirect`.

For an API client, a `204 No Content` is often better than a redirect. This
handler is a pod:

```dart title="lib/security/no_content_logout_success_handler.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
final class NoContentLogoutSuccessHandler implements LogoutSuccessHandler {
  const NoContentLogoutSuccessHandler();

  @override
  Future<void> onLogoutSuccess(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication? authentication,
  ) async {
    response.setStatus(HttpStatus.NO_CONTENT);
  }
}
```

Wire it with `logout.logoutSuccessHandler(...)`. When both a success handler and
a success URL are set, the handler wins, because the configurer only builds the
URL handler when no handler was supplied.

## Configuring

`HttpSecurity.logout(callback)` replaces the current `LogoutConfigurer` with a
fresh one, calls your callback, and exempts the configured logout URL from CSRF
validation. The configurer contributes a `LogoutFilter` only when it is enabled.
The surrounding DSL is described in [The HttpSecurity DSL](./http-security-dsl.md).

| Setting | Default | Method |
| --- | --- | --- |
| Logout URL | `/logout` | `logoutUrl` |
| HTTP method | `POST` | `httpMethod` |
| Success URL | `/login?logout` | `logoutSuccessUrl` |
| Session invalidation | `true` | `invalidateHttpSession` |
| Context clearing | `true` | `clearAuthentication` |
| CSRF cookie clearing | `true` | `clearCsrf` |
| Cookies to expire | none | `deleteCookies` |
| Extra handlers | none | `addLogoutHandler` |
| Success handler | URL handler | `logoutSuccessHandler` |
| Enabled | `true` | `disable` |

The built-in handlers are assembled in this order: `SecurityContextLogoutHandler`,
`CsrfLogoutHandler`, `CookieClearingLogoutHandler` when cookies were listed,
`RememberMeLogoutHandler` when remember-me services exist, then your extra
handlers.

```dart title="lib/security/logout_options.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import 'logout_audit.dart';
import 'no_content_logout_success_handler.dart';

@Configuration()
class LogoutOptionsConfig {
  @Pod()
  SecurityFilterChain browserChain(
    AuditLogoutHandler audit,
    NoContentLogoutSuccessHandler successHandler,
  ) =>
      (HttpSecurity()
            ..logout((logout) {
              logout.logoutUrl('/signout');
              logout.httpMethod('POST');
              logout.invalidateHttpSession();
              logout.clearAuthentication();
              logout.clearCsrf();
              logout.deleteCookies(['APP_SESSION']);
              logout.addLogoutHandler(audit);
              logout.logoutSuccessHandler(successHandler);
            })
            ..authorizeHttpRequests(
                (auth) => auth.anyRequest().authenticated()))
          .build();
}
```

With this chain, `POST /signout` invalidates the session, clears the context and
CSRF cookie, expires `APP_SESSION`, records an audit entry, and answers `204`.

## Stateless APIs

A stateless API has no session to invalidate. `SessionCreationPolicy.stateless`
installs a null context repository, so `invalidateHttpSession` finds nothing and
the context clearing only ends the current request. The bearer token stays valid
for every later request until it expires or is revoked.

Logging out a stateless client therefore means revoking the token on the
server: delete the opaque token record, call the authorization server's
revocation endpoint, or check a denylist for a signed token. A signed JWT cannot
be un-signed; a short lifetime, a denylist keyed by token id, or a rotated
signing key are the available options. Delete or revoke refresh tokens as well,
or the client can mint a new access token after logout. The
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md) page
compares the models.

:::note
`LogoutFilter` runs before bearer authentication, so `authentication` is
usually `null` in a stateless chain. A logout handler that must know the token
reads it from the request instead of relying on the context.
:::

This handler reads the `Authorization` header and records the token in an
application-owned denylist. Both classes are application code, not Jetleaf API:

```dart title="lib/security/access_token_denylist.dart"
import 'package:jetleaf_core/annotation.dart';

// Application code, not part of Jetleaf.
@Service()
final class AccessTokenDenylist {
  final Map<String, DateTime> _revoked = {};

  Future<void> revoke(String token) async {
    _revoked[token] = DateTime.now();
  }

  Future<bool> isRevoked(String token) async => _revoked.containsKey(token);
}
```

```dart title="lib/security/revoke_token_logout_handler.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'access_token_denylist.dart';

@Component()
final class RevokeTokenLogoutHandler implements LogoutHandler {
  RevokeTokenLogoutHandler(this._denylist);

  final AccessTokenDenylist _denylist;

  @override
  Future<void> logout(
    ServerHttpRequest request,
    ServerHttpResponse response,
    Authentication? authentication,
  ) async {
    final header =
        request.getHeaders().getFirst(HttpHeaders.AUTHORIZATION);
    if (header == null || !header.startsWith('Bearer ')) return;
    await _denylist.revoke(header.substring('Bearer '.length));
  }
}
```

The chain turns off the session and CSRF pieces it does not use:

```dart title="lib/security/api_logout_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import 'no_content_logout_success_handler.dart';
import 'revoke_token_logout_handler.dart';

@Configuration()
class ApiLogoutConfig {
  @Pod()
  SecurityFilterChain apiChain(
    RevokeTokenLogoutHandler revokeToken,
    NoContentLogoutSuccessHandler successHandler,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..csrf((csrf) => csrf.disable())
            ..sessionManagement((session) => session
                .sessionCreationPolicy(SessionCreationPolicy.stateless))
            ..logout((logout) {
              logout.invalidateHttpSession(false);
              logout.clearCsrf(false);
              logout.addLogoutHandler(revokeToken);
              logout.logoutSuccessHandler(successHandler);
            })
            ..authorizeHttpRequests(
                (auth) => auth.anyRequest().authenticated()))
          .build();
}
```

The denylist must be checked when the token is authenticated, or revocation has
no effect. For the authentication side, see [Authentication](../authentication.md)
and [JWT](../jwt.md); OAuth 2 revocation endpoints are described in
[OAuth 2 and OIDC](../oauth2-oidc.md). The filter's place in the chain is covered
in [The security filter chain](./filter-chain.md) and
[Filter ordering](./filter-ordering.md).
