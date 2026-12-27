---
title: Password encoding
description: "The encoder contract, the delegating {id} scheme, every shipped algorithm and the upgrade path."
---

# Password encoding

This page documents the `PasswordEncoder` family in
`package:jetleaf_security/crypto.dart`: the contract each encoder implements,
the delegating encoder that reads algorithm prefixes, the shipped algorithms
with their defaults, and how to move stored hashes to stronger settings without
resetting passwords. It is for application developers who store credentials and
need to know which defaults apply and when a hash is replaced.

## The contract

`PasswordEncoder` is the interface every algorithm implements. It has five
members:

| Member | Purpose | Default |
| --- | --- | --- |
| `encode(String rawPassword)` | Produce a self-describing hash string. | Required. |
| `matches(String rawPassword, String encodedPassword)` | Verify a candidate against a stored hash. | Required. |
| `encodeAsync(String rawPassword)` | Asynchronous counterpart of `encode`. | Forwards to `encode`. |
| `matchesAsync(String rawPassword, String encodedPassword)` | Asynchronous counterpart of `matches`. | Forwards to `matches`. |
| `upgradeEncoding(String encodedPassword)` | Report whether the stored hash should be re-encoded. | Returns `false`. |

Store the value returned by `encode` verbatim. It carries the algorithm
parameters, the salt and the digest, and every one of them is needed to verify
the password later.

```dart title="lib/credentials_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Service()
class CredentialsService {
  CredentialsService(this._encoder);

  final PasswordEncoder _encoder;

  String hash(String rawPassword) => _encoder.encode(rawPassword);

  bool verify(String rawPassword, String storedHash) =>
      _encoder.matches(rawPassword, storedHash);

  bool needsRehash(String storedHash) => _encoder.upgradeEncoding(storedHash);
}
```

The contract asks `matches` to return `false` for a malformed stored hash rather
than throw. The delegating encoder is the exception: it throws for an unknown
algorithm id and for an unprefixed hash with no fallback configured. Catch that
at the login boundary, as shown under unknown id behavior below.

### Sync and async

The synchronous methods do the derivation on the calling isolate. The
asynchronous methods exist so expensive key derivation can move off the request
isolate. The interface only declares them; its default bodies call the
synchronous methods. An implementation that does not override them is still
blocking when called through the async name.

### constantTimeEquals

`constantTimeEquals(List<int> a, List<int> b)` is the shared comparison
primitive. It XORs every byte pair and folds the result, so the elapsed time does
not depend on where the first difference is. A length mismatch returns `false`
immediately: the length of a stored hash is already visible and is not secret.

Do not compare digests with `==`. Use the primitive, or let an encoder do it.

```dart title="lib/digest_verifier.dart"
import 'dart:convert';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Service()
class DigestVerifier {
  bool equals(String candidate, String stored) =>
      constantTimeEquals(utf8.encode(candidate), utf8.encode(stored));
}
```

## The delegating encoder

`DelegatingPasswordEncoder` implements `PasswordEncoder` by writing one
algorithm and dispatching verification to whichever algorithm a stored hash
names. It is the type `PasswordEncoderFactories.createDelegatingPasswordEncoder()`
returns, and the default `PasswordEncoder` pod that `SecurityAutoConfiguration`
registers when the application does not provide one.

The factory registers Argon2id as the writer and every shipped encoder as a
verifier. New hashes are therefore Argon2id, while older rows keep verifying as
long as their id stays in the map.

```dart title="lib/password_encoder_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class PasswordEncoderConfig {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();
}
```

The constructor takes `defaultId`, a map of id to encoder, an optional
`defaultPasswordEncoderForMatches`, and `allowUnprefixedHashes` (default
`false`).

- `defaultId` is the id written in front of every new hash, and it must exist in
  `encoders` or construction throws `IllegalArgumentException`.
- `encoders` is copied into an unmodifiable map.

### The {id} prefix

`encode` returns `{<defaultId>}` followed by the delegate's own hash. With the
factory default a stored value looks like:

```text title="stored_hash.txt"
{argon2id}$argon2id$v=19$m=65536,t=3,p=4$<salt>$<hash>
```

Verification reads the text between the first `{` and `}`, looks up that id, and
passes the remainder (prefix stripped) to the matching encoder. A hash that does
not start with `{`, or has no closing brace, is treated as unprefixed.

### allowUnprefixedHashes and defaultPasswordEncoderForMatches

An unprefixed hash is rejected by default. `matches` and `matchesAsync` throw
`IllegalArgumentException` rather than guess an algorithm, because checking a
legacy digest with the wrong algorithm would lock its owner out.

Two options accept unprefixed values during a migration:

- `defaultPasswordEncoderForMatches` is the encoder used for them.
- `allowUnprefixedHashes: true` uses the encoder registered under `defaultId`
  when no explicit fallback is supplied.

```dart title="lib/legacy_password_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class LegacyPasswordConfig {
  @Pod()
  PasswordEncoder passwordEncoder() => DelegatingPasswordEncoder(
        PasswordEncoderFactories.ARGON2_ID,
        {
          PasswordEncoderFactories.ARGON2_ID: Argon2idPasswordEncoder(),
          PasswordEncoderFactories.BCRYPT_ID: BCryptPasswordEncoder(),
        },
        defaultPasswordEncoderForMatches: const Sha256PasswordEncoder(),
      );
}
```

Use the fallback only for the algorithm that actually produced the legacy rows.
Remove it once those rows have been re-encoded.

### Unknown id behavior

An id that is not in the map throws `IllegalArgumentException` from `matches`,
`matchesAsync` and `upgradeEncoding`. It never returns `false`. A record with an
id you have retired is a configuration error, not a wrong password.

```dart title="lib/safe_password_check.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/crypto.dart';

@Service()
class SafePasswordCheck {
  SafePasswordCheck(this._encoder);

  final PasswordEncoder _encoder;

  Future<bool> verify(String rawPassword, String storedHash) async {
    try {
      return await _encoder.matchesAsync(rawPassword, storedHash);
    } on IllegalArgumentException {
      // Unknown {id}, or an unprefixed hash with no fallback configured.
      return false;
    }
  }
}
```

## Argon2id

`Argon2idPasswordEncoder` is the default writer and the recommended algorithm.
It is memory-hard and hybrid: the first pass is data-independent to resist side
channels, later passes are data-dependent to resist time-memory trade-offs.

```dart title="lib/argon2_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class Argon2Config {
  @Pod()
  Argon2idPasswordEncoder argon2idEncoder() => Argon2idPasswordEncoder(
        memoryKiB: 65536,
        iterations: 3,
        parallelism: 4,
      );
}
```

| Parameter | Default | Bound |
| --- | --- | --- |
| `memoryKiB` | `65536` (64 MiB) | At least `8 * parallelism`; at most `maxMemoryKiB` (default `262144`). |
| `iterations` | `3` | At least `1`; at most `maxIterations` (default `10`). |
| `parallelism` | `4` | At least `1`; at most `maxParallelism` (default `16`). |
| `saltLength` | `16` | At least `8`. |
| `hashLength` | `32` | At least `4`. |

The output is PHC format:
`$argon2id$v=19$m=<memory>,t=<iterations>,p=<parallelism>$<salt>$<hash>`.
Stored hashes are bounds-checked before any derivation, so a hostile record
cannot request unbounded memory or time. Verification accepts a stored hash
shorter than `hashLength`; the configured length only controls new encodings,
and `upgradeEncoding` still flags the old one.

## BCrypt

`BCryptPasswordEncoder` implements `$2b$` BCrypt with a configurable cost.

```dart title="lib/bcrypt_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class BCryptConfig {
  @Pod()
  BCryptPasswordEncoder bcryptEncoder() => BCryptPasswordEncoder(
        strength: 12,
        version: '2b',
      );
}
```

| Parameter | Default | Allowed |
| --- | --- | --- |
| `strength` | `12` | `4` to `16`; work is `2^strength` rounds. |
| `version` | `'2b'` | `'2a'`, `'2b'` or `'2y'`. |
| `maxStrength` | `16` | `4` to `31`, and at least `strength`. |

Passwords are limited to 72 bytes; longer input is truncated. A stored cost
above `maxStrength` is rejected before any Eksblowfish work, so a hostile
`$2b$31$` record cannot become a denial of service. `matches` returns `false`
for malformed or truncated hashes and compares in constant time.

## PBKDF2

`Pbkdf2PasswordEncoder` uses PBKDF2 with HMAC-SHA256.

```dart title="lib/pbkdf2_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class Pbkdf2Config {
  @Pod()
  Pbkdf2PasswordEncoder pbkdf2Encoder() => Pbkdf2PasswordEncoder(
        iterations: 600000,
        format: Pbkdf2HashFormat.modular,
      );
}
```

| Parameter | Default | Meaning |
| --- | --- | --- |
| `iterations` | `600000` | Rounds; bounded by `maxIterations` (default `10000000`). |
| `hashLength` | `32` | Derived key bytes; at least `16`. |
| `saltLength` | `16` | Salt bytes; at least `8`. |
| `format` | `Pbkdf2HashFormat.modular` | Wire format. |
| `secret` | `null` | Optional pepper appended to the password. |

`Pbkdf2HashFormat.modular` writes
`$pbkdf2-sha256$<iterations>$<salt>$<hash>`, so the iteration count travels with
the hash. `Pbkdf2HashFormat.springHex` writes `<salt_hex><hash_hex>` with no
parameters; verification then uses the encoder's configured values. `matches`
accepts both formats regardless of `format`.

`upgradeEncoding` compares the stored iteration count with the configured one
for the modular format. It always returns `false` for the parameter-less hex
format, because the stored count cannot be recovered.

## SCrypt

`SCryptPasswordEncoder` implements scrypt (RFC 7914), a memory-hard function.

```dart title="lib/scrypt_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class ScryptConfig {
  @Pod()
  SCryptPasswordEncoder scryptEncoder() => SCryptPasswordEncoder(
        cost: 1 << 17,
        blockSize: 8,
        parallelism: 1,
      );
}
```

| Parameter | Default | Notes |
| --- | --- | --- |
| `cost` (`N`) | `1 << 17` | Power of two, at least `2`; capped by `maxCost` (`1 << 20`). |
| `blockSize` (`r`) | `8` | Capped by `maxBlockSize` (`32`). |
| `parallelism` (`p`) | `1` | Capped by `maxParallelism` (`16`). |
| `saltLength` | `16` | At least `8`. |
| `hashLength` | `32` | At least `16`. |
| `maxMemoryBytes` | `1 << 30` | Caps `128 * N * r` for a stored hash. |

Memory use is `128 * N * r` bytes, available as
`SCryptPasswordEncoder.memoryCost(cost, blockSize)`. The output is
`$scrypt$ln=<log2 N>,r=<r>,p=<p>$<salt>$<hash>`. `upgradeEncoding` always returns
`false`, so a scrypt hash is never flagged by its own encoder; re-encode it
explicitly when you change parameters.

## Legacy encoders

Four encoders exist for verification and migration only. They are unsalted or
unhashed and must not protect new credentials:

| Id | Encoder | Stored form |
| --- | --- | --- |
| `sha256` | `Sha256PasswordEncoder` | 64 hex characters of a single SHA-256 pass. |
| `md5` | `Md5PasswordEncoder` | 32 hex characters of MD5. |
| `ldap-sha` | `LdapShaPasswordEncoder` | `{SHA}` followed by base64 SHA-1, per RFC 2307. |
| `noop` | `NoOpPasswordEncoder` | The password itself. |

The `ldap-sha` encoder writes its own `{SHA}` marker inside the value, so a
delegating hash has two prefixes: `{ldap-sha}{SHA}...`. Each legacy encoder's own
`upgradeEncoding` returns `false`. The delegating encoder still flags them,
because its rule is `id != defaultId` first, and only then the delegate's answer.

```dart title="lib/legacy_verifier_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class LegacyVerifierConfig {
  @Pod()
  PasswordEncoder passwordEncoder() => DelegatingPasswordEncoder(
        PasswordEncoderFactories.ARGON2_ID,
        {
          PasswordEncoderFactories.ARGON2_ID: Argon2idPasswordEncoder(),
          PasswordEncoderFactories.SHA256_ID: const Sha256PasswordEncoder(),
          PasswordEncoderFactories.MD5_ID: const Md5PasswordEncoder(),
          PasswordEncoderFactories.LDAP_SHA_ID:
              const LdapShaPasswordEncoder(),
          PasswordEncoderFactories.NO_OP_ID: const NoOpPasswordEncoder(),
        },
      );
}
```

Register only the ids that exist in your store. Every id you drop makes its rows
unverifiable, and every id you keep is a verifier an attacker can also invoke.

## Async and isolates

The expensive encoders implement the async methods with `Isolate.run`, one
isolate per operation rather than a pool. Each call copies the encoder's
configuration into the isolate, derives there, and returns the result. The
legacy encoders are cheap, so their async methods call the synchronous ones
directly.

```dart title="lib/registration_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Service()
class RegistrationService {
  RegistrationService(this._encoder);

  final PasswordEncoder _encoder;

  Future<String> hash(String rawPassword) =>
      _encoder.encodeAsync(rawPassword);

  Future<bool> authenticate(String rawPassword, String storedHash) =>
      _encoder.matchesAsync(rawPassword, storedHash);
}
```

Use `matchesAsync` on every login and `encodeAsync` on registration and password
change. A per-operation isolate costs a spawn per call; under heavy login load,
measure it against the derivation cost before adding a pool outside the
framework.

## Upgrading on login

Algorithms and parameters age. A stored hash is self-describing, so a verifier can tell whether it is stale. `upgradeEncoding` is that check, and login is the only moment you hold the raw password to re-hash it.

What each encoder reports:

| Encoder | `upgradeEncoding` returns `true` when |
| --- | --- |
| `DelegatingPasswordEncoder` | The hash is unprefixed, or its id differs from `defaultId`, or the delegate says so. Throws for an unknown id. |
| `Argon2idPasswordEncoder` | The hash is unparseable, or has lower memory, iterations, parallelism or hash length than configured. |
| `BCryptPasswordEncoder` | The hash is malformed, or its cost is below `strength`. |
| `Pbkdf2PasswordEncoder` | The modular hash is malformed, or its iteration count is below `iterations`. |
| `SCryptPasswordEncoder` | Never. |
| Legacy encoders | Never, individually. |

```dart title="lib/upgrading_login.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

/// One credential row. Application-defined, not Jetleaf API.
class Account {
  Account(this.userId, this.hash);

  final String userId;
  String hash;
}

/// Persistence for credential rows. Application-defined, not Jetleaf API.
abstract interface class AccountStore {
  Future<Account?> find(String userId);
  Future<void> save(Account account);
}

@Service()
class UpgradingLogin {
  UpgradingLogin(this._encoder, this._accounts);

  final PasswordEncoder _encoder;
  final AccountStore _accounts;

  Future<bool> login(String userId, String rawPassword) async {
    final account = await _accounts.find(userId);
    if (account == null) {
      return false;
    }
    if (!await _encoder.matchesAsync(rawPassword, account.hash)) {
      return false;
    }
    if (_encoder.upgradeEncoding(account.hash)) {
      account.hash = await _encoder.encodeAsync(rawPassword);
      await _accounts.save(account);
    }
    return true;
  }
}
```

Only re-encode after a successful match. Save the new hash before returning
success, and keep the old verifier registered until no row uses it.

## Peppering

A pepper is a secret mixed into the hash and kept out of the credential
database. In this package only `Pbkdf2PasswordEncoder` has a pepper input:
`secret` is UTF-8 encoded and appended to the password bytes before derivation.
The same secret must be supplied at verification.

```dart title="lib/peppered_encoder.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class PepperedEncoderConfig {
  @Pod()
  Pbkdf2PasswordEncoder pepperedEncoder(
    @Value('#{security.password.pepper}') String pepper,
  ) =>
      Pbkdf2PasswordEncoder(
        iterations: 600000,
        secret: pepper,
      );
}
```

`Argon2idPasswordEncoder`, `BCryptPasswordEncoder` and `SCryptPasswordEncoder`
have no `secret` parameter. If you need a pepper with them, apply it yourself
before calling `encode` (for example, derive an HMAC of the password with a
key-store key) and apply the identical step before `matches`. Version the pepper
by key id beside the hash so rotation can re-hash lazily on login. Keep the
pepper in a secret manager, never in the same store as the hashes.

## Choosing parameters

Every cost parameter is a trade-off: it multiplies the attacker's work per guess
and your own work per login by the same factor. Choose the largest cost that
keeps peak login latency acceptable, then measure under concurrency rather than
on an idle machine.

| Encoder | Default cost | Dominant resource | Typical adjustment |
| --- | --- | --- | --- |
| Argon2id | 64 MiB, 3 iterations, 4 lanes | Memory per concurrent login | Raise memory first, then iterations. |
| BCrypt | Strength 12 | CPU | Raise strength by one only when latency allows. |
| PBKDF2 | 600,000 iterations | CPU | Raise iterations; no memory hardness. |
| SCrypt | `N = 2^17`, `r = 8`, `p = 1` | Memory (`128 * N * r`) | Lower `N` in tests, not in production. |

Prefer Argon2id unless a stored format or a platform constraint says otherwise.
Pin parameters in configuration so every environment uses the same policy:

```dart title="lib/password_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class PasswordPolicy {
  @Pod()
  PasswordEncoder passwordEncoder(
    @Value('#{security.password.memory-kib:65536}') int memoryKiB,
    @Value('#{security.password.iterations:3}') int iterations,
  ) =>
      DelegatingPasswordEncoder(
        PasswordEncoderFactories.ARGON2_ID,
        {
          PasswordEncoderFactories.ARGON2_ID: Argon2idPasswordEncoder(
            memoryKiB: memoryKiB,
            iterations: iterations,
          ),
          PasswordEncoderFactories.BCRYPT_ID: BCryptPasswordEncoder(),
        },
      );
}
```

The map must cover every id still present in your store; an id you omit throws on
the first login that presents it.

For why these algorithms are salted and slowed down, see
[Password storage](../concepts/password-storage.md). For how the encoder fits into
a login flow, see [Credentials and factors](../concepts/credentials-and-factors.md),
and for online guessing limits that hashing does not provide, see
[Abuse prevention](../concepts/abuse-prevention.md).
