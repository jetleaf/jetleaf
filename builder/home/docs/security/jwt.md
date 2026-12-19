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

The HMAC provider signs with a shared secret and uses a closed algorithm allowlist. Verification checks the signature before it trusts any claim, and keys are filtered by use and type.

Read the secret from the environment, never from source. Use a different secret per environment, or a token from staging will verify in production.

## Issue tokens

```dart title="lib/token_service.dart"
final accessToken = provider.generateAccessToken(
  subject: 'alice',
  roles: ['ADMIN'],
);

final refreshToken = provider.generateRefreshToken(subject: 'alice');
```

`generateAccessToken` sets the subject, the audience when configured, the roles claim, and the expiry, plus any `additionalClaims`. It also marks the token type as access. `generateRefreshToken` does the same for a refresh token without roles.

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

`verifyToken` checks the signature and returns a `JwtClaimsSet`. It does not decide whether your application should accept the token. Check the token type, the issuer and the audience yourself, or configure a validator.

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

## When verification fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| Signature error | Wrong secret or algorithm | Use the same key and algorithm on both sides |
| Expired | Access token lifetime is too short, or clocks differ | Refresh, or allow a small clock skew |
| Wrong audience | Token was issued for another service | Set `expectedAudience` and issue per service |
| Wrong issuer | Another environment signed it | Set `expectedIssuer` and separate secrets |
| Refresh token accepted as access | Token type was not checked | Check `claims.getClaim<String>('type')` |
| Missing authorities | Roles were not included or the claim name differs | Set the roles claim consistently |

For the principal and provider model see [Authentication](./authentication.md). For external identity providers and JWK sets see [OAuth2 and OIDC](./oauth2-oidc.md).
