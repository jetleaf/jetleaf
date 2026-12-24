---
title: JwtTokenProvider
description: Issue access and refresh tokens, verify them, extract authorities and use the provider as an AuthenticationProvider.
---

# JwtTokenProvider

`JwtTokenProvider` is the high-level JWT service in `jetleaf_security`. It
issues signed access and refresh tokens, verifies incoming ones, turns a
verified claim set into authorities, and implements `AuthenticationProvider`
so a `ProviderManager` can authenticate bearer requests with it.

Use this page when you are wiring JWT into an application, or when you need to
know exactly what the provider does and does not check. The cryptographic
primitives underneath it are covered in [JOSE overview](./jose-overview.md);
the general token model is in [JWT](../jwt.md).

## Constructing one

### The HMAC helper

`JwtTokenProvider.hmac` builds an encoder and a decoder around one symmetric
secret. It is the shortest path when one service both issues and verifies
tokens.

```dart title="lib/security_configuration.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
final class SecurityConfiguration {
  const SecurityConfiguration();

  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: Platform.environment['JWT_SECRET']!,
        issuer: 'https://auth.example.com',
        audience: 'orders-api',
      );
}
```

The factory configures `DartJwtEncoder` with `HS256` and the issuer, and
`DartJwtDecoder.withKey` with an allowlist of exactly `{HS256}`. It also passes
the issuer, audience and `clockSkew` (30 seconds by default) to a
`JwtValidator`. Because the allowlist is narrowed to `HS256`, a token signed
with `HS384` or `HS512` is rejected even though the same secret could verify
it.

Read the secret from the environment, not from source. A different secret per
environment keeps a staging token from verifying in production.

### The primary constructor

The unnamed constructor takes the encoder and decoder directly. Use it when
you need RSA, EC, a JWK set, or your own claim policy.

```dart title="lib/security_configuration.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
final class SecurityConfiguration {
  const SecurityConfiguration();

  @Pod()
  JwtTokenProvider jwtTokenProvider() {
    final secret = JwtSecretKey.fromString(
      Platform.environment['JWT_SECRET']!,
    );
    return JwtTokenProvider(
      encoder: DartJwtEncoder(
        signingKey: secret,
        algorithm: JwsAlgorithms.HS256,
        issuer: 'https://auth.example.com',
      ),
      decoder: DartJwtDecoder.withKey(
        secret,
        allowedAlgorithms: {JwsAlgorithms.HS256},
        validator: JwtValidator(
          expectedIssuer: 'https://auth.example.com',
          expectedAudience: 'orders-api',
        ),
      ),
      accessTokenExpiration: const Duration(minutes: 10),
      refreshTokenExpiration: const Duration(days: 30),
      authoritiesClaimName: 'scope',
    );
  }
}
```

`encoder` and `decoder` are required. Everything else has a default. With this
constructor the provider does not configure the decoder for you: the issuer,
audience and clock skew that verification enforces come from the
`JwtValidator` you pass to the decoder.

## Issuing

### Access tokens

`generateAccessToken` returns a signed compact JWT string:

```dart title="lib/token_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
final class TokenService {
  TokenService(this._jwt);

  final JwtTokenProvider _jwt;

  String issueAccess(String subject, List<String> roles) =>
      _jwt.generateAccessToken(subject: subject, roles: roles);
}
```

The payload carries `sub`, `type: access`, `aud` when an audience is
configured, and the roles claim when `roles` is not empty. The claim name is
`authoritiesClaimName` (`roles` by default). The encoder adds `iat` when it is
absent, sets `exp`, and adds `iss` from its own configuration when the claims do
not already carry one.

### Refresh tokens

`generateRefreshToken` produces a token with `type: refresh` and no roles
claim:

```dart title="lib/token_service.dart"
String issueRefresh(String subject) =>
    _jwt.generateRefreshToken(subject: subject);
```

A refresh token is meant for renewal only. It is not an authentication
credential; see [As an AuthenticationProvider](#as-an-authenticationprovider)
for the check that enforces that.

### Extra claims, expiry and key id

`additionalClaims` are merged first. The provider then writes `sub`, `type`,
and `aud` (when configured), so those reserved entries always win. You cannot
turn an access token into a refresh token through `additionalClaims`.

`expiresIn` overrides the configured lifetime for one token. `keyId` puts a
`kid` in the protected header, which a `DartJwtDecoder.withJwkSet` uses to pick
the verification key.

```dart title="lib/token_service.dart"
String issueTenantToken(String subject, String tenant) =>
    _jwt.generateAccessToken(
      subject: subject,
      additionalClaims: {'tenant': tenant},
      expiresIn: const Duration(minutes: 5),
      keyId: 'key-2026-01',
    );
```

## Verifying

`verifyToken` decodes the token and returns a `JwtClaimsSet` only after the
signature, the algorithm allowlist, key filtering and the claim policy all
pass. It throws `AuthenticationException` (a `BadCredentialsException` or a
`JwtValidationException`) on failure.

It does **not** check the `type` claim. A caller that uses `verifyToken`
directly must check the type itself before treating the claims as an access
credential.

```dart title="lib/session_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
final class SessionService {
  SessionService(this._jwt);

  final JwtTokenProvider _jwt;

  Future<String?> accessSubject(String token) async {
    final claims = await _jwt.verifyToken(token);
    if (claims.getClaim<String>('type') !=
        JwtTokenProvider.ACCESS_TOKEN_TYPE) {
      return null;
    }
    return claims.obtainSubject();
  }
}
```

Expiry is always checked because `JwtValidator` requires `exp` by default.
Issuer and audience are checked when the validator is configured with them.
Read standard claims with `obtainSubject()`, `obtainIssuer()`,
`obtainAudience()`, `obtainExpiresAt()` and `getClaim<T>(name)`.

## Extracting authorities

`extractAuthorities` runs the configured `JwtGrantedAuthoritiesConverter` over
a verified claim set. The default converter reads `authoritiesClaimName`: a
list is mapped entry by entry, and a non-empty string is split on whitespace
and commas. A missing claim or an unexpected shape yields an empty set.

```dart title="lib/permission_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
final class PermissionService {
  PermissionService(this._jwt);

  final JwtTokenProvider _jwt;

  Future<Set<String>> permissionsOf(String token) async {
    final claims = await _jwt.verifyToken(token);
    return _jwt
        .extractAuthorities(claims)
        .map((authority) => authority.obtainAuthority())
        .toSet();
  }
}
```

The claim name is configurable, and so is the prefix. Pass a converter to the
provider when your roles live under another claim:

```dart title="lib/security_configuration.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
final class SecurityConfiguration {
  const SecurityConfiguration();

  @Pod()
  JwtTokenProvider jwtTokenProvider() {
    final key = JwtSecretKey.fromString(
      Platform.environment['JWT_SECRET']!,
    );
    return JwtTokenProvider(
      encoder: DartJwtEncoder(
        signingKey: key,
        algorithm: JwsAlgorithms.HS256,
      ),
      decoder: DartJwtDecoder.withKey(
        key,
        allowedAlgorithms: {JwsAlgorithms.HS256},
      ),
      authoritiesConverter:
          const DefaultJwtGrantedAuthoritiesConverter(
        claimName: 'scope',
        authorityPrefix: 'SCOPE_',
      ),
    );
  }
}
```

When you pass `authoritiesConverter`, `authoritiesClaimName` no longer affects
extraction; the converter owns the mapping.

## As an AuthenticationProvider

`JwtTokenProvider` implements `AuthenticationProvider`. `supports` returns
`true` only for a `JwtAuthenticationToken`. `authenticate`:

- returns `null` for another token type or an empty raw token, so the manager
  can try the next provider;
- verifies the token;
- rejects anything whose `type` is not exactly `access` with a
  `BadCredentialsException` (refresh tokens, ID tokens and untyped tokens);
- builds the authenticated token through `authenticationConverter`, which
  defaults to `DefaultJwtAuthenticationConverter` over the provider's
  authorities converter.

This type check is the difference from `verifyToken`: it lives in
`authenticate`, not in verification.

Register the provider in a `ProviderManager`:

```dart title="lib/security_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Configuration()
final class SecurityConfiguration {
  const SecurityConfiguration();

  @Pod()
  AuthenticationManager authenticationManager(JwtTokenProvider jwt) =>
      ProviderManager([jwt]);
}
```

Then authenticate a bearer token through the manager:

```dart title="lib/bearer_login_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
final class BearerLoginService {
  BearerLoginService(this._manager);

  final AuthenticationManager _manager;

  Future<Authentication> signIn(String rawToken) => _manager.authenticate(
        JwtAuthenticationToken.unauthenticated(rawToken),
      );
}
```

The result is a `JwtAuthenticationToken` whose `isAuthenticated()` is `true`,
whose principal is the claims map, and whose authorities come from the
converter. For the manager's ordering and failure rules, see
[Authentication managers and providers](./managers-and-providers.md).

## Designing the claim set

Keep access tokens short and refresh tokens long. The defaults are 15 minutes
and 7 days, and that split is the point: an access token is presented on every
request and is hard to revoke, while a refresh token is presented rarely and
can be rotated or stored more carefully.

- Put `sub`, `type`, `aud` and the authorities in an access token.
- Keep the roles claim small and consistent with what authorization checks.
- Do not put passwords, secrets, card numbers or personal data in any claim.
  A JWT is signed, not encrypted, and anyone holding it can read the payload.
- Do not put rapidly changing state in a long-lived refresh token; it will be
  stale before it expires.
- Rotate refresh tokens on use if you need revocation, and store them securely
  on the client.

```dart title="lib/login_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jetleaf_security.dart';

@Service()
final class LoginService {
  LoginService(this._jwt);

  final JwtTokenProvider _jwt;

  ({String access, String refresh}) login(
    String subject,
    List<String> roles,
  ) {
    final access = _jwt.generateAccessToken(
      subject: subject,
      roles: roles,
      expiresIn: const Duration(minutes: 5),
    );
    final refresh = _jwt.generateRefreshToken(
      subject: subject,
      expiresIn: const Duration(days: 30),
    );
    return (access: access, refresh: refresh);
  }
}
```

:::warning
A JWT payload is readable by anyone who holds the token. Never put a secret in
a claim, and treat the compact string as a credential.
:::

## Defaults table

| Member | Default | Meaning |
| --- | --- | --- |
| `accessTokenExpiration` | 15 minutes | Lifetime of an access token when `expiresIn` is omitted. |
| `refreshTokenExpiration` | 7 days | Lifetime of a refresh token when `expiresIn` is omitted. |
| `authoritiesClaimName` | `roles` | Claim read by the default authorities converter. |
| `audience` | `null` | Audience written to issued tokens; the HMAC helper also requires it on validation. |
| `authoritiesConverter` | `DefaultJwtGrantedAuthoritiesConverter(claimName: authoritiesClaimName)` | Maps verified claims to authorities. |
| `authenticationConverter` | `null` | `authenticate` falls back to `DefaultJwtAuthenticationConverter`. |
| `clockSkew` (HMAC helper) | 30 seconds | Timestamp tolerance passed to `JwtValidator`. |
| `ACCESS_TOKEN_TYPE` | `access` | The reserved `type` value of an access token. |
| `REFRESH_TOKEN_TYPE` | `refresh` | The reserved `type` value of a refresh token. |

For the authority and principal types, see
[Users and authorities](./users-and-authorities.md). For the exception
hierarchy thrown here, see [Exceptions](./exceptions.md).
