---
title: Sessions, cookies and tokens
description: Stateful sessions, cookie attributes, bearer tokens and how to choose between them.
---

# Sessions, cookies and tokens

HTTP forgets each request. Something must carry the identity established at
login to the next request, and that carrier is a session, a cookie, a token or
a mix of them. This page explains how each model represents identity, what each
one costs, and how to choose one for your application.

## Stateful and stateless identity

A session is a record on the server that a client refers to. After login the
server creates the record, gives the client a key, and looks the record up on
each request.

| Model | What the client holds | What the server keeps | Where identity is decided |
| --- | --- | --- | --- |
| Stateful session | An opaque identifier | The session record | On every request, by lookup |
| Stateless token | A self-describing signed token | A key to verify signatures | On every request, by verification |
| Hybrid | Short-lived signed token plus stateful refresh | A refresh record and a signing key | Partly by signature, partly by lookup |

Stateful identity is simple to reason about and easy to revoke: deleting the
record ends the session. Its costs are a shared store, a lookup on every
request, and a record for every logged-in client.

Stateless identity moves the state into the token. The server verifies a
signature and reads the claims, so any instance can serve the request without a
shared store. The costs are the reverse: a token stays valid until it expires,
because nothing on the server says otherwise, and the token grows with the
claims it carries.

Neither model is inherently more secure. The difference is where you placed the
state, and therefore what you can change after the fact.

Jetleaf models the choice with `SecurityContextRepository`.
`HttpSessionSecurityContextRepository` keeps the context in the HTTP session,
`NullSecurityContextRepository` keeps nothing for stateless bearer-token
chains, and `SessionCreationPolicy` selects between them when a chain is built.
`SecurityContextHolder` exposes the bound context to the current request.

The repository is a pod, and request code receives it through constructor
injection. `loadDeferredContext` does no storage work until `get()` is called,
so a request that never reads the context never pays for a session lookup.

```dart title="lib/security/request_identity.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/core.dart';

@Configuration()
class IdentityConfiguration {
  @Pod()
  SecurityContextRepository securityContextRepository() =>
      const HttpSessionSecurityContextRepository(
        allowSessionCreation: false,
      );
}

@Service()
class RequestIdentity {
  RequestIdentity(this._sessions);

  final SecurityContextRepository _sessions;

  Future<void> bind(
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    final context = await _sessions.loadDeferredContext(request).get();

    SecurityContextHolder.runWithContext(() {
      SecurityContextHolder.updateContext(context);
      final authentication =
          SecurityContextHolder.obtainContext().authentication;
      if (authentication == null || !authentication.isAuthenticated()) {
        throw InsufficientAuthenticationException();
      }
    }, context);

    await _sessions.saveContext(context, request, response);
  }
}
```

## Cookies

A cookie is a small name and value pair that a server asks a browser to store
and send back with later requests to the same site. `Set-Cookie` creates or
updates it; the `Cookie` request header sends it.

A cookie is a bearer credential. The browser attaches it automatically to
matching requests, and the server treats whoever holds it as the authenticated
subject. No proof beyond possession is requested. That single fact explains
both why cookies are convenient and why cross-site request forgery exists: any
page that can cause the browser to make a request to your site makes the
browser present the credential too.

### HttpOnly, Secure, SameSite, Path, Domain, Max-Age

| Attribute | Effect | Use it because |
| --- | --- | --- |
| `HttpOnly` | Hides the cookie from `document.cookie` and script APIs | A cross-site scripting flaw cannot read the value |
| `Secure` | Sends the cookie only over HTTPS | A plaintext request cannot leak it |
| `SameSite` | Limits cross-site sending: `Strict`, `Lax`, `None` | It narrows where the browser attaches the cookie |
| `Path` | Scopes the cookie to a URL path prefix | It reduces accidental exposure, not as a boundary |
| `Domain` | Widens the cookie to a domain and its subdomains | You need it shared across subdomains, and trust them all |
| `Max-Age` / `Expires` | Makes the cookie persistent | The client should keep it after the browser closes |

`SameSite` has three values:

- `Strict` sends the cookie only for requests originating from the same site.
  Following a link from an email to your site arrives without the cookie, so
  the user appears logged out and logs in again.
- `Lax` sends it on top-level navigations that use safe methods, and not on
  cross-site `POST`, `PUT` or `DELETE`. It is the browser default in current
  versions and a reasonable default for session cookies.
- `None` sends it on every request, including cross-site ones, and requires
  `Secure`.

`Path` and `Domain` are not security boundaries. A cookie set for `Path=/` is
sent to every path, and a cookie set with `Domain=example.com` is sent to every
subdomain, so one compromised subdomain can overwrite or read it. Prefer the
host-only default and the narrowest path that works.

Cookie prefixes add a guarantee the browser checks:

- `__Host-` requires `Secure`, `Path=/` and no `Domain`. The cookie cannot be
  overwritten by a subdomain.
- `__Secure-` requires `Secure`.

### The session cookie

The session cookie carries only an opaque identifier. It should be:

- A random value with at least 128 bits of entropy, generated by a
  cryptographically secure generator.
- Set with `HttpOnly`, `Secure`, `SameSite=Lax` and a narrow scope, ideally
  `__Host-session` with `Path=/`.
- Rotated on login and on any privilege change.
- Given both an idle timeout and an absolute lifetime.

```http title="200 OK (session)"
HTTP/1.1 200 OK
Content-Type: application/json
Set-Cookie: __Host-session=Yk3c9xJ2mQ0pR8tV1nB4; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=3600

{"subject":"user-1042"}
```

```http title="GET /account (session sent back)"
GET /account HTTP/1.1
Host: app.example.com
Cookie: __Host-session=Yk3c9xJ2mQ0pR8tV1nB4
```

A separate cookie can carry a cross-site request forgery (CSRF) token. It is
deliberately readable by script, because the page must read it and echo it in a
header or form field:

```http title="200 OK (CSRF token)"
HTTP/1.1 200 OK
Set-Cookie: csrf=t7Kp2Lm9Qa4Z; Path=/; Secure; SameSite=Lax

{"formToken":"t7Kp2Lm9Qa4Z"}
```

```http title="POST /transfer (CSRF token echoed)"
POST /transfer HTTP/1.1
Host: app.example.com
Cookie: __Host-session=Yk3c9xJ2mQ0pR8tV1nB4; csrf=t7Kp2Lm9Qa4Z
X-CSRF-Token: t7Kp2Lm9Qa4Z
Content-Type: application/json

{"to":"acct-2","cents":500}
```

A "remember me" cookie is a second, longer-lived credential. It should be
rotated on each use, stored hashed on the server, and revoked like a session:

```http title="200 OK (remember me)"
HTTP/1.1 200 OK
Set-Cookie: __Host-remember=Zx8fR2vN6qL1sT5w; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=2592000
```

In Jetleaf, the session cookie is written by the `jetleaf_web` session
transport, and `HttpSessionSecurityContextRepository` stores the context under
`JETLEAF_SECURITY_CONTEXT`. `RememberMeServices` writes the longer-lived
remember-me cookie as `HttpOnly` and `SameSite=Lax`, adding `Secure` when the
request is HTTPS.

```dart title="lib/security/cookie_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class CookieChainConfiguration {
  @Pod()
  PersistentTokenRepository rememberMeTokens() =>
      InMemoryTokenRepositoryImpl();

  @Pod()
  SecurityFilterChain browserChain(
    UserDetailsService users,
    PersistentTokenRepository tokens,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/**'))
            ..csrf((csrf) {
              csrf.cookieName('XSRF-TOKEN');
              csrf.headerName('X-XSRF-TOKEN');
              csrf.secure(true);
              csrf.cookieSameSite('Lax');
            })
            ..rememberMe((remember) {
              remember.key('a-long-random-remember-me-key');
              remember.tokenValidity(const Duration(days: 14));
              remember.userDetailsService(users);
              remember.tokenRepository(tokens);
            })
            ..logout((logout) {
              logout.logoutUrl('/logout');
              logout.deleteCookies(['JSESSIONID', 'remember-me']);
            })
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().authenticated(),
            ))
          .build();
}
```

`HttpSecurity` is a web-layer type from `jetleaf_web_security`.

A remembered device is a series identifier plus a rotating secret. Rotate the
secret on every use and delete the records when the account changes.

```dart title="lib/security/remembered_device_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class RememberedDeviceService {
  RememberedDeviceService(this._tokens);

  final PersistentTokenRepository _tokens;

  Future<void> remember(String user, String series, String secret) =>
      _tokens.createNewToken(RememberMeToken(
        username: user,
        series: series,
        tokenValue: secret,
        date: DateTime.now(),
      ));

  Future<void> rotate(String series, String nextSecret) =>
      _tokens.updateToken(series, nextSecret, DateTime.now());

  Future<void> forget(String username) => _tokens.removeUserTokens(username);
}
```

:::caution
`SameSite` is not CSRF protection by itself. It does not stop same-site
forgeries, it is ignored by some clients, `Lax` still allows top-level `GET`
navigation, and flows such as OAuth redirects or payment returns often need
`SameSite=None`. Keep a CSRF token or an `Origin` check, and never change state
on `GET`.
:::

The reason is structural: CSRF succeeds because the browser attaches the cookie
to a request the user did not intend. `SameSite` reduces the set of such
requests, but a token that the attacker cannot read proves intent in a way the
cookie alone cannot. For the browser-specific details, see
[Browser security](./browser-security.md).

## Session fixation and rotation

Session fixation is an attack on when the identifier changes. The attacker
obtains a session identifier, convinces the victim to use it, and waits. If the
server keeps the same identifier after the victim logs in, the attacker's
identifier is now authenticated.

```mermaid
flowchart LR
  A[Attacker gets an id] --> B[Victim uses the id]
  B --> C[Victim logs in]
  C --> D{Server rotates?}
  D -->|No| E[Attacker shares the session]
  D -->|Yes| F[Attacker's id is dead]
```

The defense is to issue a new identifier whenever the privilege level changes:

- On login, discard the pre-login session and create a new one.
- On step-up authentication, such as re-entering a password or passing a second
  factor, rotate again.
- On role or permission change.
- On logout, delete the record and expire the cookie.

Never accept a session identifier from a URL or a request parameter; the server
must be the only source. Bind the record to the context you can check safely
(for example, a user agent hash) but do not bind it to an IP address, which
breaks mobile clients. Add an absolute lifetime so a stolen session cannot live
forever.

Jetleaf applies rotation through a `SessionAuthenticationStrategy`:
`ChangeSessionIdAuthenticationStrategy` copies the attributes into a fresh
session and invalidates the old one, and `SessionFixationProtectionStrategy` is
the convenience alias. `SessionRegistry` and `SessionInformation` track the
sessions a principal holds.

```dart title="lib/security/session_rotation.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/authentication.dart';

@Configuration()
class SessionRotationConfiguration {
  @Pod()
  SessionAuthenticationStrategy sessionAuthenticationStrategy() =>
      const SessionFixationProtectionStrategy();

  @Pod()
  SessionRegistry sessionRegistry() => InMemorySessionRegistry();
}

@Service()
class SessionRotationService {
  SessionRotationService(this._rotation, this._sessions);

  final SessionAuthenticationStrategy _rotation;
  final SessionRegistry _sessions;

  Future<void> rotate(
    Authentication authentication,
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) =>
      _rotation.onAuthentication(authentication, request, response);

  void revokeAll(Object principal) {
    for (final session in _sessions.obtainAllSessions(principal)) {
      session.expire();
      _sessions.removeSessionInformation(session.sessionId);
    }
  }
}
```

## Bearer tokens

A bearer token is any credential where possession is the whole proof: the
holder presents it and is treated as the subject. The name comes from the
`Authorization: Bearer <token>` header, but the idea is broader. A session
cookie, a signed JSON Web Token and an API key are all bearer credentials in
this sense.

### Where the client stores them

Storage decides who can steal the token and whether it survives.

| Storage | Readable by script | Survives reload | Best for |
| --- | --- | --- | --- |
| Memory in a page | Yes, while the page lives | No | Short-lived access tokens |
| `HttpOnly` cookie | No | Yes, if persistent | Refresh and session tokens |
| `localStorage` | Yes, from every script on the origin | Yes, until cleared | Nothing security-sensitive |
| `sessionStorage` | Yes, from every script on the origin | Within the tab | Nothing security-sensitive |
| Platform keystore | No, through the app | Yes | Mobile and desktop apps |
| OS keychain | No, through the app | Yes | Command-line and desktop clients |

In Jetleaf, the server side of this choice is `RememberMeServices` and its
`PersistentTokenRepository` for long-lived records, while `JwtTokenProvider`
issues the short-lived access token.

`localStorage` and `sessionStorage` are the usual mistake. Any script on the
origin can read them, so one cross-site scripting flaw hands over every token in
storage, including refresh tokens that outlive the tab. Browser extensions,
backups and shared machines add more readers. An `HttpOnly` cookie is not
readable by script, which is why it is preferred for anything long-lived, at the
price of needing CSRF protection.

### Access vs refresh

Splitting the two lets one be short and the other be protected.

- The **access token** is presented on every call. It is short-lived, minutes
  rather than days, and ideally kept in memory.
- The **refresh token** is presented only to the token endpoint. It is
  long-lived, stored in the most protected place available, and rotated on each
  use.

```mermaid
flowchart LR
  L[Login] --> A[Access token, short]
  L --> R[Refresh token, long]
  A --> E[Expires]
  E --> X[Exchange refresh]
  X --> A2[New access]
  X --> R2[New refresh]
  R2 -->|reuse of old one| Z[Revoke the family]
```

Rotation with reuse detection is what makes refresh tokens worth the trouble:
each refresh token is single-use, and if an old one appears again, either the
client or an attacker has a copy, so the whole family is revoked and the user
must log in again. Store refresh tokens hashed, exactly as you store session
identifiers.

Access tokens often carry claims to avoid a lookup. Keep them small, keep
nothing secret in them (a signed token is readable, not encrypted), and keep
their lifetime short enough that revocation can wait for expiry.

Jetleaf provides `JwtTokenProvider` for signed access and refresh tokens,
`OAuth2ResourceServer` for verifying bearer JWTs, and `OpaqueTokenIntrospector`
(with `DefaultOpaqueTokenIntrospector`) for opaque tokens. The access/refresh
split is built in: the `type` claim distinguishes the two, and a refresh token
is rejected as an authentication credential.

```dart title="lib/security/token_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class TokenConfiguration {
  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: 'a-long-random-signing-secret',
        issuer: 'https://auth.example.com',
        audience: 'orders-api',
      );
}

@Service()
class TokenService {
  TokenService(this._provider);

  final JwtTokenProvider _provider;

  String issueAccess(String subject, List<String> roles) =>
      _provider.generateAccessToken(subject: subject, roles: roles);

  String issueRefresh(String subject) =>
      _provider.generateRefreshToken(subject: subject);

  Future<JwtClaimsSet> verify(String token) => _provider.verifyToken(token);
}
```

### Introspect an opaque token

An opaque token has no readable claims, so the resource server asks the
authorization server. `DefaultOpaqueTokenIntrospector` implements RFC 7662 over
HTTP.

```dart title="lib/security/introspection.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
class IntrospectionConfiguration {
  @Pod()
  OpaqueTokenIntrospector opaqueTokenIntrospector() =>
      DefaultOpaqueTokenIntrospector(
        introspectionUri: Uri.parse('https://issuer.example.com/introspect'),
        clientId: 'orders-api',
        clientSecret: 'client-secret',
      );
}

@Service()
class OpaqueTokenVerifier {
  OpaqueTokenVerifier(this._introspector);

  final OpaqueTokenIntrospector _introspector;

  Future<String> verify(String bearerToken) async {
    final answer = await _introspector.introspect(bearerToken);
    if (!answer.active) {
      throw OAuth2AuthorizationException(
        'invalid_token',
        description: 'the authorization server rejected the token',
      );
    }
    return answer.subject ?? answer.clientId ?? 'unknown';
  }
}
```

## Revocation and logout

Revocation is where the models differ most.

- **Stateful session**: delete the record. Every later request with that
  identifier fails. Instant and complete.
- **Opaque token**: delete or mark the record. Same as a session.
- **Signed token**: the server cannot un-sign it. Options are a short lifetime,
  a denylist keyed by token id checked on each request, or rotating the signing
  key, which revokes every token at once.

Logout should do more than clear the client:

1. Delete the server-side session or token record.
2. Revoke the refresh token family.
3. Expire the cookie with an empty value and `Max-Age=0`.
4. Protect the logout request itself against CSRF, or an attacker can log the
   user out.
5. Offer "log out everywhere" for a password change or a suspected compromise.

```http title="200 OK (logout)"
HTTP/1.1 200 OK
Set-Cookie: __Host-session=; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=0
Set-Cookie: __Host-remember=; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=0
```

Change the password on any credential reset and revoke all sessions at the same
time. Otherwise an attacker who already holds a session keeps it after the
victim "fixes" the account.

In the web chain, `LogoutConfigurer` runs the logout handlers and clears the
configured cookies. Server-side records are removed with
`PersistentTokenRepository.removeUserTokens`; a signed token is revoked by a
short lifetime or by a denylist your application owns.

```dart title="lib/security/logout_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class LogoutConfiguration {
  @Pod()
  SecurityFilterChain logoutChain() => (HttpSecurity()
        ..logout((logout) {
          logout.logoutUrl('/logout');
          logout.deleteCookies(['JSESSIONID', 'remember-me']);
        })
        ..authorizeHttpRequests(
          (auth) => auth.anyRequest().authenticated(),
        ))
      .build();
}

@Service()
class RevocationService {
  RevocationService(this._sessions, this._remembered);

  final SessionRegistry _sessions;
  final PersistentTokenRepository _remembered;

  Future<void> revokeAll(String username) async {
    for (final session in _sessions.obtainAllSessions(username)) {
      session.expire();
      _sessions.removeSessionInformation(session.sessionId);
    }
    await _remembered.removeUserTokens(username);
  }
}
```

`HttpSecurity` is a web-layer type from `jetleaf_web_security`.

## Choosing a model

| Property | Server session | JWT access token | Opaque token |
| --- | --- | --- | --- |
| State lives | Server store | Inside the token | Server store |
| Revoke one token | Delete the record | Denylist or wait for expiry | Delete the record |
| Per-request cost | Store lookup | Signature check | Store lookup |
| Works across services without shared state | No | Yes | No, needs introspection |
| Carries claims | No, look them up | Yes | No, look them up |
| Size on the wire | Small cookie | Larger header | Small header |
| Readable by the client | No, if `HttpOnly` | Yes | No |

Use these rules to decide:

- **A first-party browser application** is usually best served by a stateful
  session in an `HttpOnly` cookie. It is simple, revocable, and the browser
  handles storage. If the front end must call an API, let a backend-for-frontend
  hold the tokens and talk to the API, so the browser never sees them.
- **A stateless API spread across services** benefits from short-lived signed
  access tokens, with a stateful refresh token for revocation.
- **A third-party API** should use OAuth 2.0 and OIDC rather than a custom token
  format. See [OAuth 2 and OIDC](./oauth2-and-oidc.md) and
  [JWT and JOSE](./jwt-and-jose.md).
- **A mobile or desktop client** stores refresh tokens in the platform keystore
  and keeps access tokens in memory.
- **When instant revocation matters**, such as admin actions or a compromised
  account, prefer a stateful record or a denylist, whatever the token format.
- **When you need to scale verification without a shared store**, accept that
  revocation waits for expiry and set the lifetime accordingly.

The table maps onto Jetleaf directly: `HttpSessionSecurityContextRepository`
for the server session, `JwtTokenProvider` for the JWT access token and
`OpaqueTokenIntrospector` for the opaque token.

`SessionCreationPolicy.stateless` installs `NullSecurityContextRepository`;
the other policies use `HttpSessionSecurityContextRepository`, and `always`
also adds a session-creation filter. `ifRequired` is the default for stateful
applications.

```dart title="lib/security/security_chains.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class SecurityChainConfiguration {
  /// Stateless API: no session is read or written.
  @Pod()
  SecurityFilterChain apiChain(OpaqueTokenIntrospector introspector) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..csrf((csrf) => csrf.disable())
            ..sessionManagement((session) => session
                .sessionCreationPolicy(SessionCreationPolicy.stateless))
            ..oauth2ResourceServer(
              (server) => server.opaqueToken(introspector),
            )
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().authenticated(),
            ))
          .build();

  /// Browser application: a session only when one is needed.
  @Pod()
  SecurityFilterChain browserChain(
    AuthenticationManager manager,
    UserDetailsService users,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/**'))
            ..authenticationManager(manager)
            ..sessionManagement((session) => session
                .sessionCreationPolicy(SessionCreationPolicy.ifRequired))
            ..rememberMe((remember) {
              remember.key('a-long-random-remember-me-key');
              remember.tokenValidity(const Duration(days: 14));
              remember.userDetailsService(users);
              remember.tokenRepository(InMemoryTokenRepositoryImpl());
            })
            ..logout((logout) {
              logout.logoutUrl('/logout');
              logout.deleteCookies(['JSESSIONID']);
            })
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().authenticated(),
            ))
          .build();
}
```

`HttpSecurity`, `SessionCreationPolicy` and `SecurityFilterChain` are web-layer
types from `jetleaf_web_security`; the context, token and encoder types stay in
`jetleaf_security`.

For the foundation, read [Security fundamentals](./security-fundamentals.md)
and [Threat model](./threat-model.md). For how credentials are proven in the
first place, read
[Credentials and factors](./credentials-and-factors.md). For the transport
that protects cookies and tokens on the wire, read
[Transport security](./transport-security.md). For the browser-specific risks
of cookie and script storage, read [Browser security](./browser-security.md).
