---
title: OAuth2 and OIDC
description: Resource server configuration, JWK sets and provider-specific flows.
---

# OAuth2 and OIDC

Use `OAuth2ResourceServer.withJwkSetUri` to verify tokens issued by an external identity provider:

```dart
final server = OAuth2ResourceServer.withJwkSetUri(
  Uri.parse('https://issuer.example.com/.well-known/jwks.json'),
  expectedIssuer: 'https://issuer.example.com',
  expectedAudience: 'orders-api',
);

final principal = await server.authenticateBearer(compactJwt);
```

With a locally configured key, use a decoder and validator directly:

```dart
final decoder = DartJwtDecoder.withKey(
  key,
  validator: JwtValidator(
    expectedIssuer: 'https://issuer.example.com',
    expectedAudience: 'orders-api',
    clockSkew: const Duration(seconds: 30),
  ),
);
final claims = decoder.decode(compactJwt);
```

Google, Apple, and GitHub provider verifiers (`GoogleOAuth2Provider`, `AppleOAuth2Provider`, `GitHubOAuth2Provider`) help verify OIDC identity tokens from those providers.
