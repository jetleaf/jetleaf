---
title: SQL engine (jetleaf_data_sql)
description: "The relational engine layer of Jetleaf Data: SQL dialects, rendering, type mapping and migrations."
---

# SQL engine (`jetleaf_data_sql`)

`jetleaf_data_sql` is the relational engine layer of Jetleaf Data. You use it
when your application speaks SQL: it turns a `QueryCriteria` into SQL text with
bound parameters, derives DDL from `EntityMetadata`, maps Dart types to column
types, and supplies the SQL half of the migration subsystem.

:::note
This is a dialect and engine package, not a driver. It renders statements but
never opens a connection. A driver package supplies the `DatabaseClient` that
executes them.
:::

## Where it sits in the stack

```text
jetleaf_data_sql  →  jetleaf_data  →  jetleaf_core
```

`jetleaf_data` owns the engine-neutral contracts: `DatabaseDialect`,
`RenderedQuery`, `EntityMetadata`, repositories, paging, transactions and the
migration engine interfaces. `jetleaf_data_sql` imports them and adds the SQL
implementations. `jetleaf_data` never imports `jetleaf_data_sql`.

A driver sits above this package and depends on it:

```text
jetleaf_data_postgres_driver  →  jetleaf_data_sql  →  jetleaf_data  →  jetleaf_core
```

Three layers work together, and keeping them separate explains why the same
repository code runs on SQLite in a test and PostgreSQL in production:

| Layer | Decides | Example |
| --- | --- | --- |
| Data package | The programming model | `jetleaf_data_sql` |
| Dialect | Statement syntax | `PostgreSqlDialect` |
| Driver | Transport and connection lifetime | `jetleaf_data_postgres_driver` |

The [Drivers index](./index.md) compares the packages. For the adapters, see the
[PostgreSQL driver](./postgres_driver.md), the [MySQL driver](./mysql_driver.md)
and the [SQLite driver](./sqlite_driver.md).

## What it provides

| Area | Main types |
| --- | --- |
| SQL contract base | `SqlDialect`, `SqlParameterStyle`, `SqlTypeMapper` |
| Query rendering | `SqlQueryRendering`, `SqlRenderContext`, `Join`, `JoinPlan`, `InheritancePlan` |
| DDL | `SqlDdlSupport` and the `build*Query` helpers on `SqlDialect` |
| DML | `SqlDmlSupport`: `buildInsertQuery`, `buildUpdateQuery`, `buildDeleteQuery` and their explicit-column forms |
| Type mapping | `PostgresTypeMapper`, `MySqlTypeMapper`, `SqliteTypeMapper` |
| Engine dialects | `PostgreSqlDialect`, `MySqlDialect`, `SqliteDialect` |
| Dialect registration | `SqlDialectContributor`, the three per-engine contributors, `SqlDialectConfigurer` |
| SQL migrations | `SqlMigrationPlatform`, `SqlMigrationHistoryRepository`, `TableMigrationLockManager`, schema diff/generation/synchronization, `SqlInitRunner` |
| Auto-configuration | `SqlDialectAutoConfiguration`, `SqlMigrationAutoConfiguration` |

### The SQL contract

`SqlDialect` extends `DatabaseDialect` and is the contract every relational
engine implements. It adds:

- `getParameterStyle()` returning a `SqlParameterStyle`;
- `supportsReturning()` for `INSERT ... RETURNING`;
- `supportsCreateIndexIfNotExists()`;
- `getUnboundedLimitLiteral()` for engines that require a `LIMIT` with `OFFSET`;
- `hasInlineAutoIncrementPrimaryKey()`, for engines that declare the key inline;
- `supportsAlterColumn()`;
- `escapeIdentifier(String)`, `escapeStringLiteral(String)`, `getPlaceholder(int)`
  and `placeholderAt(int)`;
- `getTypeMapper()` returning a `SqlTypeMapper`;
- the DDL builders;
- `renderQuery(QueryCriteria)` returning a `RenderedQuery`.

`SqlParameterStyle` has two values:

| Value | Placeholders | Engines |
| --- | --- | --- |
| `questionMark` | `?` | MySQL, MariaDB, SQLite |
| `dollarNumbered` | `$1`, `$2`, ... | PostgreSQL, CockroachDB |

### Rendering, DDL and DML

`AbstractSqlDialect` assembles the contract from three mixins:

- `SqlQueryRendering` renders criteria: select, count, exists, delete, joins,
  predicates, ordering, paging and locking.
- `SqlDdlSupport` renders tables, columns, indexes and `ALTER TABLE` statements.
- `SqlDmlSupport` renders `INSERT`, `UPDATE` and `DELETE` with placeholders.

`SqlRenderContext`, `Join` and `JoinPlan` are the values shared by the renderer
and the row mapper. `InheritancePlan` plans queries across `singleTable`,
`joined` and `tablePerClass` hierarchies.

### Engine dialects

| Dialect | Placeholders | Identifiers | Auto increment | `RETURNING` | `CREATE INDEX IF NOT EXISTS` |
| --- | --- | --- | --- | --- | --- |
| `PostgreSqlDialect` | `$1, $2…` | `"users"` | `BIGSERIAL` | Yes | Yes |
| `MySqlDialect` | `?` | `` `users` `` | `BIGINT AUTO_INCREMENT` | No | No |
| `SqliteDialect` | `?` | `"users"` | `INTEGER PRIMARY KEY AUTOINCREMENT` | Yes | Yes |

`PostgreSqlDialect` also serves CockroachDB. `MySqlDialect` serves MariaDB.
`SqliteDialect` reports `supportsAlterColumn() == false` and
`hasInlineAutoIncrementPrimaryKey() == true`.

Each dialect is a `const`-constructible, stateless descriptor that accepts an
optional metadata registry: `const PostgreSqlDialect([metadataRegistry])`.

### SQL migrations

The migration engine contracts stay in `jetleaf_data`. This package supplies:

| Area | Types |
| --- | --- |
| Platform | `SqlMigrationPlatform`, which creates the SQL history repository, table lock manager, entity migration generator and `schema.sql` / `data.sql` initialization |
| History and locking | `SqlMigrationHistoryRepository`, `TableMigrationLockManager` |
| Schema model | `SchemaSnapshot`, `SchemaTable`, `SchemaColumn`, `SchemaIndex` and their JSON round-trip |
| Diff and generation | `SchemaDiffer`, `DefaultSchemaDiffer`, `SchemaDiff`, `SchemaChange`, `SchemaGenerator`, `DefaultSchemaGenerator`, `MigrationScriptWriter`, `DefaultMigrationScriptWriter` |
| Synchronization | `SchemaSynchronizer`, `AutoSchemaSynchronizer`, `SchemaSynchronizerFactory`, `SchemaSynchronizationParticipant` |
| Initialization | `SqlInitProperties`, `SqlInitRunner`, `SqlScriptMigrationCallback` |
| Entity-driven generation | `EntityMigrationGenerator`, `GeneratedMigration`, `MigrationGenerator` |

`SqlMigrationAutoConfiguration` registers these collaborators as pods.

## When to use it

Add `jetleaf_data_sql` when:

- your application talks to a relational database through repositories or a
  `DatabaseClient`;
- you render SQL yourself, for example in a tool that generates DDL or a
  migration script from entity metadata;
- you extend the framework with a custom SQL engine by subclassing
  `AbstractSqlDialect`;
- you use the SQL migration platform, schema snapshot/diff tooling or
  `schema.sql` / `data.sql` initialization.

Do not add it for a document store. MongoDB has its own engine
(`jetleaf_data_mongo`); see [MongoDB](../mongodb.md).

## Installation

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_data: ^2.3.0
  jetleaf_data_sql: ^1.0.0
  jetleaf_data_postgres_driver: ^1.0.0
  jetleaf_web: ^2.1.2
```

```sh
dart pub get
```

Drop `jetleaf_web` if you do not expose HTTP endpoints, and swap the driver for
the one that matches your database. Import the narrowest data library that
fits. Every engine barrel re-exports `sql.dart`, so you rarely need more than
one data import.

| Import | Contents |
| --- | --- |
| `package:jetleaf_data_sql/jetleaf_data_sql.dart` | Everything below plus the SQL auto-configuration. |
| `package:jetleaf_data_sql/sql.dart` | SQL contracts, rendering, DDL/DML support and joins. |
| `package:jetleaf_data_sql/postgres.dart` | `PostgreSqlDialect`, `PostgresTypeMapper`, `SqlPostgresDialectContributor`. |
| `package:jetleaf_data_sql/mysql.dart` | `MySqlDialect`, `MySqlTypeMapper`, `SqlMySqlDialectContributor`. |
| `package:jetleaf_data_sql/sqlite.dart` | `SqliteDialect`, `SqliteTypeMapper`, `SqlSqliteDialectContributor`. |
| `package:jetleaf_data_sql/migration.dart` | SQL migration, schema and initialization support. |
| `package:jetleaf_data_sql/jetleaf_data.dart` | Re-export of the core data API only. |

## A complete application

The rest of the SQL sections refer to this application. It wires the SQL layer
with a `@Configuration` class, injects the dialect into a `@Service`, exposes a
controller, and boots through `JetleafApplication.run`. The migration section
adds one CLI job to the same application.

```dart title="lib/application.dart"
import 'package:jetleaf/jetleaf.dart';

/// Marks the root application and enables component scanning.
@JetleafApplicationStarter()
class Application {}
```

```dart title="lib/data_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/migration.dart';
import 'package:jetleaf_data_sql/postgres.dart';

/// Provides the SQL engine pieces the application injects.
@Configuration()
class DataConfiguration {
  /// The dialect repositories and schema tooling render through.
  @Pod()
  DatabaseDialect databaseDialect() => const PostgreSqlDialect();

  /// A bounded pool over the driver's connection factory.
  @Pod()
  ConnectionPool connectionPool(ConnectionFactory connectionFactory) =>
      DefaultConnectionPool(
        clientFactory: () async => connectionFactory.getConnection(),
        configuration: const PoolConfiguration(maxConnections: 10),
      );

  /// The relational half of the migration subsystem.
  @Pod()
  MigrationPlatform migrationPlatform(SqlInitProperties initProperties) =>
      SqlMigrationPlatform(initProperties: initProperties);
}
```

The `ConnectionFactory` comes from the driver auto-configuration; the example
uses `jetleaf_data_postgres_driver`. The `SqlInitProperties` pod is bound from
`jetleaf.data.sql.init.*`.

```dart title="lib/user.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  @Column(name: 'active')
  bool active = true;

  @DataVersion()
  int version = 0;
}
```

```dart title="lib/user_schema_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sql.dart';

import 'user.dart';

@Service()
class UserSchemaService {
  final SqlDialect _dialect;
  final EntityMetadataRegistry _metadata;

  UserSchemaService(DatabaseDialect dialect, this._metadata)
      : _dialect = dialect as SqlDialect;

  /// Renders the SELECT a repository would run for one email address.
  RenderedQuery renderByEmail(String email) => _dialect.renderQuery(
    QueryCriteria.select(
      metadata: _metadata.get<User>(),
      predicate: PartCriterion(
        const Part(property: 'email', operator: PartOperator.equals),
      ),
      values: [email],
    ),
  );

  /// Renders the DDL and DML for the entity, without executing it.
  List<String> schemaStatements() {
    final metadata = _metadata.get<User>();
    return [
      _dialect.buildCreateTableQuery(metadata),
      for (final index in metadata.getIndexes())
        _dialect.buildCreateIndexQuery(metadata, index),
      _dialect.buildInsertQuery(metadata),
      _dialect.buildUpdateQuery(metadata),
      _dialect.buildDeleteQuery(metadata),
    ];
  }
}
```

```dart title="lib/user_controller.dart"
import 'package:jetleaf_web/jetleaf_web.dart';

import 'user_schema_service.dart';

@RestController('/api/users')
class UserController {
  final UserSchemaService _users;

  const UserController(this._users);

  @GetMapping(path: '/lookup')
  Map<String, Object?> lookup(@RequestParam(value: 'email') String email) {
    final rendered = _users.renderByEmail(email);
    return {
      'sql': rendered.getSql(),
      'parameters': rendered.getParameters(),
    };
  }

  @GetMapping(path: '/ddl')
  List<String> ddl() => _users.schemaStatements();
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/application.dart';

@JetleafEntry()
Future<void> main(List<String> args) async {
  await JetleafApplication.run(Application(), args);
}
```

```yaml title="resources/application.yaml"
jetleaf:
  data:
    ddl-auto: none
    migration:
      enabled: true
      mode: migrate
      locations: [db/migration]
    sql:
      init:
        mode: always
        data-locations: [db/init/data.sql]
    postgres:
      host: localhost
      database: app
```

Run `jl build` once so the AOT registry contains `User`, then `dart run
bin/main.dart`. The context starts, discovers the configuration, service and
controller, and `GET /api/users/ddl` returns the rendered statements.

## Rendering a query

`renderQuery` accepts a `QueryCriteria` and returns a `RenderedQuery` with
`getSql()` and `getParameters()`. A predicate tree, the ordered bind values and
optional sorting and paging describe the statement.

```dart title="lib/user_schema_service.dart (excerpt)"
RenderedQuery search(String email, bool active) => _dialect.renderQuery(
  QueryCriteria.select(
    metadata: _metadata.get<User>(),
    predicate: CompositeCriterion.and([
      PartCriterion(
        const Part(property: 'email', operator: PartOperator.endingWith),
      ),
      PartCriterion(
        const Part(property: 'active', operator: PartOperator.equals),
      ),
    ]),
    values: ['%$email', active],
    sort: Sort.by([SortOrder.desc('id')]),
    limit: 20,
    offset: 40,
  ),
);
```

PostgreSQL renders numbered placeholders; MySQL and SQLite render `?`. A
`QueryCriteria.delete` renders a `DELETE`, and the count and exists criteria
render their own shapes.

**Wildcards are the caller's job when you render directly.** Rendering does not
add `%` wildcards. For `endingWith`, `containing` and similar operators, the
repository parameter binder wraps the value before the dialect sees it. When you
render criteria yourself, pass the wildcards yourself, as the excerpt does.

## Rendering DDL and DML

The same metadata drives schema statements and write statements. Nothing is
executed; each method returns SQL text.

```dart title="lib/user_schema_service.dart (excerpt)"
List<String> schemaStatements() {
  final metadata = _metadata.get<User>();
  return [
    _dialect.buildCreateTableQuery(metadata),
    for (final index in metadata.getIndexes())
      _dialect.buildCreateIndexQuery(metadata, index),
    _dialect.buildInsertQuery(metadata),
    _dialect.buildUpdateQuery(metadata),
    _dialect.buildDeleteQuery(metadata),
  ];
}
```

`buildCreateTableQuery` emits `CREATE TABLE IF NOT EXISTS`, the escaped columns
and a primary key unless the dialect declares the key inline. `buildInsertQuery`
appends `RETURNING <id>` only when the dialect supports it and the entity has an
id column. `buildUpdateQuery` and `buildDeleteQuery` predicate on the id and,
when optimistic locking is enabled, the version column.

For hierarchies that store one entity across several tables, the explicit-column
entry points take the table split:

```dart title="lib/user_schema_service.dart (excerpt)"
String insertProfileRow(EntityMetadata<dynamic> metadata) =>
    _dialect.buildInsertQueryFor(
      metadata,
      metadata.getInsertColumns(),
      tableOverride: 'users_profile',
    );
```

`buildUpdateQueryFor` and `buildDeleteQueryFor` mirror it, with required
`whereColumns`.

## Using a dialect outside the container

You do not need an application context to exercise a dialect in a unit test or
a small tool. This is an extension and testing convenience, not the normal
application path; the sections above show how an application obtains its
dialect.

```dart title="test/postgres_dialect_test.dart"
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:test/test.dart';

void main() {
  test('reports the PostgreSQL placeholder and quoting rules', () {
    const dialect = PostgreSqlDialect();

    expect(dialect.getName(), 'postgresql');
    expect(dialect.getParameterStyle(), SqlParameterStyle.dollarNumbered);
    expect(dialect.placeholderAt(0), r'$1');
    expect(dialect.placeholderAt(1), r'$2');
    expect(dialect.escapeIdentifier('a"b'), '"a""b"');
    expect(dialect.getUnboundedLimitLiteral(), 'ALL');
  });
}
```

Switch to `MySqlDialect` or `SqliteDialect` and the same calls report `?`
placeholders, backtick or double-quote identifiers, and a different unbounded
`LIMIT` literal.

## How it pairs with drivers

The driver package owns the connection; this package owns the SQL. In an
application the pairing looks like this:

1. The driver supplies a `DatabaseClient` or a `ConnectionPool`.
2. The driver's dialect contributor registers the matching dialect with the
   `DialectRegistry`.
3. The repository context resolves a `DatabaseDialect` pod and renders through
   it.
4. `jetleaf_data_sql`'s migration platform supplies history, locking and schema
   tooling for any registered `SqlDialect`.

The SQL auto-configuration registers `SqlDialectContributor`, which contributes
the PostgreSQL, MySQL/MariaDB and SQLite contributors in that order. A driver
package contributes its own dialect registration as well, so you should import
the driver for your database and let it register the dialect.

| Backend | Dialect | Driver package |
| --- | --- | --- |
| PostgreSQL | `PostgreSqlDialect` | [`jetleaf_data_postgres_driver`](./postgres_driver.md) |
| MySQL or MariaDB | `MySqlDialect` | [`jetleaf_data_mysql_driver`](./mysql_driver.md) |
| SQLite | `SqliteDialect` | [`jetleaf_data_sqlite_driver`](./sqlite_driver.md) |

Registering the dialect is not optional. When no `DatabaseDialect` pod exists,
the repository factory falls back to `SqliteDialect` and schema synchronization
is skipped, so a PostgreSQL application can quietly behave like SQLite. See
[Dialects, clients, and pooling](../dialects.md) for the client and pool
contracts.

## Type mapping

`SqlTypeMapper.getColumnType(ColumnMetadata)` is a template method. It inspects
the column descriptor and calls a hook that each engine overrides:

| Dart field type | PostgreSQL | MySQL | SQLite |
| --- | --- | --- | --- |
| `String` with length | `VARCHAR(n)` | `VARCHAR(n)` | `TEXT` |
| `String` without length | `TEXT` | `TEXT` | `TEXT` |
| `int` | `BIGINT` | `BIGINT` | `INTEGER` |
| `double` / `num` | `DOUBLE PRECISION` | `DOUBLE` | `REAL` |
| `double` / `num` with precision | `NUMERIC(p, s)` | `NUMERIC(p, s)` | `NUMERIC(p, s)` |
| `bool` | `BOOLEAN` | `TINYINT(1)` | `INTEGER` |
| `DateTime` | `TIMESTAMP WITH TIME ZONE` | `DATETIME(6)` | `TEXT` |
| `List`, `Map`, `Set` | `JSONB` | `JSON` | `TEXT` |
| `@Lob` text | `TEXT` | `TEXT` | `TEXT` |
| `@Lob` binary | `BYTEA` | `BLOB` | `BLOB` |
| Geometry | `geometry(Geometry, 4326)` | `GEOMETRY` | `TEXT` |
| Version column | `BIGINT` | `BIGINT` | `INTEGER` |
| Auto-increment id | `BIGSERIAL` | `BIGINT AUTO_INCREMENT` | `INTEGER PRIMARY KEY AUTOINCREMENT` |
| Anything else | `VARCHAR(255)` | `VARCHAR(255)` | `TEXT` |

SQLite uses type affinity rather than strict types. `bool` becomes `INTEGER`,
and `DateTime` and collections become `TEXT`; the converter registry restores
the Dart type when rows are read back.

The mapper has two jobs beyond DDL. `toColumnValue(value, column)` converts an
attribute for binding, and `fromColumnValue(value, column)` converts a raw
driver value back to the declared field type. Both pass `null` through and use
the `TypeConverterRegistry`.

## Dialect registration and extension points

### Register a custom dialect contributor

A `DialectContributor` is the extension point for name- and URL-based dialect
resolution. The `WorkshopDialect` below is a complete engine skeleton, and the
contributor registers it. This is an extension example: a real application
usually lets the driver register the dialect and only injects
`DatabaseDialect`.

```dart title="lib/workshop_dialect.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sql.dart';

final class WorkshopDialect extends AbstractSqlDialect {
  const WorkshopDialect([super.metadataRegistry]);

  @override
  String getName() => 'workshop';

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.questionMark;

  @override
  bool supportsReturning() => false;

  @override
  bool supportsCreateIndexIfNotExists() => true;

  @override
  String getUnboundedLimitLiteral() => '-1';

  @override
  SqlTypeMapper getTypeMapper() => WorkshopTypeMapper();

  @override
  String escapeIdentifier(String identifier) =>
      '`${identifier.replaceAll('`', '``')}`';

  @override
  String buildInspectColumnsQuery(EntityMetadata<dynamic> metadata) =>
      'PRAGMA table_info(${escapeIdentifier(metadata.getTableName())})';
}

final class WorkshopTypeMapper extends SqlTypeMapper {
  WorkshopTypeMapper([super.converters]);

  @override
  String getIntegerType() => 'INTEGER';

  @override
  String getBooleanType() => 'INTEGER';

  @override
  String getFloatingPointType() => 'REAL';

  @override
  String getDateTimeType() => 'TEXT';

  @override
  String getLargeTextType() => 'TEXT';

  @override
  String getAutoIncrementColumnType() =>
      'INTEGER PRIMARY KEY AUTOINCREMENT';
}

final class WorkshopDialectContributor implements DialectContributor {
  const WorkshopDialectContributor();

  @override
  String getName() => 'workshop';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    registry.register('workshop', WorkshopDialect.new);
    registry.registerUrlPattern(
      RegExp('workshop', caseSensitive: false),
      'workshop',
    );
  }
}
```

```dart title="lib/workshop_registry.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sql.dart';

import 'workshop_dialect.dart';

ConfigurableDialectRegistry buildWorkshopRegistry() =>
    DefaultDialectRegistry.defaults(
      contributors: const [
        SqlDialectContributor(),
        WorkshopDialectContributor(),
      ],
    );
```

`buildWorkshopRegistry().getDialect('workshop')` resolves the new engine by
name, and `getDialectForUrl('workshop://localhost/app')` resolves it by URL.

`AbstractSqlDialect` is not `final`, so you inherit the rendering, DML, DDL and
join algorithms and override only what differs. A dialect can also override
`resolveInheritanceHierarchy` in `SqlQueryRendering` to change how hierarchy
members are found.

### Other extension points

You can replace each default below, usually by registering a pod of the same
type. The migration engine also accepts replacements through
`MigrationConfigurer`:

| Contract | Default |
| --- | --- |
| `DialectContributor` | `SqlDialectContributor` |
| `SchemaDiffer` | `DefaultSchemaDiffer` |
| `MigrationScriptWriter` | `DefaultMigrationScriptWriter` |
| `SchemaGenerator` | `DefaultSchemaGenerator` |
| `SchemaSynchronizerFactory` | `DefaultSchemaSynchronizerFactory` |
| `SchemaSnapshotRepository` | `FileSchemaSnapshotRepository` |
| `MigrationPlatform` | `SqlMigrationPlatform` |
| `MigrationHistoryRepository` | `SqlMigrationHistoryRepository` |
| `MigrationLockManager` | `TableMigrationLockManager` |

The auto-configurations use `@ConditionalOnMissingPod`, so a pod you register
wins over the default.

## Configuration properties

`jetleaf_data_sql` owns one configuration-properties class,
`SqlInitProperties`, bound from `jetleaf.data.sql.init`. Inject it into a
`@Configuration` method or a `@Service` constructor like any other pod.

| Property | Default | Effect |
| --- | --- | --- |
| `enabled` | `true` | Master switch for SQL initialization. |
| `mode` | `always` | `always`, `embedded` or `never`; `off` is an alias for `never`. |
| `schema-locations` | `[schema.sql]` | Schema scripts, run first. |
| `data-locations` | `[data.sql]` | Data scripts, run second. |
| `separator` | `;` | Kept for configuration compatibility; `SqlStatementSplitter` always splits on `;`. |
| `encoding` | `utf-8` | `utf-8`/`utf8`, `latin1`/`iso-8859-1` or `ascii`. |
| `continue-on-error` | `false` | Keep going after a failed statement. |
| `platform` | `null` | Prefer `<name>-<platform>.sql` when it exists. |
| `embedded-databases` | `[sqlite, h2, hsqldb, derby]` | Dialect names treated as embedded by `mode: embedded`. |

The rest of the configuration belongs to `jetleaf_data`: `jetleaf.data.ddl-auto`
and `jetleaf.data.migration.*`. They are listed in
[Data configuration](../configuration.md). Connection settings such as host,
port, credentials and pooling belong to the driver package, not here.

## Configuring migrations

At startup, the framework runs migrations before `ddl-auto` synchronization.
Choose one owner for the schema: migrations in production, `ddl-auto` in
development and tests. The `DataConfiguration` above already provides the
`SqlMigrationPlatform`, so the next two files join the same application.

```dart title="lib/user_migration_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Service()
class UserMigrationService {
  final ConnectionPool _pool;
  final DatabaseDialect _dialect;
  final MigrationPlatform _platform;

  UserMigrationService(this._pool, this._dialect, this._platform);

  Future<void> migrate() async {
    final connection = await _pool.getConnection();
    try {
      final runner = DefaultMigrationRunner(
        connection,
        _dialect,
        platform: _platform,
      );

      final result = await runner.migrate([
        SqlMigration(
          MigrationVersion.parse('V1__create_users'),
          const [
            'CREATE TABLE users ('
                'id BIGSERIAL PRIMARY KEY, '
                'email_address VARCHAR(320) NOT NULL UNIQUE, '
                'active BOOLEAN NOT NULL DEFAULT TRUE)',
          ],
        ),
      ]);

      print('applied: ${result.getApplied().length}');
      print('skipped: ${result.getSkipped().length}');
    } finally {
      await connection.close();
    }
  }
}
```

```dart title="lib/migration_job.dart"
import 'package:jetleaf/jetleaf.dart';

import 'user_migration_service.dart';

@Service()
class MigrationJob implements CommandLineRunner {
  final UserMigrationService _migrations;

  MigrationJob(this._migrations);

  @override
  Future<void> run(List<String> args) => _migrations.migrate();
}
```

`bin/main.dart` is unchanged: it starts the same application, and the
`CommandLineRunner` pod runs after the context is ready. The YAML also enables
the startup initializer, which already applies migrations before the repository
context is ready; the job below shows the same engine programmatically when you
need control over the run. Pick one path per deployment.

The SQL migration collaborators behave as follows:

- **History repository.** `SqlMigrationHistoryRepository` stores one row per
  migration in the history table (default `jetleaf_schema_migrations`). The
  original four columns are `version`, `description`, `checksum` and
  `applied_at`; `type`, `installed_by`, `execution_time` and `success` are added
  best-effort, so an older table keeps working.
- **Lock manager.** `TableMigrationLockManager` uses a single-row lock table
  (default `jetleaf_migration_lock`, lock name `MIGRATION`). Acquisition does
  not wait: it inserts the row or reports `false`, and the engine retries. A
  lock older than the timeout (30 minutes by default) is reclaimed, so a crashed
  instance cannot block forever.
- **Schema snapshot.** `FileSchemaSnapshotRepository` stores
  `jetleaf-schema-snapshot.json` under `generate-location` through the
  migration resource loader, so the snapshot can be committed beside the
  scripts.
- **Diff and generation.** `DefaultSchemaDiffer` compares snapshots
  deterministically and orders changes as create table, add/alter column, add
  index, drop index, drop column, drop table. `DefaultMigrationScriptWriter`
  renders each change through the dialect and emits `-- MANUAL REVIEW`
  comments for changes it cannot express portably. `EntityMigrationGenerator`
  turns the diff into a `SqlMigration` and persists the script and snapshot.
- **Synchronization.** `AutoSchemaSynchronizer` applies `ddl-auto` for
  `none`, `validate`, `update`, `create` and `create-drop`; `generate` is left
  to the migration engine.
- **Initialization.** `SqlInitRunner` executes `schema.sql` then `data.sql`
  after a successful migration run, gated by `SqlInitProperties.shouldRun`.
  `SqlScriptMigrationCallback` runs conventionally named scripts
  (`beforeMigrate.sql`, `afterMigrate.sql`, `beforeEachMigrate.sql`,
  `afterEachMigrate.sql`, `afterMigrateError.sql`) around a run.

The full migration model, modes, file naming, checksums and configuration keys
are in [Migrations and schema management](../migrations.md).

## Capabilities and limitations

- **No driver ships here.** The package renders statements; a `DatabaseClient`
  executes them.
- **Metadata must exist first.** The DDL and rendering APIs consume
  `EntityMetadata`. Annotation-driven metadata needs the AOT registry
  (`jl build`); offline code builds metadata with the public constructor
  instead.
- **Rendering does not add `%` wildcards.** Pass them yourself when you render
  criteria directly.
- **SQLite uses type affinity.** The declared type is loose; converters restore
  the Dart type on read.
- **`ddl-auto: update` only adds.** Schema synchronization never alters,
  renames or drops a column. Use migrations for those changes.
- **Joined and table-per-class bulk deletes are rejected.** A single-table
  `DELETE` cannot span a joined hierarchy or a table-per-class root, so the
  dialect throws `UnsupportedOperationException`. Delete entity instances so
  every table is handled, or use an explicit `@Query`. A table-per-class
  subclass delete is allowed.
- **Index creation can repeat.** When the dialect lacks
  `CREATE INDEX IF NOT EXISTS` (MySQL), a repeated synchronization can fail at
  the driver.
- **Generated `ADD COLUMN` statements are not always safe.** Adding a `NOT NULL`
  column without a default fails on a table that already has rows.

:::warning
Review generated migration scripts before applying them. Destructive changes
are refused by the generator unless `allow-destructive-changes` is `true`, but
additive changes can still fail on populated tables.
:::

Reads do not have the bulk-delete restriction: joined hierarchies join their
tables, a table-per-class root reads the `UNION ALL` source, and single-table
roots project the discriminator so rows hydrate the concrete subtype.

## Testing

```sh
dart test
```

The suite covers dialect rendering, DDL/DML generation, type mapping,
inheritance planning and the SQL migration smoke path. It needs no database
server, because it renders statements and compares text.

The package also ships an offline example:

```sh
dart run example/main.dart
```

It renders the same sample `User` mapping with PostgreSQL, MySQL/MariaDB and
SQLite and exits non-zero if a demo throws. Use it as a reference for the
metadata constructors when you write your own rendering tests.

In an application test, start the real context and call the service:

```dart title="test/user_schema_service_test.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/_jetleaf/main.dart' show registerGeneratedArtifacts;
import 'package:my_app/application.dart';
import 'package:my_app/user_schema_service.dart';
import 'package:test/test.dart';

void main() {
  late ConfigurableApplicationContext context;

  setUpAll(() async {
    final app = JetleafApplication(Application())
      ..setAotRegistrar(registerGeneratedArtifacts);
    context = (await app.create(['--server.port=0']))!;
  });

  tearDownAll(() => context.close());

  test('renders a parameterised select', () async {
    final service = await context.get<UserSchemaService>(
      Class<UserSchemaService>(),
    );
    final rendered = service.renderByEmail('ada@example.com');

    expect(rendered.getSql(), contains(r'$1'));
    expect(rendered.getParameters(), ['ada@example.com']);
  });
}
```

Run `jl build` first: the test imports the generated registrar so the context
knows about `User` and `UserSchemaService`. `JetleafApplication.create([...])`
starts the context without the `run` entry point, and `--server.port=0` binds an
ephemeral port so the test never collides with a running application. Inject by
type with `context.get<T>(Class<T>())`.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| Repositories behave like SQLite | No `DatabaseDialect` pod is registered | Register the dialect that matches your driver |
| Bind error or syntax error | Dialect and driver expect different placeholder styles | Use `PostgreSqlDialect` for `$n`, `MySqlDialect` or `SqliteDialect` for `?` |
| No SQL is generated for an entity | `EntityMetadata` is missing | Run `jl build`, or register metadata with `EntityMetadataRegistry` |
| `UnsupportedOperationException` on a bulk delete | The entity uses joined or table-per-class inheritance | Delete instances, or write an explicit `@Query` |
| An index already exists and creation fails | The engine lacks `CREATE INDEX IF NOT EXISTS` | Drop the index first, or tolerate the error |
| `ALTER COLUMN` is unavailable | SQLite has no in-place column alteration | Recreate the table, or use a migration with `-- MANUAL REVIEW` |
| Added `NOT NULL` column fails | The table already has rows and there is no default | Backfill first, or add the column as nullable |
| Wildcard search returns nothing | You rendered criteria directly without `%` | Add the wildcards to the bind value |
| Migration waits, then fails | Another instance holds the lock | Wait, or inspect and clear a stale lock row |
| Checksum mismatch on startup | An applied migration was edited | Restore it and add a new migration |
| Data disappeared after startup | `ddl-auto: create` or `create-drop` ran in production | Use `validate` or `none` and migrate |

For the surrounding model, read [Data overview](../overview.md),
[Dialects, clients, and pooling](../dialects.md), [Entities](../entities.md),
[Queries](../queries.md), [Repositories](../repositories.md),
[Transactions](../transactions.md) and
[Migrations and schema management](../migrations.md).
