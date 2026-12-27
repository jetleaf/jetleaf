---
title: Social login with OAuth2 and OIDC
description: Log in with oauth2Login, or drive the OAuth2/OIDC authorization-code flow by hand.
---

# Social login with OAuth2 and OIDC

Social login lets a user sign in with an account they already have at Google,
Apple or GitHub. In Jetleaf the whole authorization-code flow comes from
`HttpSecurity.oauth2Login`: it installs the redirect and callback filters, the
session-backed storage and the entry point, so you configure a client
registration and a chain instead of writing controllers. This page shows that
path first, then how the same flow works when you drive the client engine by
hand. The protocol background is in
[OAuth2 and OIDC](../concepts/oauth2-and-oidc.md).

## Registration

A registration is the static identity of one client at one provider: a
registration id, the client id and secret, the redirect URI, the grant, the
scopes and the provider endpoints. It holds no per-user state. Tokens obtained
for a user belong in an `OAuth2AuthorizedClientRepository`.

The provider presets fill in the endpoints for you.
`OAuth2ClientRegistration.google`, `.apple` and `.github` pair those presets
with the scopes each provider expects.
`InMemoryOAuth2ClientRegistrationRepository` indexes registrations by id and
rejects a duplicate id with an `IllegalArgumentException` instead of silently
replacing the earlier one.

```dart title="lib/oauth2_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
final class OAuth2Config {
  @Pod()
  OAuth2ClientRegistrationRepository clientRegistrations() =>
      InMemoryOAuth2ClientRegistrationRepository([
        OAuth2ClientRegistration.google(
          clientId: 'web-client.apps.googleusercontent.com',
          clientSecret: 'the-client-secret',
          redirectUri: Uri.parse(
            'https://app.example.com/login/oauth2/code/google',
          ),
        ),
        OAuth2ClientRegistration.github(
          clientId: 'github-client-id',
          clientSecret: 'github-client-secret',
          redirectUri: Uri.parse(
            'https://app.example.com/login/oauth2/code/github',
          ),
        ),
      ]);

  @Pod()
  OAuth2AuthorizationStateStore authorizationStates() =>
      InMemoryOAuth2AuthorizationStateStore();

  @Pod()
  OAuth2AuthorizedClientRepository authorizedClients() =>
      InMemoryOAuth2AuthorizedClientRepository();

  @Pod()
  OAuth2AccessTokenResponseClient accessTokenClient() =>
      DefaultOAuth2AccessTokenResponseClient();
}
```

A public client, such as a mobile or single-page application, cannot keep a
secret. It sets `clientSecret` to an empty string and authenticates with
`OAuth2ClientAuthenticationMethod.none`, and it must use PKCE.

```dart title="lib/mobile_oauth2_registration.dart"
import 'package:jetleaf_security/oauth2.dart';

final OAuth2ClientRegistration mobileRegistration = OAuth2ClientRegistration(
  registrationId: 'mobile',
  clientId: 'mobile-client',
  clientSecret: '',
  redirectUri: Uri.parse('com.example.app:/oauth2/callback'),
  provider: OAuth2ProviderConfiguration.google(),
  clientAuthenticationMethod: OAuth2ClientAuthenticationMethod.none,
  scopes: const {'openid', 'email', 'profile'},
);
```

The in-memory state store and authorized-client repository are per process.
Replace them with shared or persistent implementations before running more
than one node.

## Login with oauth2Login

`oauth2Login` wires the authorization-code flow into the chain. Two filters do
the work:

- `OAuth2AuthorizationRequestRedirectFilter` owns
  `/oauth2/authorization/{registrationId}`. It looks the registration up,
  builds a fresh `state`, a PKCE challenge and, for an OIDC client, a nonce,
  stores the pending request, and redirects the user agent to the provider.
- `OAuth2LoginAuthenticationFilter` owns `/login/oauth2/code/{registrationId}`.
  It removes the pending request for the echoed `state`, consumes the stored
  state record, redeems the code, validates the ID token, maps scopes to
  authorities, saves the authorized client and binds the authentication to the
  request.

The configurer also permits both endpoints and exempts the callback from CSRF,
which providers that post the callback need.

```dart title="lib/oauth2_login_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class OAuth2LoginChain {
  @Pod()
  AuthenticationSuccessHandler successHandler() =>
      SimpleUrlAuthenticationSuccessHandler(defaultTargetUrl: '/');

  @Pod()
  OAuth2UserAuthoritiesMapper authoritiesMapper() =>
      SimpleOAuth2UserAuthoritiesMapper(
        additionalAuthorities: {SimpleGrantedAuthority('ROLE_USER')},
      );

  @Pod()
  SecurityFilterChain oauth2Chain(
    OAuth2ClientRegistrationRepository registrations,
    AuthenticationSuccessHandler successHandler,
    OAuth2UserAuthoritiesMapper authoritiesMapper,
  ) =>
      (HttpSecurity()
            ..oauth2Login((oauth2) {
              oauth2.clientRegistrationRepository(registrations);
              oauth2.defaultRegistrationId('google');
              oauth2.successHandler(successHandler);
              oauth2.userAuthoritiesMapper(authoritiesMapper);
            })
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

The registration repository is the only collaborator you must supply. The
example above passes the `OAuth2ClientRegistrationRepository` Pod from
[Registration](#registration) through the callback. You can instead publish it
with `setSharedObject<OAuth2ClientRegistrationRepository>(registrations)` on the
`HttpSecurity` and omit the callback call, because the configurer reads that
type from the shared objects during `init`. The other collaborators have
working defaults.

With this chain:

- `GET /oauth2/authorization/google` starts a login.
- The provider sends the browser back to `GET /login/oauth2/code/google` with
  `code` and `state`.
- A request to a protected path without a principal is redirected to the
  authorization endpoint by `LoginUrlAuthenticationEntryPoint`, because
  `defaultRegistrationId` is set. Without it, the entry point sends the user to
  the bare `/oauth2/authorization` URI or to `loginPage`.

The configurer's defaults are:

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

The session-backed storage is created per request, so a single node works
without configuration. A deployment with several nodes needs shared
implementations of `OAuth2AuthorizationRequestRepository`,
`OAuth2AuthorizationStateStore` and `OAuth2AuthorizedClientRepository`, passed
through `authorizationRequestRepository`, `authorizationStateStore` and
`authorizedClientRepository`. The in-memory and session stores hold live Dart
objects and do not cross processes.

Base authorities are `SCOPE_<scope>` for every granted scope; the mapper adds
your own roles on top. Set scopes with `scopes(...)` to override the
registration's own. The callback identifies the user by the ID token subject,
or by the registration's client id when the provider returns no ID token,
because it does not call a user-info endpoint. To resolve the identity against
your own store, do it in the success handler or the authorities mapper, following
[Map to a local user](#map-to-a-local-user).

## Advanced: the authorization-code flow by hand

The rest of this page reimplements what `oauth2Login` does with the client
engine, controllers and your own callback. Use it only when you need control
that the filters do not give you, for example to return an application token
instead of a session. Each section below is independent of the chain above.

### Redirect

`OAuth2AuthorizationRequestBuilder` does the security-critical bookkeeping of
the redirect. One call:

1. Generates a fresh `state`, a PKCE verifier and challenge, and, when asked,
   an OIDC nonce.
2. Stores an `OAuth2AuthorizationState` carrying the verifier and nonce in the
   `OAuth2AuthorizationStateStore`.
3. Composes the authorization URI. The reserved parameters (`response_type`,
   `client_id`, `redirect_uri`, `scope`, `state`, `code_challenge`,
   `code_challenge_method`, `nonce`) always win over extra parameters and over
   the provider's configured ones.

```dart title="lib/login_redirect_controller.dart"
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/login/oauth2')
final class LoginRedirectController {
  LoginRedirectController(this._registrations, this._states);

  final OAuth2ClientRegistrationRepository _registrations;
  final OAuth2AuthorizationStateStore _states;

  @GetMapping(path: '/authorization/{registrationId}')
  Future<String> redirect(
    @PathVariable(value: 'registrationId') String registrationId,
  ) async {
    final registration =
        await _registrations.findByRegistrationId(registrationId);
    if (registration == null) {
      throw NotFoundException('Unknown registration: $registrationId');
    }

    final request = await OAuth2AuthorizationRequestBuilder(
      registration: registration,
      stateStore: _states,
    ).build(includeNonce: true);

    return 'redirect:${request.authorizationUri}';
  }
}
```

Redirect the user agent to `request.authorizationUri` and keep nothing else
from the request: the state store already holds what the callback needs. The
builder throws `IllegalStateException` when the registration's grant is not
`authorizationCode`, so a misconfigured registration fails before a redirect
is built.

`state` is one-time. It is an opaque anti-CSRF value that the provider echoes
on the callback, and the callback looks it up with `consume`, which removes the
entry even when it has expired. A replayed `state` therefore can never
succeed. The builder's `stateTimeToLive` defaults to five minutes.

PKCE is enabled by default for every client, confidential or public. The
builder sends only the `codeChallenge`; the verifier stays in the state record
until redemption. Disable it with `build(usePkce: false)` only for a provider
that cannot handle PKCE.

### Callback

The provider sends the user agent back to the registered redirect URI with a
`code` and the `state` it received. The callback is the one place that must
consume the state, redeem the code, verify the identity, map it and establish
the session. Because the state is the anti-CSRF check for this endpoint, leave
CSRF protection for the rest of the application enabled.

```dart title="lib/social_login_callback.dart"
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/login/oauth2/code')
final class SocialLoginCallbackController {
  SocialLoginCallbackController(
    this._login,
    this._identities,
    this._users,
    this._clients,
  );

  final SocialLoginService _login;
  final SocialIdentityVerifier _identities;
  final SocialUserMapper _users;
  final OAuth2AuthorizedClientRepository _clients;

  @GetMapping(path: '/{registrationId}')
  Future<String> callback(
    @PathVariable(value: 'registrationId') String registrationId,
    @RequestParam(value: 'code') String code,
    @RequestParam(value: 'state') String state,
  ) async {
    final result = await _login.exchange(
      registrationId: registrationId,
      code: code,
      echoedState: state,
    );
    final providerToken = await _identities.verify(
      result.registration,
      result.response,
      result.nonce,
    );
    final authentication = await _users.map(providerToken);

    await _clients.save(OAuth2AuthorizedClient(
      registration: result.registration,
      principalName: authentication.user.id,
      accessToken: result.response.toAccessToken(),
      refreshToken: result.response.toRefreshToken(),
    ));

    authentication.eraseCredentials();
    SecurityContextHolder.obtainContext().authentication = authentication;
    return 'redirect:/';
  }
}
```

The callback ends by writing the mapped authentication into the request's
security context. The context holder filter saves that context through the
configured repository when the request completes. With a session-backed
repository, that save is what turns the login into a session.

### Exchange

`OAuth2AccessTokenResponseClient.exchangeAuthorizationCode` posts an
`application/x-www-form-urlencoded` request to the provider's token URI with
`Accept: application/json`, applies the registration's client authentication,
and accepts both JSON and form-encoded replies. Every transport, decoding and
protocol failure becomes an `OAuth2AuthorizationException`.

```dart title="lib/social_login_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class SocialLoginService {
  SocialLoginService(this._registrations, this._states, this._tokens);

  final OAuth2ClientRegistrationRepository _registrations;
  final OAuth2AuthorizationStateStore _states;
  final OAuth2AccessTokenResponseClient _tokens;

  Future<({
    OAuth2ClientRegistration registration,
    OAuth2TokenResponse response,
    String? nonce,
  })> exchange({
    required String registrationId,
    required String code,
    required String echoedState,
  }) async {
    final state = await _states.consume(echoedState);
    if (state == null) {
      throw OAuth2AuthorizationException(
        'invalid_request',
        description: 'Unknown, expired or replayed state',
      );
    }
    if (state.registrationId != registrationId) {
      throw OAuth2AuthorizationException(
        'invalid_request',
        description: 'State belongs to another registration',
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

    return (
      registration: registration,
      response: response,
      nonce: state.nonce,
    );
  }
}
```

:::caution
Consume the state exactly once, before exchanging the code. Do not read it,
exchange the code, and remove it later; the window between those steps is what
a replay attack uses.
:::

The `OAuth2TokenResponse` exposes `accessToken`, `tokenType`, `expiresIn`,
`refreshToken`, `scopes`, `idToken`, `issuedAt` and `obtainExpiresAt()`, plus
`toAccessToken()` and `toRefreshToken()`. Success means the response passed
shape validation, not that the identity in it is trusted yet.

### Verify the ID token

`OAuth2TokenResponse.idToken` is the raw compact string. Nothing in the
response object verifies it. The ID token carries claims about the user, so
verify it before you read them.

`DefaultOAuth2IdTokenValidator` composes two policies. `JwtValidator` checks
`exp`, `nbf` and `iat` when present, the expected issuer and the expected
audience. `OidcIdTokenValidator` checks the nonce and the authorized party
(`azp`). `DefaultOAuth2IdTokenValidator.forRegistration` builds the policy for
one registration: the provider's issuer becomes the expected `iss`, the client
id becomes the expected `aud`, and expiry is required.

```dart title="lib/id_token_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class IdTokenPolicy {
  const IdTokenPolicy();

  OAuth2IdTokenValidator forRegistration(
    OAuth2ClientRegistration registration,
  ) {
    final jwks = registration.provider.jwkSetUri;
    return DefaultOAuth2IdTokenValidator.forRegistration(
      registration,
      jwtDecoder: jwks == null
          ? null
          : DartJwtDecoder.withJwkSet(RemoteJwkSetSource(jwks)),
    );
  }
}
```

Without a `jwtDecoder`, only the payload is decoded for these policy checks.
The signature, algorithm and key are not verified. That is sufficient for a
token received directly from the token endpoint over TLS, but supply a decoder
when the token could have been relayed by an untrusted party, so the signature
and algorithm checks run first. The decoder and claim policy are covered in
[JWT](../jwt.md) and
[Claims and validation](../jetleaf-security/claims-and-validation.md).

The provider verifiers are a second, independent path. `GoogleOAuth2Provider`
and `AppleOAuth2Provider` always decode with a JWT decoder, backed by the
provider's JWK set by default, before building a principal, so signature,
algorithm, key filtering, issuer, audience, expiry, nonce and `azp` all run.
GitHub is not an OIDC provider in this flow: `GitHubOAuth2Provider` takes the
access token and calls the user-info endpoint instead.

```dart title="lib/provider_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
final class ProviderConfig {
  @Pod()
  GoogleOAuth2Provider googleProvider() =>
      GoogleOAuth2Provider(clientId: 'web-client.apps.googleusercontent.com');

  @Pod()
  GitHubOAuth2Provider githubProvider() =>
      GitHubOAuth2Provider(requiredScopes: {'read:user', 'user:email'});
}
```

```dart title="lib/social_identity_verifier.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class SocialIdentityVerifier {
  SocialIdentityVerifier(this._google, this._github);

  final GoogleOAuth2Provider _google;
  final GitHubOAuth2Provider _github;

  Future<OAuth2AuthenticationToken> verify(
    OAuth2ClientRegistration registration,
    OAuth2TokenResponse response,
    String? nonce,
  ) {
    return switch (registration.registrationId) {
      'google' => _verifyGoogle(response.idToken, nonce),
      'github' => _github.authenticateAccessToken(response.accessToken),
      final id => throw OAuth2AuthorizationException(
          'invalid_request',
          description: 'No verifier for $id',
        ),
    };
  }

  Future<OAuth2AuthenticationToken> _verifyGoogle(
    String? idToken,
    String? nonce,
  ) {
    if (idToken == null) {
      throw OAuth2AuthorizationException(
        'invalid_response',
        description: 'Google returned no ID token',
      );
    }
    return _google.authenticateIdToken(idToken, expectedNonce: nonce);
  }
}
```

The nonce rule is fail-closed in both directions: a token that carries a
nonce is rejected when you expect none, and a token without one is rejected
when you expect a value. Pass the nonce stored with the state, and nothing
else.

### Map to a local user

The provider verifier grants `ROLE_USER` and nothing more. That authority
answers one question: the provider identity was verified. It is not your
authorization policy. A Google hosted-domain claim, an Apple verified email or
a GitHub login describes the provider's view of the user, not a role you
decided they hold.

:::caution
Do not copy a provider's `roles` claim into your authorities. That makes the
provider the author of your authorization policy. Resolve the identity against
your own store and grant roles you control.
:::

Map in one place. Use the provider's stable id, qualified by the registration
id, as the lookup key, then build a new authentication with your authorities.

```dart title="lib/social_user_mapper.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class SocialUserMapper {
  SocialUserMapper(this._users);

  final UserDetailsService _users;

  Future<OAuth2AuthenticationToken> map(
    OAuth2AuthenticationToken providerToken,
  ) async {
    final key = '${providerToken.authorizedClientRegistrationId}:'
        '${providerToken.user.id}';
    final UserDetails account = await _users.loadUserByUsername(key);

    return OAuth2AuthenticationToken(
      user: providerToken.user,
      authorizedClientRegistrationId:
          providerToken.authorizedClientRegistrationId,
      idToken: providerToken.idToken,
      accessToken: providerToken.accessToken,
      authorities: account.obtainAuthorities(),
      details: providerToken.details,
    );
  }
}
```

`loadUserByUsername` throws `UsernameNotFoundException` for an unknown
identity. Decide whether that is a denial or a first-time sign-up. The rebuilt
token's authorities are what authorization reads; `user.authorities` still
holds the provider's set. See the
[users and authorities page](../jetleaf-security/users-and-authorities.md).

## Session or token

`oauth2Login` already handles the common case: the callback filter writes the
authentication to the request context and runs the session strategy, and the
context holder filter persists it when the chain is session-backed.

For a browser application, keep the mapped authentication in the request
context. When the chain uses a session-backed repository, the context holder
filter saves it at the end of the request and loads it on the next one. The
`ifRequired` policy creates a session only when a non-empty context is saved.

```dart title="lib/social_login_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
final class SocialLoginChain {
  @Pod()
  SecurityFilterChain socialLoginChain() => (HttpSecurity()
        ..sessionManagement((session) => session
            .sessionCreationPolicy(SessionCreationPolicy.ifRequired))
        ..authorizeHttpRequests((auth) {
          auth.requestMatchers(['/login/**']).permitAll();
          auth.anyRequest().authenticated();
        }))
      .build();
}
```

For a stateless API, set `SessionCreationPolicy.stateless` and return your own
token from the callback (or from the success handler when you use
`oauth2Login`) instead of writing the context. The OAuth2 access token belongs
to the provider relationship; issue a token your own resource server verifies.

```dart title="lib/app_token_issuer.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
final class TokenConfig {
  @Pod()
  JwtTokenProvider tokenProvider() => JwtTokenProvider.hmac(
        secret: 'a-long-random-secret',
        issuer: 'https://app.example.com',
        audience: 'app',
      );
}

@Service()
final class AppTokenIssuer {
  AppTokenIssuer(this._tokens);

  final JwtTokenProvider _tokens;

  String issue(OAuth2AuthenticationToken authentication) =>
      _tokens.generateAccessToken(
        subject: authentication.user.id,
        roles: [
          for (final authority in authentication.obtainAuthorities())
            authority.obtainAuthority(),
        ],
      );
}
```

Whichever you choose, call `eraseCredentials()` on the provider authentication
once the request is done. It clears the access token, while the verified user
and ID token stay available for authorization.

## Failure table

| Symptom | Cause | Fix |
| --- | --- | --- |
| `invalid_request`: unknown, expired or replayed state | State was not stored, outlived its TTL, or was consumed twice | Save before the redirect, consume once, and do not restart the callback |
| `invalid_request`: state does not match a registered redirect | The registration changed between redirect and callback, or the redirect URI differs | Compare `state.redirectUri` with the registration and keep them identical |
| `invalid_grant` on exchange | Code expired, was already redeemed, or the PKCE verifier is wrong or missing | Send the stored `codeVerifier` and use the code once |
| `invalid_client` on exchange | Wrong client id or secret, or the wrong authentication method | Match the provider's expected `clientSecretBasic`, `clientSecretPost` or `none` |
| `invalid_response` | Token endpoint reply is missing `access_token` or has a bad shape | Inspect the raw reply; do not assume JSON |
| `network_error` | Token endpoint unreachable | Retry with a configured transport and check the provider status |
| ID token nonce mismatch | Wrong stored nonce, or a replayed token | Compare against the nonce stored for this request |
| ID token audience mismatch | `clientId` is not among `aud` | Use the client id that requested the token |
| ID token signature invalid | Wrong JWK set, rotated key, or a blocked algorithm | Use the provider's JWK set and keep the asymmetric allowlist |
| ID token claims look valid but the signature was never checked | `DefaultOAuth2IdTokenValidator` was used without a `jwtDecoder` | Supply a decoder, or verify with the provider verifier |
| Email reported unverified | `email_verified` is false or missing | Do not treat the email as proof of ownership |
| `UsernameNotFoundException` after a valid login | No local account for the provider identity | Create the account, or map to an existing one |
| Login succeeds but the next request is anonymous | Chain is `stateless`, or the context was never saved | Use a session-backed policy, or return a token |
| Only `ROLE_USER` after login | That is the provider's only authority | Map the identity to your own authorities |

Every provider rejection is an `AuthenticationException` subtype, and every
client protocol failure is an `OAuth2AuthorizationException`, which extends
it. One handler covers the whole flow.

```dart title="lib/social_login_failure_message.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
final class SocialLoginFailureMessage {
  const SocialLoginFailureMessage();

  String describe(Object error) => switch (error) {
        OAuth2AuthorizationException(errorCode: 'invalid_grant') =>
          'The authorization code was rejected',
        OAuth2AuthorizationException(errorCode: 'invalid_client') =>
          'The client credentials were rejected',
        OAuth2AuthorizationException(errorCode: 'network_error') =>
          'The provider could not be reached',
        OAuth2AuthorizationException(:final errorCode) =>
          'OAuth2 request failed: $errorCode',
        AuthenticationException() => 'The provider identity was rejected',
        _ => 'Sign-in failed',
      };
}
```

The `errorDescription` from a remote server is untrusted text. Log it, and do
not render it verbatim to the user.

For the client engine in full, see
[OAuth2 client engine](../jetleaf-security/oauth2-client-engine.md). For the
provider verifiers and their principals, see
[Provider verifiers](../jetleaf-security/oauth2-provider-verifiers.md). For
where the session is stored, see
[Session management](../jetleaf-web-security/session-management.md) and
[Security context](../jetleaf-security/security-context.md).
