# data_app_postgres

A runnable **PostgreSQL-dialect parity app** for `jetleaf_data`.

It exercises the SQL surface of `jetleaf_data` with `PostgreSqlDialect` and
`PostgresTypeMapper` end to end: entity mapping, derived and declared queries,
CRUD, paging, projections, callbacks, soft delete, inheritance, conversions,
identifier/value generation, transactions, domain events, caching, tenancy,
persistence, schema synchronization, connection pooling and driver helpers.

> **No PostgreSQL server is contacted.** The "driver" is a deterministic
> in-app recorder, not a live connection. See [The recording driver](#the-recording-driver).

## Run

```bash
cd jetleaf/sample_projects/data_app_postgres
dart run lib/main.dart
```

The app prints a parity summary and exits with code `0` when every check
passes (skips are allowed and listed) and `1` when any check fails.

After adding or changing pods, entities or repositories, regenerate the AOT
registry first:

```bash
jl build --root .
```

Set `PG_PARITY_DEBUG=1` to also write every recorded statement to
`.jetleaf/recorded.sql`.

## Layout

| File | Purpose |
| --- | --- |
| `lib/main.dart` | Boots the container, prints the summary, sets the exit code. |
| `lib/data_application.dart` | `@JetleafApplicationStarter` command-line runner. |
| `lib/data_config.dart` | `@Configuration` pods: `PostgreSqlDialect`, connection pool, `AuditorAware`, seeded recorder. |
| `lib/domain/entities.dart` | Entities and embeddables covering the annotation families. |
| `lib/domain/repositories.dart` | Generated repositories: derived, native, JQL, modifying, paging, projections, stream. |
| `lib/domain/projections.dart` | DTO and interface projections. |
| `lib/services/parity_service.dart` | Every parity check, grouped by area. |
| `lib/services/tx_probe_service.dart` | `@Transactional` probe methods. |
| `lib/support/parity.dart` | The check/report model and the printed summary. |
| `lib/support/recording_database_client.dart` | The deterministic recording `DatabaseClient`. |

See [PARITY.md](PARITY.md) for the symbol-by-symbol coverage matrix and the
framework issues found while building this app.

## The recording driver

`RecordingDatabaseClient` (`lib/support/recording_database_client.dart`) is a
`DatabaseClient` that never opens a socket:

- it **records** every `query`/`execute` with its SQL and bound parameters, and
  every transaction lifecycle event (`begin`, `commit`, `rollback`,
  savepoints, read-only flags);
- it keeps small **in-memory tables** and understands the SQL subset the
  jetleaf_data SQL renderer emits: `SELECT` with `WHERE`/`ORDER BY`/`LIMIT`/
  `OFFSET`, `COUNT(*)`, `SELECT 1` existence probes, `INSERT ... RETURNING`,
  `UPDATE`, `DELETE`, and schema DDL;
- it answers **schema introspection** (`information_schema.columns`,
  `pg_indexes`) so startup schema synchronization behaves like a real server.

Checks assert against both the returned entities and the recorded SQL, for
example that PostgreSQL renders `$1` placeholders, `RETURNING "id"` or
`"age" IN ($1, $2)`.

The SQL subset is intentionally small. It exists to make repository, query,
paging, persistence and transaction flows runnable without a server; it is not
a PostgreSQL emulator.
