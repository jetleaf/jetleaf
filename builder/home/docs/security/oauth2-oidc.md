---
title: OAuth2 and OIDC
description: "Verify tokens from an external identity provider: JWK sets, local keys, issuer and audience validation, provider verifiers, and the difference between a resource server and a client."
---

# OAuth2 and OIDC

OAuth2 is an authorization framework. A client obtains an access token from an authorization server and presents it to a resource server, which decides what the token allows. OpenID Connect (OIDC) is an identity layer on top of it, adding an ID token, a user info endpoint and a discovery document.

Jetleaf most often acts as the **resource server**: it receives a token, verifies it and builds a principal. It is not an authorization server, and it does not issue tokens for third-party users.

## Where Jetleaf fits

| Role | Who does it | What it means |
| --- | --- | --- |
| Authorization server | A provider such as Google, Apple, GitHub, or your own identity platform | Issues tokens, publishes keys, authenticates the user |
| Client | The Flutter or web app | Redirects the user, obtains tokens |
| Resource server | Your Jetleaf API | Verifies the token and authorizes the request |

The API must never trust a token just because it is a JWT. It verifies the signature first, then validates `exp` (always), `nbf` and `iat` when present, then `iss`, then `aud`, then any custom predicate.

## Verify with a JWK set

A provider publishes its signing keys at a JWK set URL, usually found from its discovery document at `/.well-known/openid-configuration`.

```dart title="lib/security_config.dart"
final server = OAuth2ResourceServer.withJwkSetUri(
  Uri.parse('https://issuer.example.com/.well-known/jwks.json'),
  expectedIssuer: 'https://issuer.example.com',
  expectedAudience: 'orders-api',
);

final authentication = await server.authenticateBearer(compactJwt);
final principal = authentication.principal; // the verified claims map
```

Keys are selected by key id, and filtered by use and type. The issuer and audience are checked because a valid signature alone does not mean the token was meant for this API.

Cache the JWK set. Providers rotate keys, so refresh on an unknown key id rather than fetching the document on every request.

## Verify with a local key

When you have the public key directly, use a decoder and a validator:

```dart title="lib/security_config.dart"
final JwtKey key = JwtSecretKey.fromString(Platform.environment['JWT_SECRET']!);
final decoder = DartJwtDecoder.withKey(
  key,
  validator: JwtValidator(
    expectedIssuer: 'https://issuer.example.com',
    expectedAudience: 'orders-api',
    clockSkew: const Duration(seconds: 30),
  ),
);

final claims = await decoder.decode(compactJwt);
```

This is the usual shape for asymmetric keys: the provider signs with a private key, the API verifies with the public one.

## Provider verifiers

`GoogleOAuth2Provider` and `AppleOAuth2Provider` verify OIDC ID tokens. `GitHubOAuth2Provider` is different: GitHub is not an OIDC ID-token provider, so it exchanges an OAuth2 access token for the user profile over HTTP. Use them instead of hand-rolling each provider's quirks around nonces, audience formats or key discovery.

| Provider | Entry point | What it checks |
| --- | --- | --- |
| `GoogleOAuth2Provider(clientId:, jwkSetSource:)` | `authenticateIdToken(token, {details, expectedNonce})` | `aud` = client id; issuer `https://accounts.google.com`; `azp` = client id when present; nonce when supplied. |
| `AppleOAuth2Provider(clientId:, jwkSetSource:)` | `authenticateIdToken(token, {details, expectedNonce})` | `iss` = `https://appleid.apple.com`; `aud` = client id; nonce when supplied; `email_verified` as `true` or `'true'`. |
| `GitHubOAuth2Provider({userInfoUri, httpClient})` | `authenticateAccessToken(token, {details})` | Calls the user-info endpoint with the bearer token and requires a JSON object with HTTP 200. |

Each grants `ROLE_USER` by default; they do not encode your application's roles. Map their claims to your own authorities.

The results are ordinary security objects:

- `OAuth2User` carries `id`, `name`, `email`, `emailVerified`, `attributes` and `authorities`.
- `OidcIdToken` wraps `tokenValue`, `claims`, `subject`, `issuer`, `email`, `emailVerified`, `fullName` and `nonce`.
- `OAuth2AuthenticationToken` carries the `user`, `authorizedClientRegistrationId`, an optional `idToken` and `accessToken`, and the authorities. It is the `Authentication` placed in the security context.

## How the resource server maps claims to authorities

`OAuth2ResourceServer.extractAuthorities` reads:

- `scope` (or `scp`), as a whitespace-separated string or a list. Each value becomes `SCOPE_<value>`; the prefix is configurable through `scopeAuthorityPrefix`.
- `roles`, as a list. Each entry is added verbatim.

The server is built as `OAuth2ResourceServer(jwtDecoder: decoder, scopeAuthorityPrefix: 'SCOPE_')` or with `OAuth2ResourceServer.withJwkSetUri(uri, {expectedIssuer, expectedAudience, cacheTtl, scopeAuthorityPrefix})`. `authenticateBearer(token, {details})` returns a `JwtAuthenticationToken` whose principal is the raw claims map, so an expression such as `principal.email` works in authorization rules.

## From claims to authorities

A verified token gives you a subject and a set of claims. Your application decides what those mean: which scopes map to which authorities, which tenant claim selects a database, whether an admin claim is enough for an endpoint.

Keep that mapping in one place, and make it explicit. A claim name that silently changes is an authorization bug.

## Rules

- Validate `iss`, `aud`, `exp` and `nbf`. Never skip them because the signature passed.
- Reject `alg: none` and any algorithm outside your allowlist. Do not trust the token header to choose the algorithm.
- Filter keys by use and type.
- Use a different audience per API so a token for one service cannot be replayed against another.
- Treat access tokens as opaque to your business logic. Authorize on scopes and mapped authorities, not on raw claims scattered through handlers.
- Do not log compact tokens. They are bearer credentials.

## When verification fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| Key not found | Provider rotated keys | Refresh the JWK set on an unknown `kid` |
| Signature invalid | Wrong key set or algorithm | Match the issuer's JWK set and allowlist |
| Wrong audience | Token issued for another API | Set the expected audience per service |
| Wrong issuer | Another environment | Configure the expected issuer |
| Expired | Clock skew or a stale token | Refresh the token, allow a small skew |
| Token accepted with `alg: none` | Algorithm not restricted | Enforce an allowlist |
| Works for one endpoint only | Authorities mapped inconsistently | Centralize the claim mapping |

For tokens you issue yourself, see [JWT](./jwt.md). For the principal and provider model, see [Authentication](./authentication.md).
