# Changelog

## 2.2.1

### Generated values

- **Custom id generators** - `@IdGeneratorType` meta-annotation, the `IdentifierGenerator` SPI with `IdentifierGenerationContext`, and `ColumnMetadata.identifierGeneratorClass`. A custom annotation on an `@Id` field takes precedence over `@GeneratedValue`, runs before insert when the id is null, and may be asynchronous.
- **Custom value generators** - `@ValueGenerationType` meta-annotation with `GenerationEvent` (`insert`, `update`, `always`) and the `ValueGenerator`/`ValueGenerationContext` SPI. Generated values are applied before the matching insert or update.
- The generation contexts are abstract interfaces with internal default implementations (`DefaultIdentifierGenerationContext`, `DefaultValueGenerationContext`), so generators depend only on the contracts.

## 2.2.0

### Migration subsystem

- **Configurable, discoverable migrations** — `MigrationAutoConfiguration`,
  `MigrationProperties` (`jetleaf.data.migration.*`, mirroring `spring.flyway.*`
  and `spring.jpa.hibernate.ddl-auto`), and `MigrationInitializer`, wired into
  `DefaultRepositoryContext` so migrations run before `ddl-auto`.
- **Pluggable SPI** — `MigrationSource`, `MigrationResolver`,
  `MigrationHistoryRepository`, `MigrationLockManager`, `MigrationCallback`,
  `MigrationStrategy`, `MigrationNamingStrategy`, `MigrationChecksum`,
  `MigrationResourceLoader`, each with a default implementation registered via
  `@ConditionalOnMissingPod`.
- **Flyway-parity engine** — `MigrationEngine` with migrate, validate, info,
  baseline, repair, clean, undo, and generate; repeatable and undo migrations;
  out-of-order, target, cherry-pick, placeholders, grouping, dry-run, table
  locking, failed-run history, and per-migration callbacks.
- **File-based migrations** — `FileMigrationSource`, a quote/comment-aware
  `SqlStatementSplitter`, filesystem and asset resource loaders, and SQL
  callback scripts (`SqlScriptMigrationCallback`).
- **Entity-driven generation** — `SchemaSnapshot`, `SchemaDiffer`,
  `MigrationScriptWriter`, and `EntityMigrationGenerator` turn `@Entity` changes
  into versioned SQL migrations (`ddl-auto: generate`), with destructive-change
  guardrails.
- **Dialect DDL** — `SqlDialect.buildColumnType`, `buildDropColumnQuery`,
  `buildRenameColumnQuery`, `buildAlterColumnTypeQuery`,
  `buildAlterColumnNullabilityQuery`, and `buildDropIndexQuery`.
- **Customization hooks** — `MigrationConfigurer`, `MigrationEngineFactory`,
  `MigrationOperationsFactory`, and `MigrationCustomization`, so every engine
  collaborator can be replaced from the pod system.
- **Migration discovery stereotype** — `@SchemaMigration` registers a
  `Migration` subclass as a pod.
- **Additional configuration** — `schema`, placeholder
  prefix/suffix/replacement, `ignore-migration-patterns`,
  `skip-executing-migrations`, `validate-migration-naming`, `init-sqls`,
  `encoding`, `clean-on-validation-error`, `mixed`, `dry-run-output`, and
  `skip-default-callbacks`.
- **SQL initialization** — `SqlInitProperties`/`SqlInitRunner`
  (`jetleaf.data.sql.init.*`) for `schema.sql`/`data.sql`, run after
  migrations.
- **Legacy runner** — `MigrationRunner` is now a facade over
  `MigrationEngine` with fully injectable collaborators.
- **Extension bases** — `AbstractMigrationCallback` and
  `AbstractMigrationResourceLoader`.

### Declarative repository runtime

- **Generated repository support** — `GeneratedRepositoryDescriptor` (descriptor
  schema version guard), `RepositoryMetadataVersionException`, and
  `EmptyResultDataAccessException` for required single results that return no rows.
- **Typed pages** — `Repository.createPage` builds a real `Page<T>` from the reified
  repository type, so the erased proxy no longer forces `SimplePage<dynamic>`.
- **Query lookup strategy** — `RepositoryQueryLookupStrategy` can override the
  declared-vs-derived decision; wired through `RepositoryFactorySupport`,
  `DefaultRepositoryExecutor` and `ProxyableRepository`.
- **Name-based `PartTree` resolution** — optional `metadataResolver` callback plus
  `RelationshipMetadata.targetEntityName`, so build tooling can validate derived
  queries against analyzed entities that have no runtime `Type`.
- **Stream results** — `ReturnKind.stream` classifies `Stream<T>` methods; derived and
  declared queries execute as collections for them.
- **Fixes** — `SimplePage.map` / `SlicedChunk.convert` no longer recurse;
  `DefaultEntityMetadataRegistry.get<T>()` rebuilds when a cached entry was created as
  `EntityMetadata<dynamic>` by `getForType`; relationship metadata can carry a target
  entity name.

### Transaction subsystem

- **Manager hierarchy** - `PlatformTransactionManager` -> `AbstractPlatformTransactionManager` (propagation, suspension, completion, timeout, global rollback and synchronization) -> `DataSourceTransactionManager` (pooled resource only).
- **Resources and status** - `TransactionResource`, `PooledConnectionTransactionResource`, a standalone `TransactionContext`, and an expanded `TransactionStatus` (`isNestedTransaction`, `hasSavepoint`, `getSavepointName`, `markCompleted`, `isReadOnly`, `getSuspendedResources`).
- **Synchronization** - `TransactionSynchronization`/`AbstractTransactionSynchronization` and `TransactionSynchronizationManager` for `beforeCommit`, `beforeCompletion`, `afterCommit` and `afterCompletion`.
- **Programmatic API** - `TransactionTemplate`.
- **Propagation and isolation** - `Propagation.nested` (savepoints) and `Isolation.defaultIsolation`.
- **Driver capabilities** - `supportsIsolationLevels`/`setIsolationLevel` and `supportsSavepoints`/`createSavepoint`/`rollbackToSavepoint`/`releaseSavepoint` on `DatabaseClient` and `PooledConnection`.
- **Exceptions** - `UnexpectedRollbackException` and `TransactionTimedOutException`.
- **Auto-configuration** - a `PlatformTransactionManager` pod from an available `ConnectionFactory`, and a conditional `TransactionInterceptor` with `TransactionalMethodInterceptor` as its default.

### Connection pooling and driver

- **Hierarchy** - `AbstractConnectionPool` owns the algorithm and `DefaultConnectionPool` is its concrete implementation.
- **Pool configuration** - `minIdle`, `idleTimeout`, `maxLifetime` and `leakDetectionThreshold`, plus `closeGracefully` and lease leak reporting.
- **Factories** - `ConnectionPoolFactory`/`DefaultConnectionPoolFactory`, registered as a pod.
- **Execution helpers** - `DatabaseExceptionTranslator`/`DefaultDatabaseExceptionTranslator` and `DatabaseTemplate`.
- **Client capabilities** - `DatabaseClient` composes `SqlCapableClient`, `DocumentCapableClient`, `TransactionCapableClient` and `CloseableClient`.

### Dialects

- **Type mapper hierarchy** - a `TypeMapper` root implemented by `SqlTypeMapper` and `DocumentTypeMapper`; `SqlTypeMapper.getColumnType` is now a template method with per-dialect hooks (`getIntegerType`, `getBooleanType`, `getDecimalType`, `getJsonType`, `getDefaultType`, ...). Collections map to `JSONB`, `JSON` or `TEXT`.
- **SQL hierarchy** - `SqlDialect` is the contract; `AbstractSqlDialect` implements it through the `SqlQueryRendering`, `SqlDmlSupport` and `SqlDdlSupport` mixins, with named `SqlRenderContext`, `JoinPlan` and `Join` helpers.
- **Document hierarchy** - `AbstractDocumentDialect` between `DocumentDialect` and `MongoDialect`.
- **Introspection** - schema-qualified column and index queries for every SQL engine.
- **Registry** - `DialectRegistry.getDefaultDialect`; `ConfigurableDialectRegistry.registerDialect`, `registerUrlPattern` and `setDefaultDialect`.

### Repository context and packages

- `RepositoryTypeResolver`/`RepositoryTypeResolverRegistry` replace the hard-coded repository classification chain.
- `RepositoryContextParticipant` decouples the repository context from migrations and schema synchronization; migration and schema-synchronization participants run in order.
- `RepositoryContextDependencies` centralizes optional-pod resolution, and `EntityTypeDiscoverer` shares entity discovery.
- `TransactionManagerBinder` is an interface with `DefaultTransactionManagerBinder`.
- `RepositoryType` values are lowerCamelCase, `DataRepositoryDefinition` takes named parameters, and repository definition keys include the parameter signature.
- The migration, transaction and driver packages were reorganized into concept folders.

### Exceptions

- The single exception file was split into concern-grouped files under `src/exception/` (`constraint`, `concurrency`, `result`, `resource`, `transaction`, `mapping`, `migration`), re-exported by the public barrel.

### Compatibility notes

This release is versioned as a minor, but several public contracts changed. Treat it as a major when upgrading.

- `MigrationEngine` is now an interface; construct `DefaultMigrationEngine`.
- `MigrationEvent` was renamed `MigrationCallbackContext`.
- `DdlAutoMode`, `Isolation` and `Propagation` gained values; exhaustive switches must handle them.
- `RepositoryType` values were renamed.
- `TransactionContext` moved and now holds a `TransactionResource`.
- `SqlDialect` implementers should extend `AbstractSqlDialect`.

## 2.1.0 — 2026-11-18

**Full implementation of `roadmap/jetleaf_data.md`** — the persistence layer is
now feature-complete (269 unit tests passing).

### Refactored

- **Enterprise JetLeaf API alignment**: Replaced Dart property getters/setters with explicit method-style APIs (e.g. `getMaxConnections()`, `getActiveCount()`, `getIdleCount()`), removed trivial annotation field-wrapper getters, and added comprehensive `{@template}` / `{@macro}` Dartdoc documentation across all libraries, classes, and methods.
- **Module & annotation consolidation**: Grouped `lib/src/annotation/` into 7 domain files, merged small value/enum/helper types and `Configurable*` interface pairs into their parent domain files, removed all `export` directives from `lib/src/` (keeping exports strictly in top-level `lib/*.dart` barrels), and removed the duplicate `@Repository` annotation from `annotation.dart` in favor of `jetleaf_core`'s `@Repository`.
- **Annotation naming**: Renamed `@Version` to `@DataVersion` in `auditing.dart` to avoid collision with `Version` in `jetleaf_core`.
- **Removed `annotation_reader.dart` workaround**: Now relies directly on `jetleaf_core`'s reified generic type resolution (`TypeReifier`).

### New

- **Hot Reload & Entity Metadata Eviction** — `DefaultEntityMetadataRegistry.evict(entityType)` and `DefaultRepositoryContext` (`RefreshablePod`) evict modified `@Entity` metadata, rebuild modified `@Repository` definitions, and re-run `AutoSchemaSynchronizer` on Hot Reload without dropping `DefaultConnectionPool`.

- **Automatic schema synchronization (`ddl-auto`)** — Added `AutoSchemaSynchronizer`, `DdlAutoMode` (`none`, `validate`, `update`, `create`, `createDrop`), and `SchemaSynchronizationResult`, wired into `DefaultRepositoryContext` via `jetleaf.data.ddl-auto` (with `SqlDialect.buildAddColumnQuery` and `buildInspectColumnsQuery` for `ALTER TABLE ... ADD COLUMN` and schema introspection on startup/restart/hot reload).

- **Entity mapping** — `@Entity`, `@Table`, `@Id`, `@GeneratedValue`
  (`autoIncrement`/`identity`/`uuid`/`snowflake`), `@Column`
  (name/nullable/unique/length/precision/scale/columnDefinition/insertable/updatable),
  `@Transient`, `@Index`/`@Indexes`, `@OneToOne`, `@OneToMany`, `@ManyToOne`,
  `@ManyToMany` (cascade + fetch + join columns), `@CreatedDate`,
  `@LastModifiedDate`, `@Version` — all reflection-driven via `EntityMetadata`.
- **Query derivation** — `PartTree` parser: `findBy…`, `countBy…`, `existsBy…`,
  `deleteBy…` with `And`/`Or`, nested property paths (`profile.bio`), `OrderBy`,
  `Top`/`First<N>`, `Distinct`, `IgnoreCase`, operator aliases (`Is`, `IsNot`).
- **Dialects** — PostgreSQL (`$n`, `RETURNING`), MySQL/MariaDB (backticks,
  `AUTO_INCREMENT`, upsert suffix), SQLite (embedded), MongoDB (BSON filters,
  `$regex` escaping, `$and`/`$or` deep-merge) + `DialectRegistry` with URL
  inference and custom-dialect registration.
- **Schema migration** — `SqlMigration`/`MigrationRunner` with versioned
  migrations, checksums, drift detection and rollback; `SchemaGenerator` for
  DDL from entity metadata (`CREATE TABLE`, `CREATE INDEX`).
- **Transactions** — `@Transactional` AOP interceptor (Spring propagation and
  isolation semantics), `PlatformTransactionManager`/`DataSourceTransactionManager`,
  zone-bound ambient transactions with rollback-only propagation, read-only
  hints, `rollbackFor`/`noRollbackFor` (both Dart throwable roots, `Exception`
  and `Error`, roll back by default).
- **Repository runtime** — `JetleafRepository` interface,
  `SimpleJetleafRepository` (CRUD, batching, derived queries, auditing,
  optimistic locking), `RepositoryFactorySupport` (custom base hook),
  `DynamicRepositoryProxy` for `dynamic` call sites.
- **Driver abstraction** — `DatabaseClient`, `ConnectionFactory`,
  `ConnectionPool`, `DefaultConnectionPool` (bounded, validated, FIFO wake-up),
  `PooledConnection` (rolls back uncommitted transactions on lease return),
  `RowMapper`/`EntityRowMapper` (row → entity mapping).
- **`TypeConverterRegistry`** — `bool` ↔ `0/1`, `DateTime` ↔ ISO-8601/millis,
  `Enum` ↔ `String`, `int` ↔ `double`; extensible for encrypted/JSON attributes.
- **Exceptions** — `DataAccessException` hierarchy (`OptimisticLockException`,
  `EntityNotFoundException`, `DuplicateKeyException`, `MandatoryTransactionException`,
  `MigrationException`, `QueryDerivationException`, …).

### Existing scaffolding kept and hardened

- `Repository`/`CrudRepository`/`ListCrudRepository`/`PagingAndSortRepository`
  kept for backwards compatibility; the new hierarchy composes them.
- Fixed pre-existing defects found while building: `Sort.UNSORTED` infinite
  recursion, `AbstractPageRequest` asserting page numbers `> 0` (zero-based
  pages rejected), ambiguous `Repository` imports in package sources.
- `DataAutoConfiguration` registers the dialect registry and the transactional
  interceptor + manager binder (`TransactionManagerBinder` auto-binds an
  explicit `PlatformTransactionManager` pod or an implicit
  `DataSourceTransactionManager` from `ConnectionFactory`).

### Notes

- `jetleaf_data` does **not** depend on `jetleaf_security` — the modules are
  independent; security is not a prerequisite.
- `jl build` from `pub-cache` is stale for this workspace; use
  `dart run jetleaf_tools build --test` to generate the reflection registry.