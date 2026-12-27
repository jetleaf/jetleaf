# Jetleaf Data SQL

[![pub package](https://img.shields.io/pub/v/jetleaf_data_sql.svg?logo=dart&logoColor=white)](https://pub.dev/packages/jetleaf_data_sql)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](https://github.com/jetleaf/jetleaf/blob/main/LICENSE)

The relational engine of Jetleaf Data: SQL dialect contracts, query, DDL and
DML rendering, type mapping for PostgreSQL, MySQL/MariaDB and SQLite, and the
SQL migration platform.

## Contents

- [What this package is](#what-this-package-is)
- [Package relationship](#package-relationship)
- [Installation](#installation)
- [Quick start](#quick-start)
- [Core concepts](#core-concepts)
- [Examples](#examples)
- [Caveats and limitations](#caveats-and-limitations)
- [Testing](#testing)
- [Resources](#resources)
- [License](#license)

## What this package is

`jetleaf_data_sql` implements the relational side of the `jetleaf_data`
contracts. It turns a `QueryCriteria` into SQL text with bound parameters,
derives DDL from `EntityMetadata`, maps Dart field types to engine column types,
and supplies the SQL half of the migration subsystem (schema snapshots, diffing,
script writing, synchronization, history and locking).

It ships no database driver. An application provides a `DatabaseClient`, either
its own or through a separate driver package.

## Package relationship

```text
jetleaf_data_sql  →  jetleaf_data  →  jetleaf_core
```

- `jetleaf_data` owns the engine-neutral contracts (`DatabaseDialect`,
  `RenderedQuery`, `EntityMetadata`, repositories, paging, transactions and the
  migration engine interfaces).
- `jetleaf_data_sql` imports them and adds the SQL implementations.
- `jetleaf_data` never imports `jetleaf_data_sql`.
- `package:jetleaf_data_sql/jetleaf_data.dart` re-exports
  `package:jetleaf_data/jetleaf_data.dart`, and `sql.dart` re-exports the core
  values SQL code needs, so most SQL files import one package.

`jetleaf_data_mongo` is the sibling engine for document stores; it is not part
of this dependency chain.

## Installation

```yaml
dependencies:
  jetleaf_data: ^2.3.0
  jetleaf_data_sql: ^1.0.0
```

```sh
dart pub get
```

Import the narrowest library that fits:

| Import | Contents |
| --- | --- |
| `package:jetleaf_data_sql/jetleaf_data_sql.dart` | Everything below plus the SQL auto-configuration. |
| `package:jetleaf_data_sql/sql.dart` | SQL contracts, rendering, DDL/DML support, joins. |
| `package:jetleaf_data_sql/postgres.dart` | `PostgreSqlDialect`, `PostgresTypeMapper`, contributor. |
| `package:jetleaf_data_sql/mysql.dart` | `MySqlDialect`, `MySqlTypeMapper`, contributor. |
| `package:jetleaf_data_sql/sqlite.dart` | `SqliteDialect`, `SqliteTypeMapper`, contributor. |
| `package:jetleaf_data_sql/migration.dart` | SQL migration, schema and initialization support. |
| `package:jetleaf_data_sql/jetleaf_data.dart` | Re-export of the core data API only. |

## Quick start

`renderQuery` and the DDL builders take `EntityMetadata`. Build it with
`EntityMetadataRegistry` after generating the AOT registry, or with the public
`EntityMetadata` constructor as the example does.

```dart
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/postgres.dart';

final metadata = EntityMetadataRegistry.instance.get<User>();
const dialect = PostgreSqlDialect();

final criteria = QueryCriteria.select(
  metadata: metadata,
  predicate: PartCriterion(
    const Part(property: 'email', operator: PartOperator.equals),
  ),
  values: ['ada@example.com'],
  sort: Sort.by([SortOrder.desc('createdAt')]),
  limit: 20,
);

final rendered = dialect.renderQuery(criteria);
print(rendered.getSql());        // SELECT ... WHERE "email_address" = $1 ...
print(rendered.getParameters()); // [ada@example.com]
```

```dart
final createTable = dialect.buildCreateTableQuery(metadata);
final addColumn = dialect.buildAddColumnQuery(metadata, metadata.columnByProperty('age')!);
final dropTable = dialect.buildDropTableQuery(metadata);
```

## Core concepts

### `SqlDialect`

`SqlDialect` extends `DatabaseDialect` and is the contract every relational
engine implements. It adds:

- `getParameterStyle()` returning a `SqlParameterStyle`;
- `supportsReturning()` for `INSERT ... RETURNING`;
- `supportsCreateIndexIfNotExists()`;
- `getUnboundedLimitLiteral()` for `LIMIT`-only engines;
- `hasInlineAutoIncrementPrimaryKey()` for engines that declare the key inline;
- `supportsAlterColumn()`;
- `escapeIdentifier(String)`, `getPlaceholder(int)` and `placeholderAt(int)`;
- `getTypeMapper()` returning a `SqlTypeMapper`;
- the DDL builders (`buildCreateTableQuery`, `buildColumnDefinition`,
  `buildColumnType`, `buildAddColumnQuery`, `buildDropColumnQuery`,
  `buildRenameColumnQuery`, `buildAlterColumnTypeQuery`,
  `buildAlterColumnNullabilityQuery`, `buildCreateIndexQuery`,
  `buildDropIndexQuery`, `buildInspectColumnsQuery`,
  `buildInspectIndexesQuery`, `buildDropTableQuery`);
- `renderQuery(QueryCriteria)` returning a `RenderedQuery`.

`SqlParameterStyle` has two values:

| Value | Placeholders | Engines |
| --- | --- | --- |
| `questionMark` | `?` | MySQL, MariaDB, SQLite |
| `dollarNumbered` | `$1`, `$2`, ... | PostgreSQL, CockroachDB |

### Rendering, DDL and DML

`AbstractSqlDialect` implements the contract through three mixins:

- `SqlQueryRendering` renders criteria: select, count, exists, delete, joins,
  predicates, ordering, paging and locking.
- `SqlDdlSupport` renders tables, columns, indexes and `ALTER TABLE` statements.
- `SqlDmlSupport` renders `INSERT`, `UPDATE` and `DELETE` statements with
  placeholders.

`SqlRenderContext`, `Join` and `JoinPlan` are the values shared by the
renderer and the row mapper. `InheritancePlan` plans queries across
`singleTable`, `joined` and `tablePerClass` hierarchies.

### Type mapping

`SqlTypeMapper` converts a `ColumnMetadata` to a column type fragment through
`getColumnType`. Engine mappers override hooks such as `getIntegerType`,
`getBooleanType`, `getDecimalType`, `getJsonType`, `getDateTimeType`,
`getLargeTextType`, `getAutoIncrementColumnType`, `getVersionColumnType` and
`getDefaultType`.

### Engine dialects and registration

`PostgreSqlDialect`, `MySqlDialect` and `SqliteDialect` are `const`
constructors that accept an optional metadata registry.

Each engine has a contributor (`SqlPostgresDialectContributor`,
`SqlMySqlDialectContributor`, `SqlSqliteDialectContributor`) that registers its
name, aliases and URL pattern with a `ConfigurableDialectRegistry`.
`SqlDialectConfigurer` is a `DataConfigurer` that applies all three, and
`SqlDialectAutoConfiguration` exposes the contributors as pods. An application
that depends on this package therefore gets the dialects registered through the
repository context.

### SQL migrations

The migration engine contracts stay in `jetleaf_data`. This package supplies:

| Area | Types |
| --- | --- |
| Platform | `SqlMigrationPlatform`, which creates the SQL history repository, table lock manager, entity migration generator and `schema.sql` / `data.sql` initialization. |
| History and locking | `SqlMigrationHistoryRepository`, `TableMigrationLockManager`. |
| Schema model | `SchemaSnapshot`, `SchemaTable`, `SchemaColumn`, `SchemaIndex` and their JSON round-trip. |
| Diff and generation | `SchemaDiffer`, `DefaultSchemaDiffer`, `SchemaDiff`, `SchemaChange`, `SchemaGenerator`, `DefaultSchemaGenerator`, `MigrationScriptWriter`, `DefaultMigrationScriptWriter`. |
| Synchronization | `SchemaSynchronizer`, `AutoSchemaSynchronizer`, `SchemaSynchronizerFactory`, `SchemaSynchronizationParticipant`. |
| Initialization | `SqlInitProperties`, `SqlInitRunner`, `SqlScriptMigrationCallback`. |
| Entity-driven generation | `EntityMigrationGenerator`, `GeneratedMigration`, `MigrationGenerator`. |

`SqlMigrationAutoConfiguration` registers these collaborators as pods.

## Examples

### 1. Render SELECT and DELETE criteria per dialect

```dart
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/jetleaf_data_sql.dart';

final criteria = QueryCriteria.delete(
  metadata: metadata,
  predicate: CompositeCriterion.and([
    PartCriterion(const Part(property: 'active', operator: PartOperator.equals)),
    PartCriterion(const Part(property: 'createdAt', operator: PartOperator.lessThan)),
  ]),
  values: [false, DateTime.utc(2024, 1, 1)],
);

for (final dialect in <SqlDialect>[
  const PostgreSqlDialect(),
  const MySqlDialect(),
  const SqliteDialect(),
]) {
  final rendered = dialect.renderQuery(criteria);
  print('${dialect.getName()}: ${rendered.getSql()}');
  print(rendered.getParameters());
}
```

### 2. Generate schema DDL

```dart
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/postgres.dart';

const dialect = PostgreSqlDialect();
final metadata = EntityMetadataRegistry.instance.get<User>();

print(dialect.buildCreateTableQuery(metadata));

for (final index in metadata.getIndexes()) {
  print(dialect.buildCreateIndexQuery(metadata, index));
}

final age = metadata.columnByProperty('age')!;
print(dialect.buildAddColumnQuery(metadata, age));
print(dialect.buildDropTableQuery(metadata));
```

### 3. Define a custom dialect and type mapper

```dart
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sql.dart';

final class WorkshopDialect extends AbstractSqlDialect {
  const WorkshopDialect([super.metadataRegistry]);

  @override
  String getName() => 'workshop';

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.questionMark;

  @override
  bool supportsReturning() => true;

  @override
  bool supportsCreateIndexIfNotExists() => true;

  @override
  bool supportsAlterColumn() => false;

  @override
  bool hasInlineAutoIncrementPrimaryKey() => true;

  @override
  String getUnboundedLimitLiteral() => '-1';

  @override
  String escapeIdentifier(String identifier) =>
      '`${identifier.replaceAll('`', '``')}`';

  @override
  String escapeStringLiteral(String value) => value.replaceAll("'", "''");

  @override
  String buildInspectColumnsQuery(EntityMetadata<dynamic> metadata) =>
      'PRAGMA table_info(${escapeIdentifier(metadata.getTableName())})';

  @override
  SqlTypeMapper getTypeMapper() => WorkshopTypeMapper();
}

final class WorkshopTypeMapper extends SqlTypeMapper {
  WorkshopTypeMapper([super.converters]);

  @override
  String getStringType(int? length) => length == null ? 'TEXT' : 'VARCHAR($length)';

  @override
  String getIntegerType() => 'INTEGER';

  @override
  String getBooleanType() => 'INTEGER';

  @override
  String getDateTimeType() => 'TEXT';

  @override
  String getAutoIncrementColumnType() => 'INTEGER PRIMARY KEY AUTOINCREMENT';
}
```

Register it where the application configures dialects:

```dart
DialectRegistry.instance.registerDialect(
  const WorkshopDialect(),
  aliases: ['workshop-sql', 'ws'],
);
```

`AbstractSqlDialect` is not `final`, so an application extends it and inherits
the rendering, DML, DDL and join algorithms.

### 4. Diff two schema snapshots and write a migration script

```dart
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/migration.dart';
import 'package:jetleaf_data_sql/postgres.dart';

final dialect = PostgreSqlDialect();
final metadata = EntityMetadataRegistry.instance.get<User>();

final previous = SchemaSnapshot(
  tables: {
    'users': SchemaTable(
      name: 'users',
      columns: const {
        'id': SchemaColumn(name: 'id', type: 'BIGSERIAL', nullable: false, primaryKey: true),
        'email_address': SchemaColumn(name: 'email_address', type: 'VARCHAR(320)', nullable: false, unique: true),
      },
    ),
  },
);

final current = SchemaSnapshot.fromEntities(
  [metadata],
  columnType: (entity, column) => dialect.buildColumnType(entity, column),
);

final diff = const DefaultSchemaDiffer().diff(previous, current);

final statements = const DefaultMigrationScriptWriter().write(
  diff,
  entities: {'users': metadata},
  dialect: dialect,
);
```

### 5. Run migrations through the SQL platform

```dart
import 'package:jetleaf_data/migration.dart';
import 'package:jetleaf_data_sql/migration.dart';
import 'package:jetleaf_data_sql/postgres.dart';

final runner = DefaultMigrationRunner(
  databaseClient,
  const PostgreSqlDialect(),
  platform: const SqlMigrationPlatform(),
);

final result = await runner.migrate([
  SqlMigration(
    MigrationVersion.parse('V1__create_users'),
    ['CREATE TABLE users (id BIGSERIAL PRIMARY KEY, email_address VARCHAR(320) NOT NULL)'],
  ),
]);

print(result.getApplied());
```

## Caveats and limitations

- **No driver ships here.** The package renders statements; a `DatabaseClient`
  executes them.
- **Metadata must exist first.** The DDL and rendering APIs consume
  `EntityMetadata`. Annotation-driven metadata needs the AOT registry
  (`dart run jetleaf_tools build`); the offline example builds metadata with
  the public constructor instead.
- **Rendering does not add `%` wildcards.** For `endingWith`, `containing` and
  similar operators, the repository parameter binder wraps the value before
  the dialect sees it. When you render criteria directly, pass the wildcards
  yourself.
- **SQLite uses type affinity.** `bool` becomes `INTEGER`, and `DateTime` and
  collections become `TEXT`. The converter registry restores the Dart type when
  rows are read back.
- **`ddl-auto: update` never drops.** It creates missing tables, adds columns,
  alters a changed column type or nullability when the dialect supports
  `ALTER COLUMN`, and creates missing indexes. `update-drop` additionally
  removes indexes, columns and tables that are no longer mapped, and is
  destructive. A rename is a removal plus an addition, so it is only completed
  by `update-drop` or a migration.
- **Bulk deletes fan out through the repository.** `deleteAllById`,
  `deleteAllInBatch`, `deleteAllRecords` and derived delete methods remove
  collection/join rows first and then each hierarchy table leaf-to-root inside
  one write scope (a savepoint inside a transaction) for joined hierarchies and
  table-per-class roots. A direct single-statement `DELETE` rendered from
  criteria still cannot span those tables and throws
  `UnsupportedOperationException`; use the repository methods for that case. A
  table-per-class subclass delete remains a single table.
- **A changed index definition is not rebuilt.** `update` creates an index that
  is missing by name; it does not drop and recreate one whose columns or
  uniqueness changed, because that drop is destructive. `update-drop` removes
  only indexes the metadata no longer declares. Use a migration to change an
  existing index definition.
- **Generated `ADD COLUMN` statements are not always safe.** Adding a `NOT NULL`
  column without a default fails on a table with rows. Review generated scripts
  before applying them.

Reads do not have the bulk-delete restriction: joined hierarchies join their
tables, a table-per-class root reads the `UNION ALL` source, and single-table
roots project the discriminator so rows hydrate the concrete subtype.

## Testing

```sh
dart test
```

The suite covers dialect rendering, DDL/DML generation, type mapping,
inheritance planning and the SQL migration smoke path. It needs no database
server.

## Resources

| Resource | Link |
| --- | --- |
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Data documentation | [jetleaf.hapnium.com/docs/data](https://jetleaf.hapnium.com/docs/data) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

Related packages: `jetleaf_data` (core), `jetleaf_core` (runtime),
`jetleaf` (bootstrap), `jetleaf_data_mongo` (document engine).

## License

BSD 2-Clause License. See the repository [LICENSE](https://github.com/jetleaf/jetleaf/blob/main/LICENSE).
