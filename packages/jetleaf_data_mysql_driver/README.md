# jetleaf_data_mysql_driver

MySQL and MariaDB driver for Jetleaf Data: a `DatabaseClient` over `mysql1`, connection configuration, pooling factories, the MySQL dialect contributor and driver auto-configuration.

[![pub package](https://img.shields.io/badge/version-1.0.0-blue)](https://pub.dev/packages/jetleaf_data_mysql_driver)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](#license)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)

---

## Overview

`jetleaf_data_mysql_driver` plugs a MySQL or MariaDB server into the engine-agnostic contracts of `jetleaf_data`:

- **Connection configuration** — `MySqlConnectionConfig` holds server address, credentials, TLS, timeout, character set and pool sizing as one immutable value object.
- **Database client** — `MySqlDatabaseClient` implements `DatabaseClient`: bound-parameter queries, affected-row counts, generated keys, transactions, nested savepoints, read-only mode and isolation levels. The raw `mysql1` API sits behind a small internal interface so the client is testable without a server.
- **Connection lifecycle** — `MySqlConnectionFactory` hands out `PooledConnection` leases and `MySqlConnectionPoolFactory` builds bounded pools.
- **Dialect** — `MySqlDriverDialectContributor` registers `MySqlDialect` from `jetleaf_data_sql/mysql.dart`.
- **Auto-configuration** — `MySqlAutoConfiguration` turns `jetleaf.data.mysql.*` properties into a configuration pod and a connection factory.

The dependency direction is `jetleaf_data_mysql_driver → jetleaf_data_sql → jetleaf_data → jetleaf_core`, with `mysql1` as the only driver-specific dependency.

## Features

- Positional `?` parameters, never spliced into the statement by the client.
- `query` returns a `QueryResult`; `execute` returns the affected-row count.
- `getLastInsertId` tracks the most recent positive generated key.
- `beginTransaction`/`commitTransaction`/`rollbackTransaction`, with nested begins turned into savepoints.
- `setIsolationLevel`, `setReadOnly`, `createSavepoint`, `rollbackToSavepoint` and `releaseSavepoint`.
- `MySqlConnectionConfig.fromEnvironment` reads `MYSQL_*` variables, and `getPoolConfiguration` exposes the pool half.
- `MySqlConnectionPoolFactory.createFor(config)` builds a pool from one configuration.
- Auto-registered pods `jetleaf.data.mysqlConnectionConfig` and `jetleaf.data.mysqlConnectionFactory`.

## Installation

```yaml
dependencies:
  jetleaf_data_mysql_driver: ^1.0.0
```

```sh
dart pub get
```

`jetleaf_data_sql`, `jetleaf_data` and `jetleaf_core` come in transitively.

## Quick start

```dart
import 'package:jetleaf_data_mysql_driver/mysql.dart';

Future<void> main() async {
  const config = MySqlConnectionConfig(
    host: '127.0.0.1',
    database: 'app',
    username: 'app',
    password: 'secret',
  );

  final client = await MySqlDatabaseClient.connect(config);
  try {
    final result = await client.query(
      'SELECT id, email FROM users WHERE active = ?',
      parameters: [true],
    );
    for (final row in result.getRows()) {
      print(row['email']);
    }
  } finally {
    await client.close();
  }
}
```

## Core concepts

### Connection configuration

`MySqlConnectionConfig` is immutable and value-equal. Defaults: host `localhost`, port `3306`, `secure` `false`, timeout 30 seconds, character set `utf8mb4_general_ci`, pool max connections `10`, pool min idle `0`, pool connection timeout 30 seconds, pool idle timeout 10 minutes and pool max lifetime 30 minutes. `database`, `username` and `password` default to `null`.

The constructor asserts (in checked mode) that the port is in `1..65535`, that pool counts are non-negative and that `poolMinIdle` does not exceed `poolMaxConnections`.

### Client

`MySqlDatabaseClient.connect(config)` opens the connection and returns a client that owns it. Parameters are normalized before binding: `DateTime` becomes UTC, an enum becomes its name, and maps or other iterables are JSON-encoded. `close()` rolls back an unfinished transaction before closing the connection.

### Transactions and savepoints

The client keeps a stack of transaction frames. The first `beginTransaction` issues `START TRANSACTION`; each nested begin issues `SAVEPOINT`. Commit releases the savepoint or commits at the root, and rollback unwinds one level at a time.

### Connection factory and pooling

`MySqlConnectionFactory` opens a fresh client per lease and returns it in a `PooledConnection`; closing the lease closes the physical client. It tracks outstanding clients so `close()` can release them, and `getMaxConnections()` reports `null` because it does not enforce a ceiling. Use `MySqlConnectionPoolFactory` for reuse and bounded concurrency.

### Auto-configuration and properties

`MySqlAutoConfiguration` reads the `jetleaf.data.mysql.*` properties. Every one has a default, so none is required.

| Property | Default |
| --- | --- |
| `jetleaf.data.mysql.host` | `localhost` |
| `jetleaf.data.mysql.port` | `3306` |
| `jetleaf.data.mysql.database` | none |
| `jetleaf.data.mysql.username` | none |
| `jetleaf.data.mysql.password` | none |
| `jetleaf.data.mysql.secure` | `false` |
| `jetleaf.data.mysql.timeout` | `30s` |
| `jetleaf.data.mysql.character-set` | `45` (`utf8mb4_general_ci`) |
| `jetleaf.data.mysql.pool-max-connections` | `10` |
| `jetleaf.data.mysql.pool-min-idle` | `0` |
| `jetleaf.data.mysql.pool-connection-timeout` | `30s` |
| `jetleaf.data.mysql.pool-idle-timeout` | `10m` |
| `jetleaf.data.mysql.pool-max-lifetime` | `30m` |

Durations accept `500ms`, `30s`, `10m`, `2h`, `1d`, the clock form `1:30` or `1:30:45.500`, or a bare number of seconds. A malformed duration fails startup with `IllegalArgumentException` instead of silently using the default.

## Examples

### Pooled connection

```dart
import 'package:jetleaf_data_mysql_driver/mysql.dart';

Future<void> pooled() async {
  const config = MySqlConnectionConfig(
    host: '127.0.0.1',
    database: 'app',
    poolMaxConnections: 20,
  );

  final pool = const MySqlConnectionPoolFactory().createFor(config);
  final connection = await pool.getConnection();
  try {
    await connection.execute(
      'UPDATE users SET active = ? WHERE id = ?',
      parameters: [true, 1],
    );
  } finally {
    await connection.close();
  }
  await pool.close();
}
```

### Transactions and nested savepoints

```dart
Future<void> placeOrder(MySqlDatabaseClient client) async {
  await client.beginTransaction();
  try {
    await client.execute('INSERT INTO orders (total) VALUES (?)', parameters: [42]);
    final orderId = await client.getLastInsertId();

    await client.beginTransaction(); // SAVEPOINT
    try {
      await client.execute(
        'INSERT INTO order_lines (order_id) VALUES (?)',
        parameters: [orderId],
      );
      await client.commitTransaction(); // RELEASE SAVEPOINT
    } catch (_) {
      await client.rollbackTransaction(); // ROLLBACK TO / RELEASE SAVEPOINT
      rethrow;
    }

    await client.commitTransaction();
  } catch (_) {
    await client.rollbackTransaction();
    rethrow;
  }
}
```

### Configuration from the environment

```dart
import 'dart:io';
import 'package:jetleaf_data_mysql_driver/mysql.dart';

final config = MySqlConnectionConfig.fromEnvironment(Platform.environment);
print('${config.getHost()}:${config.getPort()}');
```

`MYSQL_HOST`, `MYSQL_PORT`, `MYSQL_DATABASE`, `MYSQL_USER`, `MYSQL_PASSWORD`, `MYSQL_SECURE`, `MYSQL_TIMEOUT_SECONDS`, `MYSQL_CHARACTER_SET` and the `MYSQL_POOL_*` variables are read. A malformed number or boolean throws `IllegalArgumentException`.

## Caveats and limitations

- **UTF-8 collations only.** The driver escapes parameters assuming an ASCII-transparent character set, so it accepts only UTF-8 collations; the default is `utf8mb4_general_ci`.
- **TLS is strict.** With `secure: true` the server must accept TLS; the driver never falls back to plaintext.
- **Generated keys are connection-scoped.** `getLastInsertId` reflects the last positive key on this connection, and MySQL reports `0` for statements that generate none.
- **Default isolation is explicit.** `Isolation.defaultIsolation` maps to `REPEATABLE READ` because the session level must be set to something; it does not mean "leave the server untouched".
- **Savepoint names are validated.** They are interpolated into SQL, so only ASCII identifiers (`[A-Za-z_][A-Za-z0-9_]*`) are accepted.
- **`copyWith` cannot clear fields.** A `null` argument keeps the current value, so `database`, `username` and `password` can only be removed by building a new configuration.
- **The bare factory does not pool.** It opens one physical connection per lease and reports `null` for max connections; wrap it in a pool for reuse.
- **Pool durations are not validated by the config.** The pool treats a non-positive duration as "no limit".
- **No document API.** `supportsDocuments()` is `false`; this client is SQL-only.

## Testing

The unit tests need no MySQL server: they cover configuration parsing and equality, dialect contribution, row and parameter mapping over a fake connection, transaction and savepoint bookkeeping, error translation and lifecycle.

```sh
dart test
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
