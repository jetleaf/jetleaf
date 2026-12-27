---
title: OAuth2 client engine
description: Registration, authorization requests with PKCE and state, token exchange, authorized-client storage, ID-token validation and revocation.
---

# OAuth2 client engine

The OAuth2 client engine runs the outbound half of OAuth2 and OpenID Connect:
your application is the client that redirects a user, redeems an authorization
code and keeps the resulting tokens. It is not the resource server. When a token
arrives at your API, the verification path is covered in
[OAuth2 and OIDC](../oauth2-oidc.md). Use this page when Jetleaf has to obtain
and hold tokens from a provider.

| Concern | Client engine | Resource server |
| --- | --- | --- |
| Direction | Your app calls the provider | A caller presents a token to your app |
| Main entry point | `OAuth2AccessTokenResponseClient` | `OAuth2ResourceServer` |
| Credentials it handles | Authorization code, access token, refresh token, ID token | Bearer access token |
| Storage | `OAuth2AuthorizedClientRepository` | None; the request carries the token |

The background protocol model is in
[OAuth2 and OIDC concepts](../concepts/oauth2-and-oidc.md).

## Client registration

A registration is the static identity of one client at one provider. It carries
the registration id used to look it up, the client id and secret, the redirect
URI, the grant, the requested scopes, the provider endpoints and the
authentication method. It holds no per-user state; tokens for a user belong in
an authorized-client repository.

```dart title="lib/oauth2_registration_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
final class OAuth2RegistrationConfig {
  @Pod()
  OAuth2ClientRegistrationRepository clientRegistrations() =>
      InMemoryOAuth2ClientRegistrationRepository([
        OAuth2ClientRegistration.google(
          clientId: 'web-client.apps.googleusercontent.com',
          clientSecret: 'the-client-secret',
          redirectUri: Uri.parse('https://app.example.com/login/oauth2/code/google'),
        ),
        OAuth2ClientRegistration.github(
          clientId: 'github-client-id',
          clientSecret: 'github-client-secret',
          redirectUri: Uri.parse('https://app.example.com/login/oauth2/code/github'),
        ),
      ]);
}
```

`InMemoryOAuth2ClientRegistrationRepository` indexes the registrations by
`registrationId` and rejects a duplicate id with an `IllegalArgumentException`
instead of silently replacing the earlier entry. Implement
`OAuth2ClientRegistrationRepository` when registrations come from a database, a
secrets manager or tenant configuration. The contract is one method,
`findByRegistrationId`, which returns `null` for an unknown id and never throws
for a simple miss.

### Provider presets

`OAuth2ProviderConfiguration` describes the endpoints and identity of a
provider. Only the authorization URI and the token URI are always required.

| Preset | Endpoints filled in | Registration factory defaults |
| --- | --- | --- |
| `OAuth2ProviderConfiguration.google()` | Authorization, token, JWK set, issuer, user info, revocation | `OAuth2ClientRegistration.google` requests `openid`, `email`, `profile`; adds `access_type=offline` |
| `OAuth2ProviderConfiguration.apple()` | Authorization, token, JWK set, issuer, revocation | `OAuth2ClientRegistration.apple` requests `name`, `email`; uses `clientSecretPost`; adds `response_mode=form_post` |
| `OAuth2ProviderConfiguration.github()` | Authorization, token, user info | `OAuth2ClientRegistration.github` requests `read:user`; uses `clientSecretPost` |

GitHub is not an OIDC provider: its preset has no issuer and no JWK set URI,
because its user profile comes from the user-info endpoint. Apple's client
secret is a signed JWT rather than a static string, and the registration sends
whatever value you give it. The issuer and JWK set for Google and Apple come
from the provider classes, so the client and resource sides of the same
provider cannot drift apart.

### Grant types and authentication methods

`AuthorizationGrantType` is the wire value sent as `grant_type`:

| Value | Wire name | Use |
| --- | --- | --- |
| `authorizationCode` | `authorization_code` | Redirect-based user login; the default |
| `refreshToken` | `refresh_token` | Exchange a stored refresh token for a new access token |
| `clientCredentials` | `client_credentials` | Machine-to-machine calls with no user principal |

`OAuth2ClientAuthenticationMethod` decides how the client proves itself at the
token, introspection or revocation endpoint:

| Value | Wire form | When |
| --- | --- | --- |
| `clientSecretBasic` | `Authorization: Basic` header | Confidential clients; the default |
| `clientSecretPost` | `client_id` and `client_secret` body fields | Providers that reject the Basic header |
| `none` | `client_id` body field only | Public clients with no secret |

A public client sets `clientSecret` to an empty string and uses `none`. Pair
that with PKCE, described below.

## The authorization request

`OAuth2AuthorizationRequestBuilder` performs the bookkeeping for the redirect:

1. It generates a fresh `state`, a PKCE verifier and challenge, and, when
   asked, an OIDC nonce.
2. It stores an `OAuth2AuthorizationState` carrying the PKCE verifier and the
   nonce in an `OAuth2AuthorizationStateStore`.
3. It composes the authorization URI. Reserved parameters (`response_type`,
   `client_id`, `redirect_uri`, `scope`, `state`, `code_challenge`,
   `code_challenge_method`, `nonce`) always win over additional parameters and
   over the provider's configured parameters.

```dart title="lib/oauth2_login_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class OAuth2LoginService {
  OAuth2LoginService(this._registrations, this._states, this._pkce);

  final OAuth2ClientRegistrationRepository _registrations;
  final OAuth2AuthorizationStateStore _states;
  final PkceGenerator _pkce;

  Future<OAuth2AuthorizationRequest?> begin(String registrationId) async {
    final registration =
        await _registrations.findByRegistrationId(registrationId);
    if (registration == null) return null;

    return OAuth2AuthorizationRequestBuilder(
      registration: registration,
      stateStore: _states,
      pkceGenerator: _pkce,
    ).build(includeNonce: true);
  }
}
```

Redirect the user agent to `request.authorizationUri`, and keep nothing else
from the request: the state store already holds what the callback needs. The
builder throws `IllegalStateException` when the registration's grant is not
`authorizationCode`, so a registration configured for `clientCredentials`
fails before a redirect is built.

### State store

The `state` parameter is an opaque anti-CSRF value. The provider echoes it on
the callback, and the application looks it up in the store. An
`OAuth2AuthorizationState` records the state value, the registration id, the
redirect URI that was sent, the PKCE verifier, the OIDC nonce, the creation
instant and an optional time to live.

`OAuth2AuthorizationStateStore` has two methods. `save` stores a state,
replacing an entry with the same value. `consume` returns the state and removes
it, even when it is expired, so a replayed `state` can never succeed. The
default `InMemoryOAuth2AuthorizationStateStore` discards expired entries on
every save, but its map is not synchronized. Use a shared store when callbacks
may be handled by another process.

:::caution
Consume the state exactly once, before exchanging the code. Do not read it,
exchange the code, and remove it later; the window between those steps is what
a replay attack uses.
:::

The builder's `stateTimeToLive` defaults to five minutes. A state without a
lifetime never expires on its own, so the store must still bound its size.

### PKCE S256

PKCE (Proof Key for Code Exchange, RFC 7636) binds the authorization request to
the token request. The client sends only the `codeChallenge` on the redirect,
keeps the `codeVerifier` locally, and sends the verifier when it redeems the
code. An attacker who intercepts the authorization response cannot redeem the
code without the verifier.

`DefaultPkceGenerator` uses `Random.secure` and SHA-256. Its verifier is the
unpadded base64url encoding of `entropyBytes` random bytes, 32 by default and
allowed between 32 and 96, and its challenge is the unpadded base64url SHA-256
digest of the ASCII verifier. `PkceCode.S256` is the only method it produces;
the plain method is deliberately not offered because it gives no protection if
the authorization request leaks.

PKCE is mandatory for public clients, which have no client secret, and the
builder enables it by default for every client. Disable it with
`build(usePkce: false)` only for a provider that cannot handle PKCE.

```dart title="lib/app_pkce_generator.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Component()
final class AppPkceGenerator implements PkceGenerator {
  const AppPkceGenerator();

  @override
  PkceCode generate() => DefaultPkceGenerator(entropyBytes: 64).generate();
}
```

Inject `AppPkceGenerator` into `OAuth2LoginService` as `PkceGenerator` to use it.
Whatever generator you choose, its verifier is stored with the state and must
be sent back on redemption.

## Token exchange and refresh

`OAuth2AccessTokenResponseClient` turns a code or a refresh token into an
`OAuth2TokenResponse`. The default HTTP implementation posts
`application/x-www-form-urlencoded` to the provider's token URI with
`Accept: application/json`, applies the registration's client authentication,
and accepts both JSON and form-encoded replies. A protocol error, an unreadable
body or a transport failure becomes an `OAuth2AuthorizationException`; no Dart
core exception escapes.

The services on this page receive their collaborators as pods. Register the
default implementations once:

```dart title="lib/oauth2_client_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
final class OAuth2ClientConfig {
  @Pod()
  OAuth2AuthorizationStateStore authorizationStateStore() =>
      InMemoryOAuth2AuthorizationStateStore();

  @Pod()
  OAuth2AuthorizedClientRepository authorizedClients() =>
      InMemoryOAuth2AuthorizedClientRepository();

  @Pod()
  OAuth2AccessTokenResponseClient accessTokenResponseClient() =>
      DefaultOAuth2AccessTokenResponseClient();

  @Pod()
  OAuth2TokenRevocationClient tokenRevocationClient() =>
      DefaultOAuth2TokenRevocationClient();
}
```

Replace the in-memory stores with shared or persistent implementations before
running more than one process. The HTTP clients accept an `http.Client`, so you
can also supply a proxy-aware, retrying or mTLS-capable transport.

The callback does three things in order: consume the state, exchange the code
with the stored verifier and nonce, and save the authorized client.

```dart title="lib/oauth2_callback_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class OAuth2CallbackService {
  OAuth2CallbackService(
    this._registrations,
    this._states,
    this._tokens,
    this._clients,
  );

  final OAuth2ClientRegistrationRepository _registrations;
  final OAuth2AuthorizationStateStore _states;
  final OAuth2AccessTokenResponseClient _tokens;
  final OAuth2AuthorizedClientRepository _clients;

  Future<OAuth2AuthorizedClient> complete({
    required String code,
    required String echoedState,
    required String principalName,
  }) async {
    final state = await _states.consume(echoedState);
    if (state == null) {
      throw OAuth2AuthorizationException(
        'invalid_request',
        description: 'Unknown, expired or replayed state',
      );
    }

    final registration =
        await _registrations.findByRegistrationId(state.registrationId);
    if (registration == null ||
        registration.redirectUri != state.redirectUri) {
      throw OAuth2AuthorizationException(
        'invalid_request',
        description: 'State does not match a registered redirect',
      );
    }

    final response = await _tokens.exchangeAuthorizationCode(
      registration: registration,
      code: code,
      codeVerifier: state.codeVerifier,
      redirectUri: state.redirectUri,
      expectedNonce: state.nonce,
    );

    final authorized = OAuth2AuthorizedClient(
      registration: registration,
      principalName: principalName,
      accessToken: response.toAccessToken(),
      refreshToken: response.toRefreshToken(),
    );
    await _clients.save(authorized);
    return authorized;
  }
}
```

When the response client was constructed with an `idTokenValidator`,
`expectedNonce` is forwarded to it, and `expectedAuthorizedParty` defaults to
the registration's client id. The response exposes `accessToken`, `tokenType`,
`expiresIn`, `refreshToken`, `scopes`, `idToken`, `issuedAt` and
`obtainExpiresAt()`, plus `toAccessToken()` and `toRefreshToken()`.

Refresh is the same client with a different grant. When the server does not
rotate the refresh token, the returned response keeps the one you sent, so you
can persist it unchanged; when it does rotate, the new value replaces the old.

```dart title="lib/oauth2_token_refresh_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class OAuth2TokenRefreshService {
  OAuth2TokenRefreshService(this._tokens, this._clients);

  final OAuth2AccessTokenResponseClient _tokens;
  final OAuth2AuthorizedClientRepository _clients;

  Future<OAuth2AuthorizedClient?> refresh(
    String registrationId,
    String principalName,
  ) async {
    final stored = await _clients.load(registrationId, principalName);
    final refreshToken = stored?.refreshToken;
    if (stored == null || refreshToken == null) return null;

    final response = await _tokens.refreshAccessToken(
      registration: stored.registration,
      refreshToken: refreshToken.tokenValue,
    );

    final renewed = stored.withTokens(
      accessToken: response.toAccessToken(),
      refreshToken: response.toRefreshToken(),
    );
    await _clients.save(renewed);
    return renewed;
  }
}
```

`withTokens` keeps the existing refresh token when the argument is `null`, so a
non-rotating server does not erase the stored value.

:::warning
Store refresh tokens on the server, in the authorized-client repository,
never in browser storage or a client-readable cookie. A refresh token is a
long-lived credential that can mint new access tokens; encrypt the store at
rest and remove the entry on logout.
:::

## Authorized clients

An authorized client is the state of one registration for one principal. It
bundles the registration, the principal name, an `OAuth2AccessToken` and an
optional `OAuth2RefreshToken`. It is immutable; a refresh produces a new object
through `withTokens`.

Both token wrappers keep the raw token value out of equality and hashing, so an
accidental log of an equal object does not reveal the credential.
`OAuth2AccessToken.expiresAt` is `null` when the server omitted `expires_in`,
and `isExpired` then returns `false`: absence of a lifetime is not proof of
expiry. `isValid` is its negation, and both accept `clockSkew`.

### Repository

`OAuth2AuthorizedClientRepository` is keyed by registration id and principal
name.

| Method | Contract |
| --- | --- |
| `load(registrationId, principalName)` | Returns the stored client, or `null`; never throws for a miss |
| `save(client)` | Replaces any existing entry for the same pair |
| `remove(registrationId, principalName)` | Removes an entry; removing an unknown entry is a no-op |

```dart title="lib/oauth2_session_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class OAuth2SessionService {
  OAuth2SessionService(this._clients);

  final OAuth2AuthorizedClientRepository _clients;

  Future<OAuth2AccessToken?> accessToken(
    String registrationId,
    String principalName,
  ) async {
    final stored = await _clients.load(registrationId, principalName);
    final token = stored?.accessToken;
    if (token == null || token.isExpired()) return null;
    return token;
  }

  Future<void> forget(String registrationId, String principalName) =>
      _clients.remove(registrationId, principalName);
}
```

`InMemoryOAuth2AuthorizedClientRepository` is suitable for tests and
single-process applications only: its map is not synchronized and does not
survive a restart. Implement the contract over an HTTP session, a database or a
distributed cache for anything else. The stored refresh token is the reason
this repository must be a trusted server-side store.

## ID-token validation

When the token response includes an `id_token`, validate it before trusting its
claims. `DefaultOAuth2IdTokenValidator` composes two existing policies:

- `JwtValidator` checks `exp`, `nbf` and `iat` when present, the expected
  issuer and the expected audience.
- `OidcIdTokenValidator` checks the nonce and the authorized party (`azp`). A
  token that carries a nonce is rejected when none is expected, and a token
  without one is rejected when one is expected. A multi-valued `aud` requires
  an `azp`.

`DefaultOAuth2IdTokenValidator.forRegistration` builds the policy for one
registration: the provider's issuer becomes the expected `iss` when the
provider publishes one, the client id becomes the expected `aud`, and expiry is
required.

```dart title="lib/oauth2_id_token_check.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class OAuth2IdTokenCheck {
  const OAuth2IdTokenCheck();

  Future<bool> isValid(
    OAuth2ClientRegistration registration,
    String idToken, {
    String? expectedNonce,
  }) async {
    final validator =
        DefaultOAuth2IdTokenValidator.forRegistration(registration);
    final result = await validator.validate(
      idToken,
      expectedNonce: expectedNonce,
      expectedAuthorizedParty: registration.clientId,
    );
    return !result.hasErrors();
  }
}
```

The validator reports failures instead of throwing: the result carries an
`errors` list of `OAuth2Error` values, and `hasErrors()` tells you whether any
check failed. Without a `jwtDecoder`, only the payload is decoded for these
policy checks. That is sufficient for a token received directly from the token
endpoint over TLS, but pass a decoder when the token could have been relayed by
an untrusted party, so the signature, algorithm and key checks run first. For
the decoder and claim policy themselves, see [JWT](../jwt.md) and
[Claims and validation](./claims-and-validation.md).

## Revocation

`OAuth2TokenRevocationClient` asks the authorization server to revoke an access
or refresh token (RFC 7009). The default HTTP implementation posts `token` and
an optional `token_type_hint` to the provider's revocation URI, using the same
client authentication as the token request. Any `2xx` answer is success.

Revocation is best effort: a server may answer `200` for a token it never
issued, so success means the request was accepted, not that the token existed.
It is still worth doing on logout, because it shortens the life of a stolen
token.

```dart title="lib/oauth2_logout_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class OAuth2LogoutService {
  OAuth2LogoutService(this._clients, this._revocation);

  final OAuth2AuthorizedClientRepository _clients;
  final OAuth2TokenRevocationClient _revocation;

  Future<void> logout(String registrationId, String principalName) async {
    final stored = await _clients.load(registrationId, principalName);
    if (stored == null) return;

    final refreshToken = stored.refreshToken;
    if (refreshToken != null) {
      await _revocation.revoke(
        registration: stored.registration,
        token: refreshToken.tokenValue,
        tokenTypeHint: 'refresh_token',
      );
    }
    await _clients.remove(registrationId, principalName);
  }
}
```

A provider without a revocation endpoint makes `revoke` throw an
`OAuth2AuthorizationException` with the `unsupported_operation` code. Always
remove the local authorized client even when revocation fails, so the token
cannot be reused from your store.

## Exceptions

Every client failure that the engine reports is an
`OAuth2AuthorizationException`. It extends `AuthenticationException`, so it
belongs to the same hierarchy as other credential failures, described in
[Security exceptions](./exceptions.md). It carries `errorCode`,
`errorDescription` and `errorUri`.

| Code | Origin | Meaning |
| --- | --- | --- |
| `invalid_request` | Client or server | Empty code, refresh token or revocation token, or a malformed request |
| `invalid_client` | Server | Client authentication failed |
| `invalid_grant` | Server | The code or refresh token is invalid, expired or replayed |
| `unauthorized_client` | Server | This client may not use the grant |
| `unsupported_grant_type` | Server | The provider does not support the grant |
| `invalid_scope` | Server | A requested scope is invalid |
| `invalid_token` | Client | The returned ID token failed validation |
| `invalid_id_token` | Client | The ID token is not a compact JWS or its payload is not a JSON object |
| `invalid_response` | Client | The token response is missing a required field or has a bad shape |
| `http_error` | Client | A non-2xx answer without an OAuth2 error body |
| `network_error` | Client | The endpoint could not be reached |
| `unsupported_operation` | Client | The provider has no revocation endpoint |

```dart title="lib/oauth2_failure_reporter.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class OAuth2FailureReporter {
  const OAuth2FailureReporter();

  String describe(OAuth2AuthorizationException error) =>
      switch (error.errorCode) {
        'invalid_grant' => 'The code or refresh token was rejected',
        'invalid_client' => 'The client credentials were rejected',
        'invalid_token' => 'The ID token failed validation',
        'network_error' => 'The token endpoint could not be reached',
        _ => 'OAuth2 request failed: ${error.errorCode}',
      };
}
```

The `errorCode` comes from the server for protocol failures and from the local
parser for shape failures. `errorDescription` from a remote server is untrusted
text: log it, do not render it verbatim to a user.

For the resource-server side of the same protocol, see
[OAuth2 and OIDC](../oauth2-oidc.md). For the token types and keys used during
validation, see [JWT](../jwt.md), [JOSE overview](./jose-overview.md) and
[Keys and JWK](./keys-and-jwk.md).
