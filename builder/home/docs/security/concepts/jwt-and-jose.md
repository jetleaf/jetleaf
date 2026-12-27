---
title: JWT and JOSE
description: What a JSON Web Token contains, what a signature proves, and how JWS and JWE differ.
---

# JWT and JOSE

A JSON Web Token (JWT) is a compact, URL-safe way to carry a set of claims between parties, defined by RFC 7519. JOSE is the family of specifications underneath it: JSON Web Signature (JWS, RFC 7515), JSON Web Encryption (JWE, RFC 7516), JSON Web Key (JWK, RFC 7517) and JSON Web Algorithms (JWA, RFC 7518).

The single fact that shapes every rule on this page: **a JWT is signed, not secret**. A signature proves who issued the bytes and that nobody changed them. It does not hide them. Anyone holding the token can read its contents.

The protocol samples on this page show wire formats and HTTP exchanges. Each section also shows how the same idea is expressed with Jetleaf types in Dart you can compile. For how these ideas fit together, start with [Security fundamentals](./security-fundamentals.md).

## A token in three parts

A signed JWT is a string with three segments separated by dots:

```text
<base64url(header)>.<base64url(payload)>.<base64url(signature)>
```

| Segment | Content | Who reads it |
| --- | --- | --- |
| Header | JSON object describing the token: `alg`, `typ`, `kid`, and optional parameters | Anyone |
| Payload | JSON object holding the claims | Anyone |
| Signature | Bytes produced by signing the first two segments | The verifier |

The encoding is base64url, a URL-safe variant of base64: `-` and `_` replace `+` and `/`, and trailing `=` padding is removed. Base64url is an encoding, not encryption. It maps bytes to text and back. It gives no confidentiality.

Here is one header encoded by hand:

```text
JSON:      {"alg":"none"}
UTF-8:     7b 22 61 6c 67 22 3a 22 6e 6f 6e 65 22 7d
base64:    eyJhbGciOiJub25lIn0=
base64url: eyJhbGciOiJub25lIn0
```

The only difference between the last two lines is the stripped padding. Decoding reverses the process: base64url-decode, then parse the bytes as UTF-8 and JSON.

In Jetleaf, `JwtBase64Url` performs the unpadded encoding and decoding of every segment, and `JwtClaimsSet` is the decoded payload. It exposes `obtainSubject()`, `obtainIssuer()`, `obtainAudience()`, `obtainIssuedAt()`, `obtainExpiresAt()`, `obtainNotBefore()` and a typed `getClaim<T>(name)` lookup.

```dart title="lib/token_inspector.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Reads a compact token's segments without trusting them.
@Service()
class TokenInspector {
  const TokenInspector();

  Map<String, Object?> describe(String compact) {
    final segments = compact.split('.');
    final header = jsonDecode(
      utf8.decode(JwtBase64Url.decode(segments[0])),
    ) as Map<String, Object?>;
    final payload = jsonDecode(
      utf8.decode(JwtBase64Url.decode(segments[1])),
    ) as Map<String, Object?>;
    final claims = JwtClaimsSet(payload);

    return {
      'alg': header['alg'],
      'subject': claims.obtainSubject(),
      'audience': claims.obtainAudience(),
      'expiresAt': claims.obtainExpiresAt(),
    };
  }
}
```

A decoded JWT looks like this. The signature is shortened and does not verify; the header and payload are real encodings of the JSON shown.

```text
eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6IjIwMjYtMDMifQ.eyJpc3MiOiJodHRwczovL2F1dGguZXhhbXBsZS5jb20iLCJzdWIiOiJ1c2VyLTE4NDIiLCJhdWQiOiJvcmRlcnMtYXBpIiwiZXhwIjoxNzY3MjI1NjAwLCJuYmYiOjE3NjcyMjIwMDAsImlhdCI6MTc2NzIyMjAwMCwianRpIjoiM2Y5YzFhN2UiLCJzY29wZSI6Im9yZGVyczpyZWFkIn0.bm90LWEtcmVhbC1zaWduYXR1cmU
```

```json title="decoded header"
{
  "alg": "RS256",
  "typ": "JWT",
  "kid": "2026-03"
}
```

```json title="decoded payload"
{
  "iss": "https://auth.example.com",
  "sub": "user-1842",
  "aud": "orders-api",
  "exp": 1767225600,
  "nbf": 1767222000,
  "iat": 1767222000,
  "jti": "3f9c1a7e",
  "scope": "orders:read"
}
```

The signature is computed over the exact ASCII bytes of `header.payload`, including the base64url text, not over the decoded JSON. Two JSON documents with the same meaning but different key order or whitespace produce different signatures. A verifier must check the signature against the received bytes before it parses anything.

## Signed and encrypted: JWS and JWE

JOSE defines two ways to protect a token, and they answer different questions.

| | JWS | JWE |
| --- | --- | --- |
| Question answered | Who produced this, and was it changed? | Who can read this, and was it changed? |
| Confidentiality | No | Yes |
| Integrity | Yes | Yes |
| Compact form | Three parts: header, payload, signature | Five parts: header, encrypted key, IV, ciphertext, tag |
| Header parameters | `alg`, `kid`, `typ`, `crit` | `alg` (key management), `enc` (content encryption), `zip`, `kid` |
| Typical algorithms | `RS256`, `ES256`, `EdDSA`, `HS256` | `RSA-OAEP-256` + `A256GCM`, `ECDH-ES` + `A128GCM` |
| Payload visible to bearer | Yes | No |

A JWS signs. The payload stays readable; the signature lets a verifier detect tampering and confirm the signer held the key. This is what almost every access token and ID token uses.

A JWE encrypts. The payload is ciphertext, and only a holder of the decryption key reads it. The authentication tag protects integrity. A JWE can carry any bytes, including a complete JWS.

You can combine them: sign the claims, then encrypt the signed token. The result is a JWE whose plaintext is a JWS, sometimes called a nested JWT. The consumer decrypts first, then verifies the inner signature. Do this when claims must stay confidential in transit or at rest, or when a token passes through an untrusted intermediary that should not read it.

Jetleaf implements both forms. `DartJwtEncoder` and `DartJwtDecoder` produce and verify JWS tokens, while `DartJweEncoder` and `DartJweDecoder` encrypt and decrypt JWE tokens. `JwsAlgorithms` and `JweAlgorithms` hold the accepted identifier sets, so the algorithm is a configuration value, never a payload choice.

```dart title="lib/crypto_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Wires the JWS and JWE codecs used by [TokenCryptoService].
@Configuration()
class CryptoConfig {
  static const String SIGNING_SECRET = 'a-long-random-signing-secret';
  static const String CONTENT_SECRET = '0123456789abcdef0123456789abcdef';

  @Pod()
  JwtEncoder jwtEncoder() => DartJwtEncoder(
        signingKey: JwtSecretKey.fromString(SIGNING_SECRET),
        algorithm: JwsAlgorithms.HS256,
        issuer: 'https://auth.example.com',
      );

  @Pod()
  JwtDecoder jwtDecoder() => DartJwtDecoder.withKey(
        JwtSecretKey.fromString(SIGNING_SECRET),
        allowedAlgorithms: const {JwsAlgorithms.HS256},
        validator: JwtValidators.createDefault(
          issuer: 'https://auth.example.com',
          audiences: const ['orders-api'],
        ),
      );

  @Pod()
  JweEncoder jweEncoder() => DartJweEncoder(
        encryptionKey: JwtSecretKey.fromString(CONTENT_SECRET),
        algorithm: JweAlgorithms.DIR,
        encryptionAlgorithm: JweAlgorithms.A256GCM,
      );

  @Pod()
  JweDecoder jweDecoder() => DartJweDecoder.withKey(
        JwtSecretKey.fromString(CONTENT_SECRET),
        allowedKeyManagementAlgorithms: const {JweAlgorithms.DIR},
        allowedEncryptionAlgorithms: const {JweAlgorithms.A256GCM},
      );
}
```

```dart title="lib/token_crypto_service.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Signs, verifies, encrypts and decrypts token payloads.
@Service()
class TokenCryptoService {
  const TokenCryptoService(
    this._encoder,
    this._decoder,
    this._jweEncoder,
    this._jweDecoder,
  );

  final JwtEncoder _encoder;
  final JwtDecoder _decoder;
  final JweEncoder _jweEncoder;
  final JweDecoder _jweDecoder;

  String sign(Map<String, Object?> claims) => _encoder.encode(
        JwtClaimsSet(claims),
        expiresIn: const Duration(minutes: 15),
      );

  Future<JwtClaimsSet> verify(String compact) => _decoder.decode(compact);

  String encrypt(Map<String, Object?> claims) =>
      _jweEncoder.encode(utf8.encode(jsonEncode(claims)));

  Future<Map<String, Object?>> decrypt(String compact) async {
    final bytes = await _jweDecoder.decode(compact);
    return jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  }
}
```

Two rules keep the distinction clear:

- An encrypted token is not automatically trustworthy. The recipient still checks who encrypted it and who signed the inner content.
- A signed token is not private. If you would not print a claim on a postcard, do not put it in a JWS payload.

For where tokens sit in a broader session design, see [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md).

## Claims that matter

Claims are name/value pairs in the payload. RFC 7519 registers a small set with defined meanings. None are mandatory by the format, but a verifier usually requires several of them.

```mermaid
flowchart LR
  T[JWT payload] --> R[Registered claims]
  T --> P[Public claims]
  T --> C[Private claims]
  R --> R1[iss, sub, aud, exp, nbf, iat, jti]
  P --> P1[Namespaced or registered elsewhere, e.g. scope, azp, nonce]
  C --> C1[Agreed between issuer and verifier, e.g. tenant_id, roles]
```

*Registered claims have standard names, public claims avoid collisions, and private claims are agreed between two parties.*

| Claim | Type | Meaning | What a verifier checks |
| --- | --- | --- | --- |
| `iss` | String | Issuer that created the token | Exact match against a trusted issuer identifier |
| `sub` | String | Subject the token is about | Used to look up or build the principal, after verification |
| `aud` | String or array of strings | Intended recipient or recipients | Contains this service's identifier |
| `exp` | NumericDate | Expiration time; the token is invalid at or after it | Present, numeric, in the future, with small clock skew |
| `nbf` | NumericDate | Not-before time; the token is invalid before it | Numeric, not in the future, with small clock skew |
| `iat` | NumericDate | Issued-at time | Not in the future; informational freshness, not proof of authentication time |
| `jti` | String | Unique identifier for this token | Optional replay detection or revocation lookup |

`JwtClaimsSet` in Jetleaf is the immutable container for this payload. It normalizes `aud` to a list, converts the time claims from epoch seconds to UTC `DateTime`, and returns `null` for a missing or wrongly typed claim instead of throwing.

```dart title="lib/claims_reader.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Reads registered and private claims from a verified payload.
@Service()
class ClaimsReader {
  const ClaimsReader();

  Map<String, Object?> describe(JwtClaimsSet claims) => {
        'subject': claims.obtainSubject(),
        'issuer': claims.obtainIssuer(),
        'audience': claims.obtainAudience(),
        'id': claims.obtainId(),
        'issuedAt': claims.obtainIssuedAt(),
        'expiresAt': claims.obtainExpiresAt(),
        'expired': claims.isExpired(
          clockSkew: const Duration(seconds: 30),
        ),
        'tenant': claims.getClaim<String>('tenant_id'),
      };
}
```

### iss

`iss` names the authority that minted the token, for example `https://auth.example.com`. A verifier must compare it to a configured list of trusted issuers, not to a value read from the token itself. Treat the comparison as exact after normalizing only what the issuer documents, such as a trailing slash.

The issuer is half of the subject's identity. `sub` alone is not globally unique; the pair (`iss`, `sub`) is.

### aud

`aud` names the intended recipient. If your API is `orders-api`, a token whose audience is `billing-api` must be rejected even when the signature is valid. Otherwise a token stolen from one service is replayed against another.

`aud` may be a single string or a list. A verifier accepts the token when its own identifier is one of the values. Some ecosystems use URLs as audience values, others use short names; follow the issuer's convention.

### exp

`exp` is the last moment the token is valid, as seconds since the Unix epoch (a NumericDate). Check it on every request, with a small clock skew, for example 30 to 60 seconds. Without `exp`, a leaked token is valid forever.

A short lifetime limits the damage of a leak but does not make revocation instant. Pair short access tokens with refresh tokens.

### nbf

`nbf` is the earliest moment the token is valid. It protects against a token used before its intended start, usually because of clock differences or staged issuance. Reject a token whose `nbf` is far in the future; allow a small skew for ordinary drift.

### iat

`iat` records when the issuer created the token. It is useful for debugging and for rejecting tokens from the future, but it is not an authentication timestamp. In OpenID Connect, `auth_time` records when the user actually authenticated, and `iat` may be later, for example after a refresh.

### jti

`jti` is a unique identifier for the token. Use it when you need replay detection or a denylist: store the identifiers of revoked or already-used tokens until their `exp`. Without storage, `jti` is only a correlation id.

### sub

`sub` identifies the principal at the issuer: a user, a service, a device. Do not treat it as an email address or a database primary key. Map it through your own identity table, and never trust a `sub` from an unverified token.

Other claims you will meet include `typ` (media type), `azp` (authorized party, in OIDC), `nonce` (replay protection for ID tokens), `auth_time`, `scope`, `roles` and tenant or organization identifiers. Treat every one as untrusted input until the signature and the standard checks pass.

## Algorithm confusion and alg: none

The header is attacker-controlled. Before verification, it is only a hint about how the token was made. A verifier that lets the header choose its algorithm hands the attacker the decision.

Two classic failures follow.

**`alg: none`.** The JWS specification defines an unsecured JWT with the algorithm `none` and an empty signature. Some libraries accepted it by default, so an attacker could rewrite the payload, set `"alg":"none"`, drop the signature, and have the token accepted. Reject `none` unconditionally. A token with no signature proves nothing.

**Algorithm confusion.** A service verifies RSA tokens with a public key. The attacker changes the header to `HS256`, which is HMAC, and signs the token using the public RSA key as the HMAC secret. A naive verifier reads `HS256`, picks the HMAC path, and uses the same key material it holds for RSA. The signature validates because the attacker and the verifier used the same bytes. The public key was never secret.

| Attack | Precondition | Defense |
| --- | --- | --- |
| `alg: none` | Verifier accepts an empty signature | Reject `none` before any other check |
| RSA to HMAC confusion | One key used for both families; header selects algorithm | Fix the algorithm per key; never convert key types |
| HMAC secret guessed | Weak shared secret | Use a random secret at least as long as the hash output |
| Key id injection | `kid` used in a file path, query, or log without validation | Look `kid` up in a fixed map; never build paths or SQL from it |
| Remote key injection | Verifier honors `jku`, `x5u`, or embedded `jwk` | Ignore those headers; use a configured JWKS |
| Unknown critical header | Verifier ignores `crit` | Reject the token when `crit` names anything you do not understand |

The defense is the same in every case: the verifier owns the algorithm choice.

- Configure an allowlist per issuer or per key, such as `['RS256']` or `['ES256']`.
- Select the key by `kid` from a trusted set, then check that the key's type and `alg` match the allowlist.
- Reject `none`, and reject any algorithm not in the allowlist, before touching the claims.
- Ignore `jku`, `x5u`, `jwk` and `x5c` in the token header unless your deployment explicitly trusts them.
- Do not share one secret between signing and verification roles, or between algorithm families.

Jetleaf enforces the allowlist. `DartJwtDecoder` checks the header `alg` against its `allowedAlgorithms` set with `JwsAlgorithms.checkAllowed`, and `Jwk.canVerify` then re-checks the key's `use`, `alg`, `key_ops`, key type and parameters for that algorithm.

```dart title="lib/algorithm_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Fixes the algorithms this service accepts.
@Service()
class AlgorithmPolicy {
  const AlgorithmPolicy();

  /// RSA only: an HMAC token never reaches the key lookup.
  static const Set<String> ALLOWED = {JwsAlgorithms.RS256};

  String check(String headerAlgorithm) {
    JwsAlgorithms.checkAllowed(headerAlgorithm, ALLOWED);
    return headerAlgorithm;
  }
}
```

## Keys, key ids and rotation

A JWS is verified with a key. Symmetric algorithms such as `HS256` use one shared secret for signing and verification. Asymmetric algorithms use a private key to sign and a public key to verify, which is why they suit distributed systems: the verifier never needs the signing secret.

A JWK is a JSON representation of a key. A JWK set (JWKS) is a JSON document with a `keys` array, usually published at a well-known URL by the issuer.

```json title="jwks.json (values abbreviated)"
{
  "keys": [
    {
      "kty": "RSA",
      "kid": "2026-03",
      "use": "sig",
      "alg": "RS256",
      "n": "<base64url modulus>",
      "e": "AQAB"
    },
    {
      "kty": "RSA",
      "kid": "2025-11",
      "use": "sig",
      "alg": "RS256",
      "n": "<base64url modulus>",
      "e": "AQAB"
    }
  ]
}
```

`kid` selects one key from the set. It is a hint, not a trust anchor: the verifier looks it up in a set it already trusts. Filter keys by `use` (`sig`) and by `alg` so a token cannot select an encryption key or a key from another algorithm family.

In Jetleaf a JWK is `Jwk` and a set is `JwkSet`. A decoder reads keys through a `JwkSource`: `RemoteJwkSetSource` fetches and caches a published document, and `StaticJwkSetSource` serves a fixed map for pinned keys or tests.

```dart title="lib/jwks_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Pins the issuer's public keys and builds a verifying decoder.
@Configuration()
class JwksConfig {
  @Pod()
  JwkSetSource jwkSetSource() => StaticJwkSetSource({
        '2026-03': Jwk.fromJson({
          'kty': 'RSA',
          'kid': '2026-03',
          'use': 'sig',
          'alg': JwsAlgorithms.RS256,
          'n': '<base64url modulus>',
          'e': 'AQAB',
        }),
      });

  @Pod()
  JwtDecoder jwtDecoder(JwkSetSource jwkSetSource) =>
      DartJwtDecoder.withJwkSet(
        jwkSetSource,
        allowedAlgorithms: JwsAlgorithms.ASYMMETRIC,
        validator: JwtValidators.createDefault(
          issuer: 'https://issuer.example.com',
          audiences: const ['orders-api'],
        ),
      );
}
```

```dart title="lib/jwks_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Verifies a token against the trusted key set.
@Service()
class JwksService {
  const JwksService(this._decoder);

  final JwtDecoder _decoder;

  Future<JwtClaimsSet> verify(String token) => _decoder.decode(token);
}
```

To follow a published JWKS document instead of pinned keys, return `RemoteJwkSetSource(jwksUri, cacheTtl: const Duration(minutes: 15))` from the same `@Pod()` method. The decoder does not change: it resolves the key by `kid` through the `JwkSetSource` either way.

| Algorithm family | Signing key | Verifying key | Minimum guidance |
| --- | --- | --- | --- |
| `HS256`, `HS384`, `HS512` | Shared secret | Same shared secret | Random, at least the hash output length; never a password |
| `RS256`, `RS384`, `RS512` | RSA private key | RSA public key | At least 2048 bits; 3072 or more for long-lived keys |
| `PS256`, `PS384`, `PS512` | RSA private key | RSA public key | Same sizes; randomized padding |
| `ES256`, `ES384`, `ES512` | EC private key | EC public key | Curves P-256, P-384, P-521 respectively |
| `EdDSA` | Ed25519 private key | Ed25519 public key | Modern, compact alternative |

Rotation keeps a compromised key from staying useful and limits the lifetime of any single key.

1. Generate a new key pair with a new `kid`.
2. Publish the new public key in the JWKS alongside the old one.
3. Start signing new tokens with the new key.
4. Keep the old public key until every token it signed has expired.
5. Remove the old key, and destroy or archive the private key according to your policy.

Verifiers cache the JWKS for a bounded time. When they see an unknown `kid`, they refresh once, with a cooldown, so random key ids cannot force a fetch on every request. If the key stays unknown, reject the token. Keep private keys in a key management service or hardware module when the deployment supports it, and never ship a signing key to a service that only verifies.

`RemoteJwkSetSource` implements this caching policy: it coalesces concurrent refreshes, applies a cooldown to unknown-`kid` refreshes, honours `Cache-Control: max-age`, replays an `ETag`, and fails closed when the cache is too old.

## Validation order

Order matters because each step protects the next. Claim checks on an unverified payload are meaningless: an attacker can put any `iss`, `aud` or `sub` in a token they wrote.

```mermaid
flowchart TD
  A[Parse compact token] --> B{Allowed alg and trusted key?}
  B -- no --> X[Reject]
  B -- yes --> C{Signature valid?}
  C -- no --> X
  C -- yes --> D{exp, nbf, iat valid?}
  D -- no --> X
  D -- yes --> E{iss and aud match?}
  E -- no --> X
  E -- yes --> F[Map subject, check scopes, authorize]
```

*The verifier rejects at the first failed gate; claims are never used for a decision before the signature check.*

A workable sequence:

1. **Parse structurally.** Exactly three segments for a JWS, valid base64url, header is a JSON object, payload is a JSON object. Enforce a maximum token size.
2. **Choose the algorithm.** From your allowlist or the key's metadata, not from the header. Reject `none`.
3. **Resolve the key.** By `kid` from the trusted JWKS, filtered by `use` and `alg`.
4. **Verify the signature.** Over the exact received bytes.
5. **Check time.** `exp` is present and in the future, `nbf` is not in the future, and `iat` is not in the future, each with a small clock skew.
6. **Check the issuer.** `iss` equals a trusted issuer.
7. **Check the audience.** `aud` contains this service.
8. **Check token type and context.** `typ` is what you expect, `azp` matches the client in OIDC, `nonce` matches the stored value when you started the flow.
9. **Apply replay and revocation checks.** `jti` denylist or introspection, when the deployment needs them.
10. **Authorize.** Map scopes and claims to permissions, and combine them with the subject's own policy.

After step 4, the claims are trustworthy only to the extent that you trust the issuer. Steps 6 and 7 decide whether *this* issuer's token was meant for *this* service. Steps 8 to 10 decide what the caller may do. See [Access control models](./access-control-models.md) for the last part.

Jetleaf applies this order inside `DartJwtDecoder.decode`: the structure, algorithm allowlist, key filtering and signature come first, and only then is the `OAuth2TokenValidator` run. `JwtValidator` is the default policy; it composes `JwtTimestampValidator`, `JwtIssuerValidator`, `JwtAudienceValidator` and `JwtNonceValidator`, and `JwtValidators.createDefault` builds the standard subset.

```dart title="lib/claims_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Supplies the claim policy used after signature verification.
@Configuration()
class ValidationConfig {
  @Pod()
  JwtValidator jwtValidator() => JwtValidator(
        expectedIssuer: 'https://auth.example.com',
        expectedAudience: 'orders-api',
        clockSkew: const Duration(seconds: 30),
      );
}

/// Applies that policy to an already-verified claims set.
@Service()
class ClaimsPolicy {
  const ClaimsPolicy(this._validator);

  final JwtValidator _validator;

  OAuth2TokenValidatorResult check(JwtClaimsSet claims) =>
      _validator.validate(claims);
}
```

## Tokens are readable

Anyone who holds a JWT reads the header and payload: a user, a log aggregator, a proxy, a browser extension, a support tool. The signature does not change that.

That makes a JWT a **bearer credential**: whoever presents it is treated as its owner. Protect it like a password.

- Send it over TLS only, and never in a URL query string, where it lands in logs, browser history and `Referer` headers. See [Transport security](./transport-security.md).
- Do not log compact tokens. If you must log something, log `jti`, `sub` and `exp` after verification, and redact the rest.
- Keep claims minimal and non-sensitive. No passwords, government ids, card numbers, health data or full personal records.
- Give access tokens short lifetimes and keep refresh tokens in storage the client can protect. See [Browser security](./browser-security.md) for the browser trade-offs.
- Store tokens where your threat model supports it, and clear them on sign-out.

Short access tokens limit the damage of a leak, but they do not make revocation instant. `JwtTokenProvider` issues both kinds: access tokens carry roles and `type: access`, refresh tokens carry `type: refresh` and no roles, and `verifyToken` returns claims only after the signature and claim policy pass.

```dart title="lib/token_lifecycle.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

/// Wires the access/refresh token engine.
@Configuration()
class TokenConfig {
  @Pod()
  JwtTokenProvider jwtTokenProvider() => JwtTokenProvider.hmac(
        secret: 'a-long-random-signing-secret',
        issuer: 'https://auth.example.com',
        audience: 'orders-api',
      );
}

/// Issues short-lived access tokens and longer-lived refresh tokens.
@Service()
class TokenService {
  const TokenService(this._provider);

  final JwtTokenProvider _provider;

  String issueAccess(String subject, List<String> roles) =>
      _provider.generateAccessToken(subject: subject, roles: roles);

  String issueRefresh(String subject) =>
      _provider.generateRefreshToken(subject: subject);

  Future<JwtClaimsSet> verify(String token) => _provider.verifyToken(token);
}
```

A resource server sees the token in an `Authorization` header on every call:

```http title="Bearer token exchange"
GET /orders/42 HTTP/1.1
Host: api.example.com
Authorization: Bearer eyJhbGciOiJSUzI1NiIsImtpZCI6IjIwMjYtMDMifQ.eyJzdWIiOiJ1c2VyLTE4NDIiLCJhdWQiOiJvcmRlcnMtYXBpIn0.c2ln

HTTP/1.1 200 OK
Content-Type: application/json

{"id":42,"status":"shipped"}
```

When the token is missing, expired or invalid, the server answers `401` and describes the problem in `WWW-Authenticate`. It does not echo the token back.

```http title="Bearer challenge"
GET /orders/42 HTTP/1.1
Host: api.example.com

HTTP/1.1 401 Unauthorized
WWW-Authenticate: Bearer realm="orders", error="invalid_token", error_description="The access token expired"
```

:::warning
A JWE hides the payload, but it does not make a token safe to log or share. The holder with the decryption key can still read it, and a leaked token remains usable until it expires or is revoked.
:::

Treat the token as a pointer to a verified identity, not as a database. If a decision needs fresh state, such as a locked account or a changed role, check that state on the server rather than trusting a claim minted an hour ago.

If a signature checks out but the token is rejected, the cause is usually an audience or issuer mismatch, clock drift, or an expired access token. If a token is accepted when it should not be, check the algorithm allowlist and the audience first.

Continue with [OAuth2 and OIDC](./oauth2-and-oidc.md) for how tokens are obtained, [Credentials and factors](./credentials-and-factors.md) for what the subject proved to get one, and [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md) for where the token lives on the client.
