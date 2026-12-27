---
title: MySQL and MariaDB driver
description: "Connect Dart to MySQL or MariaDB: configuration, pooling, TLS, transactions, generated keys and error translation."
---

# MySQL and MariaDB driver

`jetleaf_data_mysql_driver` connects your Jetleaf application to a MySQL or
MariaDB server. It supplies a `DatabaseClient` over the `mysql1` package, the
connection and pool factories, the MySQL dialect contributor and the driver
auto-configuration. Use this page when you are wiring a MySQL or MariaDB data
source and want to know which setting, factory or transaction behavior applies.

## What the driver is

The driver is the bridge between the engine-agnostic data contracts and one
specific engine. It plugs a MySQL or MariaDB server into `jetleaf_data`:

| Piece | Type | Responsibility |
| --- | --- | --- |
| Connection settings | `MySqlConnectionConfig` | Immutable value object for server, credentials, TLS, timeout, charset and pool policy. |
| Client | `MySqlDatabaseClient` | A `DatabaseClient`: bound queries, affected rows, generated keys, transactions, savepoints, read-only mode and isolation. |
| Connection lifecycle | `MySqlConnectionFactory` | Hands out `PooledConnection` leases, one physical client per lease. |
| Pooling | `MySqlConnectionPoolFactory` | Builds a `DefaultConnectionPool` from a config or a client factory. |
| Dialect | `MySqlDriverDialectContributor` | Registers `MySqlDialect` under `mysql` and `mariadb`. |
| Auto-configuration | `MySqlAutoConfiguration` | Turns `jetleaf.data.mysql.*` properties into a configuration pod and a connection factory. |

The dependency direction is
`jetleaf_data_mysql_driver → jetleaf_data_sql → jetleaf_data → jetleaf_core`,
with `mysql1` as the only driver-specific dependency. The driver never
re-implements the dialect or the data contracts; it adapts them to MySQL.

## When to use it

Use this driver when:

- Your database is MySQL or MariaDB (including managed variants that speak the
  same protocol).
- You want Jetleaf repositories, `DatabaseTemplate` or transactions over that
  database.
- You need pooling, TLS, nested savepoints or generated-key tracking without
  writing a `DatabaseClient` yourself.

Do not use it when:

- Your engine is PostgreSQL or SQLite. Use the matching driver instead; the
  dialect must match the client's placeholder style.
- You only need an in-memory database for tests. SQLite over an in-memory
  connection is faster and needs no server.
- You need a document store. This client is SQL-only: `supportsDocuments()`
  returns `false`.

## Package pairing

The driver is one layer of a stack. You normally declare only the driver and let
the rest arrive transitively:

- `jetleaf_data_mysql_driver` — this package: client, config, factories,
  dialect contributor and auto-configuration.
- `jetleaf_data_sql` — shared SQL contracts plus `MySqlDialect` and
  `MySqlTypeMapper` in `package:jetleaf_data_sql/mysql.dart`.
- `jetleaf_data` — annotations, repositories, query derivation, transactions,
  pooling and migration contracts.
- `jetleaf_core` — the container, configuration and lifecycle.

Import the narrowest library that gives you what you need:

| Import | Gives you | Not exported |
| --- | --- | --- |
| `package:jetleaf_data_mysql_driver/mysql.dart` | The driver types only. | `jetleaf_data` contracts |
| `package:jetleaf_data_mysql_driver/jetleaf_data_mysql_driver.dart` | The driver barrel (`mysql.dart`). | `jetleaf_data` contracts |
| `package:jetleaf_data_mysql_driver/jetleaf_data.dart` | A convenience re-export of `package:jetleaf_data/jetleaf_data.dart`. | Driver types |
| `package:jetleaf_data_mysql_driver/jetleaf_data_sql.dart` | A convenience re-export of `package:jetleaf_data_sql/jetleaf_data_sql.dart`. | Driver types |

The convenience libraries are deliberately separate barrels, so importing one
does not pull another data package into scope unexpectedly.

## Installation

Add the driver to your `pubspec.yaml`:

```yaml title="pubspec.yaml"
dependencies:
  jetleaf_data_mysql_driver: ^1.0.0
```

Then resolve dependencies:

```sh title="terminal"
dart pub get
```

`jetleaf_data_sql`, `jetleaf_data`, `jetleaf_core` and `mysql1` come in
transitively. The package requires Dart `^3.9.0`.

## Connecting

The first example is a complete application: a `@Configuration` class provides
the driver pod, a `@Service` receives it by constructor injection, a
`@JetleafApplicationStarter` class anchors the app, a runner does the work, and
`main` boots the context with `JetleafApplication.run`. Later snippets keep the
same wiring and show only the piece they explain, so the entry point appears
once.

### Minimal connection

`MySqlConnectionFactory` opens one physical connection per lease. It is the
smallest real wiring for a MySQL client, and it satisfies the framework's
`ConnectionFactory` contract.

```dart title="lib/app.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mysql_driver/mysql.dart';

/// Provides the MySQL settings and a pooled connection source.
@Configuration()
class DataConfig {
  @Pod()
  MySqlConnectionConfig mysqlConnectionConfig() => const MySqlConnectionConfig(
        host: '127.0.0.1',
        database: 'app',
        username: 'app',
        password: 'secret',
      );

  @Pod()
  ConnectionPool mysqlConnectionPool(MySqlConnectionConfig config) =>
      const MySqlConnectionPoolFactory().createFor(config);
}

/// Receives the pool by constructor injection.
@Service()
class UserService {
  UserService(this._pool);

  final ConnectionPool _pool;

  Future<List<String>> activeEmails() async {
    final connection = await _pool.getConnection();
    try {
      final result = await connection.query(
        'SELECT email FROM users WHERE active = ?',
        parameters: [true],
      );
      return [
        for (final row in result.getRows()) row['email'] as String,
      ];
    } finally {
      await connection.close();
    }
  }
}

/// Root application.
@JetleafApplicationStarter()
class App {}

/// Runs once the context is ready.
@Service()
class StartupRunner implements CommandLineRunner {
  StartupRunner(this._users);

  final UserService _users;

  @override
  Future<void> run(List<String> args) async {
    for (final email in await _users.activeEmails()) {
      print(email);
    }
  }
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:mysql_app/app.dart';

@JetleafEntry()
Future<void> main(List<String> args) async {
  await JetleafApplication.run(App(), args);
}
```

A `ConnectionPool` is itself a `ConnectionFactory`, so the driver
auto-configuration backs off instead of registering its own factory. `query`
returns a `QueryResult`; `execute` returns the affected-row count. Both accept
positional `?` parameters, which the client binds and never splices into the
statement.

### Full configuration

Every driver setting can come from `jetleaf.data.mysql.*` properties. The
auto-configuration binds them into a `MySqlConnectionConfig` pod, and you can
inject that pod to build a bounded pool.

```yaml title="resources/application.yaml"
jetleaf:
  data:
    mysql:
      host: db.internal
      port: 3306
      database: app
      username: app
      password: secret
      secure: true
      timeout: 10s
      character-set: 45
      pool-max-connections: 20
      pool-min-idle: 5
      pool-connection-timeout: 5s
      pool-idle-timeout: 15m
      pool-max-lifetime: 1h
```

```dart title="lib/report_app.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mysql_driver/mysql.dart';

/// Turns the auto-bound MySQL settings into a bounded pool.
@Configuration()
class DataConfig {
  @Pod()
  @Primary()
  ConnectionPool mysqlConnectionPool(MySqlConnectionConfig config) =>
      const MySqlConnectionPoolFactory().createFor(config);
}

@Service()
class UserReportService {
  UserReportService(this._pool);

  final ConnectionPool _pool;

  Future<int> countActive() async {
    final connection = await _pool.getConnection();
    try {
      final result = await connection.query(
        'SELECT COUNT(*) AS total FROM users WHERE active = ?',
        parameters: [true],
      );
      final row = result.getFirst();
      return row == null ? 0 : (row['total'] as num).toInt();
    } finally {
      await connection.close();
    }
  }
}

```

A `ConnectionPool` is itself a `ConnectionFactory`, so the driver
auto-configuration backs off from registering its plain factory while this pool
pod exists. `@Primary()` is defensive: if another `ConnectionFactory` is present
(for example from a library that registers one directly), injection by
`ConnectionFactory` still resolves to the pool.

### Configuration from the environment

`MySqlConnectionConfig.fromEnvironment` reads `MYSQL_*` entries and falls back
to the constructor defaults for anything absent. Blank values count as absent.

```dart title="lib/environment_data_config.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_mysql_driver/mysql.dart';

// Building block: only the configuration pod is shown. The service, runner
// and entry point are the same as in the minimal connection example.
@Configuration()
class EnvironmentDataConfig {
  @Pod()
  MySqlConnectionConfig mysqlConnectionConfig() =>
      MySqlConnectionConfig.fromEnvironment(Platform.environment);
}
```

| Variable | Setting |
| --- | --- |
| `MYSQL_HOST` | host |
| `MYSQL_PORT` | port |
| `MYSQL_DATABASE` | database |
| `MYSQL_USER` | username |
| `MYSQL_PASSWORD` | password |
| `MYSQL_SECURE` | secure (`true`/`false`, also `1`/`0`, `yes`/`no`, `on`/`off`) |
| `MYSQL_TIMEOUT_SECONDS` | timeout, in whole seconds |
| `MYSQL_CHARACTER_SET` | character set id |
| `MYSQL_POOL_MAX_CONNECTIONS` | pool max connections |
| `MYSQL_POOL_MIN_IDLE` | pool min idle |
| `MYSQL_POOL_CONNECTION_TIMEOUT_SECONDS` | pool connection timeout |
| `MYSQL_POOL_IDLE_TIMEOUT_SECONDS` | pool idle timeout |
| `MYSQL_POOL_MAX_LIFETIME_SECONDS` | pool max lifetime |

A malformed number or boolean throws `IllegalArgumentException`; it never
silently falls back to the default.

## Configuration properties

When the auto-configuration runs, it binds `jetleaf.data.mysql.*` into a
`MySqlConnectionConfig` pod. Every property has a default, so none is required.

| Property | Config field | Default | Notes |
| --- | --- | --- | --- |
| `jetleaf.data.mysql.host` | `host` | `localhost` | Server host name or IP. |
| `jetleaf.data.mysql.port` | `port` | `3306` | Must be `1..65535`. |
| `jetleaf.data.mysql.database` | `database` | none (`null`) | Empty property becomes `null`. |
| `jetleaf.data.mysql.username` | `username` | none (`null`) | Empty property becomes `null`. |
| `jetleaf.data.mysql.password` | `password` | none (`null`) | Empty property becomes `null`. |
| `jetleaf.data.mysql.secure` | `secure` | `false` | Require TLS. |
| `jetleaf.data.mysql.timeout` | `timeout` | `30s` | Connect and per-operation timeout. |
| `jetleaf.data.mysql.character-set` | `characterSet` | `45` (`utf8mb4_general_ci`) | Protocol collation id. |
| `jetleaf.data.mysql.pool-max-connections` | `poolMaxConnections` | `10` | Must be positive. |
| `jetleaf.data.mysql.pool-min-idle` | `poolMinIdle` | `0` | Must not exceed max connections. |
| `jetleaf.data.mysql.pool-connection-timeout` | `poolConnectionTimeout` | `30s` | Checkout wait. |
| `jetleaf.data.mysql.pool-idle-timeout` | `poolIdleTimeout` | `10m` | Idle eviction age. |
| `jetleaf.data.mysql.pool-max-lifetime` | `poolMaxLifetime` | `30m` | Physical connection lifetime. |

Duration properties accept unit suffixes (`500ms`, `30s`, `10m`, `2h`, `1d`),
the clock form (`1:30` or `1:30:45.500`), or a bare number of seconds. A
malformed duration throws `IllegalArgumentException` at startup instead of
using the default.

The constructor only asserts on `port` and the pool counts, and assertions run
in checked mode. Pool durations are not validated by the configuration. The
pool ignores a non-positive idle timeout or max lifetime (no limit), but a
non-positive connection timeout still arms a timer, so waiting checkouts fail
almost immediately. Keep every duration positive.

## Direct client vs pooled factory

There are three ways to get connections, and they differ in reuse:

| Path | Type | Reuses connections | Enforces a ceiling | Use when |
| --- | --- | --- | --- | --- |
| Direct client | `MySqlDatabaseClient.connect` | No — one physical connection | n/a | Scripts, one-off jobs, tests, a single long task. |
| Connection factory | `MySqlConnectionFactory` | No — a fresh client per lease | No — `getMaxConnections()` is `null` | You need a `ConnectionFactory` to satisfy framework wiring without pooling. |
| Pool factory | `MySqlConnectionPoolFactory` | Yes | Yes — the pool's `maxConnections` | A long-running application with concurrent requests. |

`MySqlConnectionFactory` tracks the clients it handed out so `close()` can
release them, but it is bounded only by your discipline. Wrap it in a
`ConnectionPool` when you need reuse or a limit.

:::note
The auto-configuration registers `MySqlConnectionFactory`, which does not pool.
If you want bounded concurrency, register your own `ConnectionFactory` or pool
pod; the auto-configuration backs off when a `ConnectionFactory` already exists.
:::

### Pool usage

The full configuration example builds a pool from the embedded policy. To
override the policy without touching the connection settings, pass an explicit
`PoolConfiguration`.

```dart title="lib/tuned_data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mysql_driver/mysql.dart';

// Building block: the configuration pod only. The service and entry point
// are the same as in the first example.
@Configuration()
class TunedDataConfig {
  @Pod()
  @Primary()
  ConnectionPool mysqlConnectionPool(MySqlConnectionConfig config) =>
      const MySqlConnectionPoolFactory().createFor(
        config,
        configuration: const PoolConfiguration(
          maxConnections: 20,
          minIdle: 5,
          connectionTimeout: Duration(seconds: 5),
          validateOnCheckout: true,
          validationQuery: 'SELECT 1',
        ),
      );
}
```

Each `getConnection` returns a `PooledConnection` lease. Closing the lease
returns it to the pool; you own the pool and must close it. For pool sizing
guidance and the full `PoolConfiguration` options, see
[Dialects, clients, and pooling](../dialects.md).

## TLS behavior

Set `secure: true` (or `jetleaf.data.mysql.secure: true`) to connect over TLS.
The flag is passed to `mysql1`'s `useSSL` setting.

- With `secure: true`, the server must accept TLS. If it does not advertise
  SSL support, the connection fails; the driver does not fall back to
  plaintext.
- With the default `secure: false`, the connection is plaintext.
- The driver sets only `useSSL`. It does not supply a `SecurityContext` or an
  `onBadCertificate` callback, so `mysql1`'s defaults for certificate handling
  apply. If you need a private CA or custom verification, that is a limitation
  of this driver's surface.

:::warning
Turning off TLS sends credentials and data in plaintext. On an untrusted
network keep `secure: true` and make sure the server has a valid certificate.
:::

## Transactions and savepoints

The client keeps a stack of transaction frames. The first `beginTransaction()`
issues `START TRANSACTION`; each nested begin issues a `SAVEPOINT`. Commit
releases the savepoint or commits at the root, and rollback unwinds one level at
a time.

| Call (with two begins) | Statement | Frame stack after |
| --- | --- | --- |
| `beginTransaction()` | `START TRANSACTION` | `[root]` |
| `beginTransaction()` | `SAVEPOINT jetleaf_sp_0` | `[root, sp0]` |
| `commitTransaction()` | `RELEASE SAVEPOINT jetleaf_sp_0` | `[root]` |
| `commitTransaction()` | `COMMIT` | `[]` |

A nested rollback issues `ROLLBACK TO SAVEPOINT` and then `RELEASE SAVEPOINT`.
Savepoint names generated by the client (`jetleaf_sp_<n>`) are unique per nested
begin, so a rollback-and-retry never reuses a name that still exists on the
server.

```dart title="lib/order_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Service()
class OrderService {
  OrderService(this._pool);

  final ConnectionPool _pool;

  Future<int> placeOrder(int total) async {
    final client = await _pool.getConnection();
    try {
      await client.beginTransaction();
      try {
        await client.execute(
          'INSERT INTO orders (total) VALUES (?)',
          parameters: [total],
        );
        final orderId = await client.getLastInsertId();

        await client.beginTransaction(); // SAVEPOINT
        try {
          await client.execute(
            'INSERT INTO order_lines (order_id) VALUES (?)',
            parameters: [orderId],
          );
          await client.commitTransaction(); // RELEASE SAVEPOINT
        } catch (_) {
          await client.rollbackTransaction(); // ROLLBACK TO + RELEASE
          rethrow;
        }

        await client.commitTransaction();
        return orderId ?? 0;
      } catch (_) {
        await client.rollbackTransaction();
        rethrow;
      }
    } finally {
      await client.close();
    }
  }
}
```

You can also manage savepoints explicitly with `createSavepoint`,
`rollbackToSavepoint` and `releaseSavepoint`. They require an active transaction
and validate the name.

```dart title="lib/manual_savepoint.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

// Building block: `client` is a DatabaseClient from a factory or pool.
Future<void> withSavepoint(DatabaseClient client) async {
  await client.beginTransaction();
  try {
    await client.execute(
      'INSERT INTO audit (event) VALUES (?)',
      parameters: ['start'],
    );
    await client.createSavepoint('before_risky');
    try {
      await client.execute('DELETE FROM staging');
      await client.releaseSavepoint('before_risky');
      await client.commitTransaction();
    } catch (_) {
      await client.rollbackToSavepoint('before_risky');
      await client.releaseSavepoint('before_risky');
      await client.commitTransaction();
    }
  } catch (_) {
    await client.rollbackTransaction();
    rethrow;
  }
}
```

Savepoint names are interpolated into SQL, so only ASCII identifiers matching
`[A-Za-z_][A-Za-z0-9_]*` are accepted; anything else throws
`IllegalArgumentException`. Calling a savepoint method without a transaction
throws `IllegalStateException`.

Other transaction controls:

- `setReadOnly(bool)` issues `SET SESSION TRANSACTION READ ONLY` or `READ WRITE`.
- `setIsolationLevel(Isolation)` issues
  `SET SESSION TRANSACTION ISOLATION LEVEL <level>`.
- `supportsIsolationLevels()` and `supportsSavepoints()` both return `true`.
- `resetTransactionState()` restores `READ WRITE` and `REPEATABLE READ`.

| `Isolation` value | MySQL clause |
| --- | --- |
| `readUncommitted` | `READ UNCOMMITTED` |
| `readCommitted` | `READ COMMITTED` |
| `repeatableRead` | `REPEATABLE READ` |
| `serializable` | `SERIALIZABLE` |
| `defaultIsolation` | `REPEATABLE READ` |

`defaultIsolation` maps to `REPEATABLE READ` because the session level has to be
set to something. It does not mean "leave the server untouched".

For the framework-level transaction model, see [Transactions](../transactions.md).

## Generated keys

`getLastInsertId()` returns the generated key of the most recent statement that
produced one. The client records an insert id only when it is positive, because
MySQL reports `0` for statements that generate no key. That keeps the previous
key visible, matching `LAST_INSERT_ID()` semantics. The `placeOrder` example
above reads the key right after its insert and passes it to the child row.

```dart title="lib/insert_user.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

// Building block: `client` is a DatabaseClient from a factory or pool.
Future<int?> insertUser(DatabaseClient client, String email) async {
  await client.execute(
    'INSERT INTO users (email) VALUES (?)',
    parameters: [email],
  );
  return client.getLastInsertId();
}
```

The value is connection-scoped: it is meaningful only on the same connection,
right after the insert that produced it. With a pool, do not read it from a
different lease. It is updated by both `query` and `execute`.

## Parameter normalization

Before binding, the client converts values `mysql1` cannot take as-is:

| Dart value | Bound as |
| --- | --- |
| `DateTime` | UTC `DateTime`, preserving the instant |
| `Enum` | Its `name` |
| `Map`, `Iterable` (not `Uint8List`) | JSON text |
| `Uint8List` | Binary, unchanged |
| `null`, `bool`, `num`, `String`, `BigInt`, `Duration` | Passed through |

Nested values are encoded recursively: dates become ISO-8601 strings, enums
their names, map keys strings and iterables lists. Anything else is passed
through so the driver can report it.

## Error translation

Every driver error is translated through a `DatabaseExceptionTranslator` into
the Jetleaf Data exception hierarchy, with the original driver error preserved
as the cause.

- Statement failures go through `translate(error, sql: sql, parameters: parameters)`.
- Connection-open failures become `CannotGetDatabaseConnectionException`.
- `close()` failures are translated too.

The default translator maps duplicate/unique errors to `DuplicateKeyException`,
syntax and unknown table/column errors to `BadSqlGrammarException`, timeouts to
`QueryTimeoutException` and connection failures to
`DataAccessResourceFailureException`. You can inject a driver-specific
translator through `connect`, the `MySqlConnectionFactory` constructor or
`MySqlConnectionPoolFactory.createFor`, as the custom override example shows.

See [Data exceptions](../errors.md) for the full hierarchy and how to catch it
correctly.

## Charset and collation constraints

The driver escapes parameters assuming an ASCII-transparent character set, so
only UTF-8 collations are safe. `mysql1` enforces this at connect time with its
`CharacterSet.isUtf8` check; the driver itself does not validate the id.

- The default is `45` (`utf8mb4_general_ci`).
- `33` (`utf8mb3_general_ci`) and `255` (`utf8mb4_0900_ai_ci`) are also accepted,
  along with the other utf8mb3/utf8mb4 collations `mysql1` recognizes.
- Any other id fails to connect. The failure is wrapped as
  `CannotGetDatabaseConnectionException`, so check its cause for the charset
  message.

The id is a protocol collation id, not a collation name. If you know the name,
look up its numeric id rather than guessing.

## Capabilities and limitations

`MySqlDatabaseClient` reports:

| Capability | Result |
| --- | --- |
| `supportsSql()` | `true` |
| `supportsDocuments()` | `false` |
| `supportsIsolationLevels()` | `true` |
| `supportsSavepoints()` | `true` |

Honest caveats:

- **UTF-8 collations only.** Non-UTF-8 charsets cannot bind safely and are
  rejected at connect.
- **TLS is strict but minimal.** No plaintext fallback, and no custom
  certificate configuration.
- **Generated keys are connection-scoped.** MySQL returns `0` when a statement
  generates none, so the client keeps the previous positive key.
- **The bare factory does not pool.** `MySqlConnectionFactory` opens one
  connection per lease and reports `null` for max connections.
- **`copyWith` cannot clear fields.** A `null` argument keeps the current value,
  so `database`, `username` and `password` can only be removed by building a new
  configuration.
- **Pool durations are not validated.** A non-positive idle timeout or max
  lifetime means "no limit", but a non-positive connection timeout makes
  checkouts fail almost immediately.
- **No document API.** This client is SQL-only.
- **The client is single-connection.** Concurrency comes from the pool, not the
  client.

## Custom client and factory overrides

You can inject a translator and supply your own client factory to a pool. This
application does both while keeping the service and runner ordinary.

```dart title="lib/custom_data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mysql_driver/mysql.dart';

/// Adds MySQL-specific mapping on top of the default heuristics.
class AppDatabaseExceptionTranslator implements DatabaseExceptionTranslator {
  const AppDatabaseExceptionTranslator();

  @override
  DataAccessException translate(
    Object error, {
    String? sql,
    List<Object?>? parameters,
  }) {
    return const DefaultDatabaseExceptionTranslator().translate(
      error,
      sql: sql,
      parameters: parameters,
    );
  }
}

@Configuration()
class DataConfig {
  @Pod()
  MySqlConnectionConfig mysqlConnectionConfig() => const MySqlConnectionConfig(
        host: '127.0.0.1',
        database: 'app',
        username: 'app',
        password: 'secret',
      );

  @Pod()
  @Primary()
  ConnectionPool mysqlConnectionPool(MySqlConnectionConfig config) =>
      const MySqlConnectionPoolFactory().create(
        clientFactory: () => MySqlDatabaseClient.connect(
          config,
          translator: const AppDatabaseExceptionTranslator(),
        ),
        configuration: config.getPoolConfiguration(),
      );
}

@Service()
class UserService {
  UserService(this._pool);

  final ConnectionPool _pool;

  Future<int> deactivate(int id) async {
    final connection = await _pool.getConnection();
    try {
      return await connection.execute(
        'UPDATE users SET active = ? WHERE id = ?',
        parameters: [false, id],
      );
    } finally {
      await connection.close();
    }
  }
}
```

If you register your own `ConnectionFactory` or pool pod, the driver
auto-configuration backs off from the plain factory. The
`MySqlDatabaseClient` constructor that accepts a raw connection is marked
`@visibleForTesting`; it exists so tests can supply a fake, not as a production
extension point.

## Testing

The driver's unit tests need no MySQL server. They cover configuration parsing
and equality, dialect contribution, row and parameter mapping over a fake
connection, transaction and savepoint bookkeeping, error translation and
lifecycle.

```sh title="terminal"
dart test
```

To test your own services without a server, inject a fake `ConnectionFactory`
or pool, or depend on the client's testing seam: the `MySqlDatabaseClient`
constructor is `@visibleForTesting` and takes a `MySqlRawConnection`. That
interface and `MySqlRawResult` live in
`package:jetleaf_data_mysql_driver/src/mysql_raw_connection.dart` and are marked
`@internal`, so use them from tests only, not from application code. For
end-to-end tests against real SQL, an in-memory SQLite setup is usually faster;
see [Dialects, clients, and pooling](../dialects.md).

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `CannotGetDatabaseConnectionException` on connect | Wrong host/port, bad credentials, server down, or a non-UTF-8 charset | Read the cause; verify server reachability and `characterSet`. |
| TLS handshake failure with `secure: true` | Server does not support TLS | Enable TLS on the server, or set `secure: false` only on a trusted network. |
| `DuplicateKeyException` | A primary-key or unique constraint was violated | Use a fresh key, or handle the conflict as `409`. |
| `BadSqlGrammarException` | SQL does not match the schema, or the dialect does not match the client | Check the statement, the table, and that `mysql` is the registered dialect. |
| `IllegalStateException: ... already been closed` | Reusing a client after `close()` | Create a new client; do not reuse a closed one. |
| `IllegalStateException: Cannot create a savepoint without an active transaction` | Savepoint call before a begin | Call `beginTransaction()` first. |
| `IllegalArgumentException: Invalid savepoint name` | Name is not an ASCII identifier | Use `[A-Za-z_][A-Za-z0-9_]*`. |
| Checkout timeouts from the pool | Too many concurrent leases or long transactions | Shorten transactions first, then raise `poolMaxConnections`. |
| Connections pile up | Leases never closed | Close every `PooledConnection` in a `finally`. |
| Cannot remove `database`/`username`/`password` with `copyWith` | `null` means "keep" | Build a new `MySqlConnectionConfig`. |

## Related pages

- [Dialects, clients, and pooling](../dialects.md) for the client contracts and
  pool behavior.
- [Transactions](../transactions.md) for `@Transactional`, propagation and
  savepoints at the framework level.
- [Data exceptions](../errors.md) for the exception hierarchy.
- [Data configuration reference](../configuration.md) for the other property
  families.
- [Queries](../queries.md) and [Repositories](../repositories.md) for what runs
  on top of the client.
- [Data overview](../overview.md) for how the pieces fit together.
