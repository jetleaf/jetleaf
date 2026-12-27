---
title: Claims and validation
description: "JwtClaimsSet accessors, the validator order, the OAuth2 validator chain and clock skew."
---

# Claims and validation

Signature verification proves who signed a token. Claim validation decides
whether the signed token is acceptable to your application: is it expired, was
it issued for you, does it carry the claims your policy needs. This page covers
`JwtClaimsSet`, the container of decoded claims, and the validators that run
after the signature check. It is for developers wiring JWT verification into a
service and for anyone writing a policy of their own.

The signing and decoding side is covered in [JWT](../jwt.md) and
[JWT and JOSE in jetleaf_security](./jose-overview.md); the background concepts
are in [JWT and JOSE](../concepts/jwt-and-jose.md).

## JwtClaimsSet

`JwtClaimsSet` is the decoded payload of a compact JWS, wrapped in an
unmodifiable map. It gives you typed accessors for the registered claims and a
generic lookup for everything else. It applies no policy: a missing or
wrongly-typed claim returns `null` or an empty collection instead of throwing.
Whether that is acceptable is the validator's decision.

| Accessor | Claim | Returns |
| --- | --- | --- |
| `obtainSubject()` | `sub` | `String?` |
| `obtainIssuer()` | `iss` | `String?` |
| `obtainAudience()` | `aud` | `List<String>`; a single string becomes a one-element list |
| `obtainId()` | `jti` | `String?` |
| `obtainIssuedAt()` | `iat` | UTC `DateTime?` |
| `obtainExpiresAt()` | `exp` | UTC `DateTime?` |
| `obtainNotBefore()` | `nbf` | UTC `DateTime?` |
| `getClaim<T>(name)` | any | `T?` when the value is exactly a `T` |
| `claims` | all | unmodifiable `Map<String, Object?>` |
| `toJson()` | all | mutable, JSON-ready copy |

The time claims are seconds since the Unix epoch. An `int` or `double` is
converted; a numeric string is not, and yields `null`. `getClaim<T>` performs a
strict `is T` check with no numeric widening or string coercion.

The claims set also has three comparison helpers, each taking an optional
`now` and a `clockSkew`:

- `isExpired()` is true when `exp` is earlier than `now - clockSkew`.
- `isNotYetValid()` is true when `nbf` is later than `now - clockSkew`.
- `isIssuedInFuture()` is true when `iat` is later than `now - clockSkew`.

All three return `false` when the claim is absent. That is deliberate: the
container reports facts, and `JwtTimestampValidator` is what rejects a token
that omits `exp`.

```dart title="lib/claims_inspector.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class ClaimsInspector {
  const ClaimsInspector();

  String describe(JwtClaimsSet claims) {
    final subject = claims.obtainSubject() ?? 'anonymous';
    final audiences = claims.obtainAudience();
    final expiresAt = claims.obtainExpiresAt();
    final tenant = claims.getClaim<String>('tenant');
    return 'subject=$subject audiences=$audiences '
        'expiresAt=$expiresAt tenant=$tenant';
  }

  bool stillValid(JwtClaimsSet claims) {
    const skew = Duration(seconds: 30);
    return !claims.isExpired(clockSkew: skew) &&
        !claims.isNotYetValid(clockSkew: skew) &&
        !claims.isIssuedInFuture(clockSkew: skew);
  }
}
```

`stillValid` is useful for display or pre-checks. Do not use it in place of
the validator on a decoder, because it accepts a token that has no `exp` at
all.

## JwtValidator

`JwtValidator` is the default `OAuth2TokenValidator<JwtClaimsSet>`. It composes
the focused validators and an optional predicate into one policy. Its
constructor takes:

| Parameter | Purpose |
| --- | --- |
| `expectedIssuer` | Exact `iss` value; the issuer check is skipped when `null`. |
| `expectedAudience` | Convenience form for one accepted audience. |
| `expectedAudiences` | Accepted audiences; takes precedence over `expectedAudience`. |
| `clockSkew` | Tolerance shared by `exp`, `nbf` and `iat`. Default 30 seconds. |
| `requireExpiration` | Reject a token without `exp`. Default `true`. |
| `requireIssuer`, `requireAudience` | Reject a token missing those claims even with no expected value. |
| `customValidator` | Final predicate of type `ClaimsValidator`. |
| `expectedNonce`, `expectedAuthorizedParty`, `requireNonce` | OIDC nonce and `azp` checks. |

`validate` returns an `OAuth2TokenValidatorResult`; it never throws for a
policy failure. `DartJwtDecoder` is what turns a failed result into a
`JwtValidationException`.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class TokenConfig {
  @Pod()
  OAuth2TokenValidator<JwtClaimsSet> jwtValidator() => JwtValidator(
        expectedIssuer: 'https://issuer.example.com',
        expectedAudiences: const ['orders-api', 'billing-api'],
        clockSkew: const Duration(seconds: 30),
        customValidator: (claims) =>
            claims.getClaim<String>('tenant') == 'acme',
      );
}
```

### The order

`JwtValidator.validate` runs its checks in a fixed order and collects every
error before returning. It does not stop at the first failure.

| Step | Claim | Check runs |
| --- | --- | --- |
| 1 | `exp` | Always. A present `exp` is compared; an absent one is an error when `requireExpiration` is true. |
| 2 | `nbf` | Always when present. |
| 3 | `iat` | Always when present. |
| 4 | `iss` | Only when `expectedIssuer` is set or `requireIssuer` is true. |
| 5 | `aud` | Only when an expected audience is configured or `requireAudience` is true. |
| 6 | `nonce`, `azp` | Only when a nonce or authorized party is configured, or `requireNonce` is true. |
| 7 | custom | Last, when `customValidator` is supplied. |

Expiry is always checked: every call runs the timestamp validator, so a token
with an `exp` in the past is rejected no matter what else is configured. The
issuer and audience checks are opt-in, because a validator with no expected
value has nothing to compare against. The custom predicate runs last, after
every built-in check, and a `false` result adds one more error.

### Clock skew

One `clockSkew` is shared by the three timestamp comparisons:

- `exp` is honoured until `exp + clockSkew`.
- `nbf` is accepted from `now - clockSkew`.
- `iat` is accepted from `now - clockSkew`.

The default is 30 seconds. Keep it in seconds, not minutes: it widens the
window in which an expired or not-yet-valid token is accepted. Set the same
value on the service that issues tokens and the service that verifies them.

```dart title="lib/token_clock.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class TokenClock {
  const TokenClock();

  OAuth2TokenValidatorResult check(JwtClaimsSet claims, DateTime now) =>
      JwtTimestampValidator(
        clockSkew: const Duration(seconds: 10),
      ).validate(claims, now: now);
}
```

The optional `now` argument exists on the concrete `JwtTimestampValidator`,
not on the `OAuth2TokenValidator` interface. It is what makes the boundary
testable: a token exactly at `exp + clockSkew` is still valid, because the
comparison is strict.

### requireExpiration

`requireExpiration` defaults to `true`, so a token with no `exp` is rejected
with the error `JWT token is missing the exp claim`. Set it to `false` only for
token formats that legitimately omit expiry, such as some ID tokens used for
display.

Even when it is `false`, a present `exp` is still checked for expiry. The flag
only decides what happens when the claim is missing.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class SessionTokenConfig {
  @Pod()
  OAuth2TokenValidator<JwtClaimsSet> sessionValidator() => JwtValidator(
        expectedIssuer: 'https://issuer.example.com',
        requireExpiration: false,
      );
}
```

## The validator chain

`OAuth2TokenValidator<T>` is a single method,
`OAuth2TokenValidatorResult validate(T token)`. `DelegatingOAuth2TokenValidator`
holds an ordered list of validators and runs all of them, merging every error.
It does not short-circuit, so the caller sees the complete set of problems at
once. `DartJwtDecoder` accepts any `OAuth2TokenValidator<JwtClaimsSet>`, which
makes the chain the extension point of the whole subsystem: you can add policy
without changing the decoder.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class JwtPolicyConfig {
  @Pod()
  OAuth2TokenValidator<JwtClaimsSet> jwtValidator(
    TenantClaimValidator tenantValidator,
  ) =>
      DelegatingOAuth2TokenValidator<JwtClaimsSet>([
        JwtValidators.createDefault(
          issuer: 'https://issuer.example.com',
          audiences: const ['orders-api'],
        ),
        tenantValidator,
      ]);
}
```

### JwtValidators

`JwtValidators.createDefault` builds the standard chain: timestamp validation,
then the issuer and audience checks that the arguments enable. Its parameters
are `issuer`, `audiences`, `clockSkew`, `requireExpiration`, `requireIssuer` and
`requireAudience`.

The issuer check is added when `issuer` is non-null or `requireIssuer` is true.
The audience check is added when the audience list is non-empty or
`requireAudience` is true. Otherwise the chain contains only timestamp
validation.

### Timestamp

`JwtTimestampValidator` checks `exp`, `nbf` and `iat` with one `clockSkew` and a
`requireExpiration` flag. Use it directly when you want only time checks, for
example in a refresh flow that validates the rest separately.

### Issuer

`JwtIssuerValidator` takes an allowlist of issuers and an optional
`requireIssuer`. Its rules:

- With an empty allowlist and `requireIssuer` false, any issuer is accepted.
- A token with no `iss` is rejected when `requireIssuer` is true or the
  allowlist is non-empty.
- A token whose `iss` is not in a non-empty allowlist is rejected.

The allowlist is exposed as an unmodifiable set.

### Audience

`JwtAudienceValidator` takes expected audiences and an optional
`requireAudience`. The token passes when at least one of its audiences is
expected. A token with no `aud` is rejected when `requireAudience` is true or
an expected audience is configured. Because `JwtClaimsSet.obtainAudience()`
normalizes a single string to a list, both `"aud": "orders-api"` and
`"aud": ["orders-api"]` work.

### Nonce

`JwtNonceValidator` handles the OIDC `nonce` and `azp` claims:

- `nonce` is compared only when `expectedNonce` is supplied; a mismatch or a
  missing claim is rejected.
- `azp` is compared when `expectedAuthorizedParty` is supplied.
- `requireNonce` rejects a token with no `nonce` even without an expected
  value.

The nonce belongs to one authentication request, so construct this validator
where that request's nonce is known rather than in a long-lived pod.

## Custom validators

There are two ways to add policy. The first is the `customValidator` predicate
on `JwtValidator`. `ClaimsValidator` is defined as
`bool Function(JwtClaimsSet claims)`; returning `false` produces the error
`JWT failed custom validation`. It runs after every built-in check, as shown
in the order table.

```dart title="lib/security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class TenantPolicyConfig {
  @Pod()
  OAuth2TokenValidator<JwtClaimsSet> tenantValidator() => JwtValidator(
        expectedIssuer: 'https://issuer.example.com',
        customValidator: (claims) =>
            claims.getClaim<String>('tenant') == 'acme',
      );
}
```

The second is your own `OAuth2TokenValidator<JwtClaimsSet>`. Use it when the
check should be reusable, should produce a specific `OAuth2Error` code, or
should be composed into a `DelegatingOAuth2TokenValidator` alongside other
policy.

```dart title="lib/tenant_claim_validator.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class TenantClaimValidator implements OAuth2TokenValidator<JwtClaimsSet> {
  const TenantClaimValidator();

  @override
  OAuth2TokenValidatorResult validate(JwtClaimsSet token) {
    if (token.getClaim<String>('tenant') == null) {
      return OAuth2TokenValidatorResult.failure(
        const OAuth2Error('invalid_token', 'JWT token has no tenant'),
      );
    }
    return OAuth2TokenValidatorResult.SUCCESS;
  }
}
```

Because it is a pod, the configuration above receives it through constructor
injection and appends it to the chain. A validator reports errors; it does not
throw for an invalid token.

## Failure types

A validation failure travels as data first and as an exception at the decoder
boundary.

| Type | Role |
| --- | --- |
| `OAuth2Error` | One failure: a `code` such as `invalid_token` and a safe `description`. |
| `OAuth2TokenValidatorResult` | The collected errors, `hasErrors()`, the shared `SUCCESS`, and the `failure(error)` factory. |
| `JwtValidationException` | Thrown by the decoder when the claims fail policy; extends `AuthenticationException`. |
| `BadCredentialsException` | Thrown for a malformed token or a bad signature. |

The descriptions name the failed check and never repeat the configured issuer,
audience or other secret. The decoder verifies the signature first, and only
then validates the claims, so a `JwtValidationException` means the token was
cryptographically valid but did not satisfy your policy.

```dart title="lib/token_verifier.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class TokenVerifier {
  TokenVerifier(this._decoder);

  final JwtDecoder _decoder;

  Future<JwtClaimsSet?> verify(String compact) async {
    try {
      return await _decoder.decode(compact);
    } on JwtValidationException {
      // Signature was valid; one or more claims failed policy.
      return null;
    } on AuthenticationException {
      // Malformed token or invalid signature.
      return null;
    }
  }
}
```

Catch `JwtValidationException` when you want to distinguish a policy failure
from a bad signature, or `AuthenticationException` when you treat both the
same. The complete hierarchy is in [Security exceptions](./exceptions.md).
