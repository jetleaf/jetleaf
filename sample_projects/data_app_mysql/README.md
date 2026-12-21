# data_app_mysql

A runnable **MySQL-dialect parity app** for [`jetleaf_data`](../../packages/jetleaf_data).
It boots a normal Jetleaf container (configuration, pods, repositories, a
transactional service) and runs a parity suite that exercises the MySQL
dialect, entity mapping, repository CRUD, derived and declared queries, paging,
transactions, caching, tenancy, schema synchronisation and configuration.

## Important: the driver is a recorder, not a MySQL server

There is **no live MySQL connection**. `lib/support/recording_database_client.dart`
implements `DatabaseClient` as a deterministic, in-memory recorder:

- it **records** every SQL statement and its bound parameters,
- it **interprets** the SQL subset the MySQL dialect emits (`INSERT`, `SELECT`
  with `WHERE`/`ORDER BY`/`LIMIT`/`OFFSET`, `UPDATE`, `DELETE`, `COUNT(*)`,
  DDL, savepoints, transactions) against in-memory tables, so save → find →
  page → delete flows really run end to end and return deterministic rows,
- it answers MySQL's `information_schema` introspection statements,
- checks can declare **expected SQL patterns** that are verified at the end of
  a group.

The dialect under test is the real `MySqlDialect` from
`package:jetleaf_data/mysql.dart`, so every statement is rendered exactly as it
would be for a MySQL/MariaDB server (backtick identifiers, `?` placeholders,
`BIGINT AUTO_INCREMENT`, `DATETIME(6)`, `TINYINT(1)`, `JSON`, no
`INSERT ... RETURNING`, no `CREATE INDEX IF NOT EXISTS`, `MODIFY COLUMN`, the
`18446744073709551615` unbounded `LIMIT`, `ON DUPLICATE KEY UPDATE`, …).

## Running

From this directory:

```bash
jl build --root .     # regenerate the AOT registry after adding/editing files
dart run lib/main.dart # run the parity suite
```

`dart run lib/main.dart` boots the container, prints a parity summary and
exits with status `0` when every check passes or `1` when one fails.

Example tail of the output:

```text
════════════════════ PARITY SUMMARY ════════════════════
  ✓ MySQL dialect                      11 passed, 0 failed
  ✓ Entity mapping metadata            16 passed, 0 failed
  ...
  checks      : 119
  passed      : 119
  failed      : 0
  symbols     : 252 jetleaf_data symbols covered
  RESULT      : PASS
════════════════════════════════════════════════════════
```

## Layout

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | Entry point; boots the container. |
| `lib/data_application.dart` | `@JetleafApplicationStarter` command-line runner; propagates the exit code. |
| `lib/data_config.dart` | `@Configuration` pods: `MySqlDialect`, the shared recorder, a `ConnectionPool` over it and the `AuditorAware`. |
| `lib/domain/entities.dart` | Entities covering every annotation family. |
| `lib/domain/repositories.dart` | `@Repository` contracts (derived + declared queries, advanced annotations, markers). |
| `lib/services/user_service.dart` | `@Service` with `@Transactional` variants. |
| `lib/support/recording_database_client.dart` | The deterministic in-memory `DatabaseClient`. |
| `lib/support/parity.dart` | Assertion harness and summary printer. |
| `lib/support/parity_env.dart` | Shared dependencies handed to the suites. |
| `lib/parity/*.dart` | One suite per area (dialect, entities, CRUD, queries, paging, transactions, cache, tenancy, markers, events, migration, configuration). |
| `PARITY.md` | Symbol-by-symbol coverage, gaps and framework issues. |

## Scope notes

- An `@Procedure` method lives on a `@NoRepositoryPod` contract: the current
  jetleaf_data validator rejects procedure methods on real repositories (see
  `PARITY.md`).
- Query-method checks build a `ProxyableRepository` directly (the same way the
  jetleaf_data test suite does) to avoid a typed-proxy cast bug documented in
  `PARITY.md`; CRUD checks still go through the generated container proxies.
