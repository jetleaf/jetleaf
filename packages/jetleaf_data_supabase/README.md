# jetleaf_data_supabase

Supabase support for Jetleaf Data through two independent surfaces: direct Postgres over the wire protocol and the PostgREST HTTP API.

[![pub package](https://img.shields.io/badge/version-1.0.0-blue)](https://pub.dev/packages/jetleaf_data_supabase)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](#license)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)

---

## Overview

`jetleaf_data_supabase` builds on `jetleaf_data` and `jetleaf_data_sql` and adds two ways to reach a Supabase project:

- **Direct Postgres** (`package:jetleaf_data_supabase/postgres.dart`) — a `DatabaseClient` over the `postgres` package, a bounded `ConnectionFactory`, the Postgres dialect, transactions, isolation levels and savepoints.
- **PostgREST** (`package:jetleaf_data_supabase/postgrest.dart`) — a document-oriented `DatabaseClient` over the `supabase` package's `PostgrestClient`, with filter and sort translation, plus RPC calls to SQL functions.
- **Shared configuration** — `SupabaseConfig` holds the settings of both surfaces and validates only the subset a surface uses.
- **Auto-configuration** — `SupabaseAutoConfiguration` wires whichever surface is configured from application properties.

The dependency direction is `jetleaf_data_supabase → jetleaf_data_sql → jetleaf_data → jetleaf_core`.

## Features

- `SupabasePostgresDatabaseClient` (contract) and `DefaultSupabasePostgresDatabaseClient`: SQL, transactions, isolation levels, savepoints and generated-key capture over a Postgres `Session`.
- `SupabasePostgresDatabaseClientFactory` and `DefaultSupabasePostgresDatabaseClientFactory`: the replaceable seam that creates a Postgres client per leased session.
- `SupabasePostgresConnectionFactory`: a lease pool bounded by `maxConnections`, with FIFO waiters and a `connectionTimeout`.
- `SupabasePostgresDialectContributor` and `SupabasePostgresDataConfigurer`: register `PostgreSqlDialect` under `postgresql`, `postgres` and `supabase`.
- `SupabasePostgresExceptionTranslator`: maps SQLSTATE codes to Jetleaf Data exceptions.
- `SupabasePostgrestDatabaseClient` (contract) and `DefaultSupabasePostgrestDatabaseClient`: `findDocuments`, `insertDocument`, `updateDocuments`, `deleteDocuments` and `countDocuments` over PostgREST.
- `PostgrestFilterEncoder`, `PostgrestFilter` and `PostgrestSort`: translate Jetleaf document criteria into PostgREST clauses.
- `PostgrestGateway` (seam) and `SupabasePostgrestGateway` (default transport).
- `SupabasePostgrestDatabaseClient.rpc` and `PostgrestRpcResult`: call PostgREST functions and read scalar, row, row-list and value-list results, with an optional exact, planned or estimated count.
- `SupabasePostgrestConnectionFactory` and `SupabasePostgrestExceptionTranslator`.
- `SupabaseConfig` as a `@ConfigurationProperty` pod bound by the configuration-property processor, so `supabase.*` values (including `Duration`) are converted, not hand-parsed.
- `SupabaseAutoConfiguration`, registered through `resources/meta_config/resource_configure.yaml`; it depends on the client abstractions and registers the defaults only when no user pod exists.

## Installation

```yaml
dependencies:
  jetleaf_data: ^2.1.0
  jetleaf_data_sql: ^1.0.0
  jetleaf_data_supabase: ^1.0.0
```

```sh
dart pub get
```

## Quick start

```dart
import 'package:jetleaf_data_supabase/postgres.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';

const config = SupabaseConfig(
  // PostgREST
  url: 'https://<ref>.supabase.co',
  anonKey: '<anon-key>',
  // Direct Postgres
  host: 'db.<ref>.supabase.co',
  port: 5432,
  database: 'postgres',
  username: 'postgres',
  password: '<database-password>',
);

void main() {
  // Validate only the settings a surface needs.
  config.validateForPostgrest();
  config.validateForPostgres();
}
```

`SupabaseConfig` never validates in its constructor: it may be built from environment values that are checked later by the surface that uses them. Empty strings mean "not configured".

## Core concepts

### Shared configuration (`SupabaseConfig`)

| Surface | Settings |
| --- | --- |
| PostgREST | `url`, `anonKey`, `serviceKey`, `schema` |
| Postgres | `host`, `port`, `database`, `username`, `password`, `ssl` |
| Shared | `maxConnections`, `connectionTimeout` |

Defaults: `port` `5432`, `database` `postgres`, `username` `postgres`, `ssl` `true`, `schema` `public`, `maxConnections` `10`, `connectionTimeout` 30 seconds.

`hasPostgrestCredentials()` checks for a URL and a key; `hasPostgresCredentials()` checks for a host, database and user. `getApiKey()` returns `serviceKey` when it is set, otherwise `anonKey`. `getRestUrl()` appends `/rest/v1` to `url`.

### Connection factories and pooling

`SupabasePostgresConnectionFactory` keeps idle Postgres `Connection`s, opens new ones up to `maxConnections` and queues callers when the ceiling is reached. Each lease is a `PooledConnection` over a `SupabasePostgresDatabaseClient`; closing the lease returns the connection to the factory instead of destroying it. A lease closed with an unfinished transaction is discarded, because the rollback may have left the session in an error state.

`SupabasePostgrestConnectionFactory` does not pool: HTTP is stateless, and every lease shares the same underlying client. It exists so auto-configuration can wire PostgREST through the same `ConnectionFactory` seam as the SQL drivers.

### Client abstractions and overrides

`SupabasePostgrestDatabaseClient` and `SupabasePostgresDatabaseClient` are contracts, and `DefaultSupabasePostgrestDatabaseClient` / `DefaultSupabasePostgresDatabaseClient` are the implementations auto-configuration registers. The original constructors still work: `SupabasePostgrestDatabaseClient(gateway)` and `SupabasePostgresDatabaseClient(session)` are redirecting factories that build the default implementations.

Auto-configuration declares the default pods with `@ConditionalOnMissingPod`, so an application pod of the contract type wins:

```dart
@Configuration()
class MySupabaseConfiguration {
  // Replaces the default PostgREST client.
  @Pod()
  SupabasePostgrestDatabaseClient postgrestClient(PostgrestGateway gateway) =>
      MyPostgrestClient(gateway);

  // Replaces the client used for every direct Postgres lease.
  @Pod()
  SupabasePostgresDatabaseClientFactory postgresClientFactory() =>
      const MyPostgresClientFactory();
}
```

A custom PostgREST client extends `SupabasePostgrestDatabaseClient` and calls `super.protected()`; a custom Postgres client extends `SupabasePostgresDatabaseClient` the same way. The Postgres surface creates one client per session, so its override point is the `SupabasePostgresDatabaseClientFactory` contract rather than a singleton client. `SupabasePostgresConnectionFactory` also accepts a `clientFactory` argument when you build it by hand.

The auto-configuration depends on these abstractions (and on `PostgrestGateway`), never on the concrete defaults in its pod signatures. Defaults are only the fallback registration.

### Dialect pairing

Supabase runs stock PostgreSQL, so the contributor registers `PostgreSqlDialect` rather than a new dialect. It adds the `supabase` name and URL pattern so a Supabase connection string resolves without the caller naming `postgresql`.

### Transactions

Transactions exist only on the Postgres surface. `beginTransaction`, `commitTransaction`, `rollbackTransaction`, `setIsolationLevel`, `setReadOnly` and the savepoint methods (`createSavepoint`, `rollbackToSavepoint`, `releaseSavepoint`) are supported. PostgREST has no transaction concept; the inherited methods are no-ops.

## Examples

### Direct SQL client

```dart
import 'package:jetleaf_data_supabase/postgres.dart';

Future<void> countActiveUsers(SupabaseConfig config) async {
  final factory = SupabasePostgresConnectionFactory(config);
  final lease = await factory.getConnection();
  try {
    await lease.beginTransaction();
    final result = await lease.query(
      r'SELECT id, email FROM users WHERE active = $1',
      parameters: [true],
    );
    for (final row in result.getRows()) {
      print(row['email']);
    }
    await lease.commitTransaction();
  } finally {
    await lease.close();
    await factory.close();
  }
}
```

When the server cannot infer a placeholder's type, cast it in the statement (`$1::int`) or bind a `TypedValue` from `package:postgres/postgres.dart`.

### Supabase Postgres endpoint

Supabase exposes the same database through three endpoints:

| Endpoint | Host | Port | User |
| --- | --- | --- | --- |
| Direct | `db.<ref>.supabase.co` | `5432` | `postgres` |
| Session pooler | `<region>.pooler.supabase.com` | `5432` | `postgres.<ref>` |
| Transaction pooler | `<region>.pooler.supabase.com` | `6543` | `postgres.<ref>` |

TLS is required by Supabase and is on by default (`ssl: true`).

### PostgREST document client

```dart
import 'package:jetleaf_data_supabase/postgrest.dart';

Future<void> demoTodos(SupabaseConfig config) async {
  final client = SupabasePostgrestDatabaseClient(
    SupabasePostgrestGateway(config),
  );

  final todos = await client.findDocuments(
    'todos',
    {'done': false, 'priority': {r'$gte': 2}},
    sort: {'created_at': -1},
    limit: 20,
    skip: 40,
  );

  final inserted = await client.insertDocument('todos', {'title': 'Ship'});
  final updated = await client.updateDocuments('todos', {'done': false}, {'done': true});
  final deleted = await client.deleteDocuments('todos', {'id': 7});
  final pending = await client.countDocuments('todos', {'done': false});

  print([todos, inserted, updated, deleted, pending]);
  await client.close();
}
```

Document filters map to PostgREST parameters:

| Jetleaf filter | PostgREST |
| --- | --- |
| `'name': 'Ada'` | `name=eq.Ada` |
| `'age': null` | `age=is.null` |
| `'tags': ['a', 'b']` | `tags=in.(a,b)` |
| `'age': {'$gte': 18}` | `age=gte.18` |
| `'age': {'$not': {'$eq': 5}}` | `age=not.eq.5` |
| `'name': {'$ilike': '%ada%'}` | `name=ilike.%ada%` |

### RPC (PostgREST functions)

Supabase exposes SQL functions at `POST /rest/v1/rpc/<function>`. The client calls them with named arguments and gives you the decoded result:

```dart
import 'package:jetleaf_data_supabase/postgrest.dart';

Future<void> demoRpc(SupabaseConfig config) async {
  final client = SupabasePostgrestDatabaseClient(
    SupabasePostgrestGateway(config),
  );

  // create function add(a int, b int) returns int ...
  final sum = await client.rpcScalar('add', parameters: {'a': 2, 'b': 3});

  // create function open_todos() returns setof todos ...
  final rows = await client.rpcRows('open_todos');

  // create function todo_summary(todo_id bigint) returns json ...
  final row = await client.rpcRow('todo_summary', parameters: {'todo_id': 7});

  // Full result with a count; planned and estimated are cheaper than exact.
  final result = await client.rpc(
    'open_todos',
    countMode: PostgrestCountMode.exact,
  );
  print([sum, rows, row]);
  print('${result.getRows().length} of ${result.getCount()}');

  // The client is also a ProcedureMethodExecutor.
  final procedure = await client.executeProcedure(
    'open_todos',
    namedParameters: {'done': false},
  );
  print(procedure);

  await client.close();
}
```

`rpc` takes the function name, a named-parameter map and these optional controls:

| Option | Effect |
| --- | --- |
| `countMode` | `PostgrestCountMode.exact`, `planned` or `estimated` maps to `Prefer: count=exact\|planned\|estimated`; the total is in `PostgrestRpcResult.getCount()`. `none` (the default) sends no count header. |
| `count: true` | Compatibility shorthand for `countMode: PostgrestCountMode.exact`; it applies only when `countMode` is `none`. |
| `head: true` | Sends a HEAD request. With a count mode the total is still read from `Content-Range`; arguments travel in the query string because HEAD has no body. |
| `readOnly: true` | Sends a GET so PostgREST runs the function read-only, with the arguments as query parameters. |

`exact` runs a real `COUNT(*)` and can be expensive on large results; `planned` reads the query planner's estimate and `estimated` mixes the two, so prefer them when an approximation is enough.

The response is classified by `PostgrestRpcShape`:

| Function returns | Shape | Accessor |
| --- | --- | --- |
| `void` or an empty body | `empty` | `isEmpty()` |
| a scalar (`int`, `text`, `bool`, `json` scalar) | `scalar` | `getScalar()` |
| one `json`/`jsonb` object | `row` | `getRow()` |
| `setof` a table type, or an array of objects | `rows` | `getRows()` |
| `setof` a scalar type, or an array of scalars | `valueList` | `getValues()` |

`getAffectedRows()` derives a result count from the payload (`rows.length` for lists, `1` for a single row or non-null scalar, `0` otherwise), and `getProcedureValue()` normalizes the payload for the procedure abstraction.

### Configuration through properties

Auto-configuration reads these properties. Commas mean several keys; a surface activates only when all of its required keys are present.

```properties
# PostgREST surface
supabase.url=https://<ref>.supabase.co
supabase.anon-key=<anon-key>
supabase.schema=public

# Direct Postgres surface
supabase.host=db.<ref>.supabase.co
supabase.port=5432
supabase.database=postgres
supabase.username=postgres
supabase.password=<database-password>
supabase.ssl=true

# Shared
supabase.max-connections=10
supabase.connection-timeout=30s
```

`SupabaseConfig` is a `@ConfigurationProperty` class registered directly as a pod, so the configuration-property processor binds these keys into its fields. Durations go through the shared conversion service: `500ms`, `30s`, `10m`, `2h`, `1d`, the clock form `1:30` or `1:30:45.500`, a bare number of seconds, or ISO-8601 such as `PT30S`. A malformed duration fails startup with a conversion error (`ConversionFailedException`, caused by `IllegalArgumentException`) rather than silently using the default.

Declaring your own `SupabaseConfig` pod replaces the bound default, and `supabase.connection-timeout` is now a `Duration` field - no package-private parser is involved.

## Caveats and limitations

- **One surface per application.** Jetleaf Data expects at most one `ConnectionFactory` pod, so configure one Supabase surface per application and use the other surface's client directly if you need both.
- **The transaction pooler drops session state.** On port `6543`, prepared statements across statements and `LISTEN`/`NOTIFY` do not work; use the direct endpoint or the session pooler for those.
- **PostgREST is not SQL.** `supportsSql()` is `false`, `supportsDocuments()` is `true`, and `query`/`execute` throw `UnsupportedOperationException`.
- **No PostgREST transactions.** The inherited transaction methods are no-ops.
- **RPC has no transaction across calls.** Each `rpc` is one HTTP request in its own transaction; put multi-step atomicity inside a single SQL function instead of chaining calls.
- **Function permissions decide RPC access.** The anon key runs as `anon` under Row Level Security and `EXECUTE` grants; the service key bypasses RLS. Grant `EXECUTE` only on the functions you intend to expose.
- **No table paging on RPC here.** This API does not apply PostgREST filters, ordering or `limit`/`offset` to RPC. Use `LIMIT`/`OFFSET` inside the function or page the returned rows.
- **Exact counts can be expensive.** `countMode: exact` asks PostgREST for `COUNT(*)` over the whole result; use `planned` or `estimated` when an approximation is enough.
- **RPC binds by name.** Arguments must use the SQL function's parameter names; positional parameters are rejected. Overloaded functions are resolved by the names you send.
- **HEAD has no body.** `head: true` returns no payload, and its arguments go in the query string; complex `jsonb` arguments are better sent with a normal POST.
- **Postgres is not a document store.** `supportsDocuments` stays `false` on the Postgres client.
- **`maxConnections` only bounds Postgres.** The PostgREST factory reports the value but HTTP requests are stateless.
- **Credentials.** `anonKey` grants whatever Row Level Security allows anonymous callers; `serviceKey` bypasses RLS and must never reach a client application. `password`, `anonKey` and `serviceKey` are never included in validation messages, but they are still secrets you must not log.
- **Offset without limit.** On PostgREST, an offset without a limit is sent as a range ending at the largest 32-bit integer, which PostgREST clamps to its configured row cap.
- **A closed lease is gone.** After a factory is closed, `getConnection` throws `IllegalStateException` and queued callers fail with `DataAccessResourceFailureException`.

## Testing

The test suite is offline: it covers configuration validation, dialect contribution, filter translation, RPC request/response handling over a fake HTTP transport, and Postgres row mapping over fakes.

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
