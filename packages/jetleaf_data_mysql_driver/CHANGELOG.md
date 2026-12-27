# Changelog

## 1.0.0

First release of the MySQL / MariaDB driver for JetLeaf Data.

### Driver

- `MySqlDatabaseClient`, a `DatabaseClient` over `mysql1` with bound
  positional parameters, affected-row counts, generated keys, transactions,
  nested savepoints, read-only mode and isolation levels.
- `MySqlRawConnection`, an internal seam over the `mysql1` connection so the
  client can be tested without a server.
- Error translation through `DatabaseExceptionTranslator`, with the original
  driver error preserved as the cause.

### Configuration and pooling

- `MySqlConnectionConfig`, an immutable value object for server settings,
  TLS, timeout, character set and pool sizing, with `fromEnvironment`,
  `copyWith` and `getPoolConfiguration`.
- `MySqlConnectionFactory`, a `ConnectionFactory` returning
  `PooledConnection` leases.
- `MySqlConnectionPoolFactory`, a `ConnectionPoolFactory` with a `createFor`
  shortcut for a configured data source.

### Dialect and wiring

- `MySqlDriverDialectContributor` registering `MySqlDialect` under `mysql`
  and `mariadb`, its URL pattern and the driver package name.
- `MySqlAutoConfiguration` registering `MySqlConnectionConfig` and
  `ConnectionFactory` pods from `mysql.*` properties, with per-pod
  conditions.
- `resources/meta_config/resource_configure.yaml` for auto-configuration
  discovery.

### Documentation and examples

- A runnable `example/main.dart` driven by `MYSQL_*` environment variables.
- Focused unit tests for configuration, dialect contribution, client mapping,
  transactions and lifecycle.
