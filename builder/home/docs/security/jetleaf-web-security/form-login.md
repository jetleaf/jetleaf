---
title: Form login
description: The posted login flow, generated login page, success and failure handlers, and the saved request.
---

# Form login

Form login authenticates a browser that posts a user name and password, and
stores the result in the security context. This page explains the filters behind
it and how to configure them on an `HttpSecurity` chain.

## The flow

Form login is a web-layer mechanism. It lives in `jetleaf_web_security`, reads
HTTP request parameters and writes HTTP responses. It does not verify
credentials itself: it builds a `UsernamePasswordAuthenticationToken` from the
posted fields and hands it to the `AuthenticationManager` from
`jetleaf_security`.

A login round trip has five steps:

1. An unauthenticated request reaches a protected URL. `AuthorizationFilter`
   denies it, and `ExceptionTranslationFilter` calls the chain's entry point.
   With form login configured, that is `LoginUrlAuthenticationEntryPoint`: it
   saves the request through the `RequestCache` and redirects to the login page.
   A shared entry point wins over the login entry point when one is registered.
2. The browser follows the redirect to `GET /login`. `DefaultLoginPageGeneratingFilter`
   renders the form and ends the chain, unless the request is already
   authenticated or the application serves its own page.
3. The form posts to the processing URL. `RequestCacheAwareFilter` exposes the
   saved request, if one exists, as a request attribute.
   `UsernamePasswordAuthenticationFilter` matches the POST, reads the user name
   and password, creates an unauthenticated token, and calls the manager.
4. On success, the manager returns an authenticated token. The filter stores it
   in the context, runs the session strategy, notifies remember-me services, and
   calls the success handler, which writes the redirect.
5. On failure, the filter clears the context and calls the failure handler,
   which usually redirects back to the login page with an error.

The order of the filters involved, from earliest to latest, is: request cache
(`-59`), login page (`-57`), form login (`-56`), HTTP Basic (`-54`), generic
authentication (`-50`), and authorization (`0`).

```mermaid
flowchart TD
  A[Unauthenticated request] --> B[Entry point saves request and redirects]
  B --> C[GET /login renders form]
  C --> D[POST to processing URL]
  D --> E[AuthenticationManager verifies]
  E -->|success| F[Context set, session strategy, success handler]
  E -->|failure| G[Context cleared, failure handler]
  F --> H[Redirect to saved request or default URL]
  G --> I[Redirect to failure URL]
```

The diagram shows one login round trip, from the initial challenge to the final
redirect.

The smallest chain that enables form login:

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
        ..formLogin()
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`AuthenticationManager` must be a pod. Without one, form login installs only
the generated login page and no login filter, because there is nothing that
could verify the submitted credentials.

## UsernamePasswordAuthenticationFilter

`UsernamePasswordAuthenticationFilter` is the `SecurityFilter` that processes
the posted form. It occupies the form login slot (`-56`), after the login page
filter and before HTTP Basic.

Its constructor exposes the pieces the flow uses:

| Constructor argument | Default | Set through |
| --- | --- | --- |
| `usernameParameter` | `'username'` | `formLogin.usernameParameter` |
| `passwordParameter` | `'password'` | `formLogin.passwordParameter` |
| `requiresAuthenticationRequestMatcher` | `PathPatternMatcher('/login', method: 'POST')` | `formLogin.loginProcessingUrl` |
| `successHandler` | `SavedRequestAwareAuthenticationSuccessHandler()` | `formLogin.successHandler` |
| `failureHandler` | `SimpleUrlAuthenticationFailureHandler('/login?error')` | `formLogin.failureHandler` |
| `sessionAuthenticationStrategy` | `NullAuthenticatedSessionStrategy()` | derived from the session policy |
| `rememberMeServices` | `null` | `rememberMe(...)` |

Those are the defaults when you construct the filter yourself. `FormLoginConfigurer`
supplies its own success handler (one that reads the configured request cache and
default URL), a session strategy chosen from the chain's session policy, and the
remember-me services published by `RememberMeConfigurer`.

### Field names

The filter reads the two parameters with `request.getParameter(...)`. A request
with no user name, an empty user name, or no password parameter is not treated
as an authentication attempt: the filter passes it down the chain so the
application can render its own error. An empty password is still submitted to
the manager.

Renaming the parameters also changes the generated form, because the login page
filter receives the same names.

```dart title="lib/security/field_name_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class FieldNameConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin((form) {
          form.usernameParameter('email');
          form.passwordParameter('passphrase');
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

A form now posts `email` and `passphrase` to `/login`.

### Processing URL

The processing URL is wrapped in `PathPatternMatcher(url, method: 'POST')`, so
only a POST is an authentication attempt. A GET to that path is not one; when
the login page uses the same path, the page filter handles it. The default is
`/login`, and it is independent of the login page URL: if you move the page
without moving the processing URL, the generated form still posts to `/login`.

```dart title="lib/security/processing_url_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class ProcessingUrlConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin((form) => form.loginProcessingUrl('/session'))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Now only `POST /session` is processed. Set the login page to the same path when
one URL should both show the form and accept it; the page filter handles GET and
the login filter handles POST.

## The generated login page

`DefaultLoginPageGeneratingFilter` renders a minimal HTML page so a chain with
form login works without a template engine. It runs in the login page slot
(`-57`).

- It handles only `GET` requests whose path equals the login page exactly.
- An already authenticated request passes through, so a signed-in user does not
  see the form again.
- It writes `text/html`, closes the response body, and terminates the chain.
- The form posts to the processing URL and uses the configured field names.
- The password input is `type="password"` with `autocomplete="current-password"`
  and both inputs are `required`.
- A remember-me checkbox is rendered only when remember-me services are
  configured; its name is the remember-me parameter.
- `?error` renders "Invalid credentials." and `?logout` renders "You have been
  signed out." The page does not echo the query values; the configured URLs and
  field names are HTML-escaped before they are written.
- No CSRF token field is rendered. The processing URL is exempt from CSRF
  validation, as described below.

To move the generated page, set the login page URL:

```dart title="lib/security/login_page_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class LoginPageConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin((form) => form.loginPage('/signin'))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`GET /signin` now renders the form, while the form still posts to `/login`.
Setting `loginPage` alone does not remove the generated page; call
`loginPageGenerating(false)` when the application serves the page itself, and
see the `permitAll` section for the authorization rule that page then needs.

## Success handling

When the manager returns, the filter performs these steps in order:

1. It assigns the authenticated token to `SecurityContextHolder`.
2. It calls `sessionAuthenticationStrategy.onAuthentication(...)`.
3. It calls `rememberMeServices.loginSuccess(...)` when remember-me is present.
4. It calls `successHandler.onAuthenticationSuccess(...)`.

The handler owns the response: it must write a complete response when it does
not continue the chain. The context is saved later, by
`SecurityContextHolderFilter`, after the chain returns.

### Default success URL

The default handler is `SavedRequestAwareAuthenticationSuccessHandler` with the
configured default target URL. The default target is `/`, and it is used when
there is no saved request to return to.

```dart title="lib/security/success_url_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class SuccessUrlConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin((form) => form.defaultSuccessUrl('/dashboard')))
      .build();
}
```

A successful login with no interrupted request redirects to `/dashboard`.

### Saved request

A saved request is a snapshot of the request that triggered the login
challenge. The entry point stores it in the request cache, and
`RequestCacheAwareFilter` sets it under `RequestCache.SAVED_REQUEST_ATTRIBUTE`
on the next request. The default success handler then:

- reads the attribute,
- redirects to `SavedRequest.obtainRedirectUrl()` when the attribute holds a
  `SavedRequest`,
- removes the attribute, and removes the cache entry when it was given the
  cache.

The saved request is replayed only when it exists. With no saved request, an
expired session, or a `NullRequestCache`, the handler falls back to the default
target URL.

The replay is a redirect to the saved URL, not a re-issue of the original
request: a saved POST is followed by the browser as a GET, without its body. The
snapshot also keeps only the method, URI, and parameters, never the body.

The configurer does not expose `alwaysUseDefaultTargetUrl`. Pass a handler when
you want to ignore the saved request:

```dart title="lib/security/saved_request_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class SavedRequestConfig {
  @Pod()
  AuthenticationSuccessHandler successHandler() =>
      SavedRequestAwareAuthenticationSuccessHandler(
        defaultTargetUrl: '/dashboard',
        alwaysUseDefaultTargetUrl: true,
      );

  @Pod()
  SecurityFilterChain browserChain(
    AuthenticationManager manager,
    AuthenticationSuccessHandler successHandler,
  ) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin((form) => form.successHandler(successHandler))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

With `alwaysUseDefaultTargetUrl: true`, every successful login goes to
`/dashboard`, even when a saved request exists.

## Failure handling

The filter catches `AuthenticationException` only. On that path it clears the
context, calls `rememberMeServices.loginFail(...)` when remember-me is present,
and calls `failureHandler.onAuthenticationFailure(request, response, exception)`.
An error that is not an authentication exception propagates up the chain.

The default failure handler is `SimpleUrlAuthenticationFailureHandler('/login?error')`,
which redirects to that URL. The redirect carries no reason, and the generated
page shows only the generic message for the `error` parameter. An
`AccountStatusException`, such as a locked or disabled account, is still an
`AuthenticationException`, so it reaches the same handler.

Two alternatives cover non-browser clients:

- `SimpleUrlAuthenticationFailureHandler(null)` writes a bare `401` with no
  body instead of redirecting.
- `AuthenticationEntryPointFailureHandler(entryPoint)` delegates to an entry
  point, for example to produce the same challenge a protected request would.

A custom handler can record the failure before redirecting. This one is a pod
with a constructor-injected collaborator:

```dart title="lib/security/auditing_failure_handler.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Service()
final class LoginAudit {
  final List<String> _entries = [];

  void record(String entry) => _entries.add(entry);

  List<String> get entries => List.unmodifiable(_entries);
}

@Component()
final class AuditingFailureHandler implements AuthenticationFailureHandler {
  AuditingFailureHandler(this._audit);

  final LoginAudit _audit;

  @override
  Future<void> onAuthenticationFailure(
    ServerHttpRequest request,
    ServerHttpResponse response,
    AuthenticationException exception,
  ) async {
    _audit.record(exception.runtimeType.toString());
    await response.sendRedirect(
      await response.encodeRedirectUrl('/login?error'),
    );
  }
}
```

Wire it in place of the default handler:

```dart title="lib/security/failure_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'auditing_failure_handler.dart';

@Configuration()
class FailureConfig {
  @Pod()
  SecurityFilterChain browserChain(
    AuthenticationManager manager,
    AuditingFailureHandler failureHandler,
  ) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin((form) => form.failureHandler(failureHandler))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

## permitAll

`formLogin.permitAll()` defaults to `false`. When you call it, the configurer
adds two `AuthorizationRule`s: one matching the login page (any method) and one
matching the processing URL as POST, both backed by `PermitAllAuthorizationManager`.

These rules are registered during form login configuration, before the
application's `authorizeHttpRequests` rules, and authorization is
first-match-wins, so they take precedence over a later `anyRequest().authenticated()`.

The rules matter when the login page is an application route. The generated page
and the login filter both run before `AuthorizationFilter`, so they are reachable
without a rule; a controller serving the page is not.

```dart title="lib/security/custom_page_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class CustomPageConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin((form) {
          form.loginPage('/signin');
          form.loginPageGenerating(false);
          form.permitAll();
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Without `permitAll()`, the application's own `GET /signin` route would be
denied by the catch-all authenticated rule.

## CSRF interaction

CSRF protection is enabled by default in a chain, and `CsrfFilter` runs before
the login filters. `HttpSecurity.formLogin` exempts the configured processing
URL from CSRF validation: it adds the path to the current `CsrfConfigurer` and
also remembers it, so a later `csrf(...)` call re-applies the exemption instead
of losing it.

That exemption is why the generated form can post without a token. It is keyed
on the path, not on the filter's POST-only matcher, so every request to that path
is exempt. A custom login form served by your own route at a different path is
not exempt; include the token or exempt that path yourself.

```dart title="lib/security/csrf_login_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class CsrfLoginConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..formLogin((form) => form.loginProcessingUrl('/session'))
        // The /session exemption survives this replacement.
        ..csrf((csrf) {
          csrf.cookieName('XSRF-TOKEN');
          csrf.headerName('X-XSRF-TOKEN');
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

## Session strategy interaction

The session strategy runs after a successful authentication, once the token is
in the context and before the success handler. `FormLoginConfigurer` chooses it
from the chain's `SessionCreationPolicy`:

| Policy | Strategy installed on the login filter |
| --- | --- |
| `stateless` | `NullAuthenticatedSessionStrategy` |
| `always`, `ifRequired`, `never` | `ChangeSessionIdAuthenticationStrategy` |

`ChangeSessionIdAuthenticationStrategy` protects against session fixation. When
the request has a session, it copies the attributes, invalidates the old
session, asks for a new one, and restores the attributes. If the transport cannot
produce a different identifier, it expires the session cookie instead of
pretending rotation happened. With no existing session it does nothing.

The login request usually has a session, because the entry point stored the
saved request in it. So a stateful form login normally rotates the identifier
before the redirect is written.

The strategy is not the same as context persistence. `SecurityContextHolderFilter`
saves the context through the `SecurityContextRepository` after the chain
returns; a session-backed repository keeps the login for later requests, while a
stateless chain uses a null repository and keeps it for the current request only.
On a stateless chain, a form login therefore authenticates one request and the
next request starts anonymous again.

```dart title="lib/security/session_login_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class SessionLoginConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
        ..authenticationManager(manager)
        ..sessionManagement((session) => session
            .sessionCreationPolicy(SessionCreationPolicy.ifRequired))
        ..formLogin()
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Constructing `UsernamePasswordAuthenticationFilter` directly lets you pass any
`SessionAuthenticationStrategy`, such as a `CompositeSessionAuthenticationStrategy`
that combines rotation with concurrent-session control. The configurer itself
does not expose that parameter.

## Configuring

`FormLoginConfigurer` is registered on every `HttpSecurity` by default. Calling
`formLogin(...)` replaces it with a fresh one, so repeated calls do not
accumulate settings.

| Method | Default | Effect |
| --- | --- | --- |
| `loginPage` | `'/login'` | Page that renders the form and the entry point's redirect target. |
| `loginPageGenerating` | `true` | Contributes the generated page filter. |
| `loginProcessingUrl` | `'/login'` | POST endpoint that authenticates. |
| `usernameParameter` | `'username'` | Form field carrying the user name. |
| `passwordParameter` | `'password'` | Form field carrying the password. |
| `rememberMeParameter` | `'remember-me'` | Checkbox name; used only when remember-me services exist. |
| `defaultSuccessUrl` | `'/'` | Target when no saved request is replayed. |
| `failureUrl` | `'/login?error'` | Redirect target after a rejected attempt. |
| `successHandler` | saved-request-aware handler | Replaces the redirect logic. |
| `failureHandler` | URL failure handler | Replaces the failure logic. |
| `permitAll` | `false` | Adds permit-all rules for the page and processing URL. |
| `disable` | enabled | Removes the page, the login filter and the login entry point contribution. |

A chain that combines the main options:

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
        ..formLogin((form) {
          form.loginPage('/signin');
          form.loginProcessingUrl('/signin');
          form.usernameParameter('email');
          form.passwordParameter('passphrase');
          form.defaultSuccessUrl('/dashboard');
          form.failureUrl('/signin?error');
          form.permitAll();
        })
        ..sessionManagement((session) => session
            .sessionCreationPolicy(SessionCreationPolicy.ifRequired))
        ..authorizeHttpRequests((auth) {
          auth.requestMatcher('/admin/**').hasRole('ADMIN');
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

`GET /signin` renders a form with `email` and `passphrase` fields, `POST /signin`
authenticates them, a success goes to the saved request or `/dashboard`, and a
failure returns to `/signin?error`.

For the authentication side of the same flow, see
[Authentication](../authentication.md) and
[Users and authorities](../jetleaf-security/users-and-authorities.md). For how
the context survives the next request, see
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md) and
[Security context](../jetleaf-security/security-context.md).
