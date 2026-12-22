# Changelog

## 1.0.0

Initial extraction of the relational SQL layer from `jetleaf_data` into its own
package, consolidating the SQL engine so that `jetleaf_data` no longer ships a
second copy.

### Dialects

- **SQL dialect contracts** - `SqlDialect`, `SqlTypeMapper` and
  `SqlParameterStyle`, extending the engine-agnostic `DatabaseDialect` and
  `TypeMapper` contracts that stay in `jetleaf_data`.
- **SQL rendering** - `AbstractSqlDialect`, `SqlQueryRendering`,
  `SqlDdlSupport`, `SqlDmlSupport`, `SqlRenderContext`, `Join` and `JoinPlan`
  for criteria, predicate, join, ordering, paging and lock rendering.
- **Engine dialects** - PostgreSQL (`PostgreSqlDialect`, `PostgresTypeMapper`),
  MySQL/MariaDB (`MySqlDialect`, `MySqlTypeMapper`) and SQLite
  (`SqliteDialect`, `SqliteTypeMapper`).
- `PostgresDialectContributor`, `MySqlDialectContributor`,
  `SqliteDialectContributor` and the composite `SqlDialectContributor` now live
  here. `SqlDialectConfigurer` (a `DataConfigurer`) registers the dialects,
  aliases and URL patterns with the application's `DialectRegistry`.
- The PostgreSQL, MySQL/MariaDB and SQLite dialects, type mappers and the
  `sql/` rendering/DDL/DML/join-plan support are owned exclusively by this
  package.

### SQL migrations

- **Schema model** - `SchemaSnapshot`, `SchemaTable`, `SchemaColumn`,
  `SchemaIndex` and their JSON round-trip, plus file and in-memory snapshot
  repositories.
- **Diff and generation** - `SchemaDiffer`, `DefaultSchemaDiffer`,
  `SchemaDiff`, `SchemaChange`, `SchemaGenerator`, `DefaultSchemaGenerator`,
  `MigrationScriptWriter` and `DefaultMigrationScriptWriter`.
- **Synchronization** - `SchemaSynchronizer`, `AutoSchemaSynchronizer`,
  `SchemaSynchronizerFactory`, `SchemaSynchronizationParticipant` and DDL auto
  modes.
- **Script and history** - `SqlStatementSplitter`, `SqlInitProperties`,
  `SqlInitRunner`, `SqlScriptMigrationCallback` and
  `SqlMigrationHistoryRepository`.
- **Entity-driven generation** - `EntityMigrationGenerator`, `GeneratedMigration`
  and `MigrationGenerator`.
- Added `SqlMigrationPlatform`, a `MigrationPlatform` that supplies the SQL
  history repository, table lock manager, entity migration generator and
  `schema.sql`/`data.sql` initialization to the engine-neutral initializer in
  `jetleaf_data`.
- Added `SqlMigrationAutoConfiguration`, which registers the SQL migration
  collaborators as pods (`SchemaSnapshotRepository`, `SchemaDiffer`,
  `MigrationScriptWriter`, `SchemaGenerator`, `SchemaSynchronizerFactory`,
  `SchemaSynchronizationParticipant`, `SqlInitProperties`,
  `MigrationPlatform` and `DataConfigurer`).
- The schema model and migration contracts (`SchemaSnapshot`, `SchemaDiff`,
  `SchemaDiffer`, `SchemaGenerator`, `MigrationScriptWriter`,
  `SchemaSnapshotRepository`, `SchemaSynchronizer`, `MigrationGenerator`,
  `GeneratedMigration`, `SqlStatementSplitter`) stay in `jetleaf_data` and are
  re-exported here.

### Package

- `sql.dart`, `postgres.dart`, `mysql.dart`, `sqlite.dart` and `migration.dart`
  sub-libraries, plus the `jetleaf_data_sql.dart` umbrella barrel.
- Focused dialect, DDL/DML and query-rendering tests that do not depend on the
  runtime AOT registry.
