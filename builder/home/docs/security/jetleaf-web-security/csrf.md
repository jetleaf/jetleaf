---
title: CSRF protection
description: The double-submit model, token repositories, XOR masking, HMAC signing, exemptions and rotation.
---

# CSRF protection

Cross-site request forgery (CSRF) makes a browser send a state-changing request with credentials the user did not intend to use. This page explains the model `jetleaf_web_security` implements, the token types behind it, and how to configure, exempt and rotate them.

## The attack

A browser attaches a site's cookies based on where a request goes, not on who wrote the page that triggered it. If `bank.example.com` keeps a session cookie, any page the user visits can make the browser send a request to `bank.example.com` with that cookie attached.

The classic attack is a hidden form on another site:

```html title="evil.example.com/transfer.html"
<form action="https://bank.example.com/transfer" method="POST">
  <input type="hidden" name="to" value="attacker" />
  <input type="hidden" name="amount" value="1000" />
</form>
<script>document.forms[0].submit();</script>
```

The user never sees the form. The browser submits it, follows the redirect, and the bank receives a request that looks exactly like one the user made.

Three conditions make the attack possible:

1. The target relies on an ambient credential the browser sends automatically, such as a session cookie, a remembered Basic credential or a TLS client certificate.
2. The target has a state-changing endpoint whose request the attacker can predict and forge.
3. The request needs no value that the attacker's page cannot read or guess.

Cross-origin script cannot read the response, but it does not need to. The request has already been sent by the time the response is discarded. The defense is to break condition 3: require a secret that the attacker's page cannot obtain.

A `SameSite` cookie attribute reduces condition 1, but it does not break condition 3. It is a browser-side restriction with exceptions around top-level navigation, same-site subdomains and clients that do not implement it. Keep token validation and treat `SameSite` as an extra layer.

## The double-submit model

In the double-submit model the server does not store the expected token. It writes a random token into a cookie, and on every unsafe request it requires the same token in a header or a form field. The browser sends the cookie automatically; script reads it and copies it into the header, or the server renders it into a form field. An attacking page can cause the cookie to be sent, but the same-origin policy stops it from reading the cookie to fill in the header.

Two values are compared: the token in the cookie (the expected value) and the token in the header or parameter (the submitted value). The request passes only when they match.

### Cookie and header

The defaults are cookie `XSRF-TOKEN`, header `X-XSRF-TOKEN` and parameter `_csrf`. The header is read first, then the parameter.

A request flows through the filter like this:

1. `GET /orders` arrives without a token. The filter generates one, saves it as a cookie, and exposes it to the request as `_csrf`.
2. The page renders the token into a form field or a script-readable value.
3. `POST /orders` arrives with `X-XSRF-TOKEN` (or `_csrf`). The filter loads the cookie, resolves the submitted value, and compares them.
4. A missing or different value is denied through the access-denied handler.

```dart title="lib/web_security_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..csrf((csrf) {
              csrf.cookieName('XSRF-TOKEN');
              csrf.headerName('X-XSRF-TOKEN');
              csrf.parameterName('_csrf');
            })
            ..authenticationManager(manager)
            ..formLogin()
            ..authorizeHttpRequests((auth) {
              auth.requestMatchers(['/login']).permitAll();
              auth.anyRequest().authenticated();
            }))
          .build();
}
```

CSRF protection is active even when you never call `csrf()`: `HttpSecurity` registers a `CsrfConfigurer` by default, `CsrfConfiguration.enabled` defaults to `true`, and the chain contributes a `CsrfFilter` with a cookie repository and the XOR handler. The DSL call exists to change those defaults or to disable them.

A stateless API that authenticates with a bearer token has no ambient credential to ride, so it turns CSRF off explicitly:

```dart title="lib/api_security_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiSecurityConfig {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..csrf((csrf) => csrf.disable())
            ..authenticationManager(manager)
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

`CsrfConfiguration.disabled()` is the same choice in a policy object, for when you construct a `CsrfFilter` directly.

### Safe methods

`GET`, `HEAD`, `OPTIONS` and `TRACE` are always safe and are never rejected. On a safe request with no stored token, the filter issues one and saves it; with a stored token, it loads that token. Either way it exposes the token through the request handler and continues the chain.

Every other method, including `POST`, `PUT`, `PATCH`, `DELETE` and `CONNECT`, is validated. This is why a state change must never be reachable by `GET`: the filter does not ask for a token on a safe method.

### Constant-time comparison

The expected and submitted token strings are compared with `constantTimeEquals` from `jetleaf_security`. It checks the lengths first and then XORs every byte pair, accumulating the differences instead of returning at the first mismatch. A byte-by-byte comparison that exits early leaks how many leading bytes were correct, which is enough to recover a token one byte at a time under a timing attack. A length mismatch still returns immediately, because the length is not secret.

## The token model

The filter delegates storage to a `CsrfTokenRepository` and presentation to a `CsrfTokenRequestHandler`.

```mermaid
flowchart LR
  A[Request] --> B[CsrfFilter]
  B --> C{Stored token?}
  C -- no --> D[Generate and save]
  C -- yes --> E[Load token]
  D --> F{Safe method?}
  E --> F
  F -- yes --> G[Expose to request]
  F -- no --> H{Submitted token matches?}
  H -- yes --> I[Continue]
  H -- no --> J[403]
```

Figure: how `CsrfFilter` decides between issuing, validating and denying a request.

### CsrfToken

`CsrfToken` is an immutable value with three fields: `token`, `headerName` and `parameterName`. Equality covers all three, so two tokens with the same secret but different field names are different values. `withToken` returns a copy with a new value and the same names; the request handlers use it to expose a masked value.

The active token is stored under `CsrfToken.DEFAULT_ATTRIBUTE_NAME`, which is `_csrf`. Templates and controllers read that attribute:

```dart title="lib/account_controller.dart"
import 'package:jetleaf_web/jetleaf_web.dart' hide CsrfToken;
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@RestController('/account')
class AccountController {
  @GetMapping(path: '/settings')
  Map<String, String> settings(
    @RequestAttribute(value: CsrfToken.DEFAULT_ATTRIBUTE_NAME)
    CsrfToken token,
  ) =>
      {token.parameterName: token.token};
}
```

The `hide CsrfToken` is required because both `jetleaf_web` and `jetleaf_web_security` export a type with that name; the collision is covered below. With the default XOR handler, `token.token` is the masked form, which is safe to render and is accepted when submitted.

### CsrfTokenRepository

The repository owns storage. Its contract is:

| Method | Behavior |
| --- | --- |
| `obtainHeaderName()` / `obtainParameterName()` | Names carried by generated tokens. |
| `loadToken(request)` | The stored token, or `null` when absent, empty, expired or invalid. It never throws for malformed client input. |
| `saveToken(token, request, response)` | Persists the token; a `null` token removes it. |
| `generateToken(request)` | 32 secure random bytes as unpadded base64url, with the repository's names. |
| `rotateToken(request, response)` | Generates, saves and returns a new token. |
| `clearToken(request, response)` | `saveToken(null, ...)`, typically on logout. |

Implementations must be safe to call concurrently for different requests. The two built-in implementations differ in where the expected value lives.

### Cookie repository

`CookieCsrfTokenRepository` is the default. It is stateless: the expected token is the cookie the client already holds.

Its defaults are cookie `XSRF-TOKEN`, header `X-XSRF-TOKEN`, parameter `_csrf`, path `/`, no domain, `SameSite=Lax`, no `HttpOnly`, no forced `Secure`, and a session lifetime. `HttpOnly` is off because a JavaScript client must read the cookie to echo it. The cookie is written with `Secure` when the request URI is `https` or when you force it, and clearing writes an expired cookie with `Max-Age=0`.

```dart title="lib/cookie_csrf_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class CookieCsrfConfig {
  @Value('#{security.csrf.secret}')
  late String secret;

  @Pod()
  CsrfTokenRepository csrfTokenRepository() => CookieCsrfTokenRepository(
        sameSite: 'Strict',
        secure: true,
        signer: HmacCsrfTokenSigner(secret),
      );

  @Pod()
  SecurityFilterChain browserChain(
    CsrfTokenRepository csrfTokenRepository,
  ) =>
      (HttpSecurity()
            ..csrf((csrf) {
              csrf.tokenRepository(csrfTokenRepository);
            })
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();
}
```

A repository pod is not discovered by the filter on its own. Pass it to the chain with `csrf.tokenRepository(...)`, as the example does, or the filter keeps its configuration-derived cookie repository.

### Session repository

`SessionCsrfTokenRepository` stores the expected token in the HTTP session under `jetleaf.security.csrf.token`. Because the value is server-side, a cookie planted by an attacker cannot choose it, and rotation after login genuinely invalidates the pre-login token. `loadToken` reads an existing session without creating one, while `saveToken` creates a session when needed, so the first safe request establishes it. Clearing removes the attribute but does not invalidate the session; logout owns that decision.

```dart title="lib/session_csrf_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class SessionCsrfConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..csrf((csrf) {
          csrf.tokenRepository(SessionCsrfTokenRepository(
            headerName: 'X-CSRF-TOKEN',
          ));
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();
}
```

Use the session repository for server-rendered, session-based applications, and the cookie repository for stateless or SPA clients. A request without a session never receives a token from the session repository.

### CsrfTokenRequestHandler

The handler decides how the token is exposed to the client and how the submitted value is resolved back:

- `resolveCsrfTokenValue` reads the header named by the token, then the parameter, and returns the submitted value in raw form or `null`.
- `handle` runs on safe requests, stores the token under `_csrf`, and continues the chain.

`XorCsrfTokenRequestHandler` is the filter default. `PlainCsrfTokenRequestHandler` exposes and accepts the raw value:

```dart title="lib/csrf_handler_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class CsrfHandlerConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..csrf((csrf) {
          csrf.requestHandler(const PlainCsrfTokenRequestHandler());
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();
}
```

Use the plain handler only when a client needs the unmasked value. The raw value is vulnerable to BREACH-style compression attacks when it is embedded in a compressed response.

### XOR masking

The XOR handler draws a fresh random mask for every request and exposes `base64url(mask).base64url(mask XOR tokenBytes)`. The same secret therefore renders differently on every response, so an attacker who can observe compressed responses cannot recover it. When the client echoes the masked value, `resolveCsrfTokenValue` removes the mask before the filter compares it. A value that is not valid masked data is returned unchanged, so raw tokens keep working.

Masking protects rendering, not storage. The repository still holds the raw token, and the cookie repository writes the raw value to the cookie (unless a signer is configured) so JavaScript can read it.

### HMAC signing

`HmacCsrfTokenSigner` binds a token to a server secret with HMAC-SHA256. The signed form is `<token>.<base64url(hmac)>`; the token is base64url and never contains the `.` delimiter, so the last dot separates the signature. Verification recomputes the MAC and compares it in constant time.

Signing matters for a stateless cookie repository. An attacker who can write cookies on a sibling domain can plant any token in the double-submit cookie, but cannot produce a valid signature, so `loadToken` rejects the planted value. The secret must be non-empty; the constructor throws `IllegalArgumentException` otherwise.

A signer changes what the cookie contains: the cookie holds the signed value, and `loadToken` returns the unsigned token. A client that echoes the cookie verbatim in the header sends the signed string, which does not match the expected raw token. Render the token into the page or hand it to the client through an endpoint instead of reading the signed cookie. Signing also does not revoke old tokens; pair it with a session-bound repository or rotate the secret when tokens must be invalidated.

## Configuring

`CsrfConfiguration` is the immutable policy, and `CsrfConfigurer` is the DSL object that builds it. The defaults match the cookie repository described above.

### Cookie, header and parameter names

| Option | Default | Meaning |
| --- | --- | --- |
| `cookieName` | `XSRF-TOKEN` | Cookie holding the issued token. |
| `headerName` | `X-XSRF-TOKEN` | Header that must echo it on unsafe requests. |
| `parameterName` | `_csrf` | Form or query parameter accepted as a fallback. |

The header wins when both are present. Keep the parameter for classic form submissions and the header for script clients.

### Cookie path, domain, SameSite, HttpOnly, Secure and Max-Age

| Attribute | Default | Notes |
| --- | --- | --- |
| `cookiePath` | `/` | Limits where the browser sends the cookie. |
| `cookieDomain` | `null` | Host-only cookie; set a domain to share across subdomains. |
| `cookieSameSite` | `Lax` | `Strict`, `Lax`, `None`, or `null` to omit. |
| `cookieHttpOnly` | `false` | Must stay false for a JavaScript double-submit client. |
| `secure` | `false` | Forces `Secure`; otherwise it is added only for `https` requests. |
| `cookieMaxAge` | `-1s` | Negative means a session cookie. |

```dart title="lib/browser_csrf_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class BrowserCsrfConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..csrf((csrf) {
          csrf.cookiePath('/app');
          csrf.cookieDomain('app.example.com');
          csrf.cookieSameSite('Strict');
          csrf.cookieHttpOnly(false);
          csrf.secure(true);
          csrf.cookieMaxAge(const Duration(hours: 2));
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();
}
```

Behind a TLS-terminating proxy the application often sees an `http` request URI even though the browser used `https`, so automatic `Secure` detection is skipped. Set `secure` to `true` in that deployment, or forward the original scheme. `X-Forwarded-Proto` is deliberately not trusted for this decision because any client can send it.

### Ignoring paths

An exemption skips validation entirely, so keep it as narrow as the endpoint and verify the request another way, such as a webhook signature.

```dart title="lib/webhook_security_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebhookSecurityConfig {
  @Pod()
  SecurityFilterChain webhookChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/webhooks/**'))
        ..csrf((csrf) {
          csrf.ignoringRequestMatchers([
            PathPatternMatcher('/webhooks/github', method: 'POST'),
          ]);
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();
}
```

`ignoringRequestMatchers` accepts `RequestMatcher` instances and, for compatibility, string paths. A string is converted to an exact matcher plus a subtree matcher, so matching is segment-aware rather than prefix-blind:

| Configured path | Exempts | Does not exempt |
| --- | --- | --- |
| `/api/webhook` | `/api/webhook`, `/api/webhook/events` | `/api/webhook_secret` |
| `/` | `/` | `/api/orders` |
| `''` | Nothing | Everything |

Prefer a `RequestMatcher` when the exemption is about a method, a header or an exact route.

### Rotating and clearing

Rotate when the trust level of the request changes, such as after a successful login, so a token obtained before the change no longer validates. Clear on logout. The service uses the same repository pod that the chain passes to `csrf.tokenRepository`, so both see the same storage.

```dart title="lib/csrf_token_lifecycle.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web/jetleaf_web.dart'
    hide CsrfToken, CsrfTokenRepository;
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Service()
class CsrfTokenLifecycle {
  CsrfTokenLifecycle(this._tokens);

  final CsrfTokenRepository _tokens;

  Future<CsrfToken?> rotate(
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) =>
      _tokens.rotateToken(request, response);

  Future<void> clear(
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) =>
      _tokens.clearToken(request, response);
}
```

Rotation is only a real defense against token fixation when the stored token is bound to something the attacker cannot set: the session, or a signed value. For unsigned cookie double submit, rotating replaces the cookie but does not invalidate a value the attacker already knows.

## Interactions

### Form login

`HttpSecurity.formLogin` registers the login processing URL as CSRF-ignored, so the login `POST` does not need a token. The exemption is kept on the DSL and re-applied if a later `csrf` call replaces the configurer. The login page `GET` still issues a token for the form.

If you install your own authentication endpoint instead of using `formLogin`, either exempt that path yourself or require the token on the login request.

```dart title="lib/login_security_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class LoginSecurityConfig {
  @Pod()
  SecurityFilterChain browserChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..csrf((csrf) => csrf.cookieName('XSRF-TOKEN'))
            ..authenticationManager(manager)
            ..formLogin((login) {
              login.loginProcessingUrl('/login');
              login.defaultSuccessUrl('/dashboard');
            })
            ..authorizeHttpRequests((auth) {
              auth.requestMatchers(['/login']).permitAll();
              auth.anyRequest().authenticated();
            }))
          .build();
}
```

The application entry point stays small:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/login_security_config.dart';

@JetleafApplicationStarter()
class ShopApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(ShopApplication(), args);
}
```

### Logout

`HttpSecurity.logout` exempts the logout URL, and `LogoutConfigurer` adds a `CsrfLogoutHandler` by default. That handler expires the `XSRF-TOKEN` cookie with `Max-Age=0`. The logout URL is matched as `POST` by default, so a cross-site link cannot log the user out.

```dart title="lib/logout_security_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class LogoutSecurityConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..logout((logout) {
          logout.logoutUrl('/signout');
          logout.logoutSuccessUrl('/login?logout');
          logout.deleteCookies(['APP_SESSION']);
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();
}
```

`clearCsrf(false)` keeps the cookie instead of expiring it. The built-in handler expires the default `XSRF-TOKEN` name; if you renamed the cookie, add the name to `deleteCookies` or register `CsrfLogoutHandler(cookieName: ...)` with `addLogoutHandler`.

### SPA clients

A single-page app uses the cookie repository as a readable cookie: `HttpOnly` stays `false`, the script reads `XSRF-TOKEN`, and it sends `X-XSRF-TOKEN` on unsafe requests. The masked value in the `_csrf` request attribute is for server-rendered pages; the script never sees request attributes. Keep `credentials` on the request so the cookie travels.

```js title="web/src/http.js"
function readCookie(name) {
  const prefix = `${name}=`;
  const row = document.cookie
    .split('; ')
    .find((cookie) => cookie.startsWith(prefix));
  return row ? decodeURIComponent(row.slice(prefix.length)) : null;
}

export async function postJson(url, body) {
  return fetch(url, {
    method: 'POST',
    credentials: 'same-origin',
    headers: {
      'Content-Type': 'application/json',
      'X-XSRF-TOKEN': readCookie('XSRF-TOKEN') ?? '',
    },
    body: JSON.stringify(body),
  });
}
```

:::warning
If you enable `cookieHttpOnly`, a SPA can no longer read the cookie. Leave it `false` for cookie double submit, or move the token to a server-rendered field or a dedicated endpoint.
:::

`SameSite=Lax` sends the cookie on top-level navigation but not on cross-site subrequests, which suits most apps. `Strict` can withhold the cookie on the first navigation from another site, so the next safe request issues a fresh one. `None` is only for genuinely cross-site embedding and requires `Secure`.

## The jetleaf_web name collision

`jetleaf_web` ships its own CSRF implementation and exports it from `package:jetleaf_web/jetleaf_web.dart`. `jetleaf_web_security` exports another one. Both declare `CsrfToken`, `CsrfTokenRepository` and `CsrfFilter` (and the CORS types collide as well), so importing both barrels without qualification makes a reference to `CsrfToken` ambiguous.

They are different classes, not two views of one:

- The `jetleaf_web` token exposes `getToken()`, `getHeaderName()` and `getParameterName()`.
- The `jetleaf_web_security` token has `token`, `headerName` and `parameterName` fields plus `withToken`.
- The `jetleaf_web` filter is disabled unless `jetleaf.web.csrf.enabled=true` and defaults to a request-attribute repository.
- The `jetleaf_web_security` filter is enabled by default and defaults to the cookie repository.

Hide one of them in the import that you do not mean:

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

A prefix works too when you need both: `import 'package:jetleaf_web/jetleaf_web.dart' as web;` and refer to `web.CsrfToken` explicitly.

Both filters also use the `_csrf` request attribute. The security filter leaves a request alone when another CSRF implementation has already set that attribute, so running both can silently hand validation to the other one with a different token model. Pick one implementation.

## Failure table

A denied request is answered with `403` by the filter's `AccessDeniedHandler`, not by exception translation: `CsrfFilter` runs earlier in the chain than `ExceptionTranslationFilter`. Configure the same handler on both to keep the response shape consistent. The filter occupies the `SecurityFilterOrders.CSRF` slot, ahead of authentication and authorization.

| Symptom | Cause | Fix |
| --- | --- | --- |
| `403` with `{"error":"forbidden","message":"Invalid or missing CSRF token"}` on `POST` | No token cookie, no submitted token, or the two differ | Read the cookie or the `_csrf` attribute and echo it in the header or parameter. |
| `403` only after login | The client keeps a token issued before authentication | Rotate after login and give the new token to the client. |
| SPA is denied after you add a signer | The cookie now holds the signed value, not the raw token | Render the token for the client instead of reading the cookie. |
| SPA cannot read `XSRF-TOKEN` | `cookieHttpOnly(true)` | Leave it `false`, or render the token server-side. |
| Cookie lacks `Secure` behind a TLS proxy | The application sees an `http` request URI | Set `secure(true)` or forward the original scheme. |
| `/api/webhook_secret` is still protected | `/api/webhook` matches segments, not arbitrary prefixes | Use the exact path or a `RequestMatcher`. |
| An exemption with `/` does not cover the API | `/` exempts only the root path | Configure `/api/...` or a matcher. |
| Logout returns `403` | The logout URL was not registered through `HttpSecurity.logout` | Configure it there or submit the token. |
| CSRF is still enforced on a token API | `csrf` was never disabled | Call `csrf((c) => c.disable())`. |
| The renamed CSRF cookie survives logout | `CsrfLogoutHandler` expires only `XSRF-TOKEN` | Add the name to `deleteCookies` or register a handler with the right name. |
| `CsrfToken` is ambiguous at compile time | Both `jetleaf_web` and `jetleaf_web_security` are imported | Hide one in the import. |
| A `GET` that mutates state is not protected | Safe methods are never validated | Move the mutation to an unsafe method. |

For the browser model behind the attack, see [Browser security](../concepts/browser-security.md). Cookie and session mechanics are in [Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md), transport and proxy concerns in [Transport security](../concepts/transport-security.md), and the chain that hosts the filter in [Authorization](../authorization.md). The denial type is documented in [Exceptions](../jetleaf-security/exceptions.md).
