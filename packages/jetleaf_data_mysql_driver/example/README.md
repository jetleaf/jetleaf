# MySQL driver example

A one-query example of `jetleaf_data_mysql_driver`. It reads `MYSQL_*`
environment variables, connects with `MySqlDatabaseClient`, runs
`SELECT VERSION(), DATABASE()` and prints the result.

## Run

From `packages/jetleaf_data_mysql_driver`:

```bash
dart run example/main.dart
```

With no configuration it prints which variables to set and exits with code
`0`. To connect, export the variables first:

```bash
export MYSQL_HOST=127.0.0.1
export MYSQL_PORT=3306
export MYSQL_DATABASE=app
export MYSQL_USER=app
export MYSQL_PASSWORD=secret
dart run example/main.dart
```

Optional variables:

| Variable | Meaning |
| --- | --- |
| `MYSQL_SECURE` | `true` to require TLS |
| `MYSQL_TIMEOUT_SECONDS` | connect and operation timeout |
| `MYSQL_CHARACTER_SET` | protocol collation id |
| `MYSQL_POOL_MAX_CONNECTIONS` | pool ceiling |
| `MYSQL_POOL_MIN_IDLE` | warm idle connections |
| `MYSQL_POOL_CONNECTION_TIMEOUT_SECONDS` | checkout wait |
| `MYSQL_POOL_IDLE_TIMEOUT_SECONDS` | idle eviction age |
| `MYSQL_POOL_MAX_LIFETIME_SECONDS` | connection lifetime |

A connection or query failure prints the error to stderr and exits non-zero.
