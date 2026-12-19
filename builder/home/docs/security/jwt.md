---
title: JWT
description: Token creation, claims, verification and validators.
---

# JWT

Create a provider with a shared HMAC secret (or configure a key pair):

```dart
final provider = JwtTokenProvider.hmac(
  secret: Platform.environment['JWT_SECRET']!,
  issuer: 'https://auth.example.com',
  audience: 'orders-api',
  accessTokenExpiration: const Duration(minutes: 15),
  refreshTokenExpiration: const Duration(days: 7),
);

final accessToken = provider.generateAccessToken(
  subject: 'alice',
  roles: ['ADMIN'],
);

final refreshToken = provider.generateRefreshToken(subject: 'alice');

final claims = await provider.verifyToken(accessToken);
print(claims.subject);
```

- Signatures are verified before claims, algorithms come from a closed allowlist, and keys are filtered by use and type.
- Configure `JwtValidator(expectedIssuer: ..., expectedAudience: ..., clockSkew: Duration(seconds: 30))` so issuer, audience, and expiry match between issuer and verifier.
- Because `JwtTokenProvider` implements `AuthenticationProvider`, adding it to `ProviderManager` allows `Authorization: Bearer <token>` requests to authenticate automatically.
- Use environment configuration for secrets. Never commit signing secrets or reuse them across environments.
- Store refresh tokens securely on the client and rotate them on use if your threat model requires revocation.
