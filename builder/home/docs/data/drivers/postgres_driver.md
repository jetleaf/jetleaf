---
title: PostgreSQL driver
description: Connect Jetleaf Data to PostgreSQL with jetleaf_data_postgres_driver - configuration, clients, pooling, transactions and TLS.
---

# PostgreSQL driver

`jetleaf_data_postgres_driver` is the connection layer between Jetleaf Data and a PostgreSQL server. It implements `DatabaseClient`, a `ConnectionFactory` and a `ConnectionPoolFactory` over the `postgres` Dart package, and contributes the PostgreSQL dialect from `jetleaf_data_sql`.

Use this page when you deploy on PostgreSQL and need to open connections, pool them, or run transactions from Dart. It covers the driver itself; for the surrounding model read [Data overview](../overview.md) and [Dialects, clients, and pooling](../dialects.md).

## What the driver is

The driver supplies the pieces that actually talk to a database:

| Type | Role |
| --- | --- |
| `PostgresConnectionConfig` | Immutable endpoint, TLS, timeout and pool settings. |
| `PostgresSslMode` | TLS policy: `disable`, `require` or `verifyFull`. |
| `PostgresDatabaseClient` | A `DatabaseClient` over one PostgreSQL session, with transactions and savepoints. |
| `PostgresConnectionFactory` | A `ConnectionFactory` that opens one connection per lease. |
| `PostgresConnectionPoolFactory` | A `ConnectionPoolFactory` that builds bounded, reusing pools. |
| `PostgresDriverDialectContributor` | Registers the PostgreSQL dialect and this package's name. |
| `PostgresAutoConfiguration` | Wires the configuration and factories from `jetleaf.data.postgres.*` properties. |

It does not define entities, repositories, query derivation or the transaction manager. Those live in `jetleaf_data`, and the dialect lives in `jetleaf_data_sql`. In an application you expose the driver's types as pods from a `@Configuration` class and let the container inject them into your services.

## When to use it, and when not

Use `jetleaf_data_postgres_driver` when:

- your application stores relational data in PostgreSQL;
- you want a ready `DatabaseClient` and connection pool built on the `postgres` package;
- you use `@Transactional` or programmatic transactions and need savepoints and isolation levels.

Choose a different package when:

| Situation | Package |
| --- | --- |
| MongoDB or another document store | `jetleaf_data_mongo` and its driver |
| MySQL or MariaDB | `jetleaf_data_mysql_driver` |
| SQLite, including fast in-memory tests | `jetleaf_data_sqlite_driver` |
| You only need the PostgreSQL dialect or DDL rendering | `jetleaf_data_sql` |
| You reach Supabase over PostgREST instead of a socket | `jetleaf_data_supabase` |

For a map of every backend, see [Drivers](./index.md).

## Package pairing

A PostgreSQL application normally depends on three layers:

| Package | Why it is there |
| --- | --- |
| `jetleaf_data_postgres_driver` | Opens connections and executes SQL. |
| `jetleaf_data_sql` | Provides `PostgreSqlDialect` and `PostgresTypeMapper`. |
| `jetleaf_data` | Contracts, repositories, transactions and migrations. |

The driver already depends on `jetleaf_data_sql`, `jetleaf_data`, `jetleaf_core`, `meta` and `postgres` (`^3.8.0`). Add the driver and let it bring the rest, or pin the SQL package yourself when you use its dialect types directly.

## Installation

```yaml title="pubspec.yaml"
dependencies:
  jetleaf_data_postgres_driver: ^1.0.0
```

```sh
dart pub get
```

Import the focused driver library when you only need the driver:

```dart title="lib/main.dart"
import 'package:jetleaf_data_postgres_driver/postgres.dart';
```

The umbrella barrel re-exports the focused driver library:

```dart title="lib/main.dart"
import 'package:jetleaf_data_postgres_driver/jetleaf_data_postgres_driver.dart';
```

For the dialect types, import the SQL package directly:

```dart title="lib/main.dart"
import 'package:jetleaf_data_sql/postgres.dart' show PostgreSqlDialect;
```

The umbrella barrel's documentation describes a dialect re-export, but in this version `jetleaf_data_postgres_driver.dart` exports only `postgres.dart`. Import `package:jetleaf_data_sql/postgres.dart` to use `PostgreSqlDialect` or `PostgresTypeMapper`.

After `dart pub get`, the package resolves and the imports above compile.

## Configuration properties

`PostgresAutoConfiguration` reads these optional keys from the environment. Every one has a default, so an empty configuration still targets `localhost`.

| Property | Default | Meaning |
| --- | --- | --- |
| `jetleaf.data.postgres.host` | `localhost` | Server host or IP; a socket path works if the driver accepts it. |
| `jetleaf.data.postgres.port` | `5432` | TCP port. |
| `jetleaf.data.postgres.database` | `postgres` | Database to connect to. |
| `jetleaf.data.postgres.username` | `postgres` | Authenticating role. |
| `jetleaf.data.postgres.password` | none | Password; omit it for trust or peer authentication. |
| `jetleaf.data.postgres.ssl-mode` | `disable` | `disable`, `require` or `verifyFull` (case-insensitive). |
| `jetleaf.data.postgres.application-name` | `jetleaf` | Name shown in `pg_stat_activity`. |
| `jetleaf.data.postgres.connect-timeout` | `15s` | Budget for socket connect, TLS and startup. |
| `jetleaf.data.postgres.max-connections` | `10` | Pool ceiling on physical connections. |
| `jetleaf.data.postgres.min-idle` | `0` | Idle connections the pool tries to keep warm. |
| `jetleaf.data.postgres.connection-timeout` | `30s` | Maximum wait for a pool lease. |
| `jetleaf.data.postgres.idle-timeout` | `10m` | Idle age before a pooled connection is evicted. |
| `jetleaf.data.postgres.max-lifetime` | `30m` | Maximum lifetime of a pooled physical connection. |
| `jetleaf.data.postgres.standalone-client` | `false` | Creates a standalone `PostgresDatabaseClient` pod when `true`. |

Durations accept `500ms`, `30s`, `10m`, `2h`, `1d`, the clock form `1:30` or `1:30:45.500`, or a bare number of seconds.

Two parsing rules differ on purpose:

- A malformed **duration** throws `IllegalArgumentException` at startup. It never falls back to the default.
- A malformed **integer** is ignored and the default is used.

The full data configuration reference, including the unrelated `ddl-auto` and migration keys, is in [Data configuration](../configuration.md).

## Creating a configuration in Dart

`PostgresConnectionConfig` is a value object. Two instances with the same settings are equal, and `copyWith` returns a modified copy.

This is a building block, not a full application: the next sections wrap it in a `@Configuration` pod.

```dart title="lib/database_config.dart"
import 'package:jetleaf_data_postgres_driver/postgres.dart';

const config = PostgresConnectionConfig(
  host: 'db.internal',
  port: 5432,
  database: 'orders',
  username: 'orders_app',
  password: 'secret',
  sslMode: PostgresSslMode.verifyFull,
  applicationName: 'orders-api',
  connectTimeout: Duration(seconds: 5),
  maxConnections: 20,
  minIdle: 2,
  connectionTimeout: Duration(seconds: 10),
  idleTimeout: Duration(minutes: 5),
  maxLifetime: Duration(minutes: 30),
);
```

In checked mode the constructor asserts that `host`, `database` and `username` are not empty, that `port` is in `1..65535`, that `maxConnections` is positive, and that `minIdle` is in `0..maxConnections`. Production builds compiled without assertions do not enforce these.

`copyWith` cannot clear a field: a `null` argument keeps the current value. To remove a password or application name, build a new configuration.

```dart title="lib/database_config.dart"
final readOnlyReplica = config.copyWith(
  host: 'replica.internal',
  maxConnections: 5,
);
```

In an application, either let `PostgresAutoConfiguration` read the properties above, or provide the value yourself from a `@Configuration` pod, as the examples below do.

## Direct client or pooled factory

The driver offers three ways to obtain a working connection. They differ in who owns the connection and whether it is reused.

| Approach | Reuses connections | Best for |
| --- | --- | --- |
| `PostgresDatabaseClient` | No, one session | A script, a single long-lived worker, or a test. |
| `PostgresConnectionFactory` | No, one per lease | Code that expects the `ConnectionFactory` contract. |
| `PostgresConnectionPoolFactory` | Yes, bounded pool | A server or any concurrent application. |

`PostgresConnectionFactory.getConnection()` opens a client eagerly, so a connection failure appears at checkout rather than on the first statement. Its lease is a `PooledConnection`, but no pool sits underneath: closing the lease closes the physical connection. `getMaxConnections()` reports the configured ceiling, yet the factory does not queue callers.

`PostgresConnectionPoolFactory.create(clientFactory: ...)` returns a `DefaultConnectionPool`. When you do not pass a `PoolConfiguration`, it derives one from the held `PostgresConnectionConfig` through `toPoolConfiguration()`. An explicit configuration wins.

For pool sizing, timeouts and the full `PoolConfiguration` contract, see [Dialects, clients, and pooling](../dialects.md#connection-pooling).

## Minimal connection

This is the one example on the page that shows the full application shape: a configuration pod provides the client, a service receives it by injection, a runner uses the service, and `main` boots the container. Later sections keep that shape and show only the part that changes.

```dart title="lib/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'orders_application.dart';

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(OrdersApplication, args);
  await context?.close();
}
```

```dart title="lib/orders_application.dart"
import 'package:jetleaf/jetleaf.dart';

import 'order_service.dart';

@JetleafApplicationStarter()
class OrdersApplication implements CommandLineRunner {
  final OrderService _orders;

  OrdersApplication(this._orders);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final total = await _orders.countActiveOrders();
    print('active orders: $total');
  }
}
```

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_postgres_driver/postgres.dart';

@Configuration()
class DataConfig {
  @Pod()
  DatabaseClient databaseClient() => PostgresDatabaseClient(
    const PostgresConnectionConfig(
      host: 'localhost',
      database: 'app',
      username: 'app',
      password: 'secret',
    ),
  );
}
```

```dart title="lib/order_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Service()
class OrderService {
  final DatabaseClient _client;

  OrderService(this._client);

  Future<int> countActiveOrders() async {
    final result = await _client.query(
      r'SELECT count(*) AS total FROM orders WHERE active = $1',
      parameters: [true],
    );
    return result.getFirst()!['total'] as int;
  }
}
```

Keep the files under `lib/` so the starter's component scan discovers them. Running this app boots the container, injects the client into `OrderService`, runs the command-line runner and then closes the context.

The client opens nothing until `countActiveOrders` runs its first statement. That lazy behavior is described next.

## Pool usage

Replace the single client with a pool when several requests or transactions run at once. The pod returns a `ConnectionFactory` and the service leases from it; the rest of the application keeps the shape shown in the minimal example.

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_postgres_driver/postgres.dart';

@Configuration()
class DataConfig {
  @Pod()
  PostgresConnectionConfig postgresConfig() => const PostgresConnectionConfig(
    host: 'localhost',
    database: 'app',
    username: 'app',
    password: 'secret',
    maxConnections: 16,
    minIdle: 2,
  );

  @Pod()
  ConnectionFactory connectionFactory(PostgresConnectionConfig config) {
    final factory = PostgresConnectionPoolFactory(config);
    return factory.create(
      clientFactory: () async => PostgresDatabaseClient(config),
    );
  }
}
```

```dart title="lib/inventory_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Service()
class InventoryService {
  final ConnectionFactory _connections;

  InventoryService(this._connections);

  Future<int> countProducts() async {
    final lease = await _connections.getConnection();
    try {
      final result = await lease.query(
        'SELECT count(*) AS total FROM products',
      );
      return result.getFirst()!['total'] as int;
    } finally {
      await lease.close();
    }
  }
}
```

Every lease must be closed. The pool rolls back an uncommitted transaction, resets session state and returns the connection to the pool. If checkouts time out with `CannotGetDatabaseConnectionException`, shorten transactions before raising `maxConnections`.

The pod's declared type is `ConnectionFactory`, which is all that the transaction manager and repository infrastructure need. If you need pool statistics in a service, cast the injected object to `ConnectionPool` and call `getActiveCount()`, `getIdleCount()` or `getLiveCount()`.

This is a building block for an explicit pool configuration:

```dart title="lib/pool.dart"
import 'package:jetleaf_data/jetleaf_data.dart'
    show ConnectionPool, PoolConfiguration;
import 'package:jetleaf_data_postgres_driver/postgres.dart';

ConnectionPool buildPool(PostgresConnectionConfig config) {
  final factory = PostgresConnectionPoolFactory(config);
  return factory.create(
    clientFactory: () async => PostgresDatabaseClient(config),
    configuration: const PoolConfiguration(
      maxConnections: 16,
      minIdle: 2,
      connectionTimeout: Duration(seconds: 10),
    ),
  );
}
```

## Connection lifecycle

The direct client is lazy:

1. Constructing `PostgresDatabaseClient` stores the configuration and opener; it does not connect.
2. The first `query`, `execute`, `beginTransaction` or `ensureConnected` opens the session through the configured `PostgresSessionOpener`.
3. Concurrent first operations share one in-flight open future, so only one physical connection is created.
4. If `close()` wins the race, the freshly opened session is closed and the caller gets `IllegalStateException`.
5. `close()` is idempotent. It rolls back an open transaction, then closes the session.
6. After `close()`, a query, execute, connection attempt or transaction command throws `IllegalStateException`. `getLastInsertId()` still returns the last recorded value, and `close()` itself is a no-op.

The connection factory is eager by contrast: it calls `ensureConnected()` before handing you the lease. The pool manages both ends: it opens connections up to its ceiling and returns them when leases close.

## Transactions and savepoints

`PostgresDatabaseClient` keeps a frame stack. The outermost `beginTransaction` issues `BEGIN`; each nested one issues a savepoint.

| Operation | Depth 1 (root) | Depth greater than 1 (nested) |
| --- | --- | --- |
| `beginTransaction` | `BEGIN` | `SAVEPOINT jetleaf_sp_<depth>` |
| `commitTransaction` | `COMMIT` | `RELEASE SAVEPOINT jetleaf_sp_<depth>` |
| `rollbackTransaction` | `ROLLBACK` | `ROLLBACK TO SAVEPOINT` then `RELEASE SAVEPOINT` |

`commitTransaction` and `rollbackTransaction` outside a transaction are no-ops.

Assume the `DatabaseClient` pod from the minimal example. A runner or controller calls the service methods below.

```dart title="lib/transfer_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Service()
class TransferService {
  final DatabaseClient _client;

  TransferService(this._client);

  Future<void> transfer(int from, int to, int amount) async {
    await _client.beginTransaction();
    try {
      await _client.execute(
        r'UPDATE accounts SET balance = balance - $1 WHERE id = $2',
        parameters: [amount, from],
      );

      await _client.beginTransaction(); // SAVEPOINT
      try {
        await _client.execute(
          r'UPDATE accounts SET balance = balance + $1 WHERE id = $2',
          parameters: [amount, to],
        );
        await _client.commitTransaction(); // RELEASE SAVEPOINT
      } catch (_) {
        await _client.rollbackTransaction();
        rethrow;
      }

      await _client.commitTransaction();
    } catch (_) {
      await _client.rollbackTransaction();
      rethrow;
    }
  }

  Future<void> transferWithNamedSavepoint(
    int from,
    int to,
    int amount,
  ) async {
    await _client.beginTransaction();
    try {
      await _client.execute(
        r'UPDATE accounts SET balance = balance - $1 WHERE id = $2',
        parameters: [amount, from],
      );

      await _client.createSavepoint('before_credit');
      try {
        await _client.execute(
          r'UPDATE accounts SET balance = balance + $1 WHERE id = $2',
          parameters: [amount, to],
        );
        await _client.releaseSavepoint('before_credit');
      } catch (_) {
        await _client.rollbackToSavepoint('before_credit');
      }

      await _client.commitTransaction();
    } catch (_) {
      await _client.rollbackTransaction();
      rethrow;
    }
  }
}
```

Explicit `createSavepoint`, `rollbackToSavepoint` and `releaseSavepoint` do not change `getTransactionDepth()`; only `beginTransaction` and its matching commit or rollback do. Names must match `[A-Za-z_][A-Za-z0-9_]*`, otherwise the client throws `IllegalArgumentException` before sending anything.

`resetTransactionState()` clears the depth, read-only flag and isolation level, and rolls back if a transaction was open. `close()` rolls back an open transaction before closing.

## Isolation and read-only mode

`setIsolationLevel` and `setReadOnly` apply to the next `BEGIN` when no transaction is active. Inside a transaction they issue `SET TRANSACTION` instead.

This is a building block: add this method to `TransferService` from the previous section. It reuses the injected `_client`, and `Isolation` comes from `package:jetleaf_data/jetleaf_data.dart`.

```dart title="lib/transfer_service.dart"
Future<int> countOrders() async {
  await _client.setIsolationLevel(Isolation.serializable);
  await _client.setReadOnly(true);

  await _client.beginTransaction();
  try {
    final result = await _client.query(
      'SELECT count(*) AS total FROM orders',
    );
    await _client.commitTransaction();
    return result.getFirst()!['total'] as int;
  } catch (_) {
    await _client.rollbackTransaction();
    rethrow;
  }
}
```

The root `BEGIN` becomes `BEGIN ISOLATION LEVEL SERIALIZABLE READ ONLY`. `Isolation.defaultIsolation` writes no clause and leaves the server default in place.

:::caution
PostgreSQL only accepts `SET TRANSACTION` before the first statement of a transaction. Set isolation and read-only mode immediately after `beginTransaction`, not after a query.
:::

For the transaction model, propagation and the manager hierarchy, see [Transactions](../transactions.md).

## TLS and SSL modes

`PostgresSslMode` mirrors the three policies of the `postgres` package:

| Mode | Encrypts | Verifies certificate | Use when |
| --- | --- | --- | --- |
| `disable` | No | No | Local socket or a fully trusted network. |
| `require` | Yes | No | You need encryption but have no certificate chain. |
| `verifyFull` | Yes | Yes, certificate and host name | Production. |

This is a building block: TLS is a configuration setting, so the service, starter and `main` from the minimal application stay unchanged.

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_postgres_driver/postgres.dart';

@Configuration()
class DataConfig {
  @Pod()
  DatabaseClient databaseClient() => PostgresDatabaseClient(
    const PostgresConnectionConfig(
      host: 'db.internal',
      database: 'orders',
      username: 'orders_app',
      sslMode: PostgresSslMode.verifyFull,
    ),
  );
}
```

:::warning
The default is `disable`, so the socket is plaintext and a password may travel unencrypted. Use `verifyFull` in production. `require` encrypts but accepts any certificate, so it does not stop a man-in-the-middle.
:::

When reading from properties, `ssl-mode` is matched case-insensitively against the enum names, so `verifyFull` and `verifyfull` both work.

## Error translation

Raw errors from the session never leave the client unchanged. `PostgresDatabaseClient` passes them through a `DatabaseExceptionTranslator`, which maps driver failures onto the Jetleaf data exception model. The default is `DefaultDatabaseExceptionTranslator`.

This is a building block: pass your own translator where the client is created.

```dart title="lib/main.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_postgres_driver/postgres.dart';

final client = PostgresDatabaseClient(
  const PostgresConnectionConfig(),
  translator: const DefaultDatabaseExceptionTranslator(),
);
```

State errors raised by the client itself, such as using a closed client, stay `IllegalStateException` and are not translated. The hierarchy and catch patterns are in [Data exceptions](../errors.md).

## Capabilities and limitations

The client reports its capabilities through the `DatabaseClient` contract:

| Capability | Result |
| --- | --- |
| `supportsSql()` | `true` |
| `supportsDocuments()` | `false` |
| `supportsIsolationLevels()` | `true` |
| `supportsSavepoints()` | `true` |

Inherited document operations throw because this is a SQL-only driver.

Other limits to plan around:

- **Generated keys are shape-dependent.** `getLastInsertId` is set only when a statement returns exactly one row with exactly one integer column, as in `INSERT ... RETURNING id`. PostgreSQL has no connection-scoped last insert id.
- **Enums are sent as names.** Parameters pass through unchanged except Dart enums, which become their `name`. The driver has no codec for an arbitrary enum, so cast in SQL when the column is a PostgreSQL enum type, for example `$1::my_enum`.
- **Parameters must be driver types.** Values must be `null`, `bool`, numbers, `String`, `DateTime`, `Uint8List` or a driver `TypedValue`.
- **The bare factory does not pool.** Each lease owns a fresh connection, and closing the factory does not close leases already handed out.
- **Assertions run only in checked mode.** Port and pool-range checks are `assert`s, not runtime exceptions.
- **`copyWith` cannot clear fields.** Build a new configuration to drop a password or application name.
- **Integer properties fail soft.** An unparsable integer uses its default; an unparsable duration throws.
- **The standalone client is opt-in.** It exists only when `jetleaf.data.postgres.standalone-client` is `true` and no `DatabaseClient` pod already exists.

## Custom client override

`PostgresAutoConfiguration` registers each pod only when the type is missing, so your own pod replaces the default. This is the supported override path. Any `@Service` that injects `DatabaseClient` receives this instance; the starter and `main` are unchanged.

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_postgres_driver/postgres.dart';

@Configuration()
class DataConfig {
  @Pod()
  PostgresConnectionConfig postgresConfig(Environment environment) =>
      PostgresConnectionConfig(
        host: environment.getProperty('DB_HOST') ?? 'localhost',
        database: environment.getProperty('DB_NAME') ?? 'app',
        username: environment.getProperty('DB_USER') ?? 'app',
        password: environment.getProperty('DB_PASSWORD'),
        sslMode: PostgresSslMode.verifyFull,
      );

  @Pod()
  DatabaseClient databaseClient(PostgresConnectionConfig config) =>
      PostgresDatabaseClient(
        config,
        translator: const DefaultDatabaseExceptionTranslator(),
      );
}
```

There is a lower-level seam for tests: `PostgresDatabaseClient` accepts an `opener` and a `translator`. `PostgresSession`, `PostgresSessionOpener` and `openPostgresSession` are marked `@internal` and are not exported from `postgres.dart`, so this hook is not public API. Prefer the pod override, or use the fake-session pattern shown in the package tests.

## Testing

The package's unit tests need no database server. They cover configuration defaults, dialect contribution, auto-configuration parsing, and the client's row, parameter, generated-key and transaction behavior over a fake `PostgresSession`.

```sh
dart test
```

To test your own application, inject a fake `DatabaseClient` pod or point the configuration at a disposable PostgreSQL instance. The workspace's `sample_projects/data_app_postgres` boots a real Jetleaf application with a recording client, so the wiring is exercised without a server. The driver's runnable example connects only when `POSTGRES_*` variables are set:

```sh
POSTGRES_HOST=localhost \
POSTGRES_DATABASE=app \
POSTGRES_USERNAME=app \
POSTGRES_PASSWORD=secret \
POSTGRES_SSL_MODE=verifyFull \
dart run example/main.dart
```

With no variables it prints the available settings and exits without connecting.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Connection refused | Server not running, or wrong host/port | Check the server and the endpoint; the factory reports this at checkout. |
| Password authentication failed | Wrong credentials | Fix username, password or `pg_hba.conf`. |
| Repositories behave like SQLite | No `DatabaseDialect` pod registered | Register `PostgreSqlDialect`; see [Dialects](../dialects.md). |
| `CannotGetDatabaseConnectionException` | Pool exhausted or long transactions | Shorten transactions, then raise `maxConnections`. |
| `getLastInsertId()` is null | Result is not one row with one integer column | Use `INSERT ... RETURNING id`. |
| Bind error on an enum parameter | Driver has no enum codec | Pass the name and cast with `$1::my_enum`. |
| `SET TRANSACTION` fails | Called after the transaction's first statement | Set isolation or read-only right after `beginTransaction`. |
| `Invalid savepoint name` | Name is not an SQL identifier | Use `[A-Za-z_][A-Za-z0-9_]*`. |
| Startup fails with `IllegalArgumentException` | Malformed duration property | Fix the duration; it never falls back to a default. |
| An integer property is ignored | Unparsable integer | Use a plain integer; the default applies otherwise. |
| Connections leak | A lease was never closed | Close every `PooledConnection` in a `finally` block. |

For the surrounding concepts, read [Queries](../queries.md), [Transactions](../transactions.md), [Migrations and schema management](../migrations.md) and [Dialects, clients, and pooling](../dialects.md).
