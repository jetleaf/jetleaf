# jetleaf_data_sqlite_driver

SQLite driver for Jetleaf Data: a `DatabaseClient` over the `sqlite3` package, connection and pool factories, the SQLite dialect contributor and driver auto-configuration.

[![pub package](https://img.shields.io/badge/version-1.0.0-blue)](https://pub.dev/packages/jetleaf_data_sqlite_driver)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](#license)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)

---

## Overview

`jetleaf_data_sqlite_driver` connects the engine-agnostic contracts in `jetleaf_data` to embedded SQLite:

- **`SqliteDatabaseClient`** — a `DatabaseClient` over one `sqlite3` handle. It runs queries and mutations, reports generated keys, and implements transactions (nested through savepoints), read-only mode, isolation and explicit savepoints.
- **`SqliteConnectionConfig`** — path or in-memory, read-only, foreign keys, busy timeout and pool sizing, as an immutable value object.
- **`SqliteConnectionFactory`** / **`SqliteConnectionPoolFactory`** — connection lifecycle and SQLite-tuned pooling.
- **`SqliteDriverDialectContributor`** — registers the SQLite dialect from `jetleaf_data_sql`.
- **`SqliteExceptionTranslator`** — maps raw `sqlite3` errors onto the Jetleaf Data exception hierarchy.
- **`SqliteAutoConfiguration`** — registers the driver with the Jetleaf container and `DataPackageNames`.

The dependency direction is `jetleaf_data_sqlite_driver → jetleaf_data_sql → jetleaf_data → jetleaf_core`.

## Features

- Positional `?` parameter binding through `query` and `execute`.
- Generated ids through `getLastInsertId`.
- Nested transactions: a nested `beginTransaction` creates a savepoint, and commit/rollback unwind it.
- Read-only mode through `PRAGMA query_only`, isolation through `PRAGMA read_uncommitted`, and explicit savepoints.
- Idempotent `close` that disposes a handle at most once.
- `SqliteConnectionConfig.inMemory()` and `SqliteConnectionConfig.file(path, ...)`.
- A connection factory that shares one handle for an in-memory database and opens independent handles for a file.
- A pool factory with `SELECT 1` validation that clamps a shared in-memory pool to one connection.
- `SqliteExceptionTranslator` mapping SQLite result codes to `DuplicateKeyException`, `BadSqlGrammarException`, `PessimisticLockingFailureException`, `CannotGetDatabaseConnectionException`, `DataAccessResourceFailureException` and `DataAccessException`.

## Installation

```yaml
dependencies:
  jetleaf_data: ^2.3.0
  jetleaf_data_sql: ^1.0.0
  jetleaf_data_sqlite_driver: ^1.0.0
```

```sh
dart pub get
```

## Quick start

```dart
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

Future<void> main() async {
  final client = SqliteDatabaseClient.open(SqliteConnectionConfig.inMemory());
  try {
    await client.execute('CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)');
    await client.execute('INSERT INTO users (name) VALUES (?)', parameters: ['Ada']);

    final rows = await client.query('SELECT id, name FROM users');
    for (final row in rows.getRows()) {
      print(row); // {id: 1, name: Ada}
    }
  } finally {
    await client.close();
  }
}
```

## Core concepts

### Connection configuration

`SqliteConnectionConfig` validates every field eagerly. Defaults: path `:memory:`, `readOnly` `false`, `foreignKeys` `true`, busy timeout 5 seconds, max connections `4`, min idle `0` and `reuseInMemoryConnection` `true`. The constructor throws `IllegalArgumentException` for a blank path, a negative busy timeout, a non-positive max connections, or a min idle that is negative or exceeds max connections.

`SqliteConnectionConfig.inMemory()` defaults `maxConnections` to `1`; `SqliteConnectionConfig.file(path)` keeps `4`.

### Client

`SqliteDatabaseClient.open(config)` opens the handle: `sqlite3.openInMemory()` for an in-memory configuration, otherwise `sqlite3.open` with `OpenMode.readOnly` or `OpenMode.readWriteCreate`. The constructor applies `PRAGMA foreign_keys`, `PRAGMA busy_timeout` and, for read-only configurations, `PRAGMA query_only`.

The `sqlite3` API is synchronous; the client exposes it through the asynchronous Jetleaf contract. Bound values are normalized: `bool` becomes `0`/`1`, `DateTime` becomes ISO-8601 text and an `Enum` becomes its name.

### Transactions

The client keeps a frame stack. The first `beginTransaction` runs `BEGIN IMMEDIATE` (or `BEGIN` in read-only mode); each nested begin creates `SAVEPOINT`. Commit releases the savepoint or commits at the root; rollback unwinds one level. Explicit savepoint methods require an active transaction.

`setIsolationLevel` maps onto `PRAGMA read_uncommitted`, the only isolation switch SQLite exposes; every other level leaves it at `0`.

### Connection lifecycle and pooling

For an in-memory database, `SqliteConnectionFactory` opens one shared handle and leases it repeatedly, because every `openInMemory` call creates a separate database. For a file, each lease gets its own handle. The factory tracks leases so `close()` can force-close them before releasing the shared handle.

`SqliteConnectionPoolFactory` builds a `DefaultConnectionPool` with the configured maximum and warm-idle target, always validating with `SELECT 1`. A shared in-memory pool is clamped to one connection.

### Auto-configuration

`SqliteAutoConfiguration` registers a `ConnectionFactory` and a `ConnectionPoolFactory` when a `SqliteConnectionConfig` pod exists and no factory of the same type is defined. Declaring the configuration is how an application opts into SQLite:

```dart
@Configuration()
class DataConfig {
  @Pod()
  SqliteConnectionConfig sqliteConfig() => SqliteConnectionConfig.file('app.sqlite');
}
```

## Examples

### File-backed database

```dart
final config = SqliteConnectionConfig.file(
  'app.sqlite',
  foreignKeys: true,
  busyTimeout: const Duration(seconds: 2),
  maxConnections: 8,
);
final client = SqliteDatabaseClient.open(config);
```

### Transactions

```dart
await client.beginTransaction();
try {
  await client.execute('INSERT INTO users (name) VALUES (?)', parameters: ['Grace']);
  await client.commitTransaction();
} on Object {
  await client.rollbackTransaction();
  rethrow;
}
```

### Pooling

```dart
final config = SqliteConnectionConfig.file('app.sqlite', maxConnections: 4);
final pool = SqliteConnectionPoolFactory(config).create(
  clientFactory: () async => SqliteDatabaseClient.open(config),
);

final connection = await pool.getConnection();
try {
  await connection.query('SELECT 1');
} finally {
  await connection.close(); // returns the lease to the pool
}
await pool.close();
```

### In-memory databases

SQLite creates a separate database for every `openInMemory` call. To keep data visible across checkouts, `SqliteConnectionFactory` shares one connection for an in-memory configuration by default. Opt out with `reuseInMemoryConnection: false` only if you want isolated databases per checkout.

## Caveats and limitations

- **In-memory data is per handle.** Without reuse, leases cannot see each other's data, and a pool over `:memory:` would be a pool of unrelated databases. The pool factory therefore clamps a shared in-memory pool to one connection.
- **Read-only is two mechanisms.** A file is opened with `OpenMode.readOnly`; `setReadOnly` toggles `PRAGMA query_only` on the live connection.
- **Limited bind types.** Only `null`, `int`, `double`, `String`, `bool`, `DateTime`, `Enum` and `Uint8List` are accepted; other values throw `IllegalArgumentException` instead of being stringified.
- **Isolation is coarse.** SQLite is serializable by default, and the only switch the driver exposes is `PRAGMA read_uncommitted`.
- **Savepoints need a transaction.** SQLite itself allows a bare `SAVEPOINT`, but the client rejects it with `IllegalStateException` so a savepoint cannot silently start a transaction.
- **Savepoint names are quoted, not restricted.** Only blank names are rejected.
- **Busy timeout is fixed at open.** It is applied as `PRAGMA busy_timeout` when the handle is wrapped; `0` means fail immediately on a locked database.
- **The shared handle outlives leases.** Closing a lease over a shared in-memory handle resets session state but never disposes the handle; the factory does that once.
- **SQL only.** `supportsDocuments()` is `false`; the inherited document methods throw.
- **File paths are trusted.** The path is passed to `sqlite3.open`; the driver creates a missing file unless the configuration is read-only.

## Testing

The tests run against real in-memory and temporary file-backed SQLite databases:

```sh
dart test
```

Run the example without a server:

```sh
dart run example/main.dart
```

## Resources

| Resource | Link |
| --- | --- |
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Data docs | [jetleaf.hapnium.com/docs/data](https://jetleaf.hapnium.com/docs/data) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |
| Project builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |

## License

BSD 2-Clause License. See [LICENSE](LICENSE).
