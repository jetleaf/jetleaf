# Changelog

## 1.0.0

Initial SQLite driver for Jetleaf Data, built over `sqlite3`.

### Driver

- **`SqliteDatabaseClient`** - a `DatabaseClient` over one `sqlite3` handle:
  - `query` and `execute` with positional parameter binding.
  - Generated ids through `getLastInsertId` / `lastInsertId`.
  - Transactions with nested support: a nested `beginTransaction` creates a
    savepoint and commit/rollback unwind it.
  - Read-only mode through `PRAGMA query_only`, isolation through
    `PRAGMA read_uncommitted`, and explicit savepoints.
  - Idempotent `close` that disposes a handle at most once.
  - `supportsSql() == true`, `supportsDocuments() == false`.
  - Bound values normalized: `bool` to `0`/`1`, `DateTime` to ISO-8601, `Enum`
    to its name.
- **`SqliteExceptionTranslator`** - a `DriverExceptionTranslator` mapping
  `SqliteException` result codes onto `DuplicateKeyException`,
  `BadSqlGrammarException`, `PessimisticLockingFailureException`,
  `CannotGetDatabaseConnectionException`, `DataAccessResourceFailureException`
  and `DataAccessException`.

### Connection lifecycle

- **`SqliteConnectionConfig`** - immutable value object for path or in-memory,
  read-only, foreign keys, busy timeout, pool sizing and in-memory reuse.
- **`SqliteConnectionFactory`** - leases connections; shares one handle for an
  in-memory database, opens independent handles for a file, and force-closes
  outstanding leases on shutdown.
- **`SqliteConnectionPoolFactory`** - builds `DefaultConnectionPool`s with
  SQLite sizing defaults and `SELECT 1` validation, clamping a shared in-memory
  pool to one connection.

### Integration

- **`SqliteDriverDialectContributor`** - registers `SqliteDialect` from
  `jetleaf_data_sql` and records the package with `DataPackageNames`.
- **`SqliteAutoConfiguration`** - `@AutoConfiguration` that registers the
  connection and pool factories behind per-pod conditions and registers
  `data_sqlite_driver` with `DataPackageNames`.
- `resources/meta_config/resource_configure.yaml` for auto-configuration
  discovery.
- `sqlite.dart` and `jetleaf_data_sqlite_driver.dart` libraries.
- Example (`example/main.dart`) and real tests against in-memory and temporary
  file-backed SQLite.
