---
title: Passwords
description: Hashing, verification and upgrading stored passwords.
---

# Passwords

Passwords are stored as `{id}`-prefixed hashes so the algorithm can be upgraded without a flag day:

```dart
final encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();

final hash = encoder.encode('correct horse battery staple');

if (encoder.matches('correct horse battery staple', hash)) {
  // authenticated
}

if (encoder.upgradeEncoding(hash)) {
  final upgraded = encoder.encode(rawPassword);
  // persist upgraded hash
}
```

Supported algorithms are Argon2id, BCrypt, and PBKDF2. `encodeAsync` and `matchesAsync` run the expensive derivation on a separate isolate, keeping request processing non-blocking.
