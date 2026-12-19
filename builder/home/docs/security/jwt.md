---
title: JWT
description: "Create, sign, verify and validate JSON Web Tokens with JwtTokenProvider, design the claim set, and authenticate bearer requests through ProviderManager."
---

# JWT

A JSON Web Token is a signed, compact claim set. It has three base64url parts: a header, a payload and a signature. The payload is readable by anyone. The signature proves it was issued by someone holding the key.

That last point drives every rule on this page: a JWT is signed, not encrypted. Never put a secret or personal data in a claim.

`JwtTokenProvider` creates, signs, verifies and validates tokens. It is also an `AuthenticationProvider`, so it can authenticate `Authorization: Bearer <token>` requests when it is part of a `ProviderManager`.

## Create a provider

```dart title="lib/security_config.dart"
import 'dart:io';

import 'package:jetleaf_security/jwt.dart';

final provider = JwtTokenProvider.hmac(
  secret: Platform.environment['JWT_SECRET']!,
  issuer: 'https://auth.example.com',
  audience: 'orders-api',
  accessTokenExpiration: const Duration(minutes: 15),
  refreshTokenExpiration: const Duration(days: 7),
);
```

The HMAC provider signs with a shared secret. Verification checks the signature before it trusts any claim, then runs the configured validator. The decoder's algorithm allowlist defaults to every supported algorithm (`JwsAlgorithms.all`); the HMAC key family is what limits verification to `HS256`, `HS384` and `HS512`. Pass `allowedAlgorithms` when you build a decoder yourself to narrow it. Filtering keys by use and type applies to JWK-set verification, covered in [OAuth2 and OIDC](./oauth2-oidc.md).

Read the secret from the environment, never from source. Use a different secret per environment, or a token from staging will verify in production.

## Issue tokens

```dart title="lib/token_service.dart"
final accessToken = provider.generateAccessToken(
  subject: 'alice',
  roles: ['ADMIN'],
);

final refreshToken = provider.generateRefreshToken(subject: 'alice');
```

`generateAccessToken` sets the subject, the audience when configured, the roles claim (only when roles are non-empty, under `authoritiesClaimName`, `roles` by default), and the expiry, plus any `additionalClaims`. It also marks the token type as access. `generateRefreshToken` does the same for a refresh token without roles.

Optional arguments include `expiresIn` to override the configured lifetime and `keyId` when the verifier selects a key by id.

## Verify and read claims

```dart title="lib/token_service.dart"
final claims = await provider.verifyToken(accessToken);

final subject = claims.subject;
final issuer = claims.issuer;
final expiresAt = claims.expiresAt;
final type = claims.getClaim<String>('type');

final authorities = provider.extractAuthorities(claims);
```

`verifyToken` checks the signature, runs the configured validator, and only then returns a `JwtClaimsSet`. Expiry is always checked; issuer and audience are checked when they are configured on the provider or the validator. It does **not** check the token `type` claim: `authenticate()` rejects a refresh token, but a caller that uses `verifyToken` directly must check `claims.getClaim<String>('type')` itself.

## Validate before trusting

```dart title="lib/security_config.dart"
final validator = JwtValidator(
  expectedIssuer: 'https://auth.example.com',
  expectedAudience: 'orders-api',
  clockSkew: const Duration(seconds: 30),
);
```

Issuer and audience must match between the service that issues the token and the service that verifies it. A token minted for another service or environment should be rejected even when its signature is valid.

A small clock skew prevents a freshly issued token from being rejected by a server whose clock is a second behind.

## Authenticate bearer requests

```dart title="lib/security_config.dart"
@Pod()
AuthenticationManager authenticationManager(
  UserDetailsService users,
  PasswordEncoder encoder,
  JwtTokenProvider jwt,
) =>
    ProviderManager([
      DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
      ),
      jwt,
    ]);
```

Because the provider is in the manager, a bearer token is authenticated by the same path as a password login. The result is an `Authentication` with authorities extracted from the roles claim.

## Design the claim set

Keep tokens small. Every claim travels on every request.

- Put the subject, the token type, the audience and the authorities in.
- Do not put passwords, secrets, card numbers, or data you would not display publicly.
- Do not put rapidly changing state in a long-lived token. It will be stale.
- Use a refresh token for longevity. Keep access tokens short, in minutes.
- Rotate refresh tokens on use if you need revocation, and store them securely on the client.

## Going beyond the HMAC helper

`JwtTokenProvider.hmac` is a convenience. The primary constructor lets you plug any encoder and decoder, which is how you use RSA, EC or a JWK set:

```dart
final provider = JwtTokenProvider(
  encoder: DartJwtEncoder(
    signingKey: JwtRsaKey(n: modulus, e: exponent, d: privateExponent),
    algorithm: JwsAlgorithms.rs256,
    issuer: 'https://auth.example.com',
  ),
  decoder: DartJwtDecoder.withJwkSet(
    RemoteJwkSetSource(Uri.parse('https://auth.example.com/jwks.json')),
    validator: JwtValidator(expectedIssuer: 'https://auth.example.com'),
    allowedAlgorithms: JwsAlgorithms.rsa,
  ),
  accessTokenExpiration: const Duration(minutes: 15),
  authoritiesClaimName: 'roles',
);
```

Fields and defaults:

| Member | Default | Meaning |
| --- | --- | --- |
| `accessTokenExpiration` | 15 minutes | Access token lifetime. |
| `refreshTokenExpiration` | 7 days | Refresh token lifetime. |
| `authoritiesClaimName` | `roles` | Claim that holds authorities. |
| `audience` | `null` | Audience written to issued tokens and required on validation. |

`JwtClaimsSet` exposes the raw `claims` map plus `subject`, `issuer`, `audience` (a list), `id` (`jti`), `issuedAt`, `expiresAt`, `notBefore`, `getClaim<T>(name)`, `isExpired({now, clockSkew})` and `toJson()`.

`JwtValidator` takes `expectedIssuer`, `expectedAudience` or `expectedAudiences`, `clockSkew` (30 seconds), `requireExpiration` (true) and an optional `customValidator`. It checks, in order: `exp`, `nbf`, `iat`, `iss`, `aud`, then the custom predicate. `validate(claims, {now})` accepts a fixed clock for tests.

The encoder and decoder are ordinary interfaces, so you can supply your own:

- `JwtEncoder.encode(claims, {expiresIn, keyId})`; `DartJwtEncoder` is the built-in.
- `JwtDecoder.decode(token)` returns `Future<JwtClaimsSet>`; `DartJwtDecoder.withKey(...)` pins one key and `.withJwkSet(...)` resolves keys by `kid`.
- `JwsAlgorithms` holds the algorithm names (`hs256`, `rs256`, `es256`, ...) and the `all`, `hmac`, `rsa` and `ec` sets you pass as `allowedAlgorithms`.
- Key types are `JwtSecretKey` (HMAC), `JwtRsaKey` (`n`, `e`, and `d`, `p`, `q` for signing) and `JwtEcKey` (`crv`, `x`, `y`, and `d` for signing).
- `Jwk` wraps a JWK JSON object. `JwkSetSource.resolveKey(kid)` is implemented by `StaticJwkSetSource(Map<String, Jwk>)` and `RemoteJwkSetSource(uri, {cacheTtl, unknownKidCooldown, httpClient})`, which caches the set, coalesces refreshes, and fails closed.

Pin `allowedAlgorithms` in production rather than accepting the default full set.

## When verification fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| Signature error | Wrong secret or algorithm | Use the same key and algorithm on both sides |
| Expired | Access token lifetime is too short, or clocks differ | Refresh, or allow a small clock skew |
| Wrong audience | Token was issued for another service | Set `expectedAudience` and issue per service |
| Wrong issuer | Another environment signed it | Set `expectedIssuer` and separate secrets |
| Refresh token accepted as access | The token type was not checked (only `authenticate()` checks it) | Check `claims.getClaim<String>('type')` |
| Missing authorities | Roles were not included or the claim name differs | Set the roles claim consistently |

For the principal and provider model see [Authentication](./authentication.md). For external identity providers and JWK sets see [OAuth2 and OIDC](./oauth2-oidc.md).
