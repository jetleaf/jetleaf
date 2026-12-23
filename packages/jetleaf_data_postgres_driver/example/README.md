# PostgreSQL driver example

A runnable round trip against a PostgreSQL server using
`PostgresDatabaseClient`.

## Run

From this package directory:

```bash
dart run example/main.dart
```

Without configuration it prints the available `POSTGRES_*` variables and exits
successfully; nothing is connected.

To connect, export the variables first:

```bash
export POSTGRES_HOST=localhost
export POSTGRES_PORT=5432
export POSTGRES_DATABASE=postgres
export POSTGRES_USERNAME=postgres
export POSTGRES_PASSWORD=secret
export POSTGRES_SSL_MODE=disable
dart run example/main.dart
```

`POSTGRES_SSL_MODE` accepts `disable`, `require` or `verifyFull`.

## What it does

The example builds a `PostgresConnectionConfig` from the environment, opens a
`PostgresDatabaseClient`, runs

```sql
SELECT 1 AS one, current_database() AS database, now() AS now
```

and prints each returned row before closing the client.
