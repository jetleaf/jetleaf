---
title: SQLite driver
description: "Use the SQLite driver for Jetleaf Data: configuration, pooling, transactions, type binding and troubleshooting."
---

# SQLite driver

`jetleaf_data_sqlite_driver` connects the engine-neutral contracts in
`jetleaf_data` to an embedded SQLite database over the `sqlite3` package. Use it
when your application runs on one machine and wants a real relational database
without a server: a CLI, a desktop or mobile app, a batch job, or a test suite.

## What the driver is

The package supplies the SQLite half of a data stack. The dialect and type
mapper live in `jetleaf_data_sql`; this package supplies the client, the
connection lifecycle and the runtime wiring.

| Type | Role |
| --- | --- |
| `SqliteConnectionConfig` | Immutable value object for path, read-only, foreign keys, busy timeout, pool sizing and in-memory reuse. |
| `SqliteDatabaseClient` | `DatabaseClient` over one `sqlite3` handle: queries, mutations, generated ids, transactions, savepoints, read-only mode and isolation. |
| `SqliteConnectionFactory` | `ConnectionFactory` that leases connections: one shared handle for in-memory, independent handles for a file. |
| `SqliteConnectionPoolFactory` | `ConnectionPoolFactory` that builds a `DefaultConnectionPool` with SQLite sizing defaults and `SELECT 1` validation. |
| `SqliteDriverDialectContributor` | `DialectContributor` that registers `SqliteDialect` under `sqlite` and records the package with `DataPackageNames`. |
| `SqliteExceptionTranslator` | `DriverExceptionTranslator` that maps `sqlite3` result codes onto Jetleaf Data exceptions. |
| `SqliteAutoConfiguration` | `@AutoConfiguration` that registers the connection and pool factories when SQLite is configured. |

Import the focused entry point for SQLite-only code:

```dart
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';
```

`package:jetleaf_data_sqlite_driver/jetleaf_data_sqlite_driver.dart` is the
umbrella barrel and re-exports `sqlite.dart`. The package also ships
`jetleaf_data.dart` and `jetleaf_data_sql.dart` convenience libraries that
re-export the corresponding packages; they are not part of the barrels.

### The running example

The examples build on one application. The starter and `main` appear once:

```dart title="lib/sqlite_app.dart"
import 'package:jetleaf/jetleaf.dart';

@JetleafApplicationStarter()
class SqliteApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(SqliteApplication(), args);
}
```

Every later snippet plugs into this application: use the configuration and
runner for the feature you need, one variant at a time. Snippets that are not
part of it are labeled building blocks. `main` lives in `lib/` here so the test
can import it; in a project it usually sits in `bin/main.dart`.

## When to use SQLite

SQLite fits:

- Tests and local development, especially an in-memory database per test.
- Desktop, mobile, CLI and other single-process applications.
- Read-heavy workloads and low-concurrency writes on one machine.
- Prototypes where deploying a database server is unnecessary.

SQLite does not fit:

- Several application instances that must share one database over a network.
  A SQLite database is a file, and SQLite has no network protocol.
- High write concurrency. SQLite allows one writer at a time, so parallel
  writers queue and can fail with busy or locked errors.
- Workloads that need `ALTER COLUMN` through schema synchronization. The SQLite
  dialect reports `supportsAlterColumn() == false`.

For the engine-neutral model see the [Data overview](../overview.md), and for
choosing a dialect see [Dialects, clients, and pooling](../dialects.md).

## Package pairing

The dependency direction is:

```text
jetleaf_data_sqlite_driver  →  jetleaf_data_sql  →  jetleaf_data  →  jetleaf_core
```

- `jetleaf_data` owns the contracts: `DatabaseClient`, `ConnectionFactory`,
  `ConnectionPool`, `PoolConfiguration`, transactions and exceptions.
- `jetleaf_data_sql` owns `SqliteDialect`, `SqliteTypeMapper` and the SQL
  rendering layer.
- `jetleaf_data_sqlite_driver` binds those contracts to a real SQLite handle.
- `jetleaf_core` supplies the container, annotations and runtime.
- `jetleaf` supplies the application bootstrap used in the examples below.

You do not pair this driver with a document engine such as
`jetleaf_data_mongo`. One application uses one kind of store per data stack.

## Installation

Add the driver and the packages you import directly:

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_data: ^2.4.0
  jetleaf_data_sql: ^1.0.0
  jetleaf_data_sqlite_driver: ^1.0.0
```

```sh
dart pub get
```

The driver requires Dart SDK `^3.9.0`. The native SQLite library is supplied by
the `sqlite3` package and the platform; see the Troubleshooting section below
if opening a database fails.

## Configuration

The driver reads no `jetleaf.data.sqlite.*` environment properties. It is
configured in Dart with `SqliteConnectionConfig`, an immutable value object
that validates every field in its constructor.

| Field | `SqliteConnectionConfig()` | `.inMemory()` | `.file(path)` | Meaning |
| --- | --- | --- | --- | --- |
| `path` | `:memory:` | `:memory:` | required | Database file or the in-memory marker. |
| `readOnly` | `false` | `false` | `false` | Open read-only and set `PRAGMA query_only`. |
| `foreignKeys` | `true` | `true` | `true` | Apply `PRAGMA foreign_keys`. |
| `busyTimeout` | 5 seconds | 5 seconds | 5 seconds | Lock wait applied as `PRAGMA busy_timeout`; zero fails immediately. |
| `maxConnections` | `4` | `1` | `4` | Pool ceiling. A shared in-memory pool is clamped to `1`. |
| `minIdle` | `0` | `0` | `0` | Warm idle connections; must not exceed `maxConnections`. |
| `reuseInMemoryConnection` | `true` | `true` | `true` | Share one handle for an in-memory database. Ignored for a file. |

The constructor throws `IllegalArgumentException` when:

- `path` is blank;
- `busyTimeout` is negative;
- `maxConnections` is not positive;
- `minIdle` is negative or greater than `maxConnections`.

`copyWith` changes selected fields and revalidates the result, so an invalid
combination such as `minIdle` larger than the new `maxConnections` fails at
once. Equality and hash code are value-based over every field, so a
configuration can be used as a pod or cache key.

Add these classes to the running example to set every configuration field and
inject both the configuration and the client into a runner:

```dart title="lib/full_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

@Configuration()
class SqliteConfig {
  @Pod()
  SqliteConnectionConfig sqliteConfig() {
    final base = SqliteConnectionConfig(
      path: 'app.sqlite',
      readOnly: false,
      foreignKeys: true,
      busyTimeout: const Duration(seconds: 5),
      maxConnections: 8,
      minIdle: 2,
      // Only consulted for an in-memory database.
      reuseInMemoryConnection: true,
    );

    // Changes one field and validates the whole configuration again.
    return base.copyWith(busyTimeout: const Duration(seconds: 2));
  }

  @Pod()
  SqliteDatabaseClient sqliteClient(SqliteConnectionConfig config) =>
      SqliteDatabaseClient.open(config);
}

@Service()
class ConfigRunner implements CommandLineRunner {
  final SqliteConnectionConfig _config;
  final SqliteDatabaseClient _client;

  ConfigRunner(this._config, this._client);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    print('path: ${_config.getPath()}');
    print('pool ceiling: ${_config.getMaxConnections()}');

    await _client.execute(
      'CREATE TABLE IF NOT EXISTS app_meta (key TEXT PRIMARY KEY)',
    );
  }
}
```

## File and in-memory databases

A path of `SqliteConnectionConfig.inMemoryPath` (`:memory:`) selects
`sqlite3.openInMemory`; any other path selects `sqlite3.open`.

| Aspect | File database | In-memory database |
| --- | --- | --- |
| Open call | `sqlite3.open` | `sqlite3.openInMemory` |
| Persistence | Survives process exit. | Lost when the last handle closes. |
| Visible to other handles | Yes, through the same file. | No: each `openInMemory` call is a separate database. |
| Pooling | Meaningful, up to `maxConnections`. | Effectively one connection when the handle is shared. |
| Read-only | `OpenMode.readOnly` at open. | `PRAGMA query_only` only. |

:::warning
Every `sqlite3.openInMemory` call creates a separate database. If you set
`reuseInMemoryConnection: false` on a factory or pool, each checkout sees an
empty database and cannot see another checkout's rows. Keep the default unless
you deliberately want isolated databases.
:::

`reuseInMemoryConnection` is consulted only by `SqliteConnectionFactory` and
`SqliteConnectionPoolFactory`. A direct `SqliteDatabaseClient.open` always
opens a fresh handle.

When a factory shares an in-memory handle, every lease uses the same
connection. Transactions, `query_only`, `read_uncommitted` and temporary
objects are therefore shared too: a transaction begun on one lease is a
transaction on the handle every other lease uses.

### Minimal file connection

The configuration pod provides the client, the service receives it by
constructor injection, and the runner executes it after the context starts.
Together with the starter and `main` from the running example, this is a
complete file-backed application.

```dart title="lib/file_connection.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

@Configuration()
class FileConfig {
  @Pod()
  SqliteDatabaseClient sqliteClient() => SqliteDatabaseClient.open(
        SqliteConnectionConfig.file('app.sqlite'),
      );
}

@Service()
class UserRunner implements CommandLineRunner {
  final SqliteDatabaseClient _client;

  UserRunner(this._client);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await _client.execute(
      'CREATE TABLE IF NOT EXISTS users '
      '(id INTEGER PRIMARY KEY, name TEXT)',
    );
    await _client.execute(
      'INSERT INTO users (name) VALUES (?)',
      parameters: ['Ada'],
    );
  }
}
```

A missing file is created because a non-read-only file configuration opens
with `OpenMode.readWriteCreate`. A read-only open of a missing file throws
`CannotGetDatabaseConnectionException`.

### In-memory database

Swap the configuration and runner for these to target
`SqliteConnectionConfig.inMemory()`. The database lives as long as the client
pod, so the runner can create, insert and query in one pass:

```dart title="lib/in_memory.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

@Configuration()
class InMemoryConfig {
  @Pod()
  SqliteDatabaseClient sqliteClient() => SqliteDatabaseClient.open(
        SqliteConnectionConfig.inMemory(),
      );
}

@Service()
class NoteRunner implements CommandLineRunner {
  final SqliteDatabaseClient _client;

  NoteRunner(this._client);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await _client.execute(
      'CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT)',
    );
    await _client.execute(
      'INSERT INTO notes (body) VALUES (?)',
      parameters: ['hello'],
    );

    final rows = await _client.query('SELECT id, body FROM notes');
    for (final row in rows.getRows()) {
      print(row); // {id: 1, body: hello}
    }
  }
}
```

## Pooling

Two objects handle connection lifecycle, and they are not the same:

- `SqliteConnectionFactory` is a `ConnectionFactory`. It hands out
  `PooledConnection` leases. For a shared in-memory database it opens one
  client and leases it repeatedly; for a file it opens a client per lease.
- `SqliteConnectionPoolFactory` builds a `DefaultConnectionPool`, which
  enforces a capacity, validates idle connections and queues checkouts.

`SqliteConnectionFactory.getMaxConnections()` returns `1` for a shared
in-memory database and the configured value otherwise. The factory reports
that ceiling but does not itself cap concurrent file leases; the pool does.

`SqliteConnectionPoolFactory` takes `maxConnections` and `minIdle` from the
configuration and always uses `SELECT 1` as the validation query. Other pool
settings keep the `PoolConfiguration` defaults:

| Pool option | Default for this pool | Source |
| --- | --- | --- |
| `maxConnections` | Config value, or `1` for shared in-memory | `SqliteConnectionConfig` |
| `minIdle` | Config value (`0`) | `SqliteConnectionConfig` |
| `validationQuery` | `SELECT 1` | `SqliteConnectionPoolFactory` |
| `connectionTimeout` | 30 seconds | `PoolConfiguration` |
| `idleTimeout` | 10 minutes | `PoolConfiguration` |
| `maxLifetime` | 30 minutes | `PoolConfiguration` |
| `leakDetectionThreshold` | Disabled | `PoolConfiguration` |
| `validateOnCheckout` | `true` | `PoolConfiguration` |

Here the configuration pod provides a `ConnectionPool`, and the runner leases
a connection from it:

```dart title="lib/pool.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

@Configuration()
class PoolConfig {
  @Pod()
  SqliteConnectionConfig sqliteConfig() =>
      SqliteConnectionConfig.file('app.sqlite', maxConnections: 4);

  @Pod()
  ConnectionPool sqlitePool(SqliteConnectionConfig config) =>
      SqliteConnectionPoolFactory(config).create(
        clientFactory: () async => SqliteDatabaseClient.open(config),
      );
}

@Service()
class PoolRunner implements CommandLineRunner {
  final ConnectionPool _pool;

  PoolRunner(this._pool);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final connection = await _pool.getConnection();
    try {
      await connection.execute(
        'CREATE TABLE IF NOT EXISTS logs '
        '(id INTEGER PRIMARY KEY, message TEXT)',
      );
      final rows = await connection.query('SELECT 1 AS one');
      print(rows.getFirst()); // {one: 1}
    } finally {
      await connection.close(); // returns the lease to the pool
    }
  }
}
```

The pool is a singleton pod that implements `DisposablePod`, so the application
context closes it on shutdown.

For a shared in-memory database the effective pool size is clamped to one,
because a pool of independent `:memory:` handles would be a pool of unrelated
databases. Keep `minIdle` at `0` for in-memory configurations: the clamp happens
after configuration validation, and `PoolConfiguration` asserts that `minIdle`
does not exceed its maximum.

Prefer `SqliteConnectionFactory` for in-memory work. A pool over `:memory:`
still opens databases through your `clientFactory`; if the pool discards its
single connection because of a lifetime or idle timeout, the next open starts
with an empty database. The factory's shared handle survives leases and is
released only by `factory.close()`.

## PRAGMAs

The driver applies a small, fixed set of PRAGMAs. It does not configure journal
mode, synchronous mode, cache size or memory mapping.

| PRAGMA | Set when | Value |
| --- | --- | --- |
| `foreign_keys` | Client construction | `1` or `0` from `foreignKeys`. |
| `busy_timeout` | Client construction | `busyTimeout.inMilliseconds`. |
| `query_only` | Construction when `readOnly`, and on `setReadOnly` | `1` or `0`. |
| `read_uncommitted` | `setIsolationLevel` | `1` for `Isolation.readUncommitted`, `0` otherwise. |
| `query_only`, `read_uncommitted` | `resetTransactionState` | Both reset to `0`. |

SQLite disables foreign-key enforcement by default; this driver enables it by
default because a data layer almost always wants it. The setting is per
connection, and each client applies it when it is created.

To tune something the configuration does not expose, use `getHandle()` and
issue the statement yourself. For a file database, write-ahead logging is the
usual change for concurrent readers and one writer.

This is a building block, not a full application: call it from a service that
already has a `SqliteDatabaseClient` injected.

```dart title="lib/sqlite_pragmas.dart"
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

void enableWal(SqliteDatabaseClient client) {
  final handle = client.getHandle();
  handle.execute('PRAGMA journal_mode = WAL');
  handle.execute('PRAGMA synchronous = NORMAL');
}
```

The handle belongs to the client or pool. Do not dispose it yourself.

## Transactions and savepoints

`SqliteDatabaseClient` keeps a stack of transaction frames:

- The first `beginTransaction` runs `BEGIN IMMEDIATE`, or `BEGIN` when the
  session is read-only. `IMMEDIATE` takes the write lock up front instead of
  failing later on the first write.
- A nested `beginTransaction` runs `SAVEPOINT jetleaf_savepoint_N` and pushes
  that name.
- `commitTransaction` runs `COMMIT` at the root or `RELEASE SAVEPOINT` for a
  nested frame.
- `rollbackTransaction` runs `ROLLBACK` at the root, or `ROLLBACK TO SAVEPOINT`
  followed by `RELEASE SAVEPOINT` for a nested frame.
- Commit and rollback with no active frame are no-ops.
- `close` rolls back an uncommitted transaction before disposing the handle,
  and `PooledConnection.close` does the same for a lease.

Explicit savepoints (`createSavepoint`, `rollbackToSavepoint`,
`releaseSavepoint`) require an active transaction. SQLite itself accepts a bare
`SAVEPOINT` and silently starts a transaction; the client rejects it with
`IllegalStateException` so you do not begin one by accident. Names are trimmed,
rejected when blank, and quoted before they are used.

The client is a pod and the runner injects it. Add these classes to the
running example to execute the transaction and savepoint sequence:

```dart title="lib/transactions.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

@Configuration()
class TransactionConfig {
  @Pod()
  SqliteDatabaseClient sqliteClient() => SqliteDatabaseClient.open(
        SqliteConnectionConfig.inMemory(),
      );
}

@Service()
class EventRunner implements CommandLineRunner {
  final SqliteDatabaseClient _client;

  EventRunner(this._client);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await _client.setIsolationLevel(Isolation.readUncommitted);

    await _client.execute(
      'CREATE TABLE events ('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)',
    );

    await _client.beginTransaction();
    try {
      await _client.execute(
        'INSERT INTO events (name) VALUES (?)',
        parameters: ['outer'],
      );

      // A nested begin creates a savepoint inside the transaction.
      await _client.beginTransaction();
      await _client.execute(
        'INSERT INTO events (name) VALUES (?)',
        parameters: ['inner'],
      );
      await _client.rollbackTransaction(); // back to the savepoint

      await _client.commitTransaction(); // commits the outer transaction
    } on Object {
      await _client.rollbackTransaction();
      rethrow;
    }

    // Explicit savepoints require an active transaction.
    await _client.beginTransaction();
    await _client.createSavepoint('report');
    await _client.execute('DELETE FROM events');
    await _client.rollbackToSavepoint('report');
    await _client.releaseSavepoint('report');
    await _client.commitTransaction();
  }
}
```

### Isolation levels

`supportsIsolationLevels()` returns `true`, but SQLite exposes only one
isolation switch: `PRAGMA read_uncommitted`. `setIsolationLevel` sets it to `1`
for `Isolation.readUncommitted` and to `0` for every other value, including
`Isolation.defaultIsolation`. SQLite is otherwise serializable.

| Requested level | `PRAGMA read_uncommitted` |
| --- | --- |
| `Isolation.readUncommitted` | `1` |
| Every other level, including `defaultIsolation` | `0` |

The client implements real transaction control, but `hasTransactionSupport()`
is not overridden and keeps the `DatabaseClient` default of `false`. Code that
gates on that probe sees `false` even though `beginTransaction`,
`commitTransaction` and `rollbackTransaction` work. Gate on
`supportsSavepoints()` or attempt the transaction instead, or override the
probe in a delegating `DatabaseClient` wrapper.

For propagation, nested transactions and the transaction manager, see
[Transactions](../transactions.md).

## Type affinity and parameter binding

SQLite is dynamically typed. It stores values in five storage classes (NULL,
INTEGER, REAL, TEXT and BLOB) and gives each declared column a type affinity
that converts values on write. `SqliteTypeMapper` chooses the declared types
that fit those affinities:

| Dart field type | Declared SQLite column type |
| --- | --- |
| `String` | `TEXT` |
| `int` | `INTEGER` |
| `bool` | `INTEGER` |
| `double` / `num` | `REAL` |
| `DateTime` | `TEXT` |
| `List` / `Map` / `Set` | `TEXT` |
| Unmapped types | `TEXT` |
| Auto-increment `@Id` | `INTEGER PRIMARY KEY AUTOINCREMENT` |
| `@DataVersion` | `INTEGER` |

The client normalizes every bound value before it reaches `sqlite3`:

| Dart value | Bound as |
| --- | --- |
| `null` | `NULL` |
| `bool` | `1` or `0` |
| `int` | `INTEGER` |
| `double` | `REAL` |
| `String` | `TEXT` |
| `DateTime` | ISO-8601 `TEXT` |
| `Enum` | Its `name` as `TEXT` |
| `Uint8List` | `BLOB` |
| Anything else | Rejected with `IllegalArgumentException` |

Binding is positional: use `?` placeholders and pass values in the same order.
The client takes a `List<Object?>`, so named placeholders are not part of its
API.

Two consequences matter:

- A `List` or `Map` is not bound as JSON even though the type mapper declares
  `TEXT` for it. Encode it yourself (`jsonEncode(value)`) before binding.
- Reading returns raw SQLite values. A stored `bool` comes back as `int`, a
  `DateTime` as `String`, an `Enum` as `String`. The repository layer's
  converter registry restores the Dart types; with the raw client you convert
  them yourself.

SQLite also limits the number of host parameters in one statement
(`SQLITE_MAX_VARIABLE_NUMBER`). The compiled default is 999 on SQLite before
3.32.0 and 32766 from 3.32.0 onward, and a custom build can change it. A very
large `IN (?, ?, ...)` list can hit the limit; split it into batches or load
the values into a temporary table.

## Generated ids

`getLastInsertId()` returns the rowid of the most recent insert on this
connection, and `lastInsertId()` is an alias. The value starts as `null` and is
updated after a statement that changed rows: an `execute` insert, or a `query`
such as `INSERT ... RETURNING`.

- The value is connection-scoped. An insert on another connection is not
  visible.
- A multi-row insert reports the last row's rowid.
- `UPDATE` and `DELETE` also refresh it from the handle's last insert rowid,
  which SQLite does not reset. Treat it as valid only immediately after an
  insert.
- For a `TEXT` or UUID primary key, the rowid is not your key. Use
  `INSERT ... RETURNING` and read the returned column instead.

## Error translation

Every `sqlite3` failure is passed through `SqliteExceptionTranslator`, which
chooses the closest Jetleaf Data exception from the SQLite result code. The
original error is kept as the `cause`, and an input that is already a
`DataAccessException` is returned unchanged.

| SQLite result code | Jetleaf exception |
| --- | --- |
| `SQLITE_CONSTRAINT` (19), unique or primary key | `DuplicateKeyException` |
| `SQLITE_CONSTRAINT` (19), other | `DataAccessException` |
| `SQLITE_ERROR` (1), grammar-like message | `BadSqlGrammarException` |
| `SQLITE_ERROR` (1), other | `DataAccessException` |
| `SQLITE_BUSY` (5) / `SQLITE_LOCKED` (6) | `PessimisticLockingFailureException` |
| `SQLITE_CANTOPEN` (14) | `CannotGetDatabaseConnectionException` |
| `SQLITE_IOERR` (10) / `SQLITE_NOTADB` (26) | `DataAccessResourceFailureException` |
| Anything else | `DataAccessException` |

A constraint is treated as a key conflict when the extended code is `1555`
(primary key) or `2067` (unique), or when the message mentions `unique` or
`primary key`. A `SQLITE_ERROR` is treated as a grammar error when the message
mentions `syntax error`, `near`, `no such table`, `no such column` or `no such
function`. Do not parse messages in your own code; catch the translated type.
See [Data exceptions](../errors.md) for the full hierarchy.

## Auto-configuration and dialect registration

`SqliteAutoConfiguration` is discovered through the driver's
`resources/meta_config/resource_configure.yaml`. It registers a
`ConnectionFactory` and a `ConnectionPoolFactory` when a
`SqliteConnectionConfig` pod exists and no factory of the same type is already
defined. Declaring the configuration is how an application opts into SQLite.
The file, in-memory, pooling and transaction snippets above each declare a
`SqliteConnectionConfig` pod (directly or through a factory), and the running
example's starter and `main` boot them.

With a `ConnectionFactory` present, the data auto-configuration can register a
`PlatformTransactionManager`, so `@Transactional` has a manager to bind. See
[Transactions](../transactions.md).

The dialect is registered at runtime by `SqliteDriverDialectContributor`. The
driver also ships the same contribution that `jetleaf_data_sql` provides; the
duplicate exists so an application that depends only on the driver can install
the dialect by adding one contributor, and a second registration replaces the
factory with an equivalent one.

This is a building block for applications that manage the dialect registry
themselves:

```dart title="lib/sqlite_dialect.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

void registerSqliteDialect() {
  final registry = DialectRegistry.getSharedInstance();
  registry.registerContributor(const SqliteDriverDialectContributor());
}
```

The contributor registers the dialect under `sqlite`, records
`data_sqlite_driver` with `DataPackageNames`, and matches connection URLs that
contain `sqlite` or `:memory:` or that start with `file:`.

## Capabilities and limitations

| Capability | Result |
| --- | --- |
| SQL statements | Supported (`supportsSql()` is `true`). |
| Document operations | Not supported (`supportsDocuments()` is `false`); they throw `UnsupportedOperationException`. |
| Transactions | `begin`, `commit` and `rollback` implemented. |
| `hasTransactionSupport()` | Reports `false` (inherited, not overridden). |
| Isolation levels | Supported, mapped to `PRAGMA read_uncommitted`. |
| Savepoints | Supported. |
| Streaming result sets | Not supported; `openCursor` materializes the result. |
| Document streaming | Not supported. |
| Health check | `isValid()` runs `SELECT 1`. |
| Generated ids | Integer rowid through `getLastInsertId()`. |

Other limits to plan for:

- One writer at a time. Concurrent writes surface as busy or locked errors
  unless you raise `busyTimeout`, shorten transactions or enable WAL.
- No journal mode, synchronous mode or cache configuration through
  `SqliteConnectionConfig`.
- No named parameters, and no automatic JSON binding for collections.
- No document store, no streaming cursor and no `ALTER COLUMN` in the dialect.
- Read-only is enforced by two different mechanisms: the file open mode and
  `PRAGMA query_only`. `setReadOnly` only toggles the PRAGMA, so it is not a
  security boundary against a connection that was opened read-write.
- `busyTimeout` is applied when the handle is created. Change it by opening a
  new connection or issuing the PRAGMA yourself.

## Testing

The package's suite runs against real in-memory and temporary file-backed
databases, so it needs no server:

```sh
dart test
```

Run the shipped example:

```sh
dart run example/main.dart
```

Its output has this shape:

```text
Last inserted id: 2
Rows (2):
  {id: 1, name: Coffee, price: 9.5, in_stock: 1}
  {id: 2, name: Tea, price: 4.25, in_stock: 0}
Rows after rollback: 2
```

An application test boots the same container the app uses and resolves a pod
from it. `@JetleafTest()` marks the entry, and `jl test` generates the test
registry before the test runs:

```dart title="test/file_application_test.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/_jetleaf/main.dart';
import 'package:my_app/file_connection.dart';
import 'package:my_app/sqlite_app.dart';
import 'package:test/test.dart';

@JetleafTest()
void main() {
  test('boots the application and resolves the runner', () async {
    final app = JetleafApplication(SqliteApplication())
      ..setApplicationType(ApplicationType.NONE)
      ..setAotRegistrar(registerGeneratedArtifacts);

    final context = await app.create([], null);
    expect(context, isNotNull);

    final runner = await context!.getPod<UserRunner>('userRunner');
    expect(runner, isNotNull);

    await context.close();
  });
}
```

The import of `package:my_app/_jetleaf/main.dart` is generated by
`jl build` and supplies `registerGeneratedArtifacts`. If you run tests with
`jl test`, the test registry is generated for you; see the
[unit-test recipe](../../cookbook/testing/unit-tests.md) for the smaller
`AnnotationConfigApplicationContext` variant and for the exact commands.

For direct driver tests that do not boot a container, opening one in-memory
client per test is still the fastest way to exercise SQL behavior.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `CannotGetDatabaseConnectionException` on open | Missing directory, bad permissions, or a read-only open of a missing file | Create the directory, fix permissions, or open read-write so the file is created. |
| `CannotGetDatabaseConnectionException` from a pool checkout | Pool exhausted and the checkout timed out | Shorten transactions, close every lease, or raise `maxConnections`. |
| `PessimisticLockingFailureException` | `SQLITE_BUSY` or `SQLITE_LOCKED`: another writer holds the lock | Raise `busyTimeout`, shorten transactions, enable WAL, or serialize writes. |
| `DataAccessResourceFailureException` | I/O error or a file that is not a database | Check the path, disk and file format. |
| `BadSqlGrammarException` | Missing table or column, or invalid SQL | Check the schema and that the SQLite dialect is the one registered. |
| `DuplicateKeyException` | Primary-key or unique constraint | Treat it as a conflict; do not retry with the same key. |
| `IllegalArgumentException` mentioning a value type | A bound value is not one of the supported types | Convert it to `String` (for example JSON), `Uint8List` or a supported scalar. |
| `IllegalStateException` after a call | The client was closed | Do not reuse a client after `close`; give each scope its own. |
| `IllegalStateException` on a savepoint | No active transaction | Call `beginTransaction` first. |
| In-memory data disappears between checkouts | Reuse is disabled or each checkout opened its own `:memory:` database | Use the default reuse with `SqliteConnectionFactory`, or one shared client. |
| A pool over `:memory:` behaves like one connection | By design: a shared in-memory pool is clamped to one | Use `SqliteConnectionFactory` for in-memory work. |
| Foreign keys are not enforced | The statement ran on a connection created outside this driver, or `foreignKeys` was disabled | Create connections through the driver, or apply `PRAGMA foreign_keys = 1` yourself. |
| Writes unexpectedly fail | `readOnly` was set at open, or `setReadOnly(true)` left `query_only` on | Clear it with `setReadOnly(false)` or reopen read-write. |
| `hasTransactionSupport()` is `false` | The probe is inherited and not overridden | Do not gate on it; transactions still work. |
| A runner never executes | The class is not a pod or does not implement `Runner` | Annotate it with `@Service()` (or another stereotype) and implement `CommandLineRunner` or `ApplicationRunner`. |
| Opening fails because the native SQLite library is missing | The platform has no loadable `sqlite3` library | Install or bundle the SQLite library for the platform, as the `sqlite3` package documents. |

For the SQL side see [Dialects, clients, and pooling](../dialects.md), for
transaction behavior see [Transactions](../transactions.md), for error handling
see [Data exceptions](../errors.md), and for `ddl-auto` and migration
properties see the [Data configuration reference](../configuration.md).
