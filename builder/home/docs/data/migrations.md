---
title: Migrations and schema management
description: "Evolve schemas with versioned migrations, the migration engine, entity-driven generation and ddl-auto."
---

# Migrations and schema management

A schema changes over time: a column is added, an index is needed, a table is split. Jetleaf gives you three complementary tools and one rule: **choose who owns the schema, then let only that tool change it.**

| Tool | Who it is for |
| --- | --- |
| Migrations (`Migration`, SQL files, `MigrationEngine`) | Production. Ordered, recorded, checksum-verified, reversible, auditable. |
| `ddl-auto` (`AutoSchemaSynchronizer`) | Development and tests. Compares entity metadata with the database and applies DDL directly. |
| SQL initialization (`SqlInitRunner`) | Seed or fixture scripts (`schema.sql`, `data.sql`) that are not versioned migrations. |

This page covers migrations in depth, then the automatic tools and how they interact.

## Concepts

- **Migration**: a named, ordered change with an `up` operation (and optionally a `down`).
- **Version**: an ordered sequence of integers, `1`, `1.2`, `2.0.1`. Ordering is numeric per segment, so `1.10` comes after `1.9`.
- **Schema history**: a table (or collection) recording what ran, when, by whom, and with which checksum.
- **Checksum**: a hash of a migration's content. If an applied migration changes, the next run refuses to continue.
- **Repeatable migration**: a migration without a version, rerun whenever its checksum changes.
- **Baseline**: a marker that says "everything up to this version is already in place; start after it".
- **Pending**: known to the application but absent from the history.
- **Applied**: present in the history with a matching checksum.
- **Validate**: compare supplied migrations with the history before doing anything.

## Two ways to run migrations

### Automatic at startup

`MigrationInitializer` is a lifecycle participant of the repository context. When `jetleaf_data` auto-configuration is active, migrations run **before** `ddl-auto` synchronization on startup and hot reload.

```yaml title="resources/application.yaml"
jetleaf:
  data:
    ddl-auto: none          # migrations own the schema
    migration:
      enabled: true
      mode: migrate
      locations: [db/migration]
```

### Explicitly in code

Use `MigrationRunner` for a fixed list, or `MigrationEngine` for full control.

```dart title="bin/migrate.dart"
final runner = DefaultMigrationRunner(client, const PostgreSqlDialect());
final result = await runner.migrate([
  const CreateUsers(),
  const AddUserActive(),
]);

print('Applied: ${result.getApplied().length}');
print('Skipped: ${result.getSkipped().length}');
```

```dart title="bin/migrate.dart"
final engine = DefaultMigrationEngine(
  client: client,
  dialect: const PostgreSqlDialect(),
  historyRepository: SqlMigrationHistoryRepository(
    client: client,
    dialect: const PostgreSqlDialect(),
  ),
  sources: [PodMigrationSource(context)],
  properties: MigrationProperties()..mode = MigrationMode.validate,
);

final result = await engine.execute(MigrationMode.validate);
```

`MigrationRunner` is a convenience facade; `MigrationEngine` is the extension point. The engine is itself a hierarchy:

```text
MigrationEngine
  ├─ MigrationExecutorEngine      migrate
  ├─ MigrationMaintenanceEngine   baseline, repair, clean, undo
  └─ MigrationGenerationEngine    generate
       └─ ConfigurableMigrationEngine
            └─ AbstractMigrationEngine
                 └─ DefaultMigrationEngine
```

## Writing a migration

### Dart class

```dart title="lib/migrations.dart"
final class CreateUsers extends Migration {
  const CreateUsers();

  @override
  MigrationVersion getVersion() => MigrationVersion.parse('V1__create_users');

  @override
  Future<void> up(MigrationOperations operations) async {
    await operations.execute('''
      CREATE TABLE users (
        id VARCHAR(36) PRIMARY KEY,
        email_address VARCHAR(320) NOT NULL UNIQUE,
        name VARCHAR(255) NOT NULL,
        created_at TIMESTAMP WITH TIME ZONE
      )
    ''');
  }

  @override
  Future<void> down(MigrationOperations operations) async {
    await operations.execute('DROP TABLE IF EXISTS users');
  }
}
```

`MigrationOperations` is the migration's window to the database:

| Method | Purpose |
| --- | --- |
| `execute(sql, {parameters})` | Run a mutation or DDL statement. |
| `query(sql, {parameters})` | Run a read statement and get a `QueryResult`. |
| `insertDocument(collection, document)` | Insert a document (document stores). |
| `updateDocuments(collection, filter, update)` | Update matching documents. |
| `deleteDocuments(collection, filter)` | Delete matching documents. |
| `findDocuments(collection, filter, {sort, limit, skip})` | Read matching documents. |

A migration can override `isTransactional()` and return `false` for statements that cannot run in a transaction (for example PostgreSQL `CREATE INDEX CONCURRENTLY`). `mixed: true` in configuration forces a transaction anyway.

### SQL file

Files in `locations` with the configured naming pattern are discovered automatically:

```text title="db/migration"
V1__create_users.sql
V2__add_user_active.sql
V3_1__add_email_index.sql
R__seed_reference_data.sql
U2__undo_user_active.sql
```

The default naming strategy recognizes:

| Prefix | Type | Version |
| --- | --- | --- |
| `V` | Versioned | Required, `V1_2` means `1.2`. |
| `R` | Repeatable | None; identified by the description. |
| `U` | Undo | Same version as the migration it reverses. |
| `B` | Baseline | Marker row. |

The default separator is `__` and the default suffix is `.sql`. Statements are split by a quote-, comment- and dollar-quote-aware splitter, so a semicolon inside a string, a `--` comment, or a `$$ ... $$` body does not end a statement.

Locations are plain paths. They can be local directories (`db/migration`) or package asset paths (`resources/db/migration`); the composite resource loader asks the filesystem first and Jetleaf's asset model second (`Runtime.getAllAssets()`, then `AssetPathResource.file` with the configured `AssetLoader`).

## Discovery

Migrations come from three kinds of `MigrationSource`:

1. **Pods**: any `Migration` pod. Annotate a class with `@SchemaMigration()` (equivalent to `@Component()`) or register it with a `@Pod()` factory method. Pods get constructor injection.
2. **Files**: `FileMigrationSource` over `locations`.
3. **Custom sources**: register your own `MigrationSource` pod.

All sources are aggregated and checked for duplicate identities. An identity is the version for versioned migrations, the description for repeatables, and a `U`/`B` prefix for undo/baseline migrations.

## The schema history

The history table defaults to `jetleaf_schema_migrations` (configurable with `table`, and placeable in a schema with `schema`). It stores:

| Column | Meaning |
| --- | --- |
| `version` | Migration identity (primary key). |
| `description` | Human-readable description. |
| `checksum` | Content hash recorded at apply time. |
| `applied_at` | ISO-8601 timestamp. |
| `type` | `versioned`, `repeatable`, `undo`, or `baseline`. |
| `installed_by` | Principal that ran it. |
| `execution_time` | Duration in milliseconds. |
| `success` | `true`/`false`; failures are recorded, not just thrown. |

The first four columns are the original layout. The extra columns are added best-effort on startup, so an older table keeps working and is upgraded in place. For document stores the history is a collection with the same fields.

## Configuration reference

All keys live under `jetleaf.data.migration` unless noted. Kebab-case and camelCase both bind.

| Property | Default | Effect |
| --- | --- | --- |
| `enabled` | `true` | Turns the whole subsystem on or off. |
| `mode` | `migrate` | `migrate`, `validate`, `info`, `baseline`, `repair`, `clean`, `undo`, `generate`, `none`. |
| `locations` | `[db/migration]` | Where SQL files are discovered. |
| `table` | `jetleaf_schema_migrations` | History table/collection. |
| `schema` | `null` | Schema for the history and lock tables. |
| `baseline-on-migrate` | `false` | Baseline automatically when the history is empty and migrations exist. |
| `baseline-version` | `1` | Version recorded by a baseline. |
| `baseline-description` | `<< JetLeaf Baseline >>` | Description of the baseline row. |
| `validate-on-migrate` | `true` | Validate before migrating. |
| `out-of-order` | `false` | Allow a migration older than the newest applied one. |
| `target` | `null` | Stop after this version. |
| `cherry-pick` | `[]` | Restrict a run to these versions. |
| `ignore-missing-migrations` | `false` | Do not fail when an applied migration is no longer supplied. |
| `ignore-future-migrations` | `true` | Do not fail when the history is newer than the code. |
| `ignore-migration-patterns` | `[]` | Patterns such as `*:future`, `versioned:missing`, `1.*:missing`. |
| `clean-disabled` | `true` | Refuses `clean` unless set to `false`. |
| `clean-on-validation-error` | `false` | Drop the history when validation fails, then continue. |
| `skip-executing-migrations` | `false` | Resolve and validate without applying. |
| `validate-migration-naming` | `false` | Reject migration-like files that do not parse. |
| `init-sqls` | `[]` | Statements run once before migrations, not recorded. |
| `encoding` | `utf-8` | `utf-8`, `latin1`, or `ascii` for SQL files. |
| `placeholder-replacement` | `true` | Resolve `${...}` in scripts. |
| `placeholder-prefix` / `placeholder-suffix` | `${` / `}` | Delimiters. |
| `placeholders` | `{}` | Values available to scripts. |
| `sql-migration-prefix` | `V` | Versioned prefix. |
| `repeatable-sql-migration-prefix` | `R` | Repeatable prefix. |
| `undo-migration-prefix` | `U` | Undo prefix. |
| `separator` | `__` | Version/description separator. |
| `suffixes` | `[.sql]` | Recognized file suffixes. |
| `group` | `false` | Run the whole batch in one transaction where supported. |
| `mixed` | `false` | Force a transaction even for non-transactional migrations. |
| `lock-retry-count` | `50` | Attempts to acquire the migration lock. |
| `installed-by` | OS user | Principal written to the history. |
| `connect-retries` | `0` | Retries when leasing a pooled connection. |
| `fail-on-missing-locations` | `false` | Fail when a configured location does not exist. |
| `dry-run` | `false` | Render without executing or recording. |
| `dry-run-output` | `null` | File that receives dry-run statements. |
| `generate-location` | `db/migration` | Where generated scripts and the schema snapshot are written. |
| `allow-destructive-changes` | `false` | Allow generated migrations to drop or alter. |
| `skip-default-callbacks` | `false` | Skip callbacks whose `isDefault()` is true. |

The legacy `jetleaf.data.ddl-auto` key is read separately.

## Modes

| Mode | What it does |
| --- | --- |
| `migrate` | Apply pending migrations. |
| `validate` | Check checksums, missing/future rows, failed rows, and out-of-order pending migrations. Throws on failure. |
| `info` | Describe every known migration as pending, applied, changed, missing, future, failed, baseline, or ignored. |
| `baseline` | Record a baseline row in an empty history. |
| `repair` | Remove failed rows and realign checksums with the supplied migrations. |
| `clean` | Drop the schema history (refused unless `clean-disabled: false`). |
| `undo` | Run `down()` or `U` migrations for the latest applied versioned migrations, in reverse order. |
| `generate` | Diff entities against the stored snapshot, write a migration, and apply it. |
| `none` | Do nothing. |

## Checksums

The default checksum is FNV-1a over `Migration.checksumPayload()`:

- `SqlMigration`: identity plus every statement.
- Custom `Migration`: identity plus runtime type, so editing SQL inside `up()` is not detected unless you override `checksumPayload()` or supply a `MigrationChecksum` pod.

Existing values for versioned SQL migrations are preserved from the older runner.

## Repeatable migrations

A repeatable migration (`R__seed_reference_data.sql`, or `MigrationType.repeatable`) has no version. It is identified by its description and reruns whenever its checksum changes. Its history row is replaced, not duplicated.

## Undo migrations

`undo` reverses the latest applied versioned migrations:

- A `U` file with the same version is preferred.
- Otherwise `Migration.down()` is called.
- `target` stops the undo at a version.

Undo does not fire migration callbacks.

## Baseline

Baselining is for adopting Jetleaf on an existing database:

```yaml
jetleaf:
  data:
    migration:
      baseline-on-migrate: true
      baseline-version: "42"
```

A baseline row at `42` makes migrations at or below `42` ignored; later ones apply normally. You can also run `mode: baseline` explicitly, but only when the history is empty.

## Ordering, target and cherry-pick

- Versioned migrations run in ascending version order; repeatables run last, ordered by name.
- A pending migration older than the newest applied one fails validation unless `out-of-order: true`.
- `target` caps the run; `cherry-pick` restricts it to listed versions.

## Callbacks

Callbacks are pods implementing `MigrationCallback`:

```dart title="lib/migration_callbacks.dart"
@SchemaMigration()
final class LogCallbacks extends AbstractMigrationCallback {
  @override
  Future<void> beforeMigrate(MigrationCallbackContext event) async {
    print('migrating in mode ${event.getMode().name}');
  }

  @override
  Future<void> onError(MigrationCallbackContext event) async {
    print('migration failed: ${event.getError()}');
  }
}
```

Hooks are `beforeMigrate`, `afterMigrate`, `beforeEach`, `afterEach`, and `onError`. `MigrationCallbackContext` carries the migration, applied row, mode, error, and a `MigrationOperations` handle so a callback can run its own statements.

For file-based callbacks, register `SqlScriptMigrationCallback`. It runs, when present in a migration location: `beforeMigrate.sql`, `afterMigrate.sql`, `beforeEachMigrate.sql`, `afterEachMigrate.sql`, and `afterMigrateError.sql` (names are configurable).

Application events are also published: `MigrationStartedEvent`, `MigrationCompletedEvent`, and `MigrationFailedEvent` (all `ApplicationContextEvent`s) through the application event bus.

## Locking

`MigrationLockManager` prevents two instances from migrating at once. The default SQL implementation uses a single-row lock table (`jetleaf_migration_lock`) with a stale-lock timeout; document stores use a no-op unless you provide a lock pod. Acquisition retries `lock-retry-count` times, 100 ms apart.

## Placeholders

`${key}` and `${key:default}` are resolved in scripts from `placeholders`, then the environment:

```yaml
jetleaf:
  data:
    migration:
      placeholders:
        app_schema: billing
```

```sql title="db/migration/V5__move_table.sql"
CREATE TABLE ${app_schema}.invoices (id VARCHAR(36) PRIMARY KEY);
```

An unresolved placeholder without a default aborts the migration with `MigrationException`.

## Transactions and grouping

Each migration runs in its own transaction for SQL clients (including its history row). A failed migration rolls back and is recorded as failed. `group: true` wraps the whole batch in one transaction, which also rolls back all history rows on failure. Document clients have no transaction on the migration path.

## Dry run

```yaml
jetleaf:
  data:
    migration:
      dry-run: true
      dry-run-output: build/migration-preview.sql
```

`dry-run` executes migrations against a recording `MigrationOperations` instead of the database, and writes the rendered statements to `dry-run-output` when set. Nothing is recorded.

## Generating migrations from entities

`ddl-auto: generate` (or `mode: generate`) turns entity changes into a real, versioned migration:

1. Build a `SchemaSnapshot` from current `@Entity` metadata.
2. Diff it against the last stored snapshot.
3. Render changes through the dialect.
4. Write `V<n>__auto_<slug>.sql` and apply it through the normal engine.
5. Save the snapshot after the migration succeeds.

```yaml
jetleaf:
  data:
    ddl-auto: generate
```

```dart
final engine = DefaultMigrationEngine(
  client: client,
  dialect: const PostgreSqlDialect(),
  historyRepository: history,
  generator: EntityMigrationGenerator(
    metadataRegistry: EntityMetadataRegistry.instance,
    snapshotRepository: FileSchemaSnapshotRepository(
      loader: const FileSystemMigrationResourceLoader(),
      location: 'db/migration',
    ),
    differ: const DefaultSchemaDiffer(),
    scriptWriter: const DefaultMigrationScriptWriter(),
    resourceLoader: const FileSystemMigrationResourceLoader(),
    dialect: const PostgreSqlDialect(),
    properties: MigrationProperties(),
  ),
);

await engine.generate([User, Article]);
```

Destructive changes (dropping a table or column, altering a column) are refused unless `allow-destructive-changes: true`. Renames appear as drop + add, so review generated scripts before committing them.

## `ddl-auto`

`jetleaf.data.ddl-auto` controls the automatic synchronizer:

| Mode | Startup behavior |
| --- | --- |
| `none` | No synchronization. |
| `validate` | Verifies tables, columns, and indexes exist; throws `MigrationException` on mismatch. Executes no DDL. |
| `update` | Creates missing tables and indexes, adds new columns, and alters a changed type or nullability where the dialect supports it. |
| `update-drop` | Like `update`, and drops unmapped indexes, columns and tables. Destructive. |
| `create` | Drops and recreates entity tables. Destructive. |
| `create-drop` | Like `create`, then drops on shutdown. Destructive. |
| `generate` | Writes and applies a versioned migration from the entity diff instead of altering directly. |

After startup, `create`, `create-drop` and `update-drop` are downgraded to
`update` during hot reload to avoid silently deleting data. `update` still
cannot rename objects or reconstruct every constraint; use a migration for
those.

```dart
final synchronizer = AutoSchemaSynchronizer(
  client: client,
  dialect: const SqliteDialect(),
  mode: DdlAutoMode.update,
);

final report = await synchronizer.synchronize([User, Article]);
print(report.getTablesCreated());
print(report.getColumnsAdded());
print(report.getIndexesCreated());
```

`SchemaSynchronizerFactory` is a pod, so an application can replace the synchronizer without editing the repository context.

## SQL initialization

`SqlInitRunner` executes non-versioned scripts **after** migrations:

```yaml
jetleaf:
  data:
    sql:
      init:
        mode: always
        schema-locations: [db/init/schema.sql]
        data-locations: [db/init/data.sql]
        platform: postgresql
        continue-on-error: false
```

| Property | Default | Effect |
| --- | --- | --- |
| `mode` | `always` | `always`, `embedded`, or `never`. |
| `schema-locations` | `[schema.sql]` | Schema scripts. |
| `data-locations` | `[data.sql]` | Data scripts. |
| `platform` | `null` | Prefer `<name>-<platform>.sql` when it exists. |
| `separator` | `;` | Statement separator. |
| `encoding` | `utf-8` | Script encoding. |
| `continue-on-error` | `false` | Keep going after a failed statement. |
| `embedded-databases` | `[sqlite, h2, hsqldb, derby]` | Dialect names treated as embedded. |

## Extension points

Everything below is a pod: register your own implementation and Jetleaf uses it instead of the default.

| Contract | Default |
| --- | --- |
| `MigrationSource` | Pod and file sources |
| `MigrationResolver` | `DefaultMigrationResolver` |
| `MigrationHistoryRepository` | `SqlMigrationHistoryRepository` / `DocumentMigrationHistoryRepository` |
| `MigrationLockManager` | `TableMigrationLockManager` / `NoOpMigrationLockManager` |
| `MigrationCallback` | none (pods) |
| `MigrationStrategy` | `DefaultMigrationStrategy` |
| `MigrationNamingStrategy` | `DefaultMigrationNamingStrategy` |
| `MigrationChecksum` | `FnV1aMigrationChecksum` |
| `MigrationOperationsFactory` | `ClientMigrationOperationsFactory` |
| `MigrationResourceLoader` | Composite filesystem + asset |
| `SchemaSnapshotRepository` | `FileSchemaSnapshotRepository` |
| `SchemaDiffer` | `DefaultSchemaDiffer` |
| `MigrationScriptWriter` | `DefaultMigrationScriptWriter` |
| `MigrationConfigurer` | none (pods) |
| `MigrationEngineFactory` | `DefaultMigrationEngineFactory` |
| `SchemaGenerator` | `DefaultSchemaGenerator` |
| `SchemaSynchronizerFactory` | `DefaultSchemaSynchronizerFactory` |

```dart title="lib/migration_config.dart"
@Configuration()
class MigrationConfig {
  @Pod()
  MigrationConfigurer migrationConfigurer() => _ExampleConfigurer();
}

final class _ExampleConfigurer implements MigrationConfigurer {
  @override
  int getOrder() => 0;

  @override
  void configure(MigrationProperties properties, MigrationCustomization customization) {
    customization.callbacks.add(MyCallback());
    customization.resolver = MyResolver();
  }
}
```

`MigrationCustomization` is the mutable bag assembled before the engine is built; a `MigrationConfigurer` can replace any collaborator or append sources and callbacks.

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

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

```dart title="lib/migration_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/migration.dart';

@Service()
class MigrationService {
  MigrationService(this._client, this._dialect);

  final DatabaseClient _client;
  final DatabaseDialect _dialect;

  Future<void> migrate() async {
    final runner = DefaultMigrationRunner(
      _client,
      _dialect,
      platform: const SqlMigrationPlatform(),
    );

    final result = await runner.migrate([
      SqlMigration(
        MigrationVersion.parse('V1__create_users'),
        [
          'CREATE TABLE IF NOT EXISTS users ('
              'id TEXT PRIMARY KEY, '
              'email_address TEXT NOT NULL UNIQUE)',
        ],
        undoStatements: ['DROP TABLE users'],
      ),
    ]);

    print('applied: ${result.getApplied()}');
    print('skipped: ${result.getSkipped()}');
  }
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/migration_service.dart';

@JetleafApplicationStarter()
class MigrationApplication implements CommandLineRunner {
  MigrationApplication(this._migrations);

  final MigrationService _migrations;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) => _migrations.migrate();
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    MigrationApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

For startup migrations, drop the runner and configure
`jetleaf.data.migration.*`; `MigrationInitializer` runs them before `ddl-auto`.

## A safe release sequence

1. Write a backward-compatible migration (add a nullable column, backfill, enforce later).
2. Run `mode: validate` or `MigrationRunner.validate` locally.
3. Apply migrations as a deployment step with one migrator.
4. Deploy with `ddl-auto: validate` or `none`.
5. Remove old columns only when no deployed version reads them.

Rolling deployments run old and new code together; a destructive migration breaks the old version while it is still serving.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Checksum mismatch | An applied migration was edited | Restore it; add a new migration |
| Duplicate identity | Two migrations share a version/description | Renumber one |
| Out-of-order failure | A new migration is older than the latest applied | Add it correctly or enable `out-of-order` |
| `UnexpectedRollbackException` | An inner transaction failed and was swallowed | Do not ignore transactional errors |
| Startup fails on `validate` | The database is behind the code | Apply migrations |
| Migration waits forever | Another instance holds the lock | Wait, or check a stale lock table row |
| Data disappeared | `ddl-auto: create` in production | Use `validate` or `none` |
| Generated migration is empty | Entities and snapshot already agree | Expected; nothing to apply |
| Generated migration is refused | It contains destructive changes | Review and enable `allow-destructive-changes`, or write it by hand |

For the automatic synchronizer modes in isolation, see
[Schema management](./schema-management.md). For the SQL-specific history and
locking classes, see [Dialects](./dialects.md) and the `jetleaf_data_sql`
barrel.