---
title: JWT and JOSE in jetleaf_security
description: The JWS and JWE families, the algorithm identifiers, the crypto primitives and what the package does not support.
---

# JWT and JOSE in jetleaf_security

`package:jetleaf_security/jwt.dart` implements the JOSE family in Dart: compact
JWS and JWE serialization, the JWA algorithm identifiers, JWK and JWKS key
handling, the cryptographic primitives, and claim validation. This page maps
those parts to each other and states which algorithms are supported. It is for
developers wiring token verification into an application and for anyone who
needs to know exactly what a decoder will accept.

The concepts behind the formats are covered in
[JWT and JOSE](../concepts/jwt-and-jose.md); the higher-level token provider is
covered in [JWT](../jwt.md).

## The pieces

A compact JWS has three segments: header, payload, signature. A compact JWE has
five: protected header, encrypted key, initialization vector, ciphertext,
authentication tag. Each segment is unpadded base64url.

| Type | Role |
| --- | --- |
| `JwsAlgorithms` | Closed set of JWS identifiers and family sets. |
| `JweAlgorithms` | Closed set of JWE key-management and content-encryption identifiers. |
| `JwtKey`, `JwtSecretKey`, `JwtRsaKey`, `JwtEcKey` | Sealed key hierarchy used by the encoder and decoder. |
| `Jwk`, `JwkSet`, `JwkSource` | Parsed JWK, a JWKS document, and key lookup by `kid`. |
| `JwtEncoder`, `JwtDecoder` | Sign claims and verify compact JWS strings. |
| `JweEncoder`, `JweDecoder` | Encrypt bytes and decrypt compact JWE strings. |
| `JwtCrypto`, `JweCrypto` | The underlying signing, encryption and encoding primitives. |
| `JwtClaimsSet`, `JwtValidator` | Decoded claims and the claim policy applied after verification. |
| `JwtBase64Url` | The segment and JWK integer encoding. |

The encoder and decoder are interfaces. `DartJwtEncoder`, `DartJwtDecoder`,
`DartJweEncoder` and `DartJweDecoder` are the shipped implementations. They are
ordinary pods, so you can register them in a configuration and inject them into
services.

```dart title="lib/security_config.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class TokenConfig {
  @Pod()
  JwtSecretKey jwtSecret() =>
      JwtSecretKey.fromString(Platform.environment['JWT_SECRET']!);

  @Pod()
  JwtEncoder jwtEncoder(JwtSecretKey secret) => DartJwtEncoder(
        signingKey: secret,
        algorithm: JwsAlgorithms.HS256,
        issuer: 'https://issuer.example.com',
      );

  @Pod()
  JwtDecoder jwtDecoder(JwtSecretKey secret) => DartJwtDecoder.withKey(
        secret,
        allowedAlgorithms: JwsAlgorithms.HMAC,
        validator: JwtValidator(
          expectedIssuer: 'https://issuer.example.com',
          expectedAudience: 'orders-api',
        ),
      );
}
```

The two consumers receive those pods through constructor injection.

```dart title="lib/token_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class TokenService {
  TokenService(this._encoder, this._decoder);

  final JwtEncoder _encoder;
  final JwtDecoder _decoder;

  String issue(String subject) => _encoder.encode(
        JwtClaimsSet({'sub': subject}),
        expiresIn: const Duration(minutes: 15),
      );

  Future<JwtClaimsSet> verify(String compact) => _decoder.decode(compact);
}
```

A whole application only needs the starter annotation and the run call.

```dart title="lib/main.dart"
import 'package:jetleaf/jetleaf.dart';

@JetleafApplicationStarter()
class OrdersApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(OrdersApplication(), args);
}
```

## JWS algorithms

`JwsAlgorithms` is a closed set: every identifier is a constant, and an
identifier outside the set is rejected rather than mapped to a weaker default.
The identifiers use their JWA names.

### HMAC, RSA PKCS#1, RSA-PSS, ECDSA

| Family | Identifiers | Key type | Mechanism |
| --- | --- | --- | --- |
| HMAC | `HS256`, `HS384`, `HS512` | `oct` | HMAC with SHA-256, SHA-384 or SHA-512. |
| RSA PKCS#1 v1.5 | `RS256`, `RS384`, `RS512` | `RSA` | RSASSA-PKCS1-v1_5 with a DER digest identifier. |
| RSA-PSS | `PS256`, `PS384`, `PS512` | `RSA` | RSASSA-PSS with MGF1 and a salt as long as the digest. |
| ECDSA | `ES256`, `ES384`, `ES512`, `ES256K` | `EC` | ECDSA with raw `R‖S` encoding. |

The ECDSA identifiers are tied to one curve each: `ES256` to `P-256`, `ES384` to
`P-384`, `ES512` to `P-521`, and `ES256K` to `secp256k1`. A key on a different
curve is rejected before signing or verification. RSA moduli below 2048 bits
are rejected, and HMAC secrets shorter than the hash output are rejected.

### The families and allowlists

The class exposes the family sets `HMAC`, `RSA`, `RSA_PSS`, `RSA_ALL`, `EC`,
`ASYMMETRIC` and `ALL`. `RSA_ALL` is the union of PKCS#1 and PSS because one RSA
key serves both schemes. `ASYMMETRIC` is every non-HMAC identifier.

An allowlist is mandatory in practice. `JwsAlgorithms.checkAllowed` is the first
gate in verification, and it compares the token's untrusted `alg` header against
a set the application supplies. The header can only narrow the set; it can
never widen it. `forKeyType` returns the family compatible with a key type, or
an empty set for an unknown type, which keeps the caller fail-closed.

```dart title="lib/jws_allowlist.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class JwsAllowlist {
  const JwsAllowlist();

  Set<String> familyForKeyType(String kty) => JwsAlgorithms.forKeyType(kty);

  void checkHeader(String algorithm) =>
      JwsAlgorithms.checkAllowed(algorithm, JwsAlgorithms.ASYMMETRIC);

  String requiredCurve(String algorithm) => JwsAlgorithms.ecCurve(algorithm);
}
```

The decoder is constructed with an allowlist. `DartJwtDecoder.withKey` defaults
to the family matching the key type: HMAC for `JwtSecretKey`, `RSA_ALL` for
`JwtRsaKey`, and `EC` for `JwtEcKey`. `DartJwtDecoder.withJwkSet` and
`DartJwtDecoder.withJwkSource` default to `ASYMMETRIC`, because a public JWKS
has no shared secret and an `oct` key in a public document must never be used
to verify an asymmetric token.

`checkHeader('RS256')` succeeds with the asymmetric set above;
`checkHeader('HS256')` throws `IllegalArgumentException`.

## JWE algorithms

A compact JWE carries two independent identifiers in its protected header:
`alg` for key management and `enc` for content encryption. Both are untrusted
header values. `DartJweDecoder` checks each against its own allowlist before it
resolves a key or runs any cryptography.

### Key management

| `alg` | Required key | Encrypted-key segment |
| --- | --- | --- |
| `RSA-OAEP-256` | RSA `n` and `e`; private components to decrypt | RSAES-OAEP with SHA-256 and MGF1-SHA-256 over a random content key. |
| `dir` | `oct` of exactly the content cipher's key length | Empty. |
| `A128KW` | 16-byte `oct` | AES key wrap of a random content key. |
| `A256KW` | 32-byte `oct` | AES key wrap of a random content key. |

`KEY_MANAGEMENT` holds all four, and `SYMMETRIC_KEY_MANAGEMENT` holds `dir`,
`A128KW` and `A256KW`. `DartJweDecoder.withKey` derives its default from the key
type: the symmetric family for `JwtSecretKey`, `{RSA-OAEP-256}` for
`JwtRsaKey`, and an empty set for `JwtEcKey`. `DartJweDecoder.withJwkSource`
defaults to `{RSA-OAEP-256}` because a public JWKS is an asymmetric document;
pass `SYMMETRIC_KEY_MANAGEMENT` explicitly when shared keys are intended. In
JWKS mode a candidate must also declare `use: enc` (or omit `use`) and, when
`key_ops` is present, allow `decrypt` or `unwrapKey`.

```dart title="lib/jwe_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class JweConfig {
  // Illustrative fixed key. Load a random 32-byte secret from the environment.
  @Pod()
  JwtSecretKey contentKey() => JwtSecretKey(List<int>.filled(32, 7));

  @Pod()
  JweEncoder jweEncoder(JwtSecretKey key) => DartJweEncoder(
        encryptionKey: key,
        algorithm: JweAlgorithms.DIR,
        encryptionAlgorithm: JweAlgorithms.A256GCM,
      );

  @Pod()
  JweDecoder jweDecoder(JwtSecretKey key) => DartJweDecoder.withKey(
        key,
        allowedKeyManagementAlgorithms: {JweAlgorithms.DIR},
        allowedEncryptionAlgorithms: {JweAlgorithms.A256GCM},
      );
}
```

With `dir`, the key is the content encryption key, so its length must match the
`enc` value exactly and the encrypted-key segment must be empty. The decoder
rejects a `dir` token that carries an encrypted key, and rejects any other
algorithm whose encrypted-key segment is missing.

### Content encryption

| `enc` | Content key length | Cipher |
| --- | --- | --- |
| `A128GCM` | 16 bytes | AES-128-GCM with a 128-bit tag. |
| `A192GCM` | 24 bytes | AES-192-GCM with a 128-bit tag. |
| `A256GCM` | 32 bytes | AES-256-GCM with a 128-bit tag. |

`ENCRYPTION` holds all three, and it is the default `enc` allowlist for both
decoder constructors. `contentKeyLength` returns the required byte count and
throws for an unknown identifier. The decoder also requires a 12-byte
initialization vector and a 16-byte tag.

```dart title="lib/sealed_token_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class SealedTokenService {
  SealedTokenService(this._encoder, this._decoder);

  final JweEncoder _encoder;
  final JweDecoder _decoder;

  int keyLength(String enc) => JweAlgorithms.contentKeyLength(enc);

  String seal(List<int> plaintext) =>
      _encoder.encode(plaintext, keyId: 'content-2026');

  Future<List<int>> open(String compact) => _decoder.decode(compact);
}
```

`DartJweDecoder` accepts only the five-segment compact form. It rejects a `zip`
header, because compression is not supported, and rejects every `crit` entry,
because it understands no critical extension.

## Crypto primitives

`JwtCrypto` and `JweCrypto` are the stateless layer underneath the encoders and
decoders. Both are `abstract final` classes with static methods.

| Class | Methods | Purpose |
| --- | --- | --- |
| `JwtCrypto` | `signHmac`, `verifyHmac` | HMAC signing and constant-time verification. |
| `JwtCrypto` | `signRsa`, `verifyRsa` | RSA PKCS#1 v1.5. |
| `JwtCrypto` | `signRsaPss`, `verifyRsaPss` | RSA-PSS with a digest-length salt. |
| `JwtCrypto` | `signEc`, `verifyEc` | ECDSA with raw `R‖S` output. |
| `JweCrypto` | `rsaOaepEncrypt`, `rsaOaepDecrypt` | RSAES-OAEP-SHA256. |
| `JweCrypto` | `aesKeyWrap`, `aesKeyUnwrap` | AES key wrap, RFC 3394. |
| `JweCrypto` | `encryptGcm`, `decryptGcm` | AES-GCM encryption and authenticated decryption. |
| `JweCrypto` | `randomBytes` | Platform secure random bytes. |

Verification methods fail closed: a bad signature returns `false`, and a bad
authentication tag throws `BadCredentialsException`. HMAC comparison is
constant time. ECDSA verification validates that the public point is on the
curve and in the correct subgroup before using it.

```dart title="lib/token_crypto.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Component()
class TokenCrypto {
  TokenCrypto(this._secret);

  final JwtSecretKey _secret;

  List<int> sign(List<int> signingInput) =>
      JwtCrypto.signHmac(JwsAlgorithms.HS256, _secret.bytes, signingInput);

  bool verify(List<int> signingInput, List<int> signature) =>
      JwtCrypto.verifyHmac(
        JwsAlgorithms.HS256,
        _secret.bytes,
        signingInput,
        signature,
      );
}
```

For the same secret and input, `verify` returns `true`; changing one byte of
the signature or the input makes it return `false` without throwing.

## Base64url

`JwtBase64Url` is implemented with the Dart SDK and is the single place where
segment encoding is defined. `encode` produces unpadded base64url. `decode`
accepts padded or unpadded input but validates it: padding must be trailing, the
length must be valid, and the trailing bits must be canonical. A non-canonical
input is rejected so two different textual segments can never decode to the
same bytes and be compared as one.

`encodeInteger` and `decodeInteger` handle JWK integer members. They emit the
minimal unsigned big-endian representation and, by default, reject a redundant
leading zero octet. Zero is the empty octet string.

```dart title="lib/compact_segment.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Component()
class CompactSegment {
  const CompactSegment();

  String encodeJson(Map<String, Object?> value) =>
      JwtBase64Url.encode(utf8.encode(jsonEncode(value)));

  Map<String, Object?> decodeJson(String segment) =>
      jsonDecode(utf8.decode(JwtBase64Url.decode(segment)))
          as Map<String, Object?>;

  BigInt decodeModulus(String n) => JwtBase64Url.decodeInteger(n);
}
```

`decodeJson(encodeJson(value))` returns `value`. A segment whose trailing bits
are not canonical is rejected rather than decoded to the same bytes as a
different segment.

## What is not supported

The package deliberately omits algorithms and JOSE features:

- `EdDSA` and every Ed25519 or Ed448 operation.
- `alg: none` and any unsecured JWS.
- JWS unencoded payloads (`b64: false`) and every critical header extension.
- JWS and JWE JSON serialization; only the compact forms are read and written.
- JWE compression (`zip`).
- ECDH-ES and ECDH-1PU key agreement.
- PBES2 password-based key management.
- AES-CBC-HMAC content encryption.
- `RSA1_5` and SHA-1 RSA-OAEP.

The algorithm classes are closed sets, so an identifier outside them is
rejected by `checkAllowed`, `checkAllowedKeyManagement` or
`checkAllowedEncryption` before any key is used.

### EdDSA/Ed25519

Ed25519 keys are parsed but cannot sign or verify. `Jwk` accepts `OKP` keys and
reads their `crv` and raw `x` bytes, `Jwk.fromPem` imports an Ed25519
`SubjectPublicKeyInfo`, and a JWKS source retains `OKP` entries. Nothing in the
JWS engine consumes them:

- `JwsAlgorithms` registers no `EdDSA` identifier, and `forKeyType('OKP')`
  returns an empty set.
- `Jwk.canVerify` has branches for `oct`, `RSA` and `EC` only, so an `OKP` key
  returns `false` for every algorithm.
- `DartJwtDecoder` converts JWK candidates to `JwtSecretKey`, `JwtRsaKey` or
  `JwtEcKey`; an `OKP` key produces no candidate. If it was the only key, the
  decoder throws `BadCredentialsException` with `No suitable JWK found`.
- The sealed `JwtKey` hierarchy has no `OKP` subtype, so an encoder cannot be
  given one.

The reason is recorded in the source: PointyCastle 4.0.0 ships no Ed25519
primitive, and a hand-written variable-time implementation would leak the
signing scalar. The algorithm is absent rather than unsafe. Use RSA or ECDSA
keys for JWS.

```dart title="lib/key_inspector.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Component()
class KeyInspector {
  const KeyInspector();

  /// True for RSA, EC and oct keys; false for OKP.
  bool canVerifyAnything(Jwk key) =>
      key.isUsable() && JwsAlgorithms.ALL.any(key.canVerify);

  /// A key may parse and still be unusable for a given algorithm.
  bool usableFor(Jwk key, String algorithm) => key.canVerify(algorithm);
}
```

An Ed25519 key is `isUsable() == true` and `canVerifyAnything() == false`. A
token that fails verification this way is an authentication failure; see
[Exceptions](./exceptions.md) for the exception types.
