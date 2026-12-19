---
title: Passwords
description: "Hash and verify passwords with the delegating encoder, upgrade old hashes on login, and keep expensive derivation off the request isolate."
---

# Passwords

Store a password hash, never the password. A hash is one-way, salted and deliberately slow. It is hashing, not encryption: there is no key and no way to decrypt it back to the password. If the database leaks, the attacker still has to spend time per password, and identical passwords do not produce identical hashes.

Jetleaf's encoder is a delegating one: each hash is prefixed with an algorithm id. The default is `{argon2id}`; a legacy row might be `{bcrypt}` or `{pbkdf2}`. That prefix is what lets you change algorithms without a flag day: old hashes keep verifying as long as their algorithm is still registered, and new hashes use the default algorithm.

## Hash and verify

```dart title="lib/account_service.dart"
import 'package:jetleaf_security/crypto.dart';

final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();

final hash = encoder.encode('correct horse battery staple');

if (encoder.matches('correct horse battery staple', hash)) {
  // authenticated
}
```

`matches` reads the prefix and delegates to that algorithm, whose comparison is constant time. Two edge cases matter:

- A hash with no prefix is verified with the default encoder, because `allowUnprefixedHashes` defaults to `true`.
- A hash with an unknown `{id}` throws `IllegalArgumentException`; it does not return `false`.

Do not compare hashes yourself; `constantTimeEquals` is the primitive the encoders use.

Supported algorithms are Argon2id, BCrypt and PBKDF2 (HMAC-SHA256).

## Parameters

| Encoder | Defaults | Notes |
| --- | --- | --- |
| `Argon2idPasswordEncoder` | memory 64 MiB, 3 iterations, parallelism 1, 16-byte salt, 32-byte hash | PHC format `$argon2id$v=19$m=...,t=...,p=...$salt$hash`. Has maximum bounds so a hostile stored hash cannot exhaust memory. |
| `BCryptPasswordEncoder` | strength 12, version `2b` | Strength 4-16. A password longer than 72 bytes is truncated. |
| `Pbkdf2PasswordEncoder` | 310,000 iterations, 32-byte hash, 16-byte salt | Format `$pbkdf2-sha256$iterations$salt$hash`. |

Cost parameters are a trade-off: raising them slows attackers and your own login path equally. Measure before changing them, and use `upgradeEncoding` to migrate gradually.

## Upgrade old hashes on login

```dart title="lib/account_service.dart"
if (encoder.matches(rawPassword, account.passwordHash)) {
  if (encoder.upgradeEncoding(account.passwordHash)) {
    account.passwordHash = await encoder.encodeAsync(rawPassword);
    await _accounts.save(account);
  }
}
```

The login is the only moment you have the raw password, so it is the only moment you can re-hash it. Check `upgradeEncoding` after a successful match, and persist the new hash.

## Do not block the request isolate

Password derivation is intentionally expensive. On a busy login path, run it off the main isolate:

```dart title="lib/account_service.dart"
final hash = await encoder.encodeAsync(rawPassword);
final ok = await encoder.matchesAsync(rawPassword, account.passwordHash);
```

`matchesAsync` is the one you want on every login. `encodeAsync` is for registration and password changes.

The built-in encoders implement the async methods with `Isolate.run`, one isolate per operation rather than a pool. The `PasswordEncoder` interface defaults them to calling the synchronous methods, so a custom encoder that does not override them still blocks.

## Configuring the delegating encoder

`DelegatingPasswordEncoder(defaultId, encoders, {allowUnprefixedHashes = true})` is configurable:

- `defaultId` is the algorithm written for new hashes.
- `encoders` maps each `{id}` to its encoder.
- `allowUnprefixedHashes` decides whether a value without a prefix is verified with the default encoder (default `true`).

`upgradeEncoding` returns `true` for an unprefixed hash or one whose id is not the default, and throws for an unknown id. Removing an id from the map makes old hashes with that id unverifiable.

## Rules

- Never store or log plaintext passwords, hashes, or raw request bodies that contain them.
- Rate-limit and lock out login attempts. Hashing is slow, but it is not a substitute for throttling.
- Do not send a password in a URL or a log line. Use a body over TLS.
- When in doubt, prefer the default delegating encoder over a hand-picked algorithm. It is one configuration and it keeps the upgrade path.
- Do not reveal whether the user name or the password was wrong. One message for both.

## When it does not work

| Symptom | Cause | Fix |
| --- | --- | --- |
| `matches` is always false | The stored value is malformed, or its algorithm cannot verify it | Re-encode the password with a registered encoder |
| `matches` throws | The `{id}` prefix is unknown | Register that encoder id, or migrate the value |
| Legacy plaintext rows | Data predates hashing | Force a reset, or compare once and re-hash on success |
| Upgrade is computed but ignored | The new hash was never saved | Persist it inside the login transaction |
| Login is slow under load | Derivation runs on the request isolate | Use `matchesAsync` |
| Two users with the same password have the same hash | The stored value is a deterministic legacy hash | Re-encode with a built-in encoder, which salts every hash |

For where the encoder is used during authentication, see [Authentication](./authentication.md).
