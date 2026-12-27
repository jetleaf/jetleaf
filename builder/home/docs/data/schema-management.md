---
title: Schema management and ddl-auto
description: "Control schema synchronization with jetleaf.data.ddl-auto and choose between it and migrations."
---

# Schema management and ddl-auto

Automatic schema synchronization compares entity metadata with the live
database schema and applies DDL at startup or hot reload. It is controlled by
`jetleaf.data.ddl-auto` and is separate from [versioned migrations](./migrations.md).
It is a SQL feature: a document dialect skips it.

## Modes

| Mode | Behavior |
| --- | --- |
| `none` | Does nothing. Migrations or an external tool own the schema. |
| `validate` | Inspects each entity table and throws `MigrationException` when the table or a mapped column is missing. Executes no DDL. |
| `update` | Aligns existing tables: creates missing tables and indexes, adds missing columns, and alters a changed type or nullability when the dialect supports it. Leaves removed objects in place. |
| `update-drop` | Like `update`, and drops indexes, columns and tables that are no longer mapped. Destructive. |
| `create` | Drops and recreates the entity tables on startup. Destructive. |
| `create-drop` | Like `create`, then drops the tables on shutdown. Destructive. |
| `generate` | Diffs entities against the stored snapshot, writes a versioned migration and applies it through the migration engine. |

`update` is the default when the property is absent. `DdlAutoMode.parse`
accepts `none`, `validate`, `update`, `update-drop`/`updatedrop`, `create`,
`create-drop`/`createdrop` and `generate`, case-insensitively with surrounding
whitespace ignored. Any other value throws `MigrationException` naming the
accepted values.

```yaml title="resources/application.yaml"
jetleaf:
  data:
    ddl-auto: validate
```

:::warning
`create`, `create-drop` and `update-drop` delete data. Use them only for
disposable test databases. During hot reload all three are downgraded to
`update` with a warning, because dropping or recreating objects would lose data.
:::

## What validate checks

`validate` compares table and column names. The comparison is case-insensitive:
metadata names are lowercased and matched against the inspected names. It does
not check column types, nullability, defaults, foreign keys or index definitions.

An inspection query that fails is treated like a missing table, so the error can
say "table does not exist" even when the table exists but could not be read.
Check the dialect's introspection query if that happens.

## What update does

`AutoSchemaSynchronizer` inspects the live columns, builds a `SchemaSnapshot`
from them, and diffs it against the snapshot built from entity metadata with
`DefaultSchemaDiffer`:

- a missing table is created with `CREATE TABLE IF NOT EXISTS` plus its indexes;
- a missing column is added with `ALTER TABLE ... ADD COLUMN`;
- a changed type or nullability is altered when the dialect supports it;
- missing indexes are created.

With `update-drop`, removals are applied too, and the differ orders them so
indexes are dropped before columns and columns before tables.

Limits remain: it cannot rename an object, cannot reconstruct foreign keys or
defaults reliably, and an engine without `CREATE INDEX IF NOT EXISTS` can fail
when an index already exists with a different definition. Use a migration for
those changes.

Element-collection and many-to-many join tables are created for every entity;
in `create`/`create-drop` they are dropped first. In `update-drop`, join tables
of a removed entity are not dropped automatically.

## Hot reload

`SchemaSynchronizationParticipant` runs synchronization on startup, after a
hot reload and on shutdown:

1. Read `jetleaf.data.ddl-auto`, default `update`.
2. Return immediately for `none` and `generate`.
3. On hot reload, downgrade `create`, `create-drop` and `update-drop` to
   `update`.
4. Resolve a `ConnectionPool` or `DatabaseClient`, a `DatabaseDialect`, an
   `EntityMetadataRegistry` and the entity types.
5. Obtain a `SchemaSynchronizer` from the factory and run it.
6. On shutdown in `create-drop`, call `dropAll`.

## Using the synchronizer directly

```dart title="lib/schema_task.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/migration.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

final synchronizer = AutoSchemaSynchronizer(
  client: client,
  dialect: const SqliteDialect(),
  mode: DdlAutoMode.update,
);

final report = await synchronizer.synchronize([User, Article]);
print(report.getTablesCreated());
print(report.getColumnsAdded());
print(report.getIndexesCreated());
print(report.getTablesDropped());
print(report.getStatementsExecuted());
```

`SchemaSynchronizer` exposes:

| Member | Purpose |
| --- | --- |
| `getMode()` | The configured `DdlAutoMode` |
| `synchronize(entityTypes)` | Runs one pass and returns a `SchemaSynchronizationResult` |
| `dropAll(entityTypes)` | Drops the tables, in reverse entity order |

`SchemaSynchronizationResult` exposes `getTablesCreated()`,
`getColumnsAdded()`, `getIndexesCreated()`, `getTablesDropped()` and
`getStatementsExecuted()`.

`SchemaSynchronizerFactory.create({client, connectionFactory, dialect,
metadataRegistry, mode})` builds one; `DefaultSchemaSynchronizerFactory` is the
pod-registered default. `AutoSchemaSynchronizer` requires either a `client` or a
`connectionFactory` and a `dialect`.

## Schema generation and diffing

The same machinery can generate DDL without touching the database.

```dart title="lib/schema_ddl.dart"
final generator = DefaultSchemaGenerator(const PostgreSqlDialect());
final result = generator.generateFor(metadata);
print(result.getStatements());

final previous = SchemaSnapshot.fromJson(await loadSnapshot());
final current = SchemaSnapshot.fromEntities(
  [metadata],
  columnType: (entity, column) =>
      const PostgreSqlDialect().buildColumnType(entity, column),
);

final diff = const DefaultSchemaDiffer().diff(previous, current);
for (final change in diff.getChanges()) {
  print('${change.getKind().name} ${change.getTable()} ${change.getLabel()}');
}
```

| Type | Members |
| --- | --- |
| `SchemaGenerator` | `getDialect()`, `getMetadataRegistry()`, `generateForType(Type)`, `generateFor(metadata)`, `generateForTypes(types)` |
| `SchemaGenerationResult` | `getEntityType()`, `getTableName()`, `getStatements()` |
| `SchemaSnapshot` | `getTables()`, `getTable(name)`, `isEmpty()`, `toJson()`, `fromJson`, `fromEntities` |
| `SchemaTable` | `getName()`, `getColumns()`, `getIndexes()`, `copyWith`, `toJson` |
| `SchemaColumn` | `getName()`, `getType()`, `isNullable()`, `isUnique()`, `isPrimaryKey()`, `getDefaultValue()` |
| `SchemaIndex` | `getName()`, `getColumnList()`, `isUnique()` |
| `SchemaDiff` | `getChanges()`, `isEmpty()`, `hasDestructiveChanges()`, `ofKind(kind)` |
| `SchemaChange` | `getKind()`, `getTable()`, `getPreviousColumn()`, `getCurrentColumn()`, `getPreviousIndex()`, `getCurrentIndex()`, `getLabel()` |

`SchemaChangeKind` values:

| Value | Destructive |
| --- | --- |
| `createTable` | No |
| `dropTable` | Yes |
| `addColumn` | No |
| `dropColumn` | Yes |
| `alterColumn` | Yes |
| `addIndex` | No |
| `dropIndex` | Yes |

`MigrationScriptWriter.write(diff, {entities, dialect})` turns a diff into SQL
statements. `DefaultMigrationScriptWriter` requires a `SqlDialect` and throws
`IllegalArgumentException` otherwise.

## `generate`

`generate` does not run `AutoSchemaSynchronizer`; `DefaultRepositoryContext`
skips synchronization and the migration initializer performs generation
instead. It:

1. Builds a `SchemaSnapshot` from current `@Entity` metadata.
2. Diffs it against the last stored snapshot.
3. Renders the changes through the dialect.
4. Writes `V<n>__auto_<slug>.sql` and applies it through the migration engine.
5. Saves the snapshot after the migration succeeds.

It requires `jetleaf.data.migration.generate-location` to be writable.
Destructive changes are refused unless
`jetleaf.data.migration.allow-destructive-changes` is `true`. Renames appear as
drop plus add, so review the script before committing it.

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```dart title="lib/user.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue()
  int? id;

  String email = '';

  User();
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
}
```

```dart title="lib/schema_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/migration.dart';

import './user.dart';

@Service()
class SchemaService {
  SchemaService(this._client, this._dialect);

  final DatabaseClient _client;
  final DatabaseDialect _dialect;

  Future<SchemaSynchronizationResult> validate() {
    final synchronizer = AutoSchemaSynchronizer(
      client: _client,
      dialect: _dialect,
      mode: DdlAutoMode.validate,
    );
    return synchronizer.synchronize([User]);
  }

  Future<SchemaSynchronizationResult> update() {
    final synchronizer = AutoSchemaSynchronizer(
      client: _client,
      dialect: _dialect,
      mode: DdlAutoMode.update,
    );
    return synchronizer.synchronize([User]);
  }
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/schema_service.dart';

@JetleafApplicationStarter()
class SchemaApplication implements CommandLineRunner {
  SchemaApplication(this._schema);

  final SchemaService _schema;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final report = await _schema.update();
    print('created: ${report.getTablesCreated()}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    SchemaApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

## Choosing a strategy

| Situation | Use |
| --- | --- |
| Local development and tests with a throwaway database | `create`, or `update` |
| CI that must catch schema drift | `validate` |
| Production | `validate` or `none`, plus versioned migrations |
| A team that wants generated migrations reviewed like code | `generate` |
| Removing unmapped tables in a dev database | `update-drop` |

Only one tool should own the schema. Running `update` alongside migrations lets
two writers make conflicting changes.

## SQL initialization

`jetleaf.data.sql.init.*` runs non-versioned `schema.sql`/`data.sql` scripts
after migrations. It is for seed and fixture data, not schema evolution. See
[Migrations](./migrations.md) for its properties.

## Interactions

| Feature | Interaction |
| --- | --- |
| Migrations | Run before `ddl-auto`; do not let both own the schema |
| SQL initialization | Runs after migrations |
| Hot reload | Destructive modes downgraded to `update` |
| Document dialects | Synchronization is skipped |
| Connection pooling | Synchronization leases from the pool like any client |
| Inheritance | Hierarchy tables and element-collection tables are included |

## Caveats

- `validate` checks names only, not types or constraints.
- `update` does not rename and may not remove obsolete objects.
- Inspection failure is indistinguishable from a missing table.
- Index recreation can fail on engines without `IF NOT EXISTS`.
- Generated `ADD COLUMN` statements are not always safe: adding a `NOT NULL` column without a default fails on a table with rows.
- `generate` needs a writable location and review of the generated script.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Startup fails in `validate` | The database is behind the code | Apply migrations |
| A new field never appears | The class or field was added after the last build | Run `jl build` |
| `update` cannot rename a column | It does not rename | Write a migration |
| Data disappeared | `create`, `create-drop` or `update-drop` | Use `validate` or `none` |
| Index creation fails on rerun | No `CREATE INDEX IF NOT EXISTS` support | Migrate the index instead |
| `ddl-auto` seems ignored | A document dialect is active, or the mode is `generate` | Check the engine and the migration initializer |
| `Unsupported jetleaf.data.ddl-auto value` | A typo or an old value name | Use one of the accepted values |
