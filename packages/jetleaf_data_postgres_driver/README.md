# jetleaf_data_postgres_driver

PostgreSQL driver for Jetleaf Data: a `DatabaseClient`, connection and pool factories, dialect contribution and auto-configuration over the `postgres` package.

[![pub package](https://img.shields.io/badge/version-1.0.0-blue)](https://pub.dev/packages/jetleaf_data_postgres_driver)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](#license)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)

---

## Overview

`jetleaf_data_postgres_driver` is the connection layer of the Jetleaf Data family. It builds on the engine-agnostic contracts in `jetleaf_data` and the PostgreSQL dialect in `jetleaf_data_sql`:

- **Configuration** — `PostgresConnectionConfig` describes one endpoint (host, port, database, credentials, TLS, connect timeout) plus the pool sizing and timeouts that front it.
- **Client** — `PostgresDatabaseClient` runs SQL with bound parameters, tracks generated keys, and implements transactions, nested savepoints, isolation levels and read-only mode.
- **Connection lifecycle** — `PostgresConnectionFactory` leases one connection per checkout; `PostgresConnectionPoolFactory` builds bounded pools that reuse them.
- **Dialect contribution** — `PostgresDriverDialectContributor` registers the PostgreSQL dialect and announces this package through `DataPackageNames`.
- **Auto-configuration** — `PostgresAutoConfiguration` wires the pods from `jetleaf.data.postgres.*` properties.

The dependency direction is `jetleaf_data_postgres_driver → jetleaf_data_sql → jetleaf_data → jetleaf_core`.

## Features

- `PostgresConnectionConfig`: immutable endpoint, TLS and pool settings with value equality, `copyWith` and `toPoolConfiguration`.
- `PostgresSslMode`: `disable`, `require` or `verifyFull` TLS policy.
- `PostgresDatabaseClient`: SQL `DatabaseClient` over a PostgreSQL session, with lazy connection, generated-key capture, a transaction frame stack, isolation levels, read-only mode and explicit savepoints.
- `PostgresConnectionFactory`: a `ConnectionFactory` that opens a connection per lease.
- `PostgresConnectionPoolFactory`: a `ConnectionPoolFactory` that builds `DefaultConnectionPool`s.
- `PostgresDriverDialectContributor`: registers the PostgreSQL dialect.
- `PostgresAutoConfiguration`: conditionally registers the configuration, connection factory, pool factory, template and an optional standalone client.

## Installation

```yaml
dependencies:
  jetleaf_data_postgres_driver: ^1.0.0
```

```sh
dart pub get
```

Two imports are available:

```dart
import 'package:jetleaf_data_postgres_driver/postgres.dart'; // driver only
import 'package:jetleaf_data_postgres_driver/jetleaf_data_postgres_driver.dart'; // driver + dialect
```

## Quick start

```dart
import 'package:jetleaf_data_postgres_driver/postgres.dart';

Future<void> main() async {
  const config = PostgresConnectionConfig(
    host: 'localhost',
    database: 'app',
    username: 'app',
    password: 'secret',
  );

  final client = PostgresDatabaseClient(config);
  try {
    final result = await client.query(
      r'SELECT id, email FROM users WHERE active = $1',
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

`PostgresConnectionConfig` is a value object. Defaults: host `localhost`, port `5432`, database `postgres`, username `postgres`, password `null`, `sslMode` `disable`, application name `jetleaf`, connect timeout 15 seconds, max connections `10`, min idle `0`, connection timeout 30 seconds, idle timeout 10 minutes and max lifetime 30 minutes.

The constructor asserts (in checked mode) that the port is in `1..65535`, that `maxConnections` is positive and that `minIdle` is in `0..maxConnections`.

### Client and transactions

`PostgresDatabaseClient(config)` opens nothing until the first statement. The transaction frame stack works as follows: the outermost `beginTransaction` issues `BEGIN`, and each nested begin issues `SAVEPOINT jetleaf_sp_<depth>`. Commit releases the savepoint or commits at the root; rollback unwinds one level. `setIsolationLevel` and `setReadOnly` apply to the next `BEGIN` or, inside a transaction, through `SET TRANSACTION`. `close()` rolls back an open transaction before closing the session.

### Connection factory and pooling

`PostgresConnectionFactory` opens a new client per checkout and returns it in a `PooledConnection`; closing the lease closes the physical connection. `getMaxConnections()` reports the configured value but the factory does not queue callers. Use `PostgresConnectionPoolFactory.create(clientFactory: ...)` for a bounded, reusing pool; when no `PoolConfiguration` is passed, it derives one from the held configuration through `toPoolConfiguration()`.

### Dialect pairing

`PostgresDriverDialectContributor` delegates to the SQL package's `SqlPostgresDialectContributor`, which owns the dialect, its alias and URL pattern. The umbrella import also re-exports `PostgreSqlDialect` and `PostgresTypeMapper`.

### Auto-configuration

`PostgresAutoConfiguration` reads these optional properties:

| Key | Default |
| --- | --- |
| `jetleaf.data.postgres.host` | `localhost` |
| `jetleaf.data.postgres.port` | `5432` |
| `jetleaf.data.postgres.database` | `postgres` |
| `jetleaf.data.postgres.username` | `postgres` |
| `jetleaf.data.postgres.password` | none |
| `jetleaf.data.postgres.ssl-mode` | `disable` |
| `jetleaf.data.postgres.application-name` | `jetleaf` |
| `jetleaf.data.postgres.connect-timeout` | `15s` |
| `jetleaf.data.postgres.max-connections` | `10` |
| `jetleaf.data.postgres.min-idle` | `0` |
| `jetleaf.data.postgres.connection-timeout` | `30s` |
| `jetleaf.data.postgres.idle-timeout` | `10m` |
| `jetleaf.data.postgres.max-lifetime` | `30m` |

Durations accept `500ms`, `30s`, `10m`, `2h`, `1d`, the clock form `1:30` or `1:30:45.500`, or a bare number of seconds. A malformed duration fails startup with `IllegalArgumentException` rather than silently using the default.

The auto-configuration is declared in `resources/meta_config/resource_configure.yaml`.

## Examples

### Transactions and savepoints

```dart
Future<void> transfer(PostgresDatabaseClient client, int from, int to) async {
  await client.beginTransaction();
  try {
    await client.execute(
      r'UPDATE accounts SET balance = balance - $1 WHERE id = $2',
      parameters: [100, from],
    );

    await client.beginTransaction(); // SAVEPOINT
    try {
      await client.execute(
        r'UPDATE accounts SET balance = balance + $1 WHERE id = $2',
        parameters: [100, to],
      );
      await client.commitTransaction(); // RELEASE SAVEPOINT
    } catch (_) {
      await client.rollbackTransaction();
      rethrow;
    }

    await client.commitTransaction();
  } catch (_) {
    await client.rollbackTransaction();
    rethrow;
  }
}
```

### Pool

```dart
import 'package:jetleaf_data_postgres_driver/postgres.dart';

Future<void> pooled(PostgresConnectionConfig config) async {
  final poolFactory = PostgresConnectionPoolFactory(config);
  final pool = poolFactory.create(
    clientFactory: () async => PostgresDatabaseClient(config),
  );

  final lease = await pool.getConnection();
  try {
    await lease.query('SELECT 1');
  } finally {
    await lease.close();
    await pool.close();
  }
}
```

### TLS and isolation

```dart
import 'package:jetleaf_data/jetleaf_data.dart' show Isolation;
import 'package:jetleaf_data_postgres_driver/postgres.dart';

const config = PostgresConnectionConfig(
  host: 'db.internal',
  database: 'orders',
  username: 'orders_app',
  sslMode: PostgresSslMode.verifyFull,
);

final client = PostgresDatabaseClient(config);
await client.setIsolationLevel(Isolation.serializable);
await client.setReadOnly(true);
await client.beginTransaction();
// ...
await client.commitTransaction();
await client.close();
```

## Caveats and limitations

- **TLS is off by default.** `sslMode` defaults to `disable`, so the socket is plaintext and a password may travel unencrypted. Use `require` or, preferably, `verifyFull` in production. `require` encrypts but does not verify the certificate.
- **The bare factory does not pool.** Each lease owns a fresh physical connection, and `close()` on the factory does not close leases already handed out.
- **Generated keys need the right result shape.** `getLastInsertId` is set only when a statement returns exactly one row with exactly one integer column, as in `INSERT ... RETURNING id`.
- **Enums are sent as names.** Parameters are passed through unchanged except Dart enums, which become their `name`; the driver has no codec for them.
- **Savepoint names are validated.** Caller-supplied names must match `[A-Za-z_][A-Za-z0-9_]*`.
- **`copyWith` cannot clear fields.** A `null` argument keeps the current value, so `password` and `applicationName` can only be removed by building a new configuration.
- **Assertions run only in checked mode.** Port and pool-range checks are `assert`s, not runtime exceptions.
- **Integer properties fail soft.** In auto-configuration, an unparsable integer falls back to its default, while an unparsable duration throws.
- **The standalone client is opt-in.** It is only created when `jetleaf.data.postgres.standalone-client` is `true` and no `DatabaseClient` pod exists.
- **SQL only.** `supportsDocuments()` is `false`; the inherited document methods throw.

## Testing

The unit tests need no server: they exercise configuration defaults, dialect contribution and the client over a fake session.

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
