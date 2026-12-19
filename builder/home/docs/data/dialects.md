---
title: Dialects, clients, and pooling
description: Choose a SQL or document dialect, implement DatabaseClient, and pool connections safely with DefaultConnectionPool.
---

# Dialects, clients, and pooling

`jetleaf_data` runs queries through a small set of infrastructure contracts: a `DatabaseDialect` that renders engine-specific queries and DDL, a `DatabaseClient` that executes them, and a `ConnectionFactory`/pool that provides connections. The package ships four dialects but no database drivers: your application or an integration package supplies the `DatabaseClient` adapter.

## The execution path

A repository never talks to a socket. It asks the dialect to render a statement, hands that to the `DatabaseClient`, and the client, often a pooled connection, executes it. The dialect decides syntax, the client decides transport, and the pool decides concurrency.

That separation is why the same repository code runs on SQLite in a test and PostgreSQL in production: only the dialect and the client change.

## Dialect isolation

Concrete dialects are exported from dedicated libraries so unrelated engines never enter your import namespace:

```dart
// PostgreSQL application
import 'package:jetleaf_data/postgres.dart';

// MySQL or MariaDB application
import 'package:jetleaf_data/mysql.dart';

// SQLite application
import 'package:jetleaf_data/sqlite.dart';

// MongoDB application
import 'package:jetleaf_data/mongo.dart';
```

Each dialect library also exports `sql.dart` or `document.dart` for the relevant base contracts. Import `jetleaf_data.dart` for the engine-agnostic annotations, repositories, paging, transactions, and migrations.

## Built-in dialects

| Dialect class | Library | Placeholders | Identifiers | Auto increment | `RETURNING` |
| --- | --- | --- | --- | --- | --- |
| `PostgreSqlDialect` | `postgres.dart` | `$1, $2…` | `"users"` | `BIGSERIAL` | Yes |
| `MySqlDialect` | `mysql.dart` | `?` | `` `users` `` | `BIGINT AUTO_INCREMENT` | No |
| `SqliteDialect` | `sqlite.dart` | `?` | `"users"` | `INTEGER PRIMARY KEY AUTOINCREMENT` | Yes |
| `MongoDialect` | `mongo.dart` | Document filters | Collection names | — | — |

Each dialect also has a matching type mapper (`PostgresTypeMapper`, `MySqlTypeMapper`, `SqliteTypeMapper`, `MongoTypeMapper`) that maps Dart types to engine column or document types.

Shared dialect contracts:

- `DatabaseDialect` - the base contract: `getName()`, `isRelational()`, identifier escaping, `renderQuery(QueryCriteria)`, select/insert/update/delete builders, the DDL builders (`buildCreateTableQuery`, `buildCreateIndexQuery`, `buildDropTableQuery`), and `getTypeMapper()`.
- `SqlDialect` - relational specifics: parameter style (`?` or `$n`), `supportsReturning()`, `supportsCreateIndexIfNotExists()`, `getUnboundedLimitLiteral()`, `hasInlineAutoIncrementPrimaryKey()`, qualified table names, `buildAddColumnQuery`, `buildInspectColumnsQuery`, and the SQL type mapper.
- `DocumentDialect` - document rendering: `buildFilterDocument`, `buildSortDocument`, `buildInsertDocument`, `buildUpdateDocument`, `buildIdFilter`, plus the debug renderers `formatDebugDocument`/`debugDocument`.

`renderQuery` returns a `RenderedQuery` with `getSql()`, `getParameters()`, `getDocument()`, `hasParameters()` and `hasDocument()`. For a document dialect, `getDocument()` is the executable filter and `getSql()` is a diagnostic, shell-style string.

## The dialect registry

`DefaultDialectRegistry` is pre-configured with lazy factories under these names:

| Names | Dialect |
| --- | --- |
| `postgresql`, `postgres` | `PostgreSqlDialect` |
| `mysql`, `mariadb` | `MySqlDialect` |
| `sqlite` | `SqliteDialect` |
| `mongodb`, `mongo` | `MongoDialect` |

Resolve a dialect by name or URL, or register your own:

```dart title="lib/dialects.dart"
final registry = DialectRegistry.instance; // shared registry

final dialect = registry.getDialect('postgres');
final byUrl = registry.getDialectForUrl('jdbc:postgresql://localhost/app');

registry.register('cockroachdb', CockroachDbDialect.new);
```

When the `DefaultDialectRegistry` is constructed with `defaults()`, the built-in names are available. URL inference is case-insensitive substring matching: `postgres` → PostgreSQL, `mysql`/`mariadb` → MySQL, `sqlite`/`:memory:`/`file:` → SQLite, `mongo` → MongoDB; anything else throws.

The registry is used for explicit name/URL lookups and by `DataConfigurer.configureDialects`. It is **not** how repositories pick a dialect: `DefaultRepositoryContext` resolves a `DatabaseDialect` pod, and when none is registered it silently falls back to `SqliteDialect`. That silent fallback is the usual reason a PostgreSQL app behaves like SQLite, so always register the dialect as a pod.

## Implementing `DatabaseClient`

A `DatabaseClient` is the execution boundary used by repositories, migrations, and transaction management. Implement it to adapt a driver such as `postgres`, `mysql_client`, `sqlite3`, or a MongoDB driver:

```dart title="lib/pg_database_client.dart"
final class PgDatabaseClient extends DatabaseClient {
  PgDatabaseClient(this._connection);

  final Object _connection; // your driver's connection

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    final rows = await _runQuery(sql, parameters);
    return QueryResult.fromRows(rows);
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    final affected = await _runUpdate(sql, parameters);
    return affected;
  }

  // Override beginTransaction, commitTransaction, rollbackTransaction,
  // setReadOnly, and getLastInsertId when the driver supports them.
}
```

| Member | Purpose |
| --- | --- |
| `query(sql, {parameters})` | Run a statement returning rows as a `QueryResult`. |
| `execute(sql, {parameters})` | Run a mutation or DDL statement and return affected rows. |
| `supportsSql()` / `supportsDocuments()` | Declare what the client can do (defaults `true` / `false`). |
| `isValid([validationQuery = 'SELECT 1'])` | Probe the connection. |
| `beginTransaction()`, `commitTransaction()`, `rollbackTransaction()` | Transaction control. They are **no-ops by default**, not abstract, so a client that does not override them silently has no transactions. |
| `setReadOnly(bool)` | Request a read-only session where supported. |
| `getLastInsertId()` / `lastInsertId()` | Last generated numeric key. |
| `insertDocument(collection, document)` | Insert and return the stored document. |
| `updateDocuments(collection, filter, update)` | Update matching documents, returning the count. |
| `deleteDocuments(collection, filter)` | Delete matching documents, returning the count. |
| `findDocuments(collection, filter, {sort, limit, skip})` | Read matching documents. |
| `countDocuments(collection, filter)` | Count matching documents. |
| `close()` | Release resources. |

The document methods default to `UnsupportedOperationException`; override them in your adapter.

`QueryResult` wraps rows (each a `Map<String, Object?>`), affected rows, and total rows. Use `getRows()`, `getAffectedRows()`, `getTotalRows()`, `isEmpty()`, `isNotEmpty()`, `getLength()`, `getFirst()`, and `getSingle()`, or the constructors `QueryResult.fromRows`, `QueryResult.affected` and `QueryResult.empty`.

## Connection pooling

`DefaultConnectionPool` leases connections created by a `clientFactory` and bounds concurrency. It implements `ConfigurableConnectionPool`, which is a `ConnectionFactory`: checkouts return a `PooledConnection` (a `DatabaseClient` lease) that you close to return it to the pool.

```dart title="lib/data_config.dart"
final pool = DefaultConnectionPool(
  clientFactory: () async => PgDatabaseClient(await openConnection()),
  configuration: const PoolConfiguration(
    maxConnections: 20,
    connectionTimeout: Duration(seconds: 10),
    validateOnCheckout: true,
    validationQuery: 'SELECT 1',
  ),
);
```

`PoolConfiguration` options:

| Option | Default | Description |
| --- | --- | --- |
| `maxConnections` | `10` | Maximum physical connections the pool opens. |
| `connectionTimeout` | `30s` | Maximum wait for a connection before `CannotGetDatabaseConnectionException`. |
| `validateOnCheckout` | `true` | Validate idle connections before handing them out. |
| `validationQuery` | `SELECT 1` | Probe statement used for validation. |

Behavior:

- Checkouts beyond capacity wait up to `connectionTimeout`, then fail with `CannotGetDatabaseConnectionException`.
- A `PooledConnection` delegates all client operations to its underlying connection. When a lease returns to the pool, any transaction the lease started is rolled back.
- Idle connections are validated with `validationQuery` when they are checked out, and only when `validateOnCheckout` is true.
- Idle connections are reused LIFO, new connections are opened lazily, and waiting checkouts are queued FIFO.
- The pool exposes `getActiveCount()`, `getIdleCount()`, `getLiveCount()`, `isClosed()` and `validate()`, and can be reconfigured at runtime with `setConfiguration`, `setMaxConnections`, `setConnectionTimeout` and `setValidateOnCheckout`.
- The pool implements `DisposablePod`, so it drains and closes connections when the application shuts down.

Implementations can also provide their own `ConnectionFactory` or `ConnectionPool`. A pool is accepted where a `ConnectionFactory`/`ConnectionPool` is expected (for example `RepositoryFactorySupport.pool`), not where a `DatabaseClient` is expected; the repository factory wraps it in a leasing client when it needs one.

## Sizing a pool

`maxConnections` is a cap per pool instance, not per process and not per database. Total connections are `maxConnections` times the number of pools (and application instances). Keep that below the database limit, and leave headroom for migrations and admin sessions.

`connectionTimeout` is the backpressure signal. If checkouts time out, the transaction is too long or the pool is too small. Fix the first before raising the second.

## Configuring data with `DataConfigurer`

Register a `DataConfigurer` subclass as a pod to customize engine wiring at startup:

```dart title="lib/data_config.dart"
@Configuration()
class DataSetup extends DataConfigurer {
  @override
  void configureDialects(DialectRegistry registry) {
    registry.register('cockroachdb', CockroachDbDialect.new);
  }

  @override
  void configureTypeConverters(TypeConverterRegistry registry) {
    registry.register(const MoneyConverter());
  }

  @override
  void configureEntityMetadata(EntityMetadataRegistry registry) {
    // inspect or pre-register metadata
  }

  @override
  void configureRepositoryContext(ConfigurableRepositoryContext context) {
    // customize repository definitions
  }
}
```

## Choosing a dialect

| Engine | Dialect | Dart driver examples |
| --- | --- | --- |
| PostgreSQL | `PostgreSqlDialect` | `postgres` |
| MySQL / MariaDB | `MySqlDialect` | `mysql_client` |
| SQLite | `SqliteDialect` | `sqlite3` |
| MongoDB | `MongoDialect` | `mongo_dart` |


- Match the dialect to the engine your `DatabaseClient` talks to. The dialect renders SQL; the client executes it.
- Use the dialect that matches the driver's placeholder style so generated SQL binds parameters correctly.
- Import only the dialect library your application uses.
- In tests, `SqliteDialect` over an in-memory driver gives fast, isolated persistence tests; production can target PostgreSQL or MySQL with the same repository code.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Repositories silently behave like SQLite | No `DatabaseDialect` pod registered | Register the dialect that matches the driver |
| Bind error or syntax error | Dialect does not match the client's placeholder style | Use the matching dialect |
| `CannotGetDatabaseConnectionException` | Pool exhausted or transactions are long | Shorten transactions, then raise the cap |
| Connections leak | A client was never returned | Check transaction boundaries and pool leases |
| `UnsupportedOperationException` on a document call | The `DatabaseClient` adapter does not implement the document operations | Override them in your adapter |
| Values of the wrong type | No type mapper or converter | Register a converter |
| Tests touch a real database | Wrong profile or configuration | Run against in-memory SQLite |

For the storage side see [Entities](./entities.md). For concurrency behavior see [Transactions](./transactions.md).
