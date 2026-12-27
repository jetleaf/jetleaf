---
title: Keys, JWK and JWKS
description: "Key types, JWK parsing and filtering, and local or remote key-set resolution with caching."
---

# Keys, JWK and JWKS

This page covers the key side of `package:jetleaf_security/jwt.dart`: the
`Jwk` representation of a JSON Web Key, the `JwtKey` material the signing
engine consumes, and the `JwkSource` implementations that supply verification
keys from a fixed map or a remote JWK set. It is for developers who configure
token verification and need to know which key is selected, when a document is
refetched, and what happens when it cannot be.

## Key types

A JWK declares its family in `kty`. The same family decides which `JwtKey`
subtype can carry the material into `JwtCrypto`.

| `kty` | Required public members | Signing members | `JwtKey` subtype | Algorithms |
| --- | --- | --- | --- | --- |
| `oct` | `k` | `k` | `JwtSecretKey` | `HS256`, `HS384`, `HS512` |
| `RSA` | `n`, `e` | `d`, `p`, `q` | `JwtRsaKey` | `RS*`, `PS*` |
| `EC` | `crv`, `x`, `y` | `d` | `JwtEcKey` | `ES*`, curve must match |
| `OKP` | `crv`, `x` | none registered | none | none |

`Jwk.obtainKty()` returns the raw `kty` string. `Jwk.isUsable()` checks only the
structural minimum for that family. `Jwk.canVerify(algorithm)` adds the
algorithm, `use`, `alg` and `key_ops` checks.

### Secret (`oct`)

An `oct` key is symmetric. The bytes in `k` are used both to sign and to
verify, and `Jwk.obtainKBytes()` returns them. `JwtSecretKey` holds the same
bytes, and `JwtSecretKey.fromString` takes their UTF-8 encoding.
`JwtCrypto` rejects an HMAC secret shorter than the hash output: 32 bytes for
`HS256`, 48 for `HS384`, 64 for `HS512`.

A shared secret belongs only on systems that both issue and verify the token.
Never publish it in a JWKS. A decoder backed by a public document defaults to
the asymmetric algorithms, so an `oct` entry cannot be turned into an HMAC
secret for an asymmetric token.

### RSA

An RSA key uses `n` (modulus) and `e` (exponent) to verify, and `d`, `p`, `q` to
sign. `JwtRsaKey` exposes the same fields, with `canVerify()` for the public
pair and `canSign()` for the private components. The family covers both
PKCS#1 v1.5 (`RS*`) and PSS (`PS*`). `JwtCrypto` rejects a modulus below 2048
bits.

### EC

An EC key uses `crv`, `x` and `y` to verify, and `d` to sign. `JwtEcKey` carries
the curve name and coordinates. Filtering is curve-aware: `Jwk.canVerify`
requires `crv` to equal `JwsAlgorithms.ecCurve(algorithm)`, so a P-384 key
cannot verify an `ES256` token. The registered curves are `P-256`, `P-384`,
`P-521` and `secp256k1`.

### OKP

An OKP key carries a curve name in `crv` and raw key material in `x`.
`Jwk.obtainXBytes()` decodes `x` as an octet string, not an integer, so a
leading zero byte is preserved. `Jwk.isUsable()` accepts an Ed25519 key, but no
`EdDSA` identifier is registered in `JwsAlgorithms`, so `Jwk.canVerify` returns
`false` for every algorithm. There is no `JwtKey` subtype for OKP.

The following configuration provides one key of each family that has a
`JwtKey` representation:

```dart title="lib/key_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class KeyConfig {
  @Value('#{security.hmac.secret}')
  late String hmacSecret;

  @Value('#{security.rsa.n}')
  late String rsaModulus;

  @Value('#{security.rsa.e}')
  late String rsaExponent;

  @Value('#{security.ec.crv}')
  late String ecCurve;

  @Value('#{security.ec.x}')
  late String ecX;

  @Value('#{security.ec.y}')
  late String ecY;

  @Pod()
  JwtSecretKey hmacKey() => JwtSecretKey.fromString(hmacSecret);

  @Pod()
  JwtRsaKey rsaPublicKey() => JwtRsaKey(
        n: BigInt.parse(rsaModulus),
        e: BigInt.parse(rsaExponent),
      );

  @Pod()
  JwtEcKey ecPublicKey() => JwtEcKey(
        crv: ecCurve,
        x: BigInt.parse(ecX),
        y: BigInt.parse(ecY),
      );
}
```

## Jwk

`Jwk` is an immutable view over a decoded JWK object. The constructor wraps the
supplied map with `Map.unmodifiable`, so the members cannot change after
parsing.

### Parsing

`Jwk.fromJson` performs no validation. It stores the map, and every accessor
decodes on demand:

- String members return `null` when absent or of another type.
- Integer members (`n`, `e`, `d`, `p`, `q`, `x`, `y`) are decoded as minimal
  unsigned big-endian base64url. A malformed or non-minimal value returns
  `null` instead of throwing.
- `x5c`, `x5t`, `x5t#S256` and `key_ops` are exposed for callers that pin
  certificates or inspect permitted operations. The type does not validate a
  certificate chain.

A `JwkSet` is the `keys` array of a JWKS document. `JwkSet.fromJson` ignores
entries that are not JSON objects and performs no algorithm filtering.

```dart title="lib/issuer_key_config.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class IssuerKeyConfig {
  @Value('#{security.issuer.jwks-json}')
  late String jwksJson;

  @Pod()
  JwkSet issuerKeys() => JwkSet.fromJson(
        jsonDecode(jwksJson) as Map<String, Object?>,
      );
}
```

### Use and key-type filtering

`Jwk.canVerify(algorithm)` is the security gate. A key is accepted only when:

- `use` is absent or exactly `sig`;
- `alg` is absent or exactly the token algorithm;
- `key_ops` is absent or contains `verify`;
- `kty` matches the algorithm family and every required member decodes: `k`
  for `oct`, `n` and `e` for `RSA`, and `x`, `y` plus the matching curve for
  `EC`;
- the algorithm itself is one of the registered JWA identifiers.

The key identifier is never part of that decision. A `kid` is a lookup hint
used by a source; it is not evidence that the named key is suitable. A key
with `use: enc` is rejected even when its `kid` matches the token header, and
an `oct` key can verify only an HMAC algorithm. Malformed members fail closed
with `false`, not an exception.

```dart title="lib/candidate_keys.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class CandidateKeys {
  CandidateKeys(this._keys);

  final JwkSet _keys;

  /// Every key that may verify [algorithm] for [kid], not only the first.
  List<Jwk> forToken(String? kid, String algorithm) => [
        for (final key in _keys.keysForKid(kid))
          if (key.canVerify(algorithm)) key,
      ];
}
```

## JwkSet and JwkSetSource

`JwkSet` is an immutable list of `Jwk`. `keysForKid(kid)` returns every key
whose `kid` matches, or every key when `kid` is `null`. Several keys may share
one `kid` during rotation, so the result is a candidate list, not a single key.

`JwkSource` is the contract a decoder uses. `resolveKeys(keyId)` returns all
candidates for a key id, or the default keys when the id is `null`.

- An empty list means no suitable key is available. The caller treats it as a
  failed verification, never as a reason to skip signature checking.
- Implementations fail closed on fetch or parse errors by throwing an
  `AuthenticationException`.
- Returned keys stay untrusted until the decoder applies `Jwk.canVerify` for
  the token algorithm.
- A source must not fall back to a key from an unrelated document when a
  specific `kid` is missing.

`JwkSetSource` is the compatibility contract that extends `JwkSource` with
the older single-key lookup, `resolveKey(keyId)`. New code should depend on
`JwkSource` and call `resolveKeys` so it does not discard all but one
candidate.

```dart title="lib/key_resolver.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class KeyResolver {
  KeyResolver(this._source);

  final JwkSetSource _source;

  Future<List<Jwk>> candidates(String? kid) async {
    final keys = await _source.resolveKeys(kid);
    if (keys.isEmpty) {
      throw BadCredentialsException('No key for kid $kid');
    }
    return keys;
  }
}
```

## StaticJwkSetSource

`StaticJwkSetSource` serves a fixed `Map<String, Jwk>`, copied into an
unmodifiable map. There is no refresh path. A missing `kid` yields an empty
list, which the decoder rejects. `resolveKey` returns the map entry, or the
first value when the id is `null` and the map is not empty.

Use it for pinned keys, local development and deterministic tests. Because the
backing structure is a map, it holds one key per `kid`; it cannot represent two
overlapping keys under the same identifier.

```dart title="lib/local_key_config.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class LocalKeyConfig {
  @Value('#{security.local.jwks-json}')
  late String jwksJson;

  @Pod()
  JwkSetSource localKeySource() {
    final set = JwkSet.fromJson(
      jsonDecode(jwksJson) as Map<String, Object?>,
    );
    final byKid = <String, Jwk>{};
    for (final key in set.keys) {
      final kid = key.obtainKid();
      if (kid != null) byKid[kid] = key;
    }
    return StaticJwkSetSource(byKid);
  }
}
```

## RemoteJwkSetSource

`RemoteJwkSetSource` fetches a JWKS document over HTTP and keeps it in memory.
The constructor takes the endpoint URI and these bounds:

| Parameter | Default | Meaning |
| --- | --- | --- |
| `cacheTtl` | 15 minutes | Freshness window when the response has no `max-age`. |
| `unknownKidCooldown` | 30 seconds | Minimum interval between refreshes caused by an unknown `kid`. |
| `fetchTimeout` | 10 seconds | Maximum time for one HTTP request. |
| `refreshBackoff` | 30 seconds | Delay before another attempt after a failure. |
| `maxStaleness` | `4 * cacheTtl` | How long stale keys may still be served while refreshes fail. |

A remote set must be cached. Fetching the document for every token turns
verification into an unbounded network dependency and lets an attacker drive
traffic.

It must also fail closed. A source that returns an old or unrelated key after
an error accepts tokens it cannot actually verify.

```dart title="lib/remote_key_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class RemoteKeyConfig {
  @Value('#{security.issuer.jwks-uri}')
  late String jwksUri;

  @Pod()
  JwkSetSource remoteKeySource() => RemoteJwkSetSource(
        Uri.parse(jwksUri),
        cacheTtl: const Duration(minutes: 15),
        unknownKidCooldown: const Duration(seconds: 30),
        maxStaleness: const Duration(hours: 1),
      );

  @Pod()
  JwtDecoder jwtDecoder(JwkSetSource source) =>
      DartJwtDecoder.withJwkSet(
        source,
        allowedAlgorithms: JwsAlgorithms.ASYMMETRIC,
        validator: JwtValidator(
          expectedIssuer: 'https://issuer.example.com',
        ),
      );
}
```

### Caching

A successful document is fresh for `cacheTtl`, or for the response's
`Cache-Control: max-age` when the server sends one. The `ETag` is replayed as
`If-None-Match`; a `304 Not Modified` keeps the cached keys and renews their
freshness. Every usable key is retained, grouped by `kid`, not only one key per
identifier.

Entries are kept only when they have a non-empty `kid`, a `use` of `sig` or no
`use`, a supported `kty` (`RSA`, `EC`, `OKP` or `oct`), and the decodable
members `Jwk.isUsable` requires. Algorithm filtering still happens later in
`Jwk.canVerify`.

:::caution
The cache lives on the source instance. Each process fetches and caches its own
copy, and a restart starts empty. A short `cacheTtl` with a generous
`maxStaleness` trades more refreshes for tolerance of an unavailable issuer.
:::

### Refresh coalescing

Concurrent lookups share one in-flight fetch. The source stores the running
future and every caller awaits it, so a burst of requests during an expiry or a
rotation produces one HTTP request instead of one per token.

```dart title="lib/key_warmup.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class KeyWarmup {
  KeyWarmup(this._source);

  final JwkSetSource _source;

  /// Concurrent lookups share one in-flight refresh.
  Future<void> warm(Iterable<String> kids) async {
    await Future.wait([for (final kid in kids) _source.resolveKeys(kid)]);
  }
}
```

### Unknown-kid cooldown

A token naming an unseen `kid` may trigger a refresh, because the issuer may
have rotated. That refresh is allowed at most once per `unknownKidCooldown`.
Further unknown ids inside the window are looked up in the existing cache and
usually return an empty list, which the decoder rejects.

The cooldown bounds how much network traffic an attacker can cause by
inventing key ids.

### Fail closed

Transport errors, timeouts, non-200 responses, malformed documents and a
document with no signing keys throw `BadCredentialsException`. The previous
cache is left untouched on failure.

After a failed refresh, cached keys are served only while they are younger than
`maxStaleness`. Beyond that the call throws. For an unknown `kid`, a failed
refresh never falls back to an unrelated key: the lookup returns an empty list
and verification fails.

```dart title="lib/bearer_authenticator.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class BearerAuthenticator {
  BearerAuthenticator(this._decoder);

  final JwtDecoder _decoder;

  /// Returns verified claims or throws; it never returns unverified claims.
  Future<JwtClaimsSet> authenticate(String token) async {
    try {
      return await _decoder.decode(token);
    } on AuthenticationException catch (error) {
      throw BadCredentialsException('Bearer token rejected', error);
    }
  }
}
```

## Key rotation

Rotation keeps a compromised key from staying useful and limits the lifetime
of any single key. The sequence is:

1. Generate a new key pair with a new `kid`.
2. Publish the new public key alongside the old one.
3. Start signing new tokens with the new key.
4. Keep the old public key until every token it signed has expired.
5. Remove the old key and retire its private half.

A verifier must try every candidate for a `kid`, not the first. `JwkSet` and
`RemoteJwkSetSource` both retain all keys for an identifier, and the decoder
tries each until one signature verifies. `StaticJwkSetSource` cannot hold two
keys under one `kid` because it is backed by a map; use distinct ids, or a
source that returns a list, when old and new keys overlap under the same id.

The encoder writes the key id into the protected header when you pass `keyId`
to `JwtEncoder.encode` (or `keyId` to a `JwtTokenProvider` generation method).
The verifier uses it only to find candidates.

```dart title="lib/rotation_config.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class RotationConfig {
  @Value('#{security.rotation.jwks-json}')
  late String jwksJson;

  @Value('#{security.signing.active-n}')
  late String activeN;

  @Value('#{security.signing.active-d}')
  late String activeD;

  @Value('#{security.signing.active-p}')
  late String activeP;

  @Value('#{security.signing.active-q}')
  late String activeQ;

  @Pod()
  JwkSetSource rotationKeys() {
    final set = JwkSet.fromJson(
      jsonDecode(jwksJson) as Map<String, Object?>,
    );
    final byKid = <String, Jwk>{};
    for (final key in set.keys) {
      final kid = key.obtainKid();
      if (kid != null) byKid[kid] = key;
    }
    return StaticJwkSetSource(byKid);
  }

  @Pod()
  JwtEncoder jwtEncoder() => DartJwtEncoder(
        signingKey: JwtRsaKey(
          n: BigInt.parse(activeN),
          d: BigInt.parse(activeD),
          p: BigInt.parse(activeP),
          q: BigInt.parse(activeQ),
        ),
        algorithm: JwsAlgorithms.RS256,
        issuer: 'https://auth.example.com',
      );
}
```

```dart title="lib/token_issuer.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Service()
class TokenIssuer {
  TokenIssuer(this._encoder);

  final JwtEncoder _encoder;

  String issue(JwtClaimsSet claims, String activeKid) =>
      _encoder.encode(claims, keyId: activeKid);
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

import 'package:my_app/rotation_config.dart';
import 'package:my_app/token_issuer.dart';

@JetleafApplicationStarter()
class RotationApplication implements CommandLineRunner {
  RotationApplication(this._issuer);

  final TokenIssuer _issuer;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    _issuer.issue(
      JwtClaimsSet({'sub': 'alice'}),
      'key-2026-02',
    );
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    RotationApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

## PEM/DER import

`Jwk.fromPem` imports a public key from a PEM-encoded `SubjectPublicKeyInfo`.
It reads the base64 body, parses the DER structure, and returns a `Jwk` with
`kty` and the public members: `n` and `e` for RSA, `crv`, `x` and `y` for EC,
or `crv` and `x` for OKP. `PUBLIC KEY` blocks for RSA, EC and Ed25519 are
supported, and only uncompressed EC points are accepted. A malformed block or
an unsupported algorithm throws `IllegalArgumentException`.

There is no public constructor that takes raw DER; DER is accepted only inside
the PEM envelope. The import reads public material only. The resulting key
carries no `kid`, `use` or `alg`, so add those members explicitly when the key
joins a set or a policy.

```dart title="lib/pem_key_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/jwt.dart';

@Configuration()
class PemKeyConfig {
  @Value('#{security.issuer.public-key-pem}')
  late String publicKeyPem;

  @Pod()
  Jwk issuerPublicKey() {
    final imported = Jwk.fromPem(publicKeyPem);
    return Jwk(<String, Object?>{
      ...imported.values,
      'kid': 'issuer-2026',
      'use': 'sig',
    });
  }
}
```

For the token flow that consumes these keys, see [JWT](../jwt.md) and
[OAuth2 and OIDC](../oauth2-oidc.md). For the JOSE model behind JWK and JWKS,
see [JWT and JOSE](../concepts/jwt-and-jose.md). Failures from key lookup
surface through [Exceptions](./exceptions.md).
