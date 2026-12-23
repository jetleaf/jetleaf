---
title: Supabase
description: Reach Supabase through direct Postgres or PostgREST, and choose the surface that fits your workload.
---

# Supabase

`jetleaf_data_supabase` connects Jetleaf Data to a Supabase project through
two independent surfaces. The **direct Postgres** surface speaks the Postgres
wire protocol and gives you SQL, transactions and session features. The
**PostgREST** surface speaks Supabase's HTTP API and gives you document-style
CRUD, Row Level Security and database functions.

This page explains both surfaces, when to choose each, and what each one
cannot do.

## Two ways to reach the same project

Supabase exposes one Postgres database through several entry points. This
package wraps two of them.

| Surface | Entry point | Library | Transport |
| --- | --- | --- | --- |
| Direct Postgres | `db.<ref>.supabase.co:5432` or the pooler | `package:jetleaf_data_supabase/postgres.dart` | Postgres wire protocol |
| PostgREST | `https://<ref>.supabase.co/rest/v1` | `package:jetleaf_data_supabase/postgrest.dart` | HTTP |

Use the **direct Postgres** surface when you need:

- SQL, joins, CTEs, window functions and extensions;
- transactions, isolation levels and savepoints;
- `LISTEN`/`NOTIFY`, `COPY`, or server-side prepared statements;
- the full Postgres feature set rather than a table-shaped API.

Use the **PostgREST** surface when you need:

- HTTP access from an environment that cannot open a Postgres socket;
- Row Level Security as the authorization boundary;
- simple table CRUD, filters and ordering;
- calls to SQL functions through `rpc` without writing SQL yourself.

Do not use PostgREST for SQL or multi-statement transactions: it has neither.
Do not use the direct surface for document operations: the Postgres client
reports `supportsDocuments()` as `false`. If you need both in one application,
configure one surface through auto-configuration and construct the other
client yourself.

## Package pairing and dialect

The package builds on `jetleaf_data` and `jetleaf_data_sql`, and those build on
`jetleaf_core`. The dependency direction is
`jetleaf_data_supabase → jetleaf_data_sql → jetleaf_data → jetleaf_core`.

Supabase runs stock PostgreSQL, so the dialect contributor registers the
shared `PostgreSqlDialect` instead of a new dialect. It registers it under
three names and two URL patterns:

| Name | Dialect |
| --- | --- |
| `postgresql` | `PostgreSqlDialect` |
| `postgres` | `PostgreSqlDialect` |
| `supabase` | `PostgreSqlDialect` |

The contributor also registers the package with `DataPackageNames` under the
key `data_supabase`. A Supabase connection string therefore resolves without
you naming `postgresql` explicitly. For how dialects are selected, see
[Dialects, clients, and pooling](../dialects.md).

## Installation

Add the data packages to your `pubspec.yaml`:

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.5
  jetleaf_web: ^2.1.2
  jetleaf_data: ^2.4.0
  jetleaf_data_sql: ^1.0.0
  jetleaf_data_supabase: ^1.0.0
```

`jetleaf_web` is only needed when you expose the data through a controller.
Then fetch the packages:

```sh
dart pub get
```

Import the umbrella library for both surfaces, or one focused library when you
only need one:

```dart
// Both surfaces plus auto-configuration.
import 'package:jetleaf_data_supabase/jetleaf_data_supabase.dart';

// Direct Postgres only.
import 'package:jetleaf_data_supabase/postgres.dart';

// PostgREST only.
import 'package:jetleaf_data_supabase/postgrest.dart';
```

## Bootstrapping the application

You write one entry point for the application. Jetleaf scans the package for
components, so the starter class is the only bootstrap declaration you need.

```dart title="lib/application.dart"
import 'package:jetleaf/jetleaf.dart';

/// Marks the root application and enables component scanning.
@JetleafApplicationStarter()
class SupabaseApplication {}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:supabase_app/application.dart';

Future<void> main(List<String> args) async {
  await JetleafApplication.run(SupabaseApplication(), args);
}
```

The rest of this page shows the configuration, service and controller pieces
that the scan picks up. Each snippet is one file of a Jetleaf application; the
two surfaces are alternatives, so enable the one you need.

## Configuration

Both surfaces read the same immutable `SupabaseConfig`. Every field has a
neutral default, and the constructor validates nothing: a surface validates
only the subset it uses when it connects. Empty strings mean "not configured".

| Property | Field | Default | Used by |
| --- | --- | --- | --- |
| `supabase.url` | `url` | empty | PostgREST |
| `supabase.anon-key` | `anonKey` | empty | PostgREST |
| `supabase.service-key` | `serviceKey` | empty | PostgREST |
| `supabase.schema` | `schema` | `public` | PostgREST |
| `supabase.host` | `host` | empty | Postgres |
| `supabase.port` | `port` | `5432` | Postgres |
| `supabase.database` | `database` | `postgres` | Postgres |
| `supabase.username` | `username` | `postgres` | Postgres |
| `supabase.password` | `password` | empty | Postgres |
| `supabase.ssl` | `ssl` | `true` | Postgres |
| `supabase.max-connections` | `maxConnections` | `10` | both |
| `supabase.connection-timeout` | `connectionTimeout` | `30s` | both |

Keep only the property group for the surface you enable:

```yaml title="resources/application.yaml"
supabase:
  # PostgREST surface
  url: https://<ref>.supabase.co
  anon-key: <anon-key>
  schema: public

  # Direct Postgres surface
  host: db.<ref>.supabase.co
  port: 5432
  database: postgres
  username: postgres
  password: <database-password>
  ssl: true

  # Shared
  max-connections: 10
  connection-timeout: 30s
```

`SupabaseConfig` is a `@ConfigurationProperty` class with prefix `supabase`.
The configuration-property processor converts each value to its field type, so
`supabase.connection-timeout` accepts `500ms`, `30s`, `10m`, `2h`, `1d`, the
clock forms `1:30` and `1:30:45.500`, a bare number of seconds, or ISO-8601 such
as `PT30S`. A malformed duration fails startup with a
`ConversionFailedException` instead of silently using the default.

`SupabaseAutoConfiguration` registers the surfaces from properties:

- the Postgres `ConnectionFactory` requires `supabase.host` and
  `supabase.database`;
- the PostgREST gateway, client and `ConnectionFactory` require
  `supabase.url` and `supabase.anon-key`;
- the shared `SupabaseConfig` pod always exists, and every client pod backs off
  when you declare your own pod of the same contract type.

Jetleaf Data expects at most one `ConnectionFactory` pod, so enable one
Supabase surface per application through properties. The full property
reference lives at [Data configuration reference](../configuration.md).

## The direct Postgres surface

`SupabasePostgresDatabaseClient` is a `DatabaseClient` over one Postgres
`Session`. It runs SQL, translates driver results into `QueryResult` rows, and
translates driver errors into Jetleaf Data exceptions.

### Connection factories and pooling

`SupabasePostgresConnectionFactory` is a bounded lease pool:

- it keeps idle `Connection`s and opens new ones up to `maxConnections`;
- callers beyond the ceiling wait FIFO, up to `connectionTimeout`, then fail
  with `DataAccessResourceFailureException`;
- a lease is a `PooledConnection`; closing it returns the connection to the
  factory;
- a lease closed with an unfinished transaction is discarded, because the
  rollback may have left the session in an error state;
- after `close`, `getConnection` throws `IllegalStateException`.

The factory accepts an optional `opener` (`SupabasePostgresConnectionOpener`)
for authentication schemes the `postgres` package cannot express, such as
rotating IAM tokens, and an optional `clientFactory` that creates the client
for each leased session. Auto-configuration registers
`DefaultSupabasePostgresDatabaseClientFactory` unless you provide your own
`SupabasePostgresDatabaseClientFactory` pod.

### Endpoints

| Endpoint | Host | Port | User |
| --- | --- | --- | --- |
| Direct | `db.<ref>.supabase.co` | `5432` | `postgres` |
| Session pooler | `<region>.pooler.supabase.com` | `5432` | `postgres.<ref>` |
| Transaction pooler | `<region>.pooler.supabase.com` | `6543` | `postgres.<ref>` |

TLS is required by Supabase and is on by default (`ssl: true`). Set
`ssl: false` only against a local emulator.

:::caution
The transaction pooler on port `6543` does not keep session state between
statements. Prepared statements that span statements and `LISTEN`/`NOTIFY`
do not work there. Use the direct endpoint or the session pooler for those.
:::

### Providing the client

```dart title="lib/supabase_postgres_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_supabase/postgres.dart';

@Configuration()
class SupabasePostgresConfiguration {
  @Pod()
  SupabaseConfig supabaseConfig(
    @Value('#{supabase.host}') String host,
    @Value('#{supabase.database:postgres}') String database,
    @Value('#{supabase.username:postgres}') String username,
    @Value('#{supabase.password:}') String password,
  ) =>
      SupabaseConfig(
        host: host,
        database: database,
        username: username,
        password: password,
      );

  @Pod()
  SupabasePostgresConnectionFactory supabasePostgresConnectionFactory(
    SupabaseConfig config,
  ) =>
      SupabasePostgresConnectionFactory(config);
}
```

The `@Pod` method parameters are injected by type, and `@Value` reads the
properties. Declaring your own `SupabaseConfig` and `ConnectionFactory` makes
the Supabase auto-configuration for those types back off.

### Querying and transactions

Inject the connection factory into a service. A lease is the unit of work:
close it in a `finally` block so the connection returns to the pool.

```dart title="lib/accounts.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_supabase/postgres.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@Service()
class AccountService {
  AccountService(this._connections);

  final SupabasePostgresConnectionFactory _connections;

  Future<List<Map<String, Object?>>> activeAccounts() async {
    final lease = await _connections.getConnection();
    try {
      final result = await lease.query(
        r'SELECT id, email FROM accounts WHERE active = $1',
        parameters: [true],
      );
      return result.getRows();
    } finally {
      await lease.close();
    }
  }

  Future<void> transfer(int fromId, int toId, int cents) async {
    final lease = await _connections.getConnection();
    try {
      await lease.setIsolationLevel(Isolation.serializable);
      await lease.beginTransaction();
      try {
        await lease.execute(
          r'UPDATE accounts SET balance = balance - $1 WHERE id = $2',
          parameters: [cents, fromId],
        );
        await lease.createSavepoint('after_debit');
        await lease.execute(
          r'UPDATE accounts SET balance = balance + $1 WHERE id = $2',
          parameters: [cents, toId],
        );
        await lease.commitTransaction();
      } on Object {
        await lease.rollbackTransaction();
        rethrow;
      }
    } finally {
      await lease.close();
    }
  }
}

@RestController('/accounts')
class AccountController {
  AccountController(this._accounts);

  final AccountService _accounts;

  @GetMapping()
  Future<List<Map<String, Object?>>> active() => _accounts.activeAccounts();

  @PostMapping(path: '/transfer')
  Future<void> transfer(@RequestBody() Map<String, Object?> body) async {
    await _accounts.transfer(
      body['from'] as int,
      body['to'] as int,
      body['cents'] as int,
    );
  }
}
```

Parameters use Postgres positional placeholders (`$1`, `$2`) and are forwarded
unchanged. When the server cannot infer a placeholder's type, cast it in the
statement (`$1::int`) or bind a `TypedValue` from
`package:postgres/postgres.dart`.

`execute` returns the affected-row count, `query` returns the rows, and
`getLastInsertId` reports the integer key of an `INSERT ... RETURNING id`
result.

Transactions exist only on the Postgres surface. The client emits `BEGIN`,
`COMMIT` and `ROLLBACK`, supports isolation levels and read-only hints, and
supports savepoints. `setIsolationLevel` and `setReadOnly` apply to the next
transaction when one is not active, and to the current one when it is.
Savepoint names must match `[A-Za-z_][A-Za-z0-9_]*`. For declarative
`@Transactional` boundaries and propagation, see [Transactions](../transactions.md).

## The PostgREST surface

`SupabasePostgrestDatabaseClient` maps the Jetleaf document contract onto
PostgREST. A table is a document collection, a filter map is AND-combined
criteria, and a sort map is an `order` clause. `PostgrestGateway` is the
transport seam, and `SupabasePostgrestGateway` is the default implementation
over the `supabase` package's `PostgrestClient`.

### Providing the client

```dart title="lib/supabase_rest_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';

@Configuration()
class SupabaseRestConfiguration {
  @Pod()
  SupabaseConfig supabaseConfig(
    @Value('#{supabase.url}') String url,
    @Value('#{supabase.anon-key:}') String anonKey,
    @Value('#{supabase.schema:public}') String schema,
  ) =>
      SupabaseConfig(url: url, anonKey: anonKey, schema: schema);

  @Pod()
  PostgrestGateway postgrestGateway(SupabaseConfig config) =>
      SupabasePostgrestGateway(config);

  @Pod()
  SupabasePostgrestDatabaseClient supabasePostgrestDatabaseClient(
    PostgrestGateway gateway,
  ) =>
      SupabasePostgrestDatabaseClient(gateway);
}
```

Requests carry the project key as both the `apikey` header and a bearer token,
and the configured schema is selected per request. `getApiKey()` returns
`serviceKey` when it is set, otherwise `anonKey`. `getRestUrl()` appends
`/rest/v1` to the project URL and tolerates a trailing slash.

`SupabasePostgrestConnectionFactory` exposes the same client through the
`ConnectionFactory` seam so auto-configuration can wire PostgREST like a SQL
driver. It does not pool: HTTP is stateless, every lease shares one client, and
closing a lease only resets its bookkeeping.

### CRUD through a service

```dart title="lib/todos.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

class TodoDraft {
  TodoDraft({required this.title});

  final String title;

  static TodoDraft fromJson(Map<String, dynamic> json) =>
      TodoDraft(title: json['title'] as String);

  Map<String, dynamic> toJson() => {'title': title};
}

@Service()
class TodoService {
  TodoService(this._todos);

  final SupabasePostgrestDatabaseClient _todos;

  Future<List<Map<String, Object?>>> open({int limit = 20, int skip = 0}) =>
      _todos.findDocuments(
        'todos',
        {'done': false},
        sort: {'created_at': -1},
        limit: limit,
        skip: skip,
      );

  Future<int> pendingCount() =>
      _todos.countDocuments('todos', {'done': false});

  Future<Map<String, Object?>> add(String title) =>
      _todos.insertDocument('todos', {'title': title, 'done': false});

  Future<int> complete(int id) =>
      _todos.updateDocuments('todos', {'id': id}, {'done': true});
}

@RestController('/todos')
class TodoController {
  TodoController(this._todos);

  final TodoService _todos;

  @GetMapping()
  Future<List<Map<String, Object?>>> open() => _todos.open();

  @GetMapping(path: '/count')
  Future<int> pending() => _todos.pendingCount();

  @PostMapping()
  Future<Map<String, Object?>> add(@RequestBody() TodoDraft draft) =>
      _todos.add(draft.title);

  @PostMapping(path: '/{id}/complete')
  Future<int> complete(@PathVariable(value: 'id') int id) =>
      _todos.complete(id);
}
```

### Filtering and ordering

The filter encoder translates document criteria into PostgREST parameters.

| Jetleaf filter | PostgREST |
| --- | --- |
| `'name': 'Ada'` | `name=eq.Ada` |
| `'age': null` | `age=is.null` |
| `'tags': ['a', 'b']` | `tags=in.(a,b)` |
| `'age': {'$gte': 18}` | `age=gte.18` |
| `'age': {'$not': {'$eq': 5}}` | `age=not.eq.5` |
| `'name': {'$ilike': '%ada%'}` | `name=ilike.%ada%` |

Supported operators include `eq`, `neq`/`ne`, `gt`, `gte`, `lt`, `lte`,
`like`, `ilike`, `in`, `nin`, `is`, `contains`, `containedby`, `overlaps`,
`regex`, `iregex`, `search`, `match`, `imatch`, `fts` and `not`. Names are
case-insensitive and may be written with or without a leading `$`. One column
may carry several operators, producing repeated parameters.

Sort markers accept a positive number or `true` for ascending, a negative
number or `false` for descending, `'asc'`/`'ascending'`,
`'desc'`/`'descending'`, or a map with `direction` and an optional
`nullsFirst`. An offset without a limit is sent as a range ending at the
largest 32-bit integer, which PostgREST clamps to its configured row cap.

`insertDocument` returns the stored row. `updateDocuments` and
`deleteDocuments` return the number of rows the server echoed back, so Row
Level Security can make that number smaller than the rows that match your
filter.

### Count modes

`countDocuments` always asks PostgREST for an exact count. RPC calls choose a
mode:

| Mode | Header | Cost |
| --- | --- | --- |
| `PostgrestCountMode.none` | no count header | none |
| `PostgrestCountMode.exact` | `Prefer: count=exact` | a real `COUNT(*)` |
| `PostgrestCountMode.planned` | `Prefer: count=planned` | planner estimate |
| `PostgrestCountMode.estimated` | `Prefer: count=estimated` | mixed estimate |

The `count: true` argument is a compatibility shorthand for
`countMode: PostgrestCountMode.exact`; it applies only when `countMode` is
`none`. `rpcCount` is a convenience that requests an exact count by default and
returns the total instead of the whole result. A HEAD request has no body, so
arguments travel in the query string and complex `jsonb` arguments are better
sent with a normal POST.

:::warning
`exact` counts run `COUNT(*)` over the whole result and can be expensive on
large functions or tables. Prefer `planned` or `estimated` when an
approximation is enough.
:::

### RPC calls

Supabase exposes SQL functions at `POST /rest/v1/rpc/<function>`. The client
sends one JSON object of named arguments and returns the function's JSON result
as a `PostgrestRpcResult`. This service uses the PostgREST configuration and
client from the previous section.

```dart title="lib/reports.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@Service()
class ReportService {
  ReportService(this._client);

  final SupabasePostgrestDatabaseClient _client;

  Future<int?> openTodoCount(PostgrestCountMode mode) async =>
      (await _client.rpc('open_todos', countMode: mode)).getCount();

  Future<int?> openTodoCountFromHeader() async => (await _client.rpc(
        'open_todos',
        countMode: PostgrestCountMode.estimated,
        head: true,
      ))
          .getCount();

  Future<Object?> totalFor(int todoId) =>
      _client.rpcScalar('todo_total', parameters: {'todo_id': todoId});

  Future<List<Map<String, Object?>>> openTodos() =>
      _client.rpcRows('open_todos');

  Future<Object?> runProcedure(bool done) => _client.executeProcedure(
        'open_todos',
        namedParameters: {'done': done},
      );
}

@RestController('/reports')
class ReportController {
  ReportController(this._reports);

  final ReportService _reports;

  @GetMapping(path: '/open/exact')
  Future<int?> exact() => _reports.openTodoCount(PostgrestCountMode.exact);

  @GetMapping(path: '/open/planned')
  Future<int?> planned() => _reports.openTodoCount(PostgrestCountMode.planned);

  @GetMapping(path: '/open/estimated')
  Future<int?> estimated() =>
      _reports.openTodoCount(PostgrestCountMode.estimated);

  @GetMapping(path: '/todos')
  Future<List<Map<String, Object?>>> todos() => _reports.openTodos();

  @GetMapping(path: '/todos/{id}/total')
  Future<Object?> total(@PathVariable(value: 'id') int id) =>
      _reports.totalFor(id);
}
```

The result is classified by `PostgrestRpcShape`:

| Function returns | Shape | Accessor |
| --- | --- | --- |
| `void` or an empty body | `empty` | `isEmpty()` |
| a scalar (`int`, `text`, `bool`, JSON scalar) | `scalar` | `getScalar()` |
| one `json`/`jsonb` object | `row` | `getRow()` |
| `setof` a table type, or an array of objects | `rows` | `getRows()` |
| `setof` a scalar type, or an array of scalars | `valueList` | `getValues()` |

Typed accessors throw `IllegalStateException` when the payload has another
shape. `getAffectedRows()` derives a count from the payload, and
`getProcedureValue()` normalizes it for the procedure abstraction.

RPC options:

| Option | Effect |
| --- | --- |
| `countMode` | Requests a count; the total is in `getCount()`. |
| `count: true` | Shorthand for `exact` when `countMode` is `none`. |
| `head: true` | Sends HEAD; no payload, count from `Content-Range`. |
| `readOnly: true` | Sends GET, so PostgREST runs the function read-only. |

RPC binds arguments **by name**. They must match the SQL function's parameter
names, and overloaded functions are resolved by the names you send.
`executeProcedure` rejects positional `parameters` with an
`UnsupportedOperationException`; pass them in `namedParameters` instead.

Each `rpc` call is one HTTP request in its own transaction. There is no
transaction spanning calls, no out-parameter channel and no way to attach
filters, ordering or paging to the call: this API does not wrap RPC with
PostgREST query parameters. Put `LIMIT`/`OFFSET` and multi-step atomicity
inside a single SQL function.

### Building block: translating filters without a database

This snippet is standalone: it uses no container and no connection.

```dart title="lib/filter_preview.dart"
import 'package:jetleaf_data_supabase/postgrest.dart';

List<String> describeFilters(Map<String, Object?> filter) {
  const encoder = PostgrestFilterEncoder();
  return [
    for (final clause in encoder.encode(filter))
      '${clause.column}=${clause.toQueryValue()}',
  ];
}
```

## Error translation

Both surfaces translate driver and vendor errors into the `jetleaf_data`
exception hierarchy, so a raw vendor exception does not escape. The full
hierarchy is documented in [Data exceptions](../errors.md).

Direct Postgres maps SQLSTATE codes:

| SQLSTATE | Result |
| --- | --- |
| `23505` | `DuplicateKeyException` |
| `23502`, `23503`, `23514` | `DataAccessException` |
| `42P01`, `42703`, `42601` | `BadSqlGrammarException` |
| `40001`, `40P01` | `PessimisticLockingFailureException` |
| `57P01`, `08000`, `08001`, `08006` | `DataAccessResourceFailureException` |
| fatal or panic severity | `DataAccessResourceFailureException` |

PostgREST keeps Postgres SQLSTATE meaning and adds its own `PGRST` codes:

| Code | Result |
| --- | --- |
| `23505` | `DuplicateKeyException` |
| `23502`, `23503`, `23514` | `DataAccessException` |
| `42P01`, `42703`, `42601` | `BadSqlGrammarException` |
| `PGRST116` | `EmptyResultDataAccessException` |
| `PGRST301`, `PGRST302` | `DataAccessResourceFailureException` |

Unrecognized errors fall back to `DefaultDatabaseExceptionTranslator`.
Messages keep the statement and vendor text but never the bound parameter
values or request headers.

## Row Level Security and keys

PostgREST enforces Row Level Security for the role behind the key:

- The **anon** (publishable) key runs as the anonymous role and sees only what
  RLS policies allow.
- The **service** key bypasses RLS. It must never reach a client application.
- Function access is separate: grant `EXECUTE` only on the functions you
  intend to expose through RPC.

The direct Postgres surface connects as the database user you configure
(`postgres` or a pooler tenant user), so RLS is evaluated for that role rather
than for an API key. Keep policies meaningful for both paths if you use them.

## Capabilities and limitations

| Capability | Direct Postgres | PostgREST |
| --- | --- | --- |
| `supportsSql()` | `true` | `false` |
| `supportsDocuments()` | `false` | `true` |
| Transactions | yes | no-op methods |
| Isolation levels | yes | no |
| Savepoints | yes | no |
| Connection pooling | bounded pool | stateless, no pool |
| Stored procedures | through SQL | `rpc` and named parameters |

Other limits to plan around:

- **One surface per application** through auto-configuration, because only
  one `ConnectionFactory` pod is expected.
- **No PostgREST transactions.** `beginTransaction`, `commitTransaction`,
  `rollbackTransaction` and `setReadOnly` are inherited no-ops;
  `hasTransactionSupport()` is `false`. Isolation and savepoint calls throw
  `UnsupportedOperationException`.
- **PostgREST is not SQL.** `query` and `execute` throw
  `UnsupportedOperationException`.
- **`maxConnections` only bounds Postgres.** The PostgREST factory reports it,
  but HTTP requests are stateless and share one client.
- **RPC has no cross-call transaction.** Each call is its own request.
- **RPC has no filters, order or paging** in this API.
- **Exact counts can be expensive.**
- **The transaction pooler drops session state.**
- **Credentials are secrets.** `password`, `anonKey` and `serviceKey` are left
  out of validation messages, but you must still keep them out of logs.

## Testing

The package's test suite is offline. It covers configuration validation,
duration binding, dialect contribution, filter and sort translation, RPC
request and response handling over a fake HTTP transport, and Postgres row
mapping and transaction SQL over a fake `Session`.

For your own tests, the seams exist for fakes:

- implement `PostgrestGateway` to record clauses instead of making HTTP calls;
- inject a `PostgrestClient` with a fake `http.Client` through
  `SupabasePostgrestGateway(config, client: ...)`;
- pass a `SupabasePostgresConnectionOpener` to the Postgres factory to avoid
  opening a socket;
- replace the client through `SupabasePostgresDatabaseClientFactory` or
  `SupabasePostgrestConnectionFactory(config, client: ...)`.

Run the package tests with:

```sh
dart test
```

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `IllegalArgumentException` at startup | Missing `supabase.url`, key, schema, host, database or username, or an invalid port | Fill in the subset the surface needs |
| `ConversionFailedException` | Malformed `supabase.connection-timeout` | Use a form such as `30s`, `1:30` or `PT30S` |
| Timed out waiting for a connection | Pool exhausted at `max-connections` | Raise the ceiling, shorten leases, or raise `connection-timeout` |
| `UnsupportedOperationException` from `query` | Running SQL on the PostgREST client | Use the direct Postgres surface |
| RPC returns function-not-found or ambiguity errors | Argument names do not match, or an overload is unclear | Send the exact parameter names the function declares |
| `getCount()` is `null` | No count mode was requested, or the server sent no `Content-Range` | Request a count mode |
| Rows missing under PostgREST | RLS policy or key role hides them | Review policies and which key you use |
| Prepared statements or `LISTEN` fail | You are on the transaction pooler, port `6543` | Use the direct endpoint or session pooler |
| Connection rejected | Wrong host, port, user, password, or TLS setting | Check the endpoint table and keep `ssl: true` for Supabase |
| Two `ConnectionFactory` pods conflict | Both surfaces are enabled | Enable one through properties and build the other client directly |

For the shared execution contracts see [Dialects, clients, and pooling](../dialects.md)
and [Data exceptions](../errors.md). For transaction semantics see
[Transactions](../transactions.md), and for the SQL driver this package pairs
with see [Postgres driver](./postgres.md).
