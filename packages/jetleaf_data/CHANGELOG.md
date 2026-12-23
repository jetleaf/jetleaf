# Changelog

## 2.4.0 - 2026-12-23

### Added

- **JQL**: a JetLeaf Query Language front end with `JqlTokenizer`, `JqlParser`, `JqlAst` and `JqlTranslator`, exported from `package:jetleaf_data/query.dart`, so query methods can be written in JQL as well as derived names.
- **Cursor streaming**: `RowCursor` and cursor-based repository reads (`openCursor`), with a materialized fallback for drivers without a native cursor and stream support that closes the cursor on completion, failure or cancellation.
- **Querydsl-style DSL**: type-safe query building alongside criteria queries.
- **Dynamic projections** and **repository fragments**: projection types can be chosen per call, and custom repository fragments are composed into generated repositories.
- **Reactive repositories**: the `reactive.dart` surface for reactive repository contracts.
- **Caching**: repository-level cache regions (`RepositoryCache`), per-entity regions and cache statistics.
- **Tenancy**: tenant-aware execution and the `tenancy.dart` surface.
- **Persistence deltas**: the persistence context tracks ordered deltas consumed at flush instead of re-diffing whole entities.
- **Inheritance writes**: insert/update/delete planning across joined, single-table and table-per-class hierarchies.

### Changed

- **Package split**: the relational SQL layer moved to `jetleaf_data_sql` and the document/MongoDB layer to `jetleaf_data_mongo`; the PostgreSQL, MySQL, SQLite, MongoDB, Supabase and Firebase drivers now live in their own packages. `jetleaf_data` keeps the engine-agnostic core.
- **Migrations**: reworked the migration platform, schema generation and synchronization, and script/history handling on top of the extracted SQL package.
- **Documentation**: the README and package docs were rewritten around the split packages.
- **Dependency alignment**: `jetleaf_core ^2.1.0` and `jetleaf_plugin ^1.0.0`; the SQL package is a dev dependency again.

## 2.3.0

### Fetch joins

- **Eager to-one fetch joins** - to-one relationships declared with `FetchType.eager` are `LEFT JOIN`ed by every select and projected as `<alias>_<column>`, and `EntityRowMapper` hydrates the related entity from those aliased columns. The `FetchPlan` value type defines the alias convention shared by the SQL renderer and the mapper.
- **Explicit and nested fetch plans** - `QueryCriteria.fetchPaths` (with `getFetchPaths()` and `copyWith`), merged with eager paths by `JoinPlan`; nested to-one paths such as `profile.address` chain `LEFT JOIN`s and hydrate recursively.
- **To-many batching** - collection fetch paths are never joined; the repository runs one follow-up query per collection with deduplicated owner ids and groups children by foreign key (one-to-many and join-table shapes). Root limit/offset apply only to the root query.

### Generated values

- **Custom id generators** - `@IdGeneratorType` meta-annotation, the `IdentifierGenerator` SPI with `IdentifierGenerationContext`, and `ColumnMetadata.identifierGeneratorClass`. A custom annotation on an `@Id` field takes precedence over `@GeneratedValue`, runs before insert when the id is null, and may be asynchronous.
- **Custom value generators** - `@ValueGenerationType` meta-annotation with `GenerationEvent` (`insert`, `update`, `always`) and the `ValueGenerator`/`ValueGenerationContext` SPI. Generated values are applied before the matching insert or update.
- The generation contexts are abstract interfaces with internal default implementations (`DefaultIdentifierGenerationContext`, `DefaultValueGenerationContext`), so generators depend only on the contracts.

### Lazy relationships

- **`@Lazy()`** field marker plus `LazyReference<T>` (interface -> abstract -> default) with cached, deduplicated async loads, `peek`, `isLoaded`, `clear` and value semantics.
- **`LazyLoader`/`DefaultLazyLoader`** loads to-one relationships through the persistence context or repository, and to-many relationships with one batched read.
- **Generated accessors** - `LazyRelationshipExtension` in the `jetleaf_data` build plugin emits `load<Property>()` and `<property>Reference` extensions under `_jetleaf/proxies/data/lazy/`, recorded in `lazy_manifest.json`. This is explicit async loading, not a transparent proxy: Dart getters cannot await database I/O.

### Persistence context

- **`PersistenceContext`** - a zone-scoped first-level cache with an identity map, entity states (`pending`, `managed`, `detached`, `removed`), snapshot-based dirty checking over columns and collection fields, cascade registration for `persist`/`remove`, foreign-key linking for cascaded children, and ordered pending insert/update/delete queues.
- **`PersistenceContextHolder`** and **`UnitOfWork`** bind a context to a block of work; `UnitOfWork.runInTransaction` binds it to a transaction, flushes before commit, and rolls back on failure.
- The context follows the Jetleaf hierarchy: `PersistenceContext` → `ConfigurablePersistenceContext` → `AbstractPersistenceContext` → `DefaultPersistenceContext`, with `EntitySnapshot` extracted as the dirty-checking value object and `UnitOfWork`/`DefaultUnitOfWork` for zone binding.
- **Repository integration** - inside a context, `save`, `delete` and `deleteById` register work, `findById` returns the identity-mapped instance, `flush` writes pending inserts, dirty updates and removals, and `getReferenceById` returns an id-only reference.
- Relationship fields are now reflectively readable and writable through `EntityMetadata`, so cascade and snapshot code can access them.
- **Managed collections** - `orphanRemoval` on to-many relationships, `CollectionChange`, `getCollectionChanges`/`processCollectionChanges`, element-identity snapshots, and flush-time FK linking/unlinking. Added children are persisted and linked to the owner; removed children are unlinked or removed as orphans.

### Repository extensibility

- **Markers** - `Persistable<T>` (`isNew`/`getId`), `Streamable<T>` and `Window<T>`, plus the `@NoRepositoryPod()` and `@RepositoryDefinition(domainType, idType)` annotations.

### Entity callbacks and domain events

- **Lifecycle callbacks** - `EntityCallback<T>` with `BeforeSaveCallback`, `AfterSaveCallback`, `BeforeConvertCallback`, `AfterConvertCallback` and `AfterLoadCallback`, dispatched by `EntityCallbacks`/`DefaultEntityCallbacks` in stable order.
- **Domain events** - `@DomainEvents()` and `@AfterDomainEventPublication()`, with `DomainEventsPublisher`/`DefaultDomainEventsPublisher` publishing aggregate events through the application event bus.

### Document store (MongoDB)

- **Mongo annotations** - `@Document`, `@DBField`, `@DBRef`, `@Indexed`, `@CompoundIndex`, `@TextIndexed`, `@GeoSpatialIndexed` and `@Tailable`.
- **Builders** - `MongoCriteria`, `MongoUpdate` and `MongoAggregation` (rendering pipeline stages), plus `MongoIndexSpecification`.
- **`MongoTemplate`** - insert/find/update/delete/count/distinct/aggregate through the document client, with an injectable `MongoAggregationExecutor` for drivers that support aggregation.

### Execution and driver depth

- **Row cursors** - `RowCursor`/`QueryCursor` with `AbstractRowCursor` and `MaterializedRowCursor`, and `DatabaseClient.openCursor` (defaults to materializing through `query`).
- **Statement options** - `StatementOptions` (`fetchSize`, `queryTimeout`, `maxRows`) with `queryWithOptions`/`executeWithOptions`.
- **Batch execution** - `BatchExecutor`/`DefaultBatchExecutor` over `BatchStatement`, retaining per-statement result counts.
- **Stored procedures** - `StoredProcedureCall`/`SimpleStoredProcedureCall` and the `ProcedureExecutor` SPI.
- **Driver exception translation** - `DriverExceptionTranslator` and an immutable `TranslatorRegistry` with a default fallback.

### Cross-cutting infrastructure

- **Repository cache** - `RepositoryCache`/`DefaultRepositoryCache` (optional LRU bound), `RepositoryCacheManager` with per-entity regions, eviction policies and hit/miss statistics, and a `CachingDatabaseClient` decorator.
- **Multi-tenancy** - zone-scoped `TenantContext`, `TenantResolver` with fixed and header implementations, and `TenantAwareDatabaseClient` (document filters are always scoped; SQL requires a `SqlTenantPredicateRenderer`).
- **Read/write routing** - `ReadWriteRoutingDatabaseClient` with a lexical `StatementClassifier` and replica selection.
- **XA contracts** - `XaResource`, `XaTransactionManager`/`DefaultXaTransactionManager` two-phase coordination and an in-memory test participant. This is not JTA parity: no durable log, recovery or heuristics.

### Dynamic queries

- **Specification** - `Specification<T>` with `and`/`or`/`not`/`allOf`/`anyOf`/`where`, `SpecificationPredicate`, `AbstractSpecification` and `DefaultSpecification` leaf factories (equality, like, comparisons, between, in, null and boolean checks).
- **Query by Example** - `Example<T>`, `ExampleMatcher` (string matchers, ignored paths, ignore-case and null handling, matching-all/any), `ExamplePredicate` and `ExamplePredicateBuilder`.

### Query features

- **New operators** - `IsEmpty`, `IsNotEmpty`, `Matches`, `Exists`, `NotExists`, `Near`, `Within`, plus predicate-wide `AllIgnoreCase`. Operators that cannot be rendered portably fail loudly (`QueryDerivationException` or `UnsupportedOperationException`) instead of silently degrading.
- **Annotations** - `Query.countQuery`, `Modifying.flushAutomatically`, `@Lock` with `LockModeType`, `@EntityGraph`, `@QueryHint`/`@QueryHints` and `@Procedure`.
- **Procedure support** - `ProcedureMethodExecutor`/`DefaultProcedureMethodExecutor` and the `ProcedureInvoker` callback (named to avoid the driver-level `ProcedureExecutor`).

### Entity mapping depth

- **Embeddables** - `@Embeddable`, `@Embedded`, `@AttributeOverride(s)`, nested attribute paths (`address.city`) in metadata and row mapping, and `@EmbeddedId` composite identifiers.
- **Converters and value types** - `@Convert`, `@Enumerated`/`EnumType`, `@Temporal`/`TemporalType` and `@Lob`, with field-level converters taking precedence over the global chain.
- **Inheritance and collections** - `@MappedSuperclass`, `@Inheritance`/`InheritanceType`, `@ElementCollection`, `@CollectionTable` and `@MappedCollection` recorded in metadata.
- **Lifecycle callbacks** - `@PrePersist`, `@PostPersist`, `@PreUpdate`, `@PostUpdate`, `@PreRemove`, `@PostRemove`, `@PostLoad` and `@EntityListeners`, invoked around repository writes and after row hydration.
- **Named queries and soft delete** - `@NamedQuery(ies)` lookup on `EntityMetadata`, and opt-in `@SoftDelete` turning deletes into flag updates and filtering reads.

### Packaging

- **Barrels** - `tenancy.dart` and `persistence.dart` at the package root, re-exported by `jetleaf_data.dart`.
- No `src/` file contains an `export` directive: annotation files no longer re-export siblings, and consumers import the specific annotation library they use.

### Conventions

- `@Field` (MongoDB) was renamed `@DBField` to avoid colliding with `Field` in `jetleaf_core`.
- Ordering contracts (`MigrationCallback`, `MigrationConfigurer`, `RepositoryTypeResolver`, `RepositoryContextParticipant`, `EntityCallback`) implement `Ordered`, and sorting uses `OrderComparator`.
- Framework code throws Jetleaf exception classes (`IllegalArgumentException`, `IllegalStateException`, `UnsupportedOperationException`, ...) instead of Dart core errors.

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