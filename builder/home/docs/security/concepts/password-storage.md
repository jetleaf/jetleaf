---
title: Password storage
description: Why passwords are hashed with a salted, slow algorithm and how algorithm upgrades stay possible.
---

# Password storage

A password is a low-entropy secret that a user reuses and forgets. You cannot
make it strong, so you make stealing it expensive. The way you do that is to
store a *hash* produced by a deliberately slow, salted, memory-hard function,
and to verify a login by recomputing it.

This page explains why hashing is not encryption, what salt, cost and memory
hardness each defend against, how the common algorithm families compare, how to
migrate records without a flag day, when a pepper or hardware-backed key helps,
and which practices are never acceptable. It is framework-agnostic: the Dart is
illustrative, compiles against the page-local definitions shown with it, and is
not a Jetleaf API.

## Hashing is not encryption

Encryption is reversible. With the key, you get the plaintext back, which is why
encrypted data can be searched, displayed or migrated. Hashing is one-way: a
fixed-length digest is computed from the input, and there is no key and no
decrypt operation. Verification means hashing the candidate again and comparing.

That difference is the whole security model for passwords:

| Property | Encryption | Password hashing |
| --- | --- | --- |
| Reversible | Yes, with the key. | No. |
| Key required | Yes. | No. |
| Output | Same length as input, roughly. | Fixed-length digest. |
| Changing one byte of input | Changes the ciphertext locally. | Changes the entire digest. |
| What a leak exposes | Everything, if the key is nearby. | Only guesses an attacker can test. |

Encrypting passwords is worse than hashing them because the application must
hold the key to log anyone in. Anyone who reads both the database and the
configuration recovers every password at once. Hashing keeps the verification
key-less: there is nothing to steal that turns a dump into plaintext.

A bare hash has a second problem. The same password always produces the same
digest, so two users with `hunter2` would have identical stored values. An
attacker who cracks one learns the other, and a dump reveals which accounts
share a password. A **salt** removes that equality, and it is why every stored
record includes unique random bytes.

## Salt, cost and memory hardness

Three independent mechanisms raise the cost of an attack, and you want all
three.

**Salt** is a random value, unique per password, stored beside the digest and fed
into the hash. It defeats precomputed tables (rainbow tables) and makes
identical passwords produce different hashes. Salts are not secret; their job is
uniqueness, not secrecy. Use a cryptographic random source and at least 16 bytes.

**Cost** is the number of iterations or rounds. It multiplies the attacker's work
per guess and yours per login. Because it applies equally to both, it is a budget
decision: choose the largest cost that keeps your login latency acceptable under
peak concurrency.

**Memory hardness** forces each guess to occupy a large amount of memory for the
duration. General-purpose attackers use GPUs and ASICs, which have many cores but
limited fast memory per core. A function that needs tens of megabytes per guess
collapses that parallelism. This is the property that separates modern
algorithms (Argon2, scrypt) from older ones (PBKDF2, bcrypt).

| Knob | Defends against | Cost to you | Typical choice |
| --- | --- | --- | --- |
| Unique salt | Precomputation, cross-account equality. | A few random bytes. | 16 bytes, CSPRNG. |
| Iterations / rounds | Faster brute force. | Linear login latency. | Tuned to a target time. |
| Memory | GPU/ASIC parallelism. | Peak RAM per concurrent login. | Tens of MiB with Argon2id or scrypt. |
| Parallelism / lanes | Some attacks, but also helps attackers. | Threads per hash. | Keep at 1 unless measured. |
| Pepper | Offline cracking after a database leak. | Key management and rotation. | Optional, versioned. |

A stored record therefore needs more than the digest:

```text
algorithm id | parameters | salt | digest
$argon2id$v=19$m=65536,t=3,p=1$c29tZXNhbHQ$aGFzaGJ5dGVz
```

Every field is required to verify later. If you drop the parameters you can
never re-check the password; if you drop the salt you reintroduce equality; if
you drop the algorithm id you cannot migrate.

## Algorithm families

All four families below are password hashing functions. They differ in what
they make expensive and in how well they have aged.

### Argon2id

Argon2 won the Password Hashing Competition in 2015 and is the current default
recommendation. `id` is the hybrid variant: it behaves like `Argon2i` for the
first pass (data-independent memory access, which resists side channels) and
like `Argon2d` afterwards (data-dependent access, which resists time-memory
trade-offs).

Its parameters are memory `m` in kibibytes, iterations `t`, and lanes `p`. The
two you tune are `m` and `t`: raise `m` until memory is the limit, then `t` until
latency is. A 64 MiB hash is a common server default; lower it for mobile or
memory-constrained environments and raise iterations to compensate. The encoded
form is self-describing, so a record written with different parameters still
verifies.

### bcrypt

bcrypt is built on the Blowfish key schedule and has been deployed for decades.
Its cost factor is logarithmic: cost 12 means `2^12` rounds, and each increment
doubles the work. It uses a 16-byte salt and produces a 24-byte value.

Two limits matter. First, it is not memory-hard, so GPUs and FPGAs gain a large
advantage. Second, the input is effectively capped at 72 bytes, and some
implementations also stop at a NUL byte. Longer passwords are silently
truncated, which means two different long passwords can authenticate the same
account. If you must support arbitrary-length passwords with bcrypt, pre-hash the
password (for example with SHA-256 and a base64 encoding to avoid NULs) and
document that the stored value no longer matches the raw password.

### PBKDF2

PBKDF2 is an iterative key-derivation function built on an HMAC. It is simple,
widely available, and approved by standards bodies, which is why it appears in
environments that require FIPS-validated primitives. It is also the least
resistant of the four to modern hardware: it uses almost no memory, so a GPU can
test an enormous number of guesses in parallel.

Parameter choice is the iteration count, and it must be large: hundreds of
thousands of iterations for HMAC-SHA-256, not the thousands that old examples
show. PBKDF2 remains acceptable when compliance demands it, and is a reasonable
fallback when nothing better is available.

### scrypt

scrypt is memory-hard by design. Its parameters are `N` (a power of two), `r`
(the block size) and `p` (parallelization). Memory use is roughly
`128 * N * r` bytes, so `N = 2^15`, `r = 8` needs about 32 MiB. It predates
Argon2 and is well supported, though it is somewhat harder to tune safely and
can be vulnerable to cache-timing effects at low parameters.

| Algorithm | Memory-hard | Tuning knobs | Encoded form (example) | Strength | Watch out |
| --- | --- | --- | --- | --- | --- |
| Argon2id | Yes | `m`, `t`, `p` | `$argon2id$v=19$m=65536,t=3,p=1$…` | Best current default. | Memory per concurrent login. |
| bcrypt | No | `cost` | `$2b$12$…` | Mature, ubiquitous. | 72-byte limit; no memory hardness. |
| PBKDF2 | No | iterations | `$pbkdf2-sha256$600000$…` | Standards-approved. | GPU-friendly; needs high counts. |
| scrypt | Yes | `N`, `r`, `p` | `$scrypt$ln=15,r=8,p=1$…` | Strong memory hardness. | Tuning is easy to get wrong. |

These formats are conventions, not a standard: different libraries emit
different encodings for the same algorithm. What matters is that your verifier
can parse what your writer wrote, and that the record carries the algorithm and
parameters.

## Upgrading on login

Algorithms age. Parameters that were expensive in one decade are cheap in the
next. You need a way to move existing records to stronger settings without
resetting everyone's password, and without a maintenance window.

The trick is that the stored value is self-describing. A short prefix, such as
`$argon2id$` or `{bcrypt}`, tells the verifier which algorithm and parameters
produced it. On a successful login you have the raw password for the only
moment you will ever have it, so you can re-hash it with the current settings and
save the result.

```mermaid
flowchart TD
    A["Login: user id and password"] --> B{"Record exists?"}
    B -->|no| Z["Reject with the same generic error"]
    B -->|yes| C{"verify password"}
    C -->|no| Z
    C -->|yes| D{"needsUpgrade?"}
    D -->|no| E["Accept"]
    D -->|yes| F["hash with current parameters"]
    F --> G["Persist the new hash"]
    G --> E
```

*The raw password is available only during login, so that is where the upgrade happens.*

The Dart below is illustrative and compiles with the page-local definitions it
includes. It shows the shape of the flow, not a library you should copy
wholesale:

```dart title="lib/login.dart"
/// One row of the credential store.
class PasswordRecord {
  PasswordRecord({required this.userId, required this.hash});

  final String userId;
  String hash;
}

/// The hashing contract the login path depends on.
abstract class PasswordHasher {
  Future<String> hash(String password);
  Future<bool> verify(String password, String stored);
  bool needsUpgrade(String stored);
}

/// Persistence for password records.
abstract class AccountStore {
  Future<PasswordRecord?> find(String userId);
  Future<void> save(PasswordRecord record);
}

/// Authenticates [userId] and rehashes a stale record on success.
Future<bool> login({
  required String userId,
  required String password,
  required PasswordHasher hasher,
  required AccountStore store,
}) async {
  final record = await store.find(userId);
  if (record == null) {
    return false;
  }

  if (!await hasher.verify(password, record.hash)) {
    return false;
  }

  if (hasher.needsUpgrade(record.hash)) {
    record.hash = await hasher.hash(password);
    await store.save(record);
  }

  return true;
}
```

A `needsUpgrade` implementation typically returns `true` when any of these hold:

| Condition | Example | Action |
| --- | --- | --- |
| Different algorithm | `$2b$…` under an Argon2id default. | Rehash with the default. |
| Weaker parameters | Argon2id `m=16384` against a `m=65536` policy. | Rehash with current parameters. |
| Unknown or missing prefix | A legacy unprefixed digest. | Verify with the legacy encoder, then rehash. |
| Pepper version changed | A key id that is no longer current. | Rehash with the current key. |

Details that make the upgrade safe:

- Only rehash after a successful verification. Rehashing on failure would let an
  attacker overwrite a hash with a value derived from a wrong password.
- Handle the race where two logins upgrade the same record at once. Both hashes
  are valid, so the last write wins; do not treat it as an authentication error.
- Save the new hash before you return success, and do it in the same unit of work
  as the rest of the login side effects.
- Keep the old verifier registered until you have evidence that no records use
  it. Removing an algorithm makes those rows unverifiable.
- Do not log the old or new hash. Both are secrets in the same sense as the
  password.

You can also upgrade on password change and on any administrative reset, which
covers accounts that never log in again.

## Peppering and hardware-backed secrets

A pepper is an additional secret mixed into the hash, kept outside the database.
Where a salt is public and unique per password, a pepper is secret and often
shared across records or versioned by key id. If an attacker steals only the
database, every guess still needs the pepper, which moves cracking from "offline
and unlimited" to "offline but gated by a secret".

| Property | Salt | Pepper |
| --- | --- | --- |
| Secret | No. | Yes. |
| Unique per password | Yes. | No; shared or versioned. |
| Stored with the hash | Yes. | No; in a key store. |
| Defends against | Precomputation and equal hashes. | Offline cracking after a database leak. |
| Rotation | Free; every hash gets a new one. | Requires rehashing each record. |

The pepper is only as good as its custody. Put it in a secret manager or a
hardware-backed store, not in source control or the same database as the hashes.
If it leaks with the database, it adds nothing.

Hardware-backed secrets go further. An HSM, cloud KMS, TPM or secure enclave can
hold the pepper and perform an HMAC or unwrap operation without exporting the
key. The password hash becomes an HMAC over the derived key, and the hardware
enforces rate limits and audit. Envelope encryption is the usual pattern: the
HSM wraps a data key, and the data key peppers the hashes. The trade-offs are
latency, availability (if the HSM is down, logins fail) and cost, so reserve it
for high-value systems.

Version your peppers. Store a key id beside each hash so a rotation can rehash
records lazily on login instead of locking everyone out at once.

## What never to do

Some of these are obvious and still appear in production. Each one is listed
with the reason it fails:

- **Store the password itself**, in any form, including "temporarily" for a
  migration. A leak exposes it immediately.
- **Use a fast general-purpose hash** such as MD5, SHA-1 or a single SHA-256.
  They are designed for speed, which is the opposite of what a password needs.
- **Encrypt instead of hashing.** The key has to live next to the data.
- **Skip the salt or use one global salt.** Equality between accounts survives,
  and precomputation works.
- **Use a deterministic legacy digest.** Two users with the same password get the
  same stored value.
- **Compare with `==` on the digest.** Use a constant-time comparison; ordinary
  equality can leak through timing.
- **Truncate passwords silently.** If an algorithm has a limit (bcrypt's 72
  bytes), pre-hash or document it. Never cap a password at eight characters.
- **Trim or normalize without saying so.** Decide whether leading and trailing
  spaces and Unicode forms matter, and apply the same rule at registration and
  login.
- **Hash an unbounded input naively.** A multi-megabyte password is a cheap way
  to exhaust the server; cap the input length before hashing, not after.
- **Log passwords, hashes or request bodies containing them.** Logs outlive the
  incident.
- **Send a password in a URL, query string or header that gets cached.** Use a
  request body over TLS.
- **Email a password, or generate one you cannot rotate.** Send a reset link
  instead.
- **Use password hints or "security questions" as a recovery factor.** They are
  often weaker than the password.
- **Roll your own cryptographic construction.** Use a reviewed library with the
  parameter sets it recommends.
- **Treat hashing as a substitute for throttling.** Slow hashes raise the cost
  per guess; rate limits and lockouts raise the cost per attempt online.

A malformed stored record is easy to produce and hard to notice, because it
fails only when that user logs in. These values all look plausible and none can
be verified:

```text title="stored_password_hashes.txt"
# Parameters but no salt and no digest: verify can never succeed.
$argon2id$v=19$m=65536,t=3,p=1

# Cost 99 is outside bcrypt's range, and the payload is not valid bcrypt.
$2b$99$abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMNOPQRSTUV

# Truncated PBKDF2: iteration count, salt and digest are all missing.
$pbkdf2-sha256$

# A hex digest with no algorithm, parameters or salt: which function?
5f4dcc3b5aa765d61d8327deb882cf99
```

Treat an unparseable record as a failed login, log the fact (not the value), and
give the user a reset path. Never fall back to comparing the raw password
against the stored string, and never "fix" the row by hashing the submitted
password in place of a failed check.

For where passwords sit among other factors, see
[Credentials and factors](./credentials-and-factors.md). For the principles
behind these choices, see [Security fundamentals](./security-fundamentals.md).
For throttling and lockout, see [Abuse prevention](./abuse-prevention.md). For
keeping the password off the wire in the first place, see
[Transport security](./transport-security.md), and for what happens after a
successful login, see
[Sessions, cookies and tokens](./sessions-cookies-and-tokens.md).
