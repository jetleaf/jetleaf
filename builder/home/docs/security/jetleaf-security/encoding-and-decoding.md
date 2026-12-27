---
title: Encoding and verifying JWTs
description: "Signing with JwtEncoder, verifying with JwtDecoder, pinning algorithms, and encrypting with JWE."
---

# Encoding and verifying JWTs

This page covers the two halves of a token exchange in
`package:jetleaf_security/jwt.dart`: producing a signed compact JWS with
`JwtEncoder`, and turning it back into claims with `JwtDecoder`. It also covers
the JWE pair for encrypted payloads and the header rules both decoders enforce.
It is for developers who wire token issuance and verification into a Jetleaf
application.

The format background is in [JWT and JOSE](../concepts/jwt-and-jose.md), the
algorithm and primitive map is in
[JWT and JOSE in jetleaf_security](./jose-overview.md), and key handling is in
[Keys, JWK and JWKS](./keys-and-jwk.md).

## JwtEncoder

`JwtEncoder` has one method:

```dart
String encode(JwtClaimsSet claims, {Duration? expiresIn, String? keyId});
```

It returns the unpadded `header.payload.signature` string. The output is a
credential: treat it as sensitive and clear it from request state once it has
been verified.

### DartJwtEncoder

`DartJwtEncoder` is the built-in implementation. Its constructor takes the
signing key, the JWA algorithm and an optional issuer:

| Parameter | Default | Meaning |
| --- | --- | --- |
| `signingKey` | required | `JwtSecretKey`, `JwtRsaKey` or `JwtEcKey`. |
| `algorithm` | `JwsAlgorithms.HS256` | Must belong to the key's family. |
| `issuer` | `null` | `iss` written when the claims do not carry one. |

The algorithm is checked against `JwsAlgorithms.ALL` on every call, and the key
is checked against the algorithm family before any signature is produced. A
secret paired with `RS256`, or an RSA key without `d`, `p` and `q`, throws
`IllegalArgumentException` instead of emitting a token that cannot be verified.

Register the encoder as a pod:

```dart title="lib/token_config.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class TokenConfig {
  @Pod()
  JwtSecretKey signingKey() =>
      JwtSecretKey.fromString(Platform.environment['JWT_SECRET']!);

  @Pod()
  JwtEncoder jwtEncoder(JwtSecretKey key) => DartJwtEncoder(
        signingKey: key,
        algorithm: JwsAlgorithms.HS256,
        issuer: 'https://issuer.example.com',
      );
}
```

### Claims, expiry and key id

`encode` copies the claims before it injects anything, so the `JwtClaimsSet`
you pass is not modified. Three standard claims are managed for you:

- `exp` is set from `expiresIn`, measured from the current UTC time in epoch
  seconds, and replaces any `exp` already in the claims.
- `iat` is added only when it is absent.
- `iss` is taken from the encoder's `issuer` only when the claims have no `iss`.

`keyId` writes a `kid` into the protected header. The verifier uses it to find
candidate keys; it is a lookup hint, not proof that the key is suitable.

```dart title="lib/token_issuer.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class TokenIssuer {
  TokenIssuer(this._encoder);

  final JwtEncoder _encoder;

  String issue(String subject) => _encoder.encode(
        JwtClaimsSet({'sub': subject, 'scope': 'orders:read'}),
        expiresIn: const Duration(minutes: 15),
        keyId: 'signing-2026-01',
      );
}
```

The result is a three-segment string whose payload carries `sub`, `scope`,
`exp`, `iat` and, when configured, `iss`.

## JwtDecoder

`JwtDecoder` has one method:

```dart
Future<JwtClaimsSet> decode(String token);
```

The decoder verifies before it returns claims. There is no mode that returns
the payload of an unverified token: the structure is checked, the header is
checked, `alg` is checked against the allowlist, a key is resolved, at least one
signature must verify, and only then is the claims policy applied. Any failure
throws an `AuthenticationException`.

### withKey

`DartJwtDecoder.withKey` pins one static key. Use it when a single issuer signs
tokens with a key you already hold:

```dart title="lib/decoder_config.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class DecoderConfig {
  @Pod()
  JwtSecretKey verificationKey() =>
      JwtSecretKey.fromString(Platform.environment['JWT_SECRET']!);

  @Pod()
  JwtDecoder jwtDecoder(JwtSecretKey key) => DartJwtDecoder.withKey(
        key,
        allowedAlgorithms: const {JwsAlgorithms.HS256},
        validator: JwtValidator(
          expectedIssuer: 'https://issuer.example.com',
          expectedAudience: 'orders-api',
        ),
      );
}
```

The key's family must still match the token algorithm. A static HMAC secret is
never used for an RSA or EC token.

### withJwkSet

`DartJwtDecoder.withJwkSet` resolves keys by `kid` from a `JwkSetSource`, and
`withJwkSource` does the same for any `JwkSource`. Use them when the issuer
publishes a key set and rotates keys:

```dart title="lib/remote_decoder_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class RemoteDecoderConfig {
  @Pod()
  JwkSetSource issuerKeys() => RemoteJwkSetSource(
        Uri.parse('https://issuer.example.com/.well-known/jwks.json'),
        cacheTtl: const Duration(minutes: 15),
      );

  @Pod()
  JwtDecoder jwtDecoder(JwkSetSource keys) => DartJwtDecoder.withJwkSet(
        keys,
        allowedAlgorithms: JwsAlgorithms.ASYMMETRIC,
        validator: JwtValidator(expectedIssuer: 'https://issuer.example.com'),
      );
}
```

Every candidate returned for the `kid` is tried; the token is accepted when one
signature verifies. A missing or unusable key fails closed with
`BadCredentialsException`. Caching and refresh behavior are covered in
[Keys, JWK and JWKS](./keys-and-jwk.md).

### Algorithm allowlist

The untrusted `alg` header never chooses the algorithm. It is compared against
the decoder's `allowedAlgorithms`, and it can only narrow what the application
already accepts. When you do not pass an allowlist, the default follows the key
type:

| Decoder | Default allowlist |
| --- | --- |
| `withKey` with `JwtSecretKey` | `JwsAlgorithms.HMAC` |
| `withKey` with `JwtRsaKey` | `JwsAlgorithms.RSA_ALL` |
| `withKey` with `JwtEcKey` | `JwsAlgorithms.EC` |
| `withJwkSet` / `withJwkSource` | `JwsAlgorithms.ASYMMETRIC` |

The JWKS default is asymmetric because a public key document must never supply
an `oct` key that could be used as an HMAC secret. Prefer an explicit family set
in production:

```dart title="lib/pinned_decoder.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class PinnedDecoder {
  @Pod()
  // JwtRsaKey comes from a key configuration; see Keys, JWK and JWKS.
  JwtDecoder jwtDecoder(JwtRsaKey publicKey) => DartJwtDecoder.withKey(
        publicKey,
        // The issuer only signs with RS256; do not accept PS256 or ES256.
        allowedAlgorithms: const {JwsAlgorithms.RS256},
      );
}
```

## Reserved claims and crit

Reserved claims belong to the code that mints the token. `JwtClaimsSet` wraps
its map with `Map.unmodifiable`, so a verified claim set cannot be changed
after construction. When `JwtTokenProvider` builds a token it merges
`additionalClaims` first and writes `sub`, `type` and `aud` after them, so those
values always win and a caller cannot turn an access token into another token
type. At the encoder level, `exp` from `expiresIn` replaces a supplied `exp`.

The `crit` header is a different kind of reservation: it lists header
parameters that the recipient must understand. Both decoders understand none
(`UNDERSTOOD_CRITICAL_HEADERS` is empty), so a token with any `crit` entry is
rejected. The JWT decoder also rejects `b64: false` and a `typ` outside `JWT`,
`at+jwt` and `application/at+jwt`; the JWE decoder rejects `zip`.

You can inspect a header, but only the decoder's rejection is authoritative:

```dart title="lib/header_inspector.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class HeaderInspector {
  const HeaderInspector();

  /// Reads the protected header without trusting any value in it.
  Map<String, Object?> peek(String compact) =>
      jsonDecode(utf8.decode(JwtBase64Url.decode(compact.split('.').first)))
          as Map<String, Object?>;
}
```

A header that looks acceptable here can still be rejected by `decode`.

## JWE

JWE protects the payload by encryption rather than signing. `JweEncoder`
produces a five-segment compact string, and `JweDecoder` returns plaintext only
after the authentication tag has been verified. The `alg` (key management) and
`enc` (content encryption) header values are untrusted and are checked against
separate allowlists.

### Encrypt

`DartJweEncoder` takes a key, a key-management algorithm and a content
encryption algorithm (default `A256GCM`). With `dir`, the supplied key is the
content key and its length must equal the `enc` key length.

```dart title="lib/sealed_token_config.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class SealedTokenConfig {
  @Pod()
  JwtSecretKey contentKey() => JwtSecretKey.fromString(
        Platform.environment['JWE_CONTENT_KEY']!,
      );

  @Pod()
  JweEncoder jweEncoder(JwtSecretKey key) => DartJweEncoder(
        encryptionKey: key,
        algorithm: JweAlgorithms.DIR,
        encryptionAlgorithm: JweAlgorithms.A256GCM,
      );
}
```

`JWE_CONTENT_KEY` must encode exactly 32 bytes for `A256GCM`. A wrong length or
key type throws `IllegalArgumentException` when encoding.

### Decrypt

`DartJweDecoder.withKey` derives its key-management allowlist from the key type:
the symmetric family for `JwtSecretKey`, `{RSA-OAEP-256}` for `JwtRsaKey`, and
an empty set for `JwtEcKey`. `withJwkSource` defaults to `{RSA-OAEP-256}`.
Pass the content-encryption allowlist explicitly to keep it narrow.

The `contentKey` pod above satisfies the `JwtSecretKey` parameter here.

```dart title="lib/jwe_decoder_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class JweDecoderConfig {
  @Pod()
  JweDecoder jweDecoder(JwtSecretKey key) => DartJweDecoder.withKey(
        key,
        allowedKeyManagementAlgorithms: const {JweAlgorithms.DIR},
        allowedEncryptionAlgorithms: const {JweAlgorithms.A256GCM},
      );
}
```

```dart title="lib/sealed_token_service.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class SealedTokenService {
  SealedTokenService(this._encoder, this._decoder);

  final JweEncoder _encoder;
  final JweDecoder _decoder;

  String seal(Map<String, Object?> payload, String keyId) =>
      _encoder.encode(utf8.encode(jsonEncode(payload)), keyId: keyId);

  Future<Map<String, Object?>> open(String compact) async {
    final bytes = await _decoder.decode(compact);
    return jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  }
}
```

A `dir` token that carries an encrypted-key segment is rejected, as is any
other algorithm whose encrypted-key segment is empty. A tampered ciphertext or
header fails the tag check and throws `BadCredentialsException`.

## Errors

Every rejection from `decode` extends `AuthenticationException`, so one handler
covers verification failures. Configuration errors are separate. See
[Exceptions](./exceptions.md) for the full hierarchy.

| Error | Raised when |
| --- | --- |
| `BadCredentialsException` | Malformed token, disallowed algorithm, missing or unusable key, bad signature, bad JWE tag, unsupported `crit`, `b64` or `zip`. |
| `JwtValidationException` | The signature verified, but `exp`, `nbf`, `iat`, `iss`, `aud`, `nonce` or a custom check failed. |
| `IllegalArgumentException` | Configuration is wrong: an unsupported algorithm, or a key family or length that does not match. From `encode` it is thrown directly; inside `decode` it is wrapped as `BadCredentialsException`. |

Distinguishing a claim failure from a signature or key failure:

```dart title="lib/bearer_authenticator.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class BearerAuthenticator {
  BearerAuthenticator(this._decoder);

  final JwtDecoder _decoder;

  Future<JwtClaimsSet> authenticate(String token) async {
    try {
      return await _decoder.decode(token);
    } on JwtValidationException {
      rethrow;
    } on AuthenticationException catch (error) {
      throw BadCredentialsException('Bearer token rejected', error);
    }
  }
}
```

For the high-level provider built on these classes, see [JWT](../jwt.md).
