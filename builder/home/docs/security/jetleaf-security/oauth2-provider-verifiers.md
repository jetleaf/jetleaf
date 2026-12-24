---
title: Provider verifiers: Google, Apple, GitHub
description: What each provider verifier checks, what principal it returns, and how to map its claims to your authorities.
---

# Provider verifiers: Google, Apple, GitHub

`jetleaf_security` ships three provider verifiers for common social identity
providers. Each one turns a token that a client obtained from Google, Apple or
GitHub into an `OAuth2AuthenticationToken` that you can place in the security
context. This page is for application code that receives those tokens and for
anyone deciding which of their claims to trust.

The protocol background is in [OAuth2 and OIDC](../concepts/oauth2-and-oidc.md).

## OIDC ID tokens vs access-token profiles

Google and Apple are OpenID Connect (OIDC) identity providers. The client
receives a signed ID token, a JWT whose claims describe the user, and your API
verifies it against the provider's published JWK set. Verification is local: no
call to the provider is made per login. The JWK set is described in
[Keys and JWK](./keys-and-jwk.md).

GitHub is not an OIDC ID-token provider in this flow. `GitHubOAuth2Provider`
receives an OAuth2 access token and calls GitHub's user-info endpoint over
HTTPS; the JSON profile that comes back is the identity. There is no signature
to verify, because the access token is a bearer credential and the endpoint's
answer is the proof that it works.

The difference matters. ID-token verification is offline and claim-based.
GitHub verification is online and profile-based. Both produce the same
`OAuth2AuthenticationToken` shape, so downstream code can treat them alike.

Google and Apple implement `OidcIdTokenVerifier`, whose entry point is
`authenticateIdToken`. `GitHubOAuth2Provider` exposes `authenticateAccessToken`
instead.

```dart title="lib/provider_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/oauth2.dart';

@Configuration()
class ProviderConfig {
  @Pod()
  GoogleOAuth2Provider googleProvider() => GoogleOAuth2Provider(
        clientId: 'my-client.apps.googleusercontent.com',
      );

  @Pod()
  AppleOAuth2Provider appleProvider() => AppleOAuth2Provider(
        clientId: 'com.example.services',
      );

  @Pod()
  GitHubOAuth2Provider githubProvider() => GitHubOAuth2Provider(
        requiredScopes: {'read:user', 'user:email'},
      );
}
```

The optional collaborators are `jwkSetSource`, `allowedAlgorithms` and
`idTokenValidator` for the OIDC providers, and `userInfoUri`, `httpClient`,
`requiredScopes` and `userInfoValidator` for GitHub. The defaults are the
provider's public JWK set and the platform HTTP client. The OIDC providers
default to the asymmetric algorithm families; do not widen that allowlist in
production.

## Google

`GoogleOAuth2Provider` configures a JWT decoder with Google's public JWK set
and a validator that pins the issuer and audience. Signature, algorithm, key
filtering, issuer, audience and expiry all run before a user is constructed.

### Audience

`aud` must contain the client id you pass as `clientId`. The audience validator
accepts the token when at least one of its `aud` values is expected. A token
issued for another client is rejected even when its signature is valid.

### Issuer

`iss` must equal `GoogleOAuth2Provider.ISSUER`, which is
`https://accounts.google.com`, exactly. A bare `accounts.google.com` is not
accepted, and neither is a lookalike such as
`https://accounts.google.com.evil.example`. The `exp` claim is required and is
checked with the default 30-second clock skew.

### Authorized party (`azp`)

`azp` names the client the token was issued to. When it is present it must equal
`clientId`. When `aud` lists more than one value, `azp` is required, so a
multi-audience token without one is rejected. That closes the case where your
client id is one of several audiences but the token was minted for another
party.

### Nonce

The nonce is your replay guard, and its rule is fail-closed in both directions:
a nonce is required when present and expected when supplied. If the token
carries `nonce`, pass the value you stored at authorization-request time as
`expectedNonce`, and it must match. If you pass `expectedNonce`, a token without
a nonce is rejected. Google echoes the nonce verbatim, so a hashed value is not
accepted.

```dart title="lib/google_id_token_verifier.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class GoogleIdTokenVerifier {
  const GoogleIdTokenVerifier(this._provider);

  final GoogleOAuth2Provider _provider;

  Future<OAuth2AuthenticationToken> verify(
    String idToken, {
    required String nonce,
  }) =>
      _provider.authenticateIdToken(idToken, expectedNonce: nonce);
}
```

The result has `authorizedClientRegistrationId` set to `'google'`, the
verified `OidcIdToken` in `idToken`, and an `OAuth2User` whose authorities are
`{ROLE_USER}`.

## Apple

`AppleOAuth2Provider` has the same shape with Apple's issuer and JWK set. Its
`clientId` is the Services ID or Bundle ID that Apple puts in `aud`.

### Issuer

`iss` must equal `AppleOAuth2Provider.ISSUER`, which is
`https://appleid.apple.com`. The comparison is exact.

### Audience

`aud` must contain `clientId`. As with Google, one matching audience is enough.
A token with several audiences must also carry an `azp` that matches, and a
single-audience token with a foreign `azp` is rejected too.

### Nonce

Apple hashes the nonce it echoes: the ID token carries the SHA-256 hex digest of
the value you sent. `AppleOAuth2Provider` therefore uses
`DefaultOidcIdTokenValidator(acceptHashedNonce: true)`, which accepts either the
raw expected nonce or its digest. The two-sided rule still holds: an unexpected
nonce is rejected, and an expected nonce must be present.

### email_verified

`email_verified` is read as either the boolean `true` or the string `'true'`.
Any other shape, including a missing claim, is treated as unverified
(`false`). The claim describes the email address; it is not a statement about
the account's standing in your application.

```dart title="lib/apple_id_token_verifier.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class AppleIdTokenVerifier {
  const AppleIdTokenVerifier(this._provider);

  final AppleOAuth2Provider _provider;

  Future<({OAuth2AuthenticationToken authentication, bool emailVerified})>
      verify(String idToken, {required String nonce}) async {
    final authentication = await _provider.authenticateIdToken(
      idToken,
      expectedNonce: nonce,
    );
    return (
      authentication: authentication,
      emailVerified: authentication.user.emailVerified,
    );
  }
}
```

The result has `authorizedClientRegistrationId` set to `'apple'`. The user's
`name` is the email when present, otherwise the subject.

## GitHub

`GitHubOAuth2Provider` takes an access token, not an ID token, and returns the
same authentication type.

### The user-info call

`authenticateAccessToken(accessToken, {details})` sends a `GET` to
`userInfoUri`, which defaults to `GitHubOAuth2Provider.DEFAULT_USER_INFO_URI`,
`https://api.github.com/user`. The request carries
`Authorization: Bearer <token>`, `Accept: application/vnd.github+json` and
`User-Agent: jetleaf-security`.

The response must be HTTP 200 and a JSON object. `id` supplies the user id,
`login` (then `name`, then the id) supplies the display name, and a string
`email` is optional. A non-string email, malformed JSON, a non-object payload or
a non-200 status becomes a `BadCredentialsException`. An empty token is
rejected before any request is made.

`emailVerified` is always `false` for GitHub. The endpoint exposes no
verified-email claim, so the verifier never asserts one.

```dart title="lib/github_profile_verifier.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class GitHubProfileVerifier {
  const GitHubProfileVerifier(this._provider);

  final GitHubOAuth2Provider _provider;

  Future<OAuth2AuthenticationToken> verify(String accessToken) =>
      _provider.authenticateAccessToken(accessToken);
}
```

The result has `authorizedClientRegistrationId` set to `'github'` and stores
the access token in `accessToken`, so `eraseCredentials()` clears it when the
request is done.

### Scope validation

A `200` from the user-info endpoint says the token is valid, not that it holds
the scopes your application needs. GitHub reports the granted scopes in the
`X-OAuth-Scopes` response header, comma-separated. `GitHubScopeValidator`, the
default `GitHubUserInfoValidator`, requires every scope in `requiredScopes` to
appear there. An empty requirement disables the check, and a missing header
counts as an empty grant, so a token with no scopes can never satisfy a
non-empty requirement.

Implement `GitHubUserInfoValidator` when you need a check the built-in one does
not provide. Passing `userInfoValidator` replaces the default
`GitHubScopeValidator`, so `requiredScopes` is then ignored and every
requirement belongs in your validator.

```dart title="lib/require_user_email_scope.dart"
import 'package:http/http.dart' as http;
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';

@Component()
class RequireUserEmailScope implements GitHubUserInfoValidator {
  const RequireUserEmailScope();

  @override
  void validate(http.Response response) {
    final header = response.headers['x-oauth-scopes'] ?? '';
    final granted = header.split(',').map((scope) => scope.trim()).toSet();
    if (!granted.contains('user:email')) {
      throw BadCredentialsException('GitHub token is missing user:email');
    }
  }
}
```

## The resulting principals

All three verifiers return an `OAuth2AuthenticationToken`. The nested objects
differ by flow.

### OAuth2User

`OAuth2User` is the principal. It carries `id`, the provider's stable
identifier (`sub` for OIDC, `id` for GitHub), `name`, `email`, `emailVerified`,
`attributes` and `authorities`. `attributes` and `authorities` are unmodifiable
at construction. `authorities` defaults to an empty set, and the providers fill
it with `ROLE_USER` only. For the OIDC providers, `attributes` is the raw claims
map; for GitHub it is the decoded profile.

### OidcIdToken

`OidcIdToken` wraps a verified ID token: `tokenValue` and `claims`, a
`JwtClaimsSet`. It exposes `obtainSubject()`, `obtainIssuer()`, `obtainEmail()`,
`obtainEmailVerified()`, `obtainFullName()`, `obtainNonce()` and
`obtainAuthorizedParty()`. `obtainEmailVerified()` returns `false` when the
claim is absent. `tokenValue` is a credential, so equality of the token ignores
it. Google and Apple set `idToken`; GitHub leaves it null.

### OAuth2AuthenticationToken

`OAuth2AuthenticationToken` is the `Authentication`. It carries `user`,
`authorizedClientRegistrationId`, optional `idToken` and `accessToken`,
`authorities` and `details`. It is authenticated at construction;
`updateAuthenticated(true)` throws, so trust can only be revoked.
`obtainPrincipal()` returns the user, `obtainName()` returns its name, and
`obtainCredentials()` returns the access token or, when there is none, the ID
token string. `authorities` defaults to the user's authorities but can be
supplied explicitly, which is how you replace `ROLE_USER`.

```dart title="lib/principal_summary.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class PrincipalSummary {
  const PrincipalSummary();

  Map<String, Object?> describe(
    OAuth2AuthenticationToken authentication,
  ) {
    final user = authentication.user;
    final idToken = authentication.idToken;
    return {
      'provider': authentication.authorizedClientRegistrationId,
      'id': user.id,
      'name': authentication.obtainName(),
      'email': user.email,
      'emailVerified': user.emailVerified,
      'nonce': idToken?.obtainNonce(),
      'authorities': authentication
          .obtainAuthorities()
          .map((authority) => authority.obtainAuthority())
          .toList(),
    };
  }
}
```

## Mapping to your authorities

Each provider grants `ROLE_USER` by default. That authority answers one
question: the token was verified. It says nothing about what the person may do
in your application. Provider claims are not your roles. A Google hosted-domain
claim, an Apple verified email or a GitHub `login` describes the provider's view
of the identity; none of them is an authorization decision you made.

Map in one place. Resolve the provider's stable `id` against your own store,
then build a new authentication with your authorities.

```dart title="lib/provider_authority_mapper.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class ProviderAuthorityMapper {
  const ProviderAuthorityMapper(this._users);

  final UserDetailsService _users;

  Future<OAuth2AuthenticationToken> map(
    OAuth2AuthenticationToken authentication,
  ) async {
    final providerUser = authentication.user;
    final account = await _users.loadUserByUsername(providerUser.id);

    return OAuth2AuthenticationToken(
      user: providerUser,
      authorizedClientRegistrationId:
          authentication.authorizedClientRegistrationId,
      idToken: authentication.idToken,
      accessToken: authentication.accessToken,
      authorities: {
        SimpleGrantedAuthority('ROLE_USER'),
        ...account.obtainAuthorities(),
      },
      details: authentication.details,
    );
  }
}
```

Keep `ROLE_USER` if you want a baseline, or drop it and grant only the resolved
authorities. `loadUserByUsername` throws `UsernameNotFoundException` for an
unknown provider identity; decide whether that is a denial or a first-time
sign-up. The rebuilt token's authorities are what authorization code sees,
while `user.authorities` still holds the provider's set, so read authorities
from the token after mapping.

:::caution
Do not copy a provider's `roles` claim straight into your authorities. That
makes the provider the author of your authorization policy. Map identities to
roles you control.
:::

## Failure table

| Symptom | Provider | Cause | Fix |
| --- | --- | --- | --- |
| Invalid signature, or key not found | Google, Apple | Wrong JWK set, rotated key, or blocked algorithm | Use the provider's JWK set, keep the asymmetric allowlist, refresh on an unknown `kid` |
| Invalid issuer | Google, Apple | Token from another provider or environment | Use the matching provider; the issuer is exact |
| Invalid audience | Google, Apple | `clientId` is not among the token's `aud` | Pass the client id that requested the token |
| Invalid authorized party | Google, Apple | `azp` names another client | Reject tokens minted for other clients |
| Multiple audiences but no `azp` | Google, Apple | Token has several `aud` values and no `azp` | Reject it; a token for your client should carry `azp` |
| Nonce mismatch | Google, Apple | Wrong stored nonce, or a replayed token | Compare against the nonce stored for this request |
| Token carries a nonce but none was expected | Google, Apple | `expectedNonce` omitted | Pass the stored nonce if this request sent one; otherwise reject the token |
| ID token has no nonce | Google, Apple | `expectedNonce` supplied for a token without one | Pass a nonce only when the request sent one |
| Expired, not yet valid, or future `iat` | Google, Apple | Stale token or clock difference | Refresh the token; the skew is 30 seconds |
| Email reported unverified | Google, Apple | `email_verified` is false or missing | Do not treat the email as proof of ownership |
| Missing required scopes | GitHub | `X-OAuth-Scopes` lacks a required scope | Request the scope or lower the requirement |
| User-info request failed | GitHub | Expired or revoked access token | Reauthorize the client |
| Invalid user-info response | GitHub | Non-JSON, non-object, or non-string `email` | Fix the endpoint or token; do not cast blindly |
| Access token empty | GitHub | No token supplied | Reject before calling |
| Only `ROLE_USER` after login | All | That is the provider's only authority | Map the identity to your own authorities |

Every rejection listed above is an `AuthenticationException` subtype, so one
handler covers all three providers.

```dart title="lib/sign_in_outcome.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/oauth2.dart';

@Service()
class SignInOutcome {
  const SignInOutcome(this._google);

  final GoogleOAuth2Provider _google;

  Future<String> message(String idToken, String nonce) async {
    try {
      final authentication = await _google.authenticateIdToken(
        idToken,
        expectedNonce: nonce,
      );
      return 'signed in as ${authentication.obtainName()}';
    } on AuthenticationException catch (error) {
      return 'sign-in failed: $error';
    }
  }
}
```

For the resource-server side of token verification, see
[OAuth2 and OIDC](../oauth2-oidc.md). The shared claim checks are described in
[Claims and validation](./claims-and-validation.md), and the authority model in
[Users, authorities and user services](./users-and-authorities.md).
