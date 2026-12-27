---
title: OAuth2 and OIDC
description: The four OAuth2 roles, the authorization-code flow with PKCE, and what OIDC adds.
---

# OAuth2 and OIDC

OAuth2 is a delegation framework: it lets a client obtain limited access to a protected resource on behalf of a resource owner, without handling that owner's credentials. OpenID Connect (OIDC) adds an identity layer on top, so a client can also learn who the user is and when they authenticated.

OAuth2 answers an authorization question ("what may this client do with this resource?"), not an authentication question ("who is this user?"). OIDC supplies the second answer with an ID token and a user-info endpoint. Mixing the two up is the source of many broken integrations.

The HTTP traces and JSON on this page are protocol illustrations. Each section also shows how the same idea is expressed with Jetleaf types in Dart you can compile. For the token format itself, read [JWT and JOSE](./jwt-and-jose.md).

## Roles

OAuth2 defines four roles. A single deployment can play more than one, but each role has distinct responsibilities.

| Role | Who it is | Holds | Main job |
| --- | --- | --- | --- |
| Resource owner | The user, service account, or organization that can grant access | The credentials used at the authorization server | Decides whether to delegate access |
| Client | The application requesting access | `client_id`, optionally a `client_secret` or private key | Starts flows, holds tokens, calls the resource server |
| Authorization server | The identity platform that authenticates owners and clients | Signing keys, client registry, consent, scopes | Issues access tokens, refresh tokens and ID tokens |
| Resource server | The API that protects the data | The ability to validate access tokens | Accepts a token and enforces what it allows |

Jetleaf names the roles directly. `OAuth2ClientRegistration` describes a client (its id, secret, redirect URI, scopes and provider endpoints), `OAuth2ProviderConfiguration` describes an authorization server's endpoints, and `OAuth2ResourceServer` is the resource-server side that verifies bearer tokens.

```dart title="lib/oauth2_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

/// Registers the client identity and its provider endpoints.
@Configuration()
class OAuth2Config {
  @Pod()
  OAuth2ClientRegistration googleRegistration() =>
      OAuth2ClientRegistration.google(
        clientId: 'my-client.apps.googleusercontent.com',
        clientSecret: 'secret',
        redirectUri: Uri.parse('https://app.example.com/callback'),
      );

  @Pod()
  OAuth2ClientRegistrationRepository registrationRepository(
    OAuth2ClientRegistration googleRegistration,
  ) =>
      InMemoryOAuth2ClientRegistrationRepository([googleRegistration]);
}
```

### Resource owner

The resource owner is the entity with authority over the resource. For a banking API it is the customer; for a machine-to-machine integration it may be the team that owns a service account. In the authorization-code flow, the owner interacts with the authorization server in a browser, logs in, and consents to the requested scopes.

The resource owner never hands their password to the client. That separation is the point of the framework. See [Credentials and factors](./credentials-and-factors.md) for what the owner proves during that login.

### Client

The client is the application that wants access. It has a registered `client_id`, one or more redirect URIs, and a set of allowed scopes.

- A **confidential client** can keep a secret, such as a backend service or a server-rendered web app. It authenticates to the token endpoint with a client secret, a signed assertion, or mutual TLS.
- A **public client** cannot keep a secret, such as a mobile app, a desktop app, or a single-page web app. Its binary or JavaScript is readable by the user, so any embedded secret is not a secret. Public clients rely on PKCE and exact redirect URI matching.

Calling a client "public" is a statement about its ability to keep credentials, not about the sensitivity of its users.

In Jetleaf, the client's authentication style is `OAuth2ClientAuthenticationMethod`: `clientSecretBasic`, `clientSecretPost`, or `none` for a public client. The preset registrations choose it for you; `OAuth2ClientRegistration.apple` and `.github` use `clientSecretPost`, and `.google` uses the default basic authentication.

### Authorization server

The authorization server authenticates the resource owner, authenticates confidential clients, collects consent, and issues tokens. It publishes authorization, token, introspection and revocation endpoints, plus discovery metadata and a JWKS. It defines which scopes exist and which clients may request them.

A framework or application commonly acts as a **resource server**, and sometimes as a **client** to another provider. It is not an authorization server unless it implements the whole issuing side: owner authentication, consent, client registry, token minting, key publication and revocation. Receiving and validating a token is not the same as issuing one.

### Resource server

The resource server holds the protected resource, an API in most deployments. It accepts an access token, validates it, and decides whether the request is allowed. It does not run the login flow and does not see the resource owner's password or the client's secret.

Validation means more than checking a signature: issuer, audience, expiry and scopes all matter. The details are in [JWT and JOSE](./jwt-and-jose.md).

## Flows

A grant type is the method a client uses to obtain a token. Each one fits a different kind of client and a different presence of the resource owner.

| Flow | Client type | Resource owner present | Use it for |
| --- | --- | --- | --- |
| Authorization code + PKCE | Public or confidential | Yes, in a browser | Web apps, mobile apps, desktop apps, CLIs that open a browser |
| Client credentials | Confidential | No | Service-to-service calls, background jobs |
| Device code | Public | Yes, on a second device | TVs, consoles, CLIs without a browser |
| Implicit | Public | Yes | Legacy; returns tokens in the redirect |
| Resource owner password | Confidential | Yes | Legacy; the client sees the password |

### Authorization code with PKCE

This is the default for anything that involves a user. The client sends the user to the authorization server, receives a short-lived authorization code, and exchanges that code at the token endpoint. The access token never travels through the browser redirect.

PKCE (Proof Key for Code Exchange, RFC 7636) binds the code to the client that requested it. The client generates a random `code_verifier`, hashes it into a `code_challenge`, and sends the challenge with the authorization request. When it redeems the code, it sends the original verifier, and the server checks the hash. A stolen code is useless without the verifier.

Jetleaf implements PKCE with `PkceGenerator` and its default, `DefaultPkceGenerator`, which returns a `PkceCode` carrying the verifier, the challenge and the `S256` method. The plain method is deliberately not offered.

```dart title="lib/login_flow.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

/// Wires the authorization-code flow with PKCE.
@Configuration()
class LoginConfig {
  @Pod()
  OAuth2ClientRegistration googleRegistration() =>
      OAuth2ClientRegistration.google(
        clientId: 'my-client.apps.googleusercontent.com',
        clientSecret: 'secret',
        redirectUri: Uri.parse('https://app.example.com/callback'),
      );

  @Pod()
  OAuth2AuthorizationStateStore authorizationStateStore() =>
      InMemoryOAuth2AuthorizationStateStore();

  @Pod()
  PkceGenerator pkceGenerator() => DefaultPkceGenerator();

  @Pod()
  OAuth2AuthorizationRequestBuilder authorizationRequestBuilder(
    OAuth2ClientRegistration googleRegistration,
    OAuth2AuthorizationStateStore authorizationStateStore,
    PkceGenerator pkceGenerator,
  ) =>
      OAuth2AuthorizationRequestBuilder(
        registration: googleRegistration,
        stateStore: authorizationStateStore,
        pkceGenerator: pkceGenerator,
        additionalParameters: const {'access_type': 'offline'},
      );

  @Pod()
  OAuth2AccessTokenResponseClient accessTokenResponseClient(
    OAuth2ClientRegistration googleRegistration,
  ) =>
      DefaultOAuth2AccessTokenResponseClient(
        idTokenValidator:
            DefaultOAuth2IdTokenValidator.forRegistration(googleRegistration),
      );
}

/// Starts the redirect and redeems the callback code.
@Service()
class LoginFlow {
  const LoginFlow(
    this._builder,
    this._stateStore,
    this._registration,
    this._tokenClient,
  );

  final OAuth2AuthorizationRequestBuilder _builder;
  final OAuth2AuthorizationStateStore _stateStore;
  final OAuth2ClientRegistration _registration;
  final OAuth2AccessTokenResponseClient _tokenClient;

  Future<OAuth2AuthorizationRequest> start() =>
      _builder.build(includeNonce: true);

  Future<OAuth2TokenResponse> finish({
    required String state,
    required String code,
  }) async {
    final stored = await _stateStore.consume(state);
    if (stored == null) {
      throw StateError('unknown or expired OAuth2 state');
    }
    return _tokenClient.exchangeAuthorizationCode(
      registration: _registration,
      code: code,
      codeVerifier: stored.codeVerifier,
      expectedNonce: stored.nonce,
    );
  }
}
```

```mermaid
sequenceDiagram
  participant U as Resource owner
  participant C as Client
  participant A as Authorization server
  participant R as Resource server
  U->>C: Start sign-in
  C->>A: /authorize with code_challenge and state
  A->>U: Authenticate and consent
  U->>A: Approve scopes
  A-->>C: Redirect with code and state
  C->>A: /token with code and code_verifier
  A-->>C: Access, refresh and ID tokens
  C->>R: Bearer access token
  R-->>C: Protected resource
```

*The browser carries only the code; the tokens come back over the client's direct connection to the authorization server.*

A full HTTP trace, with values abbreviated:

```http title="Authorization code with PKCE"
GET /authorize?response_type=code
    &client_id=orders-web
    &redirect_uri=https%3A%2F%2Fapp.example.com%2Fcallback
    &scope=openid%20orders%3Aread
    &state=9f1c2b7e
    &nonce=4d8a0f61
    &code_challenge=Q1w2E3r4T5y6U7iO9p0aS1d2F3g4H5j6K7l8Z9x0C1v
    &code_challenge_method=S256
Host: auth.example.com

HTTP/1.1 302 Found
Location: https://auth.example.com/login?request_uri=urn%3Aietf%3Aparams%3Aoauth%3Arequest_uri%3A6f1d

... after the user authenticates and consents ...

HTTP/1.1 302 Found
Location: https://app.example.com/callback?code=SplxlOBeZQQYbYS6WxSbIA
    &state=9f1c2b7e

POST /token HTTP/1.1
Host: auth.example.com
Content-Type: application/x-www-form-urlencoded

grant_type=authorization_code
&code=SplxlOBeZQQYbYS6WxSbIA
&redirect_uri=https%3A%2F%2Fapp.example.com%2Fcallback
&client_id=orders-web
&code_verifier=dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk

HTTP/1.1 200 OK
Content-Type: application/json
Cache-Control: no-store
```

Rules that make this flow safe:

- **Generate a fresh `state`** per request and compare it on the callback. It binds the response to the browser session and blocks login CSRF.
- **Use `nonce` with OIDC**, store it, and check it inside the ID token.
- **Use S256, not `plain`**, for the code challenge. `plain` only helps when the code is intercepted without the request.
- **Match redirect URIs exactly.** No wildcards, no open redirects. A loose redirect URI sends codes to an attacker.
- **Treat the code as single-use and short-lived.** The server invalidates it after redemption and binds it to the client, redirect URI and verifier.
- **Keep tokens off the redirect.** The code goes through the browser; the tokens come back in the token response.
- **Authenticate confidential clients** at the token endpoint in addition to PKCE.

### Client credentials

The client acts as itself, with no resource owner. It authenticates to the token endpoint and receives an access token for its own identity.

```http title="Client credentials"
POST /token HTTP/1.1
Host: auth.example.com
Authorization: Basic b3JkZXJzLXdvcmtlcjpTM2NyZXQ
Content-Type: application/x-www-form-urlencoded

grant_type=client_credentials&scope=orders%3Aread%20orders%3Awrite
```

Use it for service-to-service calls, scheduled jobs and daemons. The token represents the service, not a user, so do not use it where an audit trail must name a person. Keep the client secret out of source control and rotate it. Prefer `private_key_jwt` or mutual TLS when the authorization server supports them, because a secret is replayable if leaked.

### Device code

For devices that cannot display a browser or accept a keyboard, such as a TV or a CLI over SSH, the device starts the flow and the user finishes it on a phone or laptop.

1. The device posts its `client_id` and `scope` to the device authorization endpoint.
2. The server returns a `device_code`, a short `user_code`, a `verification_uri`, an `expires_in` and a polling `interval`.
3. The device shows the code and URL.
4. The user opens the URL on another device, signs in, and approves.
5. The device polls the token endpoint with `grant_type=urn:ietf:params:oauth:grant-type:device_code` and its `device_code`.

The poll returns `authorization_pending` until the user decides, `slow_down` if the device polls too fast, `access_denied` if the user refuses, and `expired_token` after the deadline. Back off on `slow_down` by the returned interval. The device never sees the user's credentials.

### Why implicit and password grants are avoided

Both flows predate PKCE and the current guidance, and both put credentials where they should not be.

**Implicit** (`response_type=token`) returns the access token directly in the redirect fragment. The token lands in browser history, can leak through scripts on the page, and cannot be bound to the client. There is no code exchange, so there is no place to apply PKCE or client authentication, and no refresh token in the original design. The authorization code flow with PKCE gives the same user experience with a far smaller exposure.

**Resource owner password** sends the user's username and password to the client, which forwards them to the token endpoint. The client sees the password, so it can impersonate the user forever and a compromise of the client compromises the account. It defeats multi-factor authentication and federation, because the client must collect the raw factor. Use it only for migrating a legacy system, and move to a redirect-based flow.

OAuth 2.1 removes both grants, requires PKCE for the authorization-code flow, and requires exact redirect URI matching. If a provider still offers them, prefer the code flow.

## Tokens: access, refresh, ID

The three tokens have different audiences and different rules.

| Token | Issued to | Presented to | Lifetime | Contents | Treat it as |
| --- | --- | --- | --- | --- | --- |
| Access | Client | Resource server | Minutes | Scopes, subject, audience, expiry; opaque or JWT | A bearer capability for one API |
| Refresh | Client | Authorization server | Days to months | Opaque handle, or a JWT with its own rules | A long-lived credential, never sent to an API |
| ID | Client | Client | Minutes | OIDC claims: `iss`, `sub`, `aud`, `exp`, `iat`, `auth_time`, `nonce` | Proof of the user's authentication, not an API credential |

An access token is for the resource server. It may be a JWT or an opaque string; either way, the resource server validates it and enforces its scopes. It is not proof of who the user is to the client, and it must not be forwarded to unrelated services.

A refresh token is for the token endpoint only. It gets a new access token, and often a new refresh token. It must be stored more carefully than an access token because it lives longer. Rotate it on every use and detect reuse: if an old refresh token appears after rotation, the authorization server revokes the family and forces re-authentication. Bind it to the client and never expose it to JavaScript or to the resource server.

An ID token is for the client. It describes the authentication event and the user, with `aud` equal to the client's `client_id`. Validate it as an OIDC token: issuer, audience, expiry, nonce, and signature. Do not send it to an API as an access token, and do not authorize API calls from its claims. The audience check alone should stop that misuse, since the API is not the client.

A token response carries all three:

```json title="POST /token response"
{
  "access_token": "eyJhbGciOiJSUzI1NiIsImtpZCI6IjIwMjYtMDMifQ.eyJpc3MiOiJodHRwczovL2F1dGguZXhhbXBsZS5jb20iLCJzdWIiOiJ1c2VyLTE4NDIiLCJhdWQiOiJvcmRlcnMtYXBpIiwic2NvcGUiOiJvcmRlcnM6cmVhZCIsImV4cCI6MTc2NzIyNTYwMH0.c2ln",
  "token_type": "Bearer",
  "expires_in": 900,
  "refresh_token": "v1.Mf9xQ2h...opaque...",
  "id_token": "eyJhbGciOiJSUzI1NiJ9.eyJpc3MiOiJodHRwczovL2F1dGguZXhhbXBsZS5jb20iLCJzdWIiOiJ1c2VyLTE4NDIiLCJhdWQiOiJvcmRlcnMtd2ViIiwibm9uY2UiOiI0ZDhhMGY2MSIsImF1dGhfdGltZSI6MTc2NzIxOTgwMH0.c2ln",
  "scope": "openid orders:read"
}
```

`expires_in` is a hint in seconds. The resource server still checks `exp` in the token; it does not trust the client's clock. `token_type` is `Bearer` for ordinary tokens, or `DPoP` for sender-constrained ones.

Jetleaf models the exchange result as `OAuth2TokenResponse`, which keeps `accessToken`, `tokenType`, `expiresIn`, `refreshToken`, `scopes`, `idToken` and `issuedAt`, so you compute expiry from `issuedAt + expiresIn`. `OidcIdToken` wraps a verified ID token and exposes `obtainSubject()`, `obtainIssuer()`, `obtainEmail()`, `obtainEmailVerified()`, `obtainFullName()`, `obtainNonce()` and `obtainAuthorizedParty()`.

```dart title="lib/token_response_parser.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

/// Parses a token-endpoint reply and computes its expiry.
@Service()
class TokenResponseParser {
  const TokenResponseParser();

  OAuth2TokenResponse parse(Map<String, Object?> json) =>
      OAuth2TokenResponse.fromJson(json);

  DateTime? expiresAt(OAuth2TokenResponse response) {
    final lifetime = response.expiresIn;
    return lifetime == null ? null : response.issuedAt.add(lifetime);
  }
}
```

A provider ID token is verified against that provider's JWKS, issuer and your client id. `GoogleOAuth2Provider`, `AppleOAuth2Provider` and `GitHubOAuth2Provider` each pin those values; the first two verify OIDC ID tokens, while GitHub exchanges an access token for a user profile.

```dart title="lib/id_token_verifier.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

/// Wires the Google ID-token verifier.
@Configuration()
class OidcConfig {
  @Pod()
  GoogleOAuth2Provider googleProvider() => GoogleOAuth2Provider(
        clientId: 'my-client.apps.googleusercontent.com',
      );
}

/// Checks a provider ID token and keeps the authenticated user.
@Service()
class IdTokenVerifier {
  const IdTokenVerifier(this._google);

  final GoogleOAuth2Provider _google;

  Future<OAuth2AuthenticationToken> verify(
    String idToken, {
    required String nonce,
  }) =>
      _google.authenticateIdToken(idToken, expectedNonce: nonce);
}
```

## Scopes are not roles

A scope is a delegated permission: it describes what a client may do with a resource, as approved by the resource owner and the authorization server. A role is an attribute of a principal inside your application: what a user is allowed to do because of who they are or what your policy grants them.

| | Scope | Role |
| --- | --- | --- |
| Granted by | Authorization server, during consent | Your application's policy or directory |
| Describes | What a client may do | What a principal may do |
| Example | `orders:read`, `orders:write`, `openid`, `profile` | `ADMIN`, `SUPPORT`, `CUSTOMER` |
| Carried in | Access token (and consent screen) | Application database, directory, or a claim your app maps |
| Lifetime | The token's lifetime | The principal's membership |
| Typical check | Does the token allow this operation on this API? | Is this user allowed to perform it? |

A token with `scope=orders:read` allows reading orders. It says nothing about whether the user is an administrator. A token with a `roles=ADMIN` claim still should not allow a write when the scope is read-only. Check both, in that order: the token must be valid for the API and the operation (scope), and the principal must be authorized for the resource (policy).

The `openid` scope is special in OIDC: requesting it asks for an ID token. `profile`, `email` and `address` request specific claims. `offline_access` asks for a refresh token in some providers. These are still scopes, not roles.

Map scopes to operations in one place. Do not scatter string comparisons like `scope.contains('admin')` through handlers. See [Access control models](./access-control-models.md) for how scope checks combine with role and attribute checks.

Jetleaf does the mapping in one place too. `OAuth2ResourceServer.extractAuthorities` turns `scope` (or `scp`) into `SCOPE_<value>` authorities and adds `roles` verbatim; `OAuth2TokenIntrospection.authorities` does the same for an introspection answer.

```dart title="lib/authority_mapper.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

/// Verifies bearer tokens with the issuer's published keys.
@Configuration()
class ResourceServerConfig {
  @Pod()
  OAuth2ResourceServer resourceServer() =>
      OAuth2ResourceServer.withJwkSetUri(
        Uri.parse('https://issuer.example.com/jwks'),
        expectedIssuer: 'https://issuer.example.com',
        expectedAudience: 'orders-api',
      );
}

/// Maps scopes and roles to authorities in one place.
@Service()
class AuthorityMapper {
  const AuthorityMapper(this._resourceServer);

  final OAuth2ResourceServer _resourceServer;

  Set<String> authoritiesOf(JwtClaimsSet claims) => _resourceServer
      .extractAuthorities(claims)
      .map((authority) => authority.obtainAuthority())
      .toSet();
}
```

## Resource server vs client responsibilities

A service can be a resource server, a client, or both. The roles stay separate even when one process plays them.

| Concern | Client | Resource server |
| --- | --- | --- |
| Starts a login flow | Yes | No |
| Holds a client secret | Confidential clients only | No, unless it is also a client |
| Receives an authorization code | Yes | No |
| Redeems a code or refresh token | Yes, at the token endpoint | No |
| Stores refresh tokens | Yes | No |
| Validates access tokens | No | Yes, on every request |
| Checks scopes | No, except for its own downstream calls | Yes |
| Serves the protected resource | No | Yes |
| Validates ID tokens | Yes, if it uses OIDC | No, an ID token is not an API credential |

A Jetleaf application is commonly a resource server. It receives `Authorization: Bearer`, verifies the token, maps the subject and scopes to a principal, and authorizes the request. It can also be a client when it calls another service: then it obtains its own token, by client credentials or by token exchange, and follows the client rules for that call. It is still not the authorization server, because it does not authenticate the user or issue tokens to other clients.

Keep the two roles' tokens apart. An incoming access token is not a credential for calling downstream; use a token obtained for that downstream audience. Passing the incoming token through is a confused-deputy pattern, because the downstream service cannot tell who the token was meant for unless it checks the audience.

```dart title="lib/orders_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web/annotation.dart';

/// Turns a bearer header into an authenticated principal.
@RestController('/orders')
class OrdersController {
  const OrdersController(this._resourceServer);

  final OAuth2ResourceServer _resourceServer;

  @GetMapping(path: '/me')
  Future<Map<String, Object?>> me(
    @RequestHeader(value: 'Authorization') String authorization,
  ) async {
    final token = authorization.startsWith('Bearer ')
        ? authorization.substring(7)
        : authorization;
    final authentication = await _resourceServer.authenticateBearer(token);
    return {
      'name': authentication.obtainName(),
      'authorities': authentication
          .obtainAuthorities()
          .map((authority) => authority.obtainAuthority())
          .toList(),
    };
  }
}
```

The HTTP filter that places this provider in a request chain belongs to the web layer in `jetleaf_web_security`.

## Introspection and revocation

Resource servers validate access tokens locally (signature and claims) or by asking the authorization server (introspection). Each approach trades latency against freshness.

**Introspection** (RFC 7662) lets a protected resource ask the authorization server about a token. The caller authenticates as a client, and the response says whether the token is active and what it allows. It is the usual choice for opaque tokens, and for cases where a revoked token must stop working immediately.

```http title="POST /introspect"
POST /introspect HTTP/1.1
Host: auth.example.com
Authorization: Basic b3JkZXJzLWFwaTpTM2NyZXQ
Content-Type: application/x-www-form-urlencoded

token=eyJhbGciOiJSUzI1NiIsImtpZCI6IjIwMjYtMDMifQ.eyJzdWIiOiJ1c2VyLTE4NDIifQ.c2ln
&token_type_hint=access_token
```

```json title="Introspection response"
{
  "active": true,
  "scope": "orders:read",
  "client_id": "orders-web",
  "username": "ada@example.com",
  "token_type": "Bearer",
  "exp": 1767225600,
  "iat": 1767222000,
  "nbf": 1767222000,
  "sub": "user-1842",
  "aud": "orders-api",
  "iss": "https://auth.example.com",
  "jti": "3f9c1a7e"
}
```

Read the response carefully:

- `active: false` means the token is unknown, expired, revoked, or not valid for the caller. The spec deliberately does not say which.
- `active: true` does not mean the token is valid for *your* API. Check `aud`, `scope`, `iss` and `exp` yourself.
- Introspection is a network call with the token in it. Authenticate the endpoint, use TLS, and cache the result no longer than the token's remaining lifetime and your revocation tolerance allow.
- Never expose the introspection endpoint publicly without client authentication, or it becomes an oracle for probing tokens.

**Revocation** (RFC 7009) lets a client tell the authorization server to invalidate a token, usually at sign-out or when a refresh token is compromised.

```http title="POST /revoke"
POST /revoke HTTP/1.1
Host: auth.example.com
Authorization: Basic b3JkZXJzLXdlYjpTM2NyZXQ
Content-Type: application/x-www-form-urlencoded

token=v1.Mf9xQ2h...opaque...&token_type_hint=refresh_token
```

The server answers `200 OK` even when the token is unknown, so an attacker cannot use the endpoint to test whether a token exists. Revoking a refresh token stops new access tokens but does not necessarily invalidate access tokens already issued. A self-contained JWT stays valid until `exp` unless the resource server checks a denylist or introspects. Size access-token lifetimes to that gap.

| Approach | Latency | Freshness | Works with opaque tokens | Cost |
| --- | --- | --- | --- | --- |
| Local JWT validation | No network hop | Until `exp`; revocation lags | No | Key distribution and clock handling |
| Introspection | One call per token, or cached | Near-immediate | Yes | Authorization server load and availability |
| Denylist by `jti` | One cache lookup | Near-immediate | Yes | Shared storage and cleanup |

For a deployment that must revoke quickly, combine short access tokens with refresh-token rotation and a denylist. For one that can tolerate minutes of lag, local validation is enough.

An opaque token carries no readable claims, so `DefaultOpaqueTokenIntrospector`
asks the authorization server through `OAuth2TokenIntrospection`. Reject an
inactive or expired answer before trusting any field. To revoke a token,
`DefaultOAuth2TokenRevocationClient` posts it to the provider's revocation
endpoint.

```dart title="lib/opaque_token_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

/// Wires introspection and revocation against one authorization server.
@Configuration()
class OpaqueTokenConfig {
  @Pod()
  OpaqueTokenIntrospector opaqueTokenIntrospector() =>
      DefaultOpaqueTokenIntrospector(
        introspectionUri: Uri.parse('https://auth.example.com/introspect'),
        clientId: 'orders-api',
        clientSecret: 'secret',
      );

  @Pod()
  OAuth2TokenRevocationClient tokenRevocationClient() =>
      DefaultOAuth2TokenRevocationClient();
}

/// Rejects inactive tokens and revokes refresh tokens at sign-out.
@Service()
class OpaqueTokenService {
  const OpaqueTokenService(this._introspector, this._revocationClient);

  final OpaqueTokenIntrospector _introspector;
  final OAuth2TokenRevocationClient _revocationClient;

  Future<OAuth2TokenIntrospection> inspect(String token) async {
    final introspection = await _introspector.introspect(token);
    if (!introspection.active || introspection.isExpired()) {
      throw StateError('token is not active');
    }
    return introspection;
  }

  Future<void> revoke(
    OAuth2ClientRegistration registration,
    String refreshToken,
  ) =>
      _revocationClient.revoke(
        registration: registration,
        token: refreshToken,
        tokenTypeHint: 'refresh_token',
      );
}
```

Whatever the choice, keep the token flow on TLS, as described in [Transport security](./transport-security.md), and handle the browser-specific storage and redirect risks in [Browser security](./browser-security.md). For the abuse side of login and token endpoints, see [Abuse prevention](./abuse-prevention.md), and for the threat model behind these decisions, [Threat model](./threat-model.md).
