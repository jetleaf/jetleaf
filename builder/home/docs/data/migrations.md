---
title: Migrations and schema management
description: Evolve schemas with versioned Migration classes, MigrationRunner, SchemaGenerator, and AutoSchemaSynchronizer.
---

# Migrations and schema management

Jetleaf offers three complementary tools for schema work:

| Tool | Use |
| --- | --- |
| `SchemaGenerator` | Produce DDL (`CREATE TABLE`, `CREATE INDEX`) from entity metadata. |
| `Migration` + `MigrationRunner` | Apply ordered, checksum-verified migrations and record them in the database. |
| `AutoSchemaSynchronizer` | Synchronize schemas automatically according to `jetleaf.data.ddl-auto`. |

## How the three tools relate

Entity metadata is the source. `SchemaGenerator` turns it into DDL. `AutoSchemaSynchronizer` compares that DDL with the live database and applies changes according to `ddl-auto`. `MigrationRunner` records versioned statements in a table and applies them in order.

They overlap on purpose. `ddl-auto` is for development speed. Migrations are for controlled production change. Do not run both against the same production schema.

## Versioned migrations

A migration has a version and an `up` operation that applies one or more statements:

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
        created_at TIMESTAMP
      )
    ''');
  }
}

final class AddUserActive extends Migration {
  const AddUserActive();

  @override
  MigrationVersion getVersion() => MigrationVersion.parse('V2__add_user_active');

  @override
  Future<void> up(MigrationOperations operations) async {
    await operations.execute(
      'ALTER TABLE users ADD COLUMN active BOOLEAN NOT NULL DEFAULT TRUE',
    );
  }
}
```

For plain SQL files, `SqlMigration` wraps a version and a list of statements:

```dart title="lib/migrations.dart"
final createUsers = SqlMigration(
  MigrationVersion.parse('V1__create_users'),
  [
    'CREATE TABLE users (id VARCHAR(36) PRIMARY KEY, email_address VARCHAR(320) NOT NULL)',
    'CREATE UNIQUE INDEX idx_users_email ON users (email_address)',
  ],
);
```

## `MigrationVersion`

Versions are ordered sequences of integers, optionally with a description:

- `MigrationVersion([1])` — `1`
- `MigrationVersion([1, 2], 'add user active')` — `1.2 (add user active)`
- `MigrationVersion.parse('V1__create_users')` — parses the Flyway-style filename into version `1` with description `create users`.
- `MigrationVersion.parse('2_1')` and `MigrationVersion.parse('2.1')` — version `2.1`.

Versions are compared numerically segment by segment, so `1.10` sorts after `1.2`. Use `getValue()`, `getDescription()`, `getSegments()`, and `compareTo(...)`.

## Running migrations

```dart title="bin/migrate.dart"
final runner = MigrationRunner(client, const PostgreSqlDialect());

final result = await runner.migrate([
  const CreateUsers(),
  const AddUserActive(),
]);

print('Applied: ${result.getApplied().length}');
print('Skipped: ${result.getSkipped().length}');
```

`MigrationRunner` guarantees:

- **Bookkeeping** in the `jetleaf_schema_migrations` table (or a collection of the same name for document stores), storing version, description, checksum, and `applied_at`. The SQL schema is `version VARCHAR(255) PRIMARY KEY`, `description VARCHAR(1024)`, `checksum VARCHAR(64) NOT NULL`, `applied_at TEXT NOT NULL`.
- **Ordering**: pending migrations run in ascending version order. For SQL dialects each migration, including its bookkeeping row, runs in its own transaction; document dialects run it without a transaction.
- **Idempotency**: migrations already recorded are skipped on subsequent runs.
- **Integrity**: changing an already-applied `SqlMigration`'s statements changes its checksum and aborts the run with `MigrationException`.
- **Duplicate detection**: two migrations with the same version abort before anything is applied.

The checksum is FNV-1a over the version plus the statements. For a custom `Migration` that executes SQL inside `up()`, only the version and runtime type are hashed, so editing the SQL in `up()` is **not** detected. Only `SqlMigration` statement edits are.

`validate(migrations)` returns the `MigrationVersion`s whose recorded checksum differs from the supplied migration. It does not detect supplied migrations that are missing from the database or extra applied versions, and it does not throw; inspect the returned list. `MigrationRunResult` exposes `getApplied()`, `getSkipped()`, and `getTotal()`.

Migrations are up-only: there is no `down`, undo or revert API, and the only rollback is within a failed SQL migration. There is also no migration lock, so run a single migrator at a time. Each migration is its own transaction, so earlier migrations stay applied if a later one fails.

## Generating DDL from entities

`SchemaGenerator` renders DDL from entity metadata, using the active dialect's types, quoting, and auto-increment rules:

```dart title="bin/schema.dart"
final generator = SchemaGenerator(const PostgreSqlDialect());

final result = generator.generateForType(User);
for (final statement in result.getStatements()) {
  print('$statement;');
}

for (final schema in generator.generateForTypes([User, Article, Comment])) {
  print('-- ${schema.getTableName()}');
  print(schema.getStatements().join(';\n'));
}
```

`generateForType(Type)` resolves metadata from the shared `EntityMetadataRegistry`; `generateFor(EntityMetadata)` uses metadata directly; `generateForTypes(Iterable<Type>)` returns one result per entity. A `SchemaGenerationResult` carries the entity type, table name, and generated statements, including entity indexes.

This is useful when bootstrapping a first migration or exporting a schema for review.

## Automatic synchronization (`ddl-auto`)

Set `jetleaf.data.ddl-auto` to control startup schema synchronization:

```yaml title="resources/application.yaml"
jetleaf:
  data:
    ddl-auto: update
```

| Mode | Startup behavior |
| --- | --- |
| `none` | No synchronization. |
| `validate` | Verifies tables and columns exist; throws `MigrationException` on mismatch. |
| `update` | Creates missing tables and indexes, adds newly introduced columns with `ALTER TABLE`. Default when a database client and dialect are available. |
| `create` | Drops and recreates entity tables on startup. |
| `create-drop` | Drops and recreates entity tables on startup, then drops them on shutdown. |

Synchronization can also be driven directly:

```dart title="bin/sync.dart"
final synchronizer = AutoSchemaSynchronizer(
  client: client,
  dialect: const SqliteDialect(),
  mode: DdlAutoMode.update,
);

final report = await synchronizer.synchronize([User, Article]);
print('Created tables: ${report.getTablesCreated()}');
print('Added columns: ${report.getColumnsAdded()}');
print('Created indexes: ${report.getIndexesCreated()}');
```

`AutoSchemaSynchronizer` accepts either a `DatabaseClient` or a `ConnectionFactory` (prefer a pool in production). It only applies SQL DDL for relational dialects; document databases are skipped. `SchemaSynchronizationResult` reports created tables, added columns, created indexes, dropped tables, and every executed statement.

### Choosing a strategy

| Environment | Recommended |
| --- | --- |
| Local development | `ddl-auto: update` or a disposable `create-drop` database. |
| CI integration tests | `create-drop` on an ephemeral database. |
| Staging and production | Versioned `Migration`s applied before deploy, with `ddl-auto: validate` or `none`. |

Automatic DDL cannot rename or drop columns safely, and drops in `create` and `create-drop` are destructive.

Caveats of the automatic path:

- `update` inspects columns only. It does not detect removed or renamed columns, changed types or dropped indexes. When a table already exists it re-issues every `CREATE INDEX`; on MySQL, which has no `CREATE INDEX IF NOT EXISTS`, a second startup can fail on an existing index.
- `validate` checks table existence and column names, not types, nullability, indexes or extra columns.
- Synchronization silently does nothing when no client/pool or no dialect is registered, so a misconfigured app can appear to have run it.

Keep production changes explicit and reviewed as migrations.

## A safe release sequence

1. Write a backward-compatible migration. Add a nullable column, backfill it, then enforce the constraint in a later release.
2. Validate locally with `MigrationRunner.validate`.
3. Apply migrations as a deployment step, with one runner.
4. Deploy the application with `ddl-auto: validate` or `none`.
5. Remove old columns only after no deployed version reads them.

Rolling deployments run old and new code at once. A destructive migration breaks the old version while it is still serving traffic.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Checksum mismatch | An applied migration was edited | Restore it and add a new migration |
| Duplicate version | Two migrations share a version | Renumber one |
| Startup fails on `validate` | The database is behind the code | Apply the migrations |
| Migration hangs | Another process holds a connection or lock | Run one migrator at a time |
| Data disappeared | `ddl-auto: create` in production | Use `validate` or `none` |
| Renamed column lost data | Automatic sync cannot rename | Write an explicit migration |

## Migrations with a pool

`MigrationRunner(DatabaseClient client, DatabaseDialect dialect)` takes a client, not a pool. In production, lease a `PooledConnection` from your pool (or pass a dedicated client), close it yourself when the run finishes, deploy migrations as a step before serving traffic, and ensure only one process runs them at a time.
