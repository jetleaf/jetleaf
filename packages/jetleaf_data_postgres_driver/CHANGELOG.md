# Changelog

## 1.0.0

Initial PostgreSQL driver package for JetLeaf Data, built over the `postgres`
package.

### Driver

- `PostgresConnectionConfig` - immutable endpoint, TLS and pool configuration
  with value equality, `copyWith` and `toPoolConfiguration`.
- `PostgresSslMode` - `disable`, `require` and `verifyFull` TLS policies.
- `PostgresDatabaseClient` - a `DatabaseClient` that runs SQL with bound
  parameters, records generated keys from single-column integer results, and
  implements transactions as a savepoint frame stack, isolation levels,
  read-only mode and explicit savepoints.
- `PostgresSession` - an internal seam over the raw `postgres` API so the client
  can be tested with a fake session.

### Connection lifecycle

- `PostgresConnectionFactory` - a `ConnectionFactory` that leases one
  `PooledConnection` per checkout.
- `PostgresConnectionPoolFactory` - a `ConnectionPoolFactory` that builds
  `DefaultConnectionPool`s from a driver configuration.

### Dialect and auto-configuration

- `PostgresDriverDialectContributor` - registers the PostgreSQL dialect from
  `jetleaf_data_sql` and announces the package through `DataPackageNames`.
- `PostgresAutoConfiguration` - conditionally registers the configuration,
  connection factory, pool factory, template and an optional standalone
  client from `jetleaf.data.postgres.*` properties.
- `resources/meta_config/resource_configure.yaml` - declares the
  auto-configuration class.

### Package

- `postgres.dart` focused library and the `jetleaf_data_postgres_driver.dart`
  umbrella barrel.
- A runnable `example/main.dart` driven by `POSTGRES_*` environment variables.
- Unit tests for configuration defaults, dialect contribution, row and
  parameter mapping, generated keys and the transaction state machine.
