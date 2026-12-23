---
title: Dialects, clients, and pooling
description: "Choose a SQL or document dialect, extend AbstractSqlDialect, implement DatabaseClient, and pool connections."
---

# Dialects, clients, and pooling

The data layer runs queries through a small set of infrastructure contracts:

- a **`DatabaseDialect`** that renders engine-specific queries and DDL;
- a **`DatabaseClient`** that executes them;
- a **`ConnectionFactory`/`ConnectionPool`** that supplies connections;
- a **`DatabaseTemplate`** that ties execution, row mapping and error
  translation together.

No engine package ships a database driver: your application or an integration
package supplies the `DatabaseClient` adapter.

## The execution path

A repository never talks to a socket. It asks the dialect to render a statement,
hands that to the client, and the client (often a pooled connection) executes
it. The dialect decides syntax, the client decides transport, and the pool
decides concurrency.

That separation is why the same repository code runs on SQLite in a test and
PostgreSQL in production: only the dialect and the client change.

## Where each piece lives

| Concern | Package |
| --- | --- |
| `DatabaseDialect`, `DocumentDialect`, `DatabaseClient`, pooling, `QueryResult` | `jetleaf_data` |
| `SqlDialect`, `AbstractSqlDialect`, SQL rendering, DDL/DML, `PostgreSqlDialect`, `MySqlDialect`, `SqliteDialect` | `jetleaf_data_sql` |
| `MongoDialect`, `AbstractDocumentDialect`, BSON type mapping | `jetleaf_data_mongo` |

Import a focused library so unrelated engines never enter your namespace:

```dart
// PostgreSQL application
import 'package:jetleaf_data_sql/postgres.dart';

// MySQL or MariaDB application
import 'package:jetleaf_data_sql/mysql.dart';

// SQLite application
import 'package:jetleaf_data_sql/sqlite.dart';

// MongoDB application
import 'package:jetleaf_data_mongo/mongo.dart';
```

Each dialect library also exports its `sql.dart` or `document.dart` contracts.
Import `package:jetleaf_data/jetleaf_data.dart` for the engine-agnostic
annotations, repositories, paging, transactions and migrations.

## The dialect hierarchy

```text
TypeMapper
  ├─ SqlTypeMapper          column DDL types and value conversion
  └─ DocumentTypeMapper     document field conversion

DatabaseDialect
  ├─ SqlDialect  →  AbstractSqlDialect
  │                   with SqlQueryRendering, SqlDmlSupport, SqlDdlSupport
  │                    ├─ PostgreSqlDialect
  │                    ├─ MySqlDialect
  │                    └─ SqliteDialect
  └─ DocumentDialect  →  AbstractDocumentDialect
                           └─ MongoDialect
```

- **`DatabaseDialect`** is the base contract: `getName()`, `isRelational()`,
  `escapeIdentifier`, `renderQuery(QueryCriteria)`, the insert/update/delete
  builders, the DDL builders, `getTypeMapper()` and `getMetadataRegistry()`.
- **`SqlDialect`** adds relational specifics: parameter style (`?` or `$n`),
  `supportsReturning()`, `supportsCreateIndexIfNotExists()`,
  `getUnboundedLimitLiteral()`, `hasInlineAutoIncrementPrimaryKey()`,
  `supportsAlterColumn()`, qualified table names, `placeholderAt` and the SQL
  DDL helpers.
- **`AbstractSqlDialect`** is the shared implementation. It composes three
  mixins:
  - `SqlQueryRendering` renders `SELECT`, predicates, sorting, paging, implicit
    joins and inheritance plans.
  - `SqlDmlSupport` renders `INSERT`, `UPDATE` and `DELETE`.
  - `SqlDdlSupport` renders `CREATE TABLE`, indexes, column alteration and
    introspection queries.
- **`DocumentDialect`** renders document filters and updates;
  `AbstractDocumentDialect` provides shared diagnostic rendering.

A custom SQL engine extends `AbstractSqlDialect` and overrides only what
differs:

```dart title="lib/cockroach_dialect.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/postgres.dart';

final class CockroachDbDialect extends AbstractSqlDialect {
  const CockroachDbDialect([super.metadataRegistry]);

  @override
  String getName() => 'cockroachdb';

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.dollarNumbered;

  @override
  bool supportsReturning() => true;

  @override
  bool supportsCreateIndexIfNotExists() => true;

  @override
  String getUnboundedLimitLiteral() => 'ALL';

  @override
  SqlTypeMapper getTypeMapper() => PostgresTypeMapper();
}
```

## Built-in dialects

| Dialect class | Library | Placeholders | Identifiers | Auto increment | `RETURNING` |
| --- | --- | --- | --- | --- | --- |
| `PostgreSqlDialect` | `postgres.dart` | `$1, $2…` | `"users"` | `BIGSERIAL` | Yes |
| `MySqlDialect` | `mysql.dart` | `?` | `` `users` `` | `BIGINT AUTO_INCREMENT` | No |
| `SqliteDialect` | `sqlite.dart` | `?` | `"users"` | `INTEGER PRIMARY KEY AUTOINCREMENT` | Yes |
| `MongoDialect` | `mongo.dart` | Document filters | Collection names | — | — |

SQLite does not support `ALTER COLUMN`, so `supportsAlterColumn()` returns
`false` there and generation emits a `-- MANUAL REVIEW` statement instead of
silently doing nothing.

`renderQuery` returns a `RenderedQuery` with `getSql()`, `getParameters()`,
`getDocument()`, `hasParameters()` and `hasDocument()`. For a document dialect
`getDocument()` is the executable filter and `getSql()` is a diagnostic,
shell-style string.

## Type mapping

`SqlTypeMapper.getColumnType(ColumnMetadata)` is a template method. The base
decides by Dart type and calls hooks that each dialect overrides:

| Field type | Hook | PostgreSQL | MySQL | SQLite |
| --- | --- | --- | --- | --- |
| `String` | `getStringType(length)` | `VARCHAR(n)` / `TEXT` | `VARCHAR(n)` / `TEXT` | `TEXT` |
| `int` | `getIntegerType()` | `BIGINT` | `BIGINT` | `INTEGER` |
| `double`/`num` | `getDecimalType` / `getFloatingPointType()` | `NUMERIC` / `DOUBLE PRECISION` | `NUMERIC` / `DOUBLE` | `REAL` |
| `bool` | `getBooleanType()` | `BOOLEAN` | `TINYINT(1)` | `INTEGER` |
| `DateTime` | `getDateTimeType()` | `TIMESTAMP WITH TIME ZONE` | `DATETIME(6)` | `TEXT` |
| `List`, `Map`, `Set` | `getJsonType()` | `JSONB` | `JSON` | `TEXT` |
| anything else | `getDefaultType()` | `VARCHAR(255)` | `VARCHAR(255)` | `TEXT` |

`getVersionColumnType()` (default `BIGINT`), `getAutoIncrementColumnType()` and
`getLargeTextType()` complete the set. A new engine subclasses `SqlTypeMapper`
and overrides only the hooks it needs.

`DocumentTypeMapper` converts values to and from document representations
through the `TypeConverterRegistry`.

## The dialect registry

`DefaultDialectRegistry` is a synchronized name-to-factory map with optional URL
patterns and a default name. In `jetleaf_data` alone it starts empty:
`DefaultDialectRegistry.defaults()` registers nothing unless it is given
`DialectContributor`s. Engine packages supply those contributors, and
`SqlDialectConfigurer` (a `DataConfigurer`) registers the SQL dialects when an
application starts.

When the engine packages are active, these names resolve:

| Names | Dialect |
| --- | --- |
| `postgresql`, `postgres` | `PostgreSqlDialect` |
| `mysql`, `mariadb` | `MySqlDialect` |
| `sqlite` | `SqliteDialect` |
| `mongodb`, `mongo` | `MongoDialect` |

The read-only `DialectRegistry` contract offers `supports`, `getNames`,
`getDialect`, `get`, `getDialectForUrl`, `forUrl` and `getDefaultDialect`. The
`ConfigurableDialectRegistry` extends it with `register`, `registerDialect`,
`registerUrlPattern`, `setDefaultDialect`, `unregister` and `clear`.

```dart title="lib/dialects.dart"
final registry = DialectRegistry.getSharedInstance(); // DefaultDialectRegistry

final dialect = registry.getDialect('postgres');
final byUrl = registry.getDialectForUrl('jdbc:postgresql://localhost/app');

registry.register('cockroachdb', CockroachDbDialect.new);
registry.registerUrlPattern(RegExp(r'^cockroachdb://'), 'cockroachdb');
registry.setDefaultDialect('postgresql');
```

URL inference checks your registered patterns first, then the built-in
heuristics: `postgres` → PostgreSQL, `mysql`/`mariadb` → MySQL,
`sqlite`/`:memory:`/`file:` → SQLite, `mongo` → MongoDB. Anything else throws.

The registry is used for explicit name/URL lookups, by
`DataConfigurer.configureDialects`, and as a fallback for `DatabaseDialect`
resolution in migrations and schema synchronization. It is **not** how
repositories pick a dialect: `DefaultRepositoryContext` resolves a
`DatabaseDialect` pod, and when none is registered the repository factory calls
`RepositoryFactorySupport.getDefaultDialect()`, which asks the shared registry
for `sqlite`. With `jetleaf_data_sql` active that resolves to `SqliteDialect`,
which is the usual reason a PostgreSQL app behaves like SQLite. If no dialect is
registered at all, the lookup throws instead. Always register the dialect that
matches your driver as a pod.

## Introspection and DDL helpers

`SqlDialect` exposes the statements used by `SchemaGenerator`,
`AutoSchemaSynchronizer` and entity-driven migration generation:

| Method | Purpose |
| --- | --- |
| `buildCreateTableQuery(metadata)` | `CREATE TABLE IF NOT EXISTS` with columns and primary key. |
| `buildCreateIndexQuery(metadata, index)` | `CREATE [UNIQUE] INDEX [IF NOT EXISTS]`. |
| `buildDropTableQuery(metadata)` | `DROP TABLE IF EXISTS`. |
| `buildAddColumnQuery(metadata, column)` | `ALTER TABLE ... ADD COLUMN`. |
| `buildDropColumnQuery(metadata, column)` | `ALTER TABLE ... DROP COLUMN`. |
| `buildRenameColumnQuery(metadata, old, new)` | `ALTER TABLE ... RENAME COLUMN`. |
| `buildAlterColumnTypeQuery(metadata, column, type)` | Type change (MySQL overrides with `MODIFY COLUMN`). |
| `buildAlterColumnNullabilityQuery(metadata, column, nullable)` | `SET`/`DROP NOT NULL`. |
| `buildDropIndexQuery(metadata, index)` | `DROP INDEX`. |
| `buildInspectColumnsQuery(metadata)` | Existing column names (schema-qualified where the engine supports it). |
| `buildInspectIndexesQuery(metadata)` | Existing index names. |

## Implementing `DatabaseClient`

`DatabaseClient` composes four capability contracts:

```dart
abstract class DatabaseClient
    implements SqlCapableClient, DocumentCapableClient, TransactionCapableClient, CloseableClient
```

| Capability | Members |
| --- | --- |
| `SqlCapableClient` | `supportsSql()`, `query`, `execute`, `getLastInsertId`, `lastInsertId` |
| `DocumentCapableClient` | `supportsDocuments()`, `insertDocument`, `updateDocuments`, `deleteDocuments`, `findDocuments`, `countDocuments` |
| `TransactionCapableClient` | `beginTransaction`, `commitTransaction`, `rollbackTransaction`, `setReadOnly`, `supportsIsolationLevels`, `setIsolationLevel`, `supportsSavepoints`, `createSavepoint`, `rollbackToSavepoint`, `releaseSavepoint` |
| `CloseableClient` | `close` |

Implement the members your driver supports and inherit no-op defaults for the
rest:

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
    return await _runUpdate(sql, parameters);
  }

  @override
  Future<void> beginTransaction() => _begin();

  @override
  Future<void> commitTransaction() => _commit();

  @override
  Future<void> rollbackTransaction() => _rollback();

  @override
  Future<void> setReadOnly(bool readOnly) => _setReadOnly(readOnly);

  @override
  bool supportsIsolationLevels() => true;

  @override
  Future<void> setIsolationLevel(Isolation isolation) => _setIsolation(isolation);

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) => _savepoint(name);

  @override
  Future<void> rollbackToSavepoint(String name) => _rollbackTo(name);

  @override
  Future<void> releaseSavepoint(String name) => _release(name);
}
```

`QueryResult` wraps rows (each a `Map<String, Object?>`), affected rows and
total rows. Use `getRows()`, `getAffectedRows()`, `getTotalRows()`, `isEmpty()`,
`isNotEmpty()`, `getLength()`, `getFirst()`, `getSingle()`, or the constructors
`QueryResult.fromRows`, `QueryResult.affected` and `QueryResult.empty`.

`RowMapper<T>` maps one row to one object; `EntityRowMapper<T>` does it
reflectively through entity metadata and the type converters.

## Connection pooling

`AbstractConnectionPool` owns the algorithm and `DefaultConnectionPool` is the
concrete implementation. A pool implements `ConfigurableConnectionPool`, which
is a `ConnectionFactory`: checkouts return a `PooledConnection` (a
`DatabaseClient` lease) that you close to return it.

```dart title="lib/data_config.dart"
final pool = DefaultConnectionPool(
  clientFactory: () async => PgDatabaseClient(await openConnection()),
  configuration: const PoolConfiguration(
    maxConnections: 20,
    minIdle: 2,
    connectionTimeout: Duration(seconds: 10),
    idleTimeout: Duration(minutes: 10),
    maxLifetime: Duration(minutes: 30),
    leakDetectionThreshold: Duration(minutes: 1),
    validateOnCheckout: true,
    validationQuery: 'SELECT 1',
  ),
);
```

| Option | Default | Description |
| --- | --- | --- |
| `maxConnections` | `10` | Maximum physical connections. |
| `minIdle` | `0` | Idle connections the pool tries to keep. |
| `connectionTimeout` | `30s` | Maximum wait for a connection before `CannotGetDatabaseConnectionException`. |
| `idleTimeout` | `10m` | Idle connection retirement. `0` disables. |
| `maxLifetime` | `30m` | Physical connection retirement. `0` disables. |
| `leakDetectionThreshold` | `0` (off) | Report leases held longer than this. |
| `validateOnCheckout` | `true` | Validate idle connections before handing them out. |
| `validationQuery` | `SELECT 1` | Probe statement for validation. |

Behavior:

- Checkouts beyond capacity wait up to `connectionTimeout`, then fail with
  `CannotGetDatabaseConnectionException`. Capacity is reserved before opening a
  connection, so concurrent checkouts never exceed `maxConnections`.
- A `PooledConnection` delegates client operations to its underlying
  connection. Closing it rolls back an uncommitted transaction, resets session
  state, and returns the connection to the pool.
- Idle connections are validated on checkout when enabled, reused LIFO, and
  evicted when they exceed `idleTimeout` or `maxLifetime`.
- Waiting checkouts are queued FIFO. A waiter that times out is cancelled, so it
  cannot steal the next released connection.
- `getActiveCount()`, `getIdleCount()`, `getLiveCount()`, `isClosed()`,
  `validate()` and `getLeakedConnections()` expose the pool. `setConfiguration`,
  `setMaxConnections`, `setConnectionTimeout` and `setValidateOnCheckout`
  reconfigure it.
- `close()` closes immediately; `closeGracefully(drainTimeout)` waits for
  active leases first. The pool is a `DisposablePod`, so it closes with the
  application context.

A repository factory accepts a pool through `RepositoryFactorySupport(pool: ...)`
and wraps it in a leasing client when needed.

`ConnectionPoolFactory` is a pod, so an application can replace the pool
implementation:

```dart
final pool = poolFactory.create(
  clientFactory: () async => await driver.open(),
  configuration: const PoolConfiguration(maxConnections: 16),
);
```

### Sizing a pool

`maxConnections` is per pool instance, not per process or database. Total
connections are `maxConnections` × pools × application instances. Keep that
below the database limit and leave headroom for migrations and admin sessions.

`connectionTimeout` is the backpressure signal. If checkouts time out, the
transaction is too long or the pool is too small. Fix the first before raising
the second.

`requiresNew` and `nested` need a second connection while an outer transaction
is active; give the pool at least two.

## `DatabaseTemplate`

`DatabaseTemplate` is the high-level execution helper: parameter binding, row
mapping, cardinality checks and error translation.

```dart title="lib/user_dao.dart"
final template = DatabaseTemplate(client);

final users = await template.query(
  'SELECT * FROM users WHERE active = ?',
  parameters: [true],
  rowMapper: const UserRowMapper(),
);

final user = await template.queryForObject(
  'SELECT * FROM users WHERE id = ?',
  parameters: [id],
  rowMapper: const UserRowMapper(),
  required: true,
);

final updated = await template.update(
  'UPDATE users SET active = ? WHERE id = ?',
  parameters: [false, id],
);
```

`queryForObject` throws `IncorrectResultSizeDataAccessException` when more than
one row matches and `EmptyResultDataAccessException` when `required` is true and
nothing matches.

`DatabaseExceptionTranslator` maps driver errors to the Jetleaf exception
model. The default passes `DataAccessException` through, maps timeouts to
`QueryTimeoutException`, duplicate/unique errors to `DuplicateKeyException`,
syntax/unknown table-column errors to `BadSqlGrammarException`, and connection
failures to `DataAccessResourceFailureException`. Drivers with structured error
codes should register their own translator pod.

## Read/write routing

When an application has separate primary and replica clients,
`ReadWriteRoutingDatabaseClient` sends reads to replicas and writes to the
primary. `StatementClassifier` decides the route from the statement text, and
`ReplicaSelection` chooses among replicas.

## Configuring data with `DataConfigurer`

Register a `DataConfigurer` subclass as a pod to customize engine wiring at
startup:

```dart title="lib/data_config.dart"
@Configuration()
class DataSetup extends DataConfigurer {
  @override
  void configureDialects(ConfigurableDialectRegistry registry) {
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

Match the dialect to the engine your `DatabaseClient` talks to. Use the
placeholder style the driver expects. In tests, `SqliteDialect` over an
in-memory driver gives fast, isolated persistence tests; production can target
PostgreSQL or MySQL with the same repository code.

## A complete application

```dart title="lib/user_row_mapper.dart"
final class UserRowMapper implements RowMapper<UserRow> {
  const UserRowMapper();

  @override
  UserRow mapRow(Map<String, Object?> row) => UserRow(
        id: row['id'] as int?,
        email: row['email_address'] as String? ?? '',
      );
}

final class UserRow {
  const UserRow({this.id, required this.email});

  final int? id;
  final String email;
}
```

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

@Configuration()
class DataConfig {
  @Pod()
  DatabaseDialect databaseDialect() => const SqliteDialect();

  @Pod()
  DatabaseClient databaseClient() => SqliteDatabaseClient.open(
        SqliteConnectionConfig.file('.jetleaf/app.sqlite'),
      );

  @Pod()
  DataConfigurer dataConfigurer() => const SqliteAliases();
}

/// Adds an extra name for the SQLite dialect in the shared registry.
final class SqliteAliases extends DataConfigurer {
  const SqliteAliases();

  @override
  void configureDialects(ConfigurableDialectRegistry registry) {
    registry.registerDialect(const SqliteDialect(), aliases: ['sqlite3']);
  }
}
```

```dart title="lib/user_dao.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import './user_row_mapper.dart';

@Service()
class UserDao {
  UserDao(this._client);

  final DatabaseClient _client;

  Future<List<UserRow>> all() {
    final template = DatabaseTemplate(_client);
    return template.query(
      'SELECT id, email_address FROM users',
      rowMapper: const UserRowMapper(),
    );
  }
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/user_dao.dart';

@JetleafApplicationStarter()
class ClientApplication implements CommandLineRunner {
  ClientApplication(this._dao);

  final UserDao _dao;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final rows = await _dao.all();
    print('rows: ${rows.length}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    ClientApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

The earlier dialect and client snippets are building blocks: they show one
contract at a time. This application wires the real ones together.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Repositories silently behave like SQLite | No `DatabaseDialect` pod registered | Register the dialect that matches the driver |
| Bind error or syntax error | Dialect does not match the client's placeholder style | Use the matching dialect |
| `CannotGetDatabaseConnectionException` | Pool exhausted or transactions are long | Shorten transactions, then raise the cap |
| Connections leak | A client was never returned | Close every `PooledConnection`; check transaction boundaries |
| `UnsupportedOperationException` on a document call | The `DatabaseClient` adapter does not implement the document operations | Override them in the adapter |
| `UnsupportedOperationException` on isolation/savepoint | The driver does not implement those members | Implement them or avoid the feature |
| Values of the wrong type | No type mapper or converter | Register a converter |

For the storage side see [Entities](./entities.md). For concurrency behavior see
[Transactions](./transactions.md).
