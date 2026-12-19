---
title: Passwords
description: "Hash and verify passwords with the delegating encoder, upgrade old hashes on login, and keep expensive derivation off the request isolate."
---

# Passwords

Store a password hash, never the password. A hash is one-way, salted and deliberately slow. If the database leaks, the attacker still has to spend time per password, and identical passwords do not produce identical hashes.

Jetleaf's encoder is a delegating one: each hash is prefixed with an algorithm id, such as `{bcrypt}`. That prefix is what lets you change algorithms without a flag day. Old hashes keep verifying, and new hashes use the new algorithm.

## Hash and verify

```dart title="lib/account_service.dart"
import 'package:jetleaf_security/crypto.dart';

final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();

final hash = encoder.encode('correct horse battery staple');

if (encoder.matches('correct horse battery staple', hash)) {
  // authenticated
}
```

`matches` reads the prefix, chooses the same algorithm, and compares in constant time. Do not compare hashes yourself.

Supported algorithms are Argon2id, BCrypt and PBKDF2.

## Upgrade old hashes on login

```dart title="lib/account_service.dart"
if (encoder.matches(rawPassword, account.passwordHash)) {
  if (encoder.upgradeEncoding(account.passwordHash)) {
    account.passwordHash = encoder.encode(rawPassword);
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

## Rules

- Never store or log plaintext passwords, hashes, or raw request bodies that contain them.
- Rate-limit and lock out login attempts. Hashing is slow, but it is not a substitute for throttling.
- Do not send a password in a URL or a log line. Use a body over TLS.
- When in doubt, prefer the default delegating encoder over a hand-picked algorithm. It is one configuration and it keeps the upgrade path.
- Do not reveal whether the user name or the password was wrong. One message for both.

## When it does not work

| Symptom | Cause | Fix |
| --- | --- | --- |
| `matches` is always false | The stored value is not a prefixed hash, or has the wrong prefix | Re-encode or migrate the legacy value |
| Legacy plaintext rows | Data predates hashing | Force a reset, or compare once and re-hash on success |
| Upgrade is computed but ignored | The new hash was never saved | Persist it inside the login transaction |
| Login is slow under load | Derivation runs on the request isolate | Use `matchesAsync` |
| Two users with the same password have the same hash | A bare hash without a salt | Use the salted encoder |

For where the encoder is used during authentication, see [Authentication](./authentication.md).
