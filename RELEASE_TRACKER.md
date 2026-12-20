# Release Tracker

Pending changes per package. Update the package's `CHANGELOG.md` and bump its version before publishing, in the order below.

Each package starts with a plain-language line, then the technical detail. "Committed" means it is on `2.1.3`. "In progress" means it is in the working tree and not yet committed.

## jetleaf_core (2.1.0) - publish first

> In plain terms: Jetleaf can now describe Dart's own built-in error types, so exception handling works correctly in compiled applications.

### Added

- SDK type-hierarchy metadata on `MaterializedLibrary`: `registerTypeHierarchy`, `superClassOfType`, `interfacesOfType` and `qualifiedNameOfType`.
- Synthesized Dart SDK declarations now report their real owning library (for example `dart:core.StateError`) and take part in `Class` assignability and subclass checks.
- `Constant` entries for source and generated file extensions (`.dart`, `.g.dart`, `.freezed.dart`) and the `package:` URI prefix.
- `JetleafPaths` helpers for the main and test cache directories under the workspace.

### Fixed

- `@ExceptionHandler(StateError)` did not match synthesized Dart SDK error types in AOT reflection. Synthesized declarations now get their superclass and interface links from generated metadata instead of hardcoded lists.

### Changed

- Cache path and serializer helpers were updated for the workspace cache layout.
- The runtime material library now synthesizes declarations from the registered hierarchy.
- Repeated `'package:synthetic'` literals were replaced with `Constant.SYNTHETIC_PACKAGE`.

## jetleaf_tools (1.1.3) - publish after jetleaf_core

> In plain terms: The build tool now generates repository implementations from declarative interfaces, validates them before keeping anything, runs a pluggable extension system, and can execute build extensions written inside the project being built.

> Suggested next version: **1.2.0** (minor: new generator and extension APIs, plus a new `jetleaf_data` dependency).

### Added (committed)

- `AotSdkTypeRegistryWriter` generates `registry_sdk_types.g.dart` from the installed Dart SDK sources using the analyzer, without `dart:mirrors`.
- `AotRegistrarWriter` adds the generated part and the SDK imports, and calls hierarchy registration during runtime initialization.
- `AotDataProxyWriter` emits the data proxy sources.
- A repository source pipeline: scan a repository contract, resolve its base kind, validate it with structured diagnostics, emit generated Dart, and write a JSON manifest. It introduces `RepositoryContractModel`, `RepositoryDiagnostic`, `SymbolId`, `TypeRef`, and scanner, resolver, validator, emitter and manifest writer contracts.
- Cache contracts split into a reader, a scanner and a writer, plus a shared source manifest.
- Regression tests for cache invalidation, runtime declaration cleanup, repository contract resolution, source validation and the AOT data proxy.

### Fixed (committed)

- The binary cache was written with an empty file manifest, so `CacheManager.isValid` always returned `true` and modified, added or deleted sources were never detected.
- Cache validation now compares the complete current file set with exact mtimes, without the 1000ms tolerance and including added files.
- `jl dev` retriggered its own warm forever because generated `lib/_jetleaf` writes were treated as source changes.
- File changes were dropped while a warm was running; they are now queued and replayed.
- Deleted files aborted the reload compile batch. They are filtered from compilation but kept in the delta.
- `jl run` could hang for ten minutes when the entry VM died before its command server was ready.
- Reload and restart reused stale runtime declarations. The isolate now clears and rescans them.
- Entry isolates dispatched through a stale AOT registry. Warm now regenerates both the main and test registries.
- The watcher ignored asset edits (`.yaml`, `.properties`, `.jtl`, `.html`, `.env`, ...). It now watches them.

### Changed (committed)

- Bump the `jetleaf_core` dependency once core is published.
- Repeated `'package:synthetic'` literals were replaced with `Constant.SYNTHETIC_PACKAGE`.
- Structural changes (constructor, hierarchy, members) reboot the entry isolate from a freshly compiled dill. Body-only edits keep the in-place hot reload. In-place structural reload produced mixed old and new code, so it is not enabled.

### In progress (working tree, not committed)

#### Data AOT: declarative repository generation

- `AotDataProxyWriter` turns an abstract `@Repository` contract into a concrete implementation under `lib/_jetleaf/proxies/data/`. It indexes the project's classes, resolves every contract, validates derived methods, emits source, validates the generated file and records the artifact.
- `RepositoryContractResolver` (interface) and `DefaultRepositoryContractResolver`: analyzer-based root matching by canonical library identity, generic substitution through `allSupertypes`, entity/identifier unification across roots, concrete-type checks, pod-name precedence and effective method collection.
- `RepositorySourceEmitter` and `DefaultRepositorySourceEmitter`: interface and abstract-class forms, `Interceptable` + `ClassGettable`, `when(...)`-routed query methods, DTO and interface projections, fragments, constructor forwarding, pod semantics, `Page`/`Slice`/`Stream` results, and fail-closed member classification.
- `RepositorySourceScanner` / `DefaultRepositorySourceScanner`: deterministic project source discovery with generated-output exclusions.
- `RepositorySourceValidator` with `ParseRepositorySourceValidator` and `AnalysisContextRepositorySourceValidator`: syntax or fully resolved validation; invalid files are deleted and removed from the manifest.
- `RepositoryManifestWriter` / `JsonRepositoryManifestWriter`: owner-scoped artifact record at `.jetleaf/proxy/repository_manifest.json`.
- `RepositoryMethodValidator` / `DefaultRepositoryMethodValidator`: build-time validation of derived query names through the runtime `PartTree` against analyzer-built entity metadata (`JDR101`, `JDR102`).
- Diagnostics: `JDR001`–`JDR006`, `JDR101`, `JDR102`, `JDR301`–`JDR303`, `JDR402`.
- Pipeline integration in `build_command.dart` and `proxy_emitter.dart`: generated repositories participate in declarations, reachability and the AOT registrar, and are resolved with the real analyzer.

#### Build extension architecture

- `BuildExtension` SPI plus `AbstractBuildExtension`, `BuildPhase`, `BuildMode`, `BuildApiVersion` and `BuildApiVersionRange`.
- `BuildContext`, `BuildContextBuilder` and `DefaultBuildContext`.
- `ArtifactSink` with `InMemoryArtifactSink` and `FileArtifactSink` (owner-scoped file output).
- `DiagnosticSink` with `CollectingDiagnosticSink`.
- `AnalyzerService` with `SharedAnalyzerService` (lazy, single analysis context shared by all extensions).
- `PackageGraphService` with `DefaultPackageGraphService` (package-root and longest-prefix ownership).
- `BuildExtensionHost` with `DefaultBuildExtensionHost` (SPI validation, ordered execution, best-effort vs. fatal policy, outcome records).
- `BuildExtensionOrderResolver` with a deterministic topological resolver that reports cycles by full path, unknown dependencies and duplicate ids.
- `BuildExtensionRegistry`, `BuildExtensionLoader` and `BuiltInExtensionLoader`.
- `BuildExtensionCatalog` and the sample `BuildSummaryExtension` (`--extension=build-summary`).
- Project-provided extensions: `ProjectExtensionDiscoverer`, `ProjectExtensionEntrypointWriter` and `runProjectExtensions`. A `BuildExtension` written in the app or shipped by a dependency/dev dependency (excluding `jetleaf_tools`' built-ins and `test/` sources) is discovered, compiled into `.jetleaf/build/extension_entrypoint.dart`, and executed in the project's package context.

> Together these are two layers: declarative data repositories generated by the tool, and a build-extension system that lets a project plug its own work into `jl build`.

#### Reachability discovery policy

- `PackageDiscovery` (`auto`, `onImport`) and `PackageDiscoveryPolicy`, which reads the top-level `jetleaf.discovery` key from a package's `pubspec.yaml` with a line-based parser, so no YAML dependency is added. Unknown or missing values mean `auto`.
- `ReachablePackageResolver` (abstract) in `reachability.dart`: it declares `projectRoot`/`packageUris`, caches one policy per package, and exposes `resolve`/`shouldSeed`. `ReachabilityAnalyzer` now extends it.
- Root seeding consults the policy: `auto` keeps seeding every `jetleaf`, `jetleaf_*`, `jetson` and `jtl` package, while `on-import` seeds such a package only when the import graph reaches it.
- Tests for block and inline pubspec forms, accepted aliases, nested `jetleaf` dependencies and the seeded/pruned behavior.
- `jetson` and `jtl` opt into `on-import` discovery: neither ships auto-configuration or pods, and both are reached through imports (`jetleaf_web` imports them, or the app imports them directly). Every other data/web/security package stays `auto` because it ships auto-configuration or an `ApplicationModule` selected dynamically at runtime.

#### Fixes found by building it end to end

- Generated data proxies were excluded from declarations, reachability and the AOT registrar; they are now included through a targeted `_jetleaf/proxies/data` exception.
- The pod classifier confused the `Repository<T, ID>` contract with the `@Repository` annotation; a direct pod stereotype now wins over the annotation heuristic.
- Repository root identities pointed at the `repository.dart` barrel instead of the libraries that declare each contract.
- Shape diagnostics were reported for unrelated abstract classes; they now apply only after a contract root matches.
- Repository generation was scoped to the project being built instead of every workspace dependency.
- Generated proxies imported `/src/` libraries; type libraries are now normalized to public barrels.
- Fragment delegation injected the fragment interface into the repository itself; it now binds `<Fragment>Impl`.
- Derived `Page<T>` results could not be cast from `SimplePage<dynamic>`; typed pages are built by the reified repository instance.

### Changed (working tree, not committed)

- `jetleaf_tools` now depends on `jetleaf_data` so the generator reuses the runtime `PartTree` parser and entity metadata model instead of duplicating them.
- `SharedAnalyzerService` creates its analysis context lazily, so extensions that do not analyze add no second context.

### Verification (working tree)

- `jetleaf_tools`: `dart analyze lib test` clean; aggregate suite **382 passed**.
- `jetleaf_tools` reachability: `dart analyze` clean and `dart test test/builder/reachability_test.dart` **10 passed**.
- `jetleaf_data`: `dart analyze lib` clean.
- `sample_projects/data_proxy_app`: runtime repository test passes; its own `AppBuildExtension` runs during `jl build` and writes `.jetleaf/build/app_extension.txt`.

## jetleaf_data (2.2.0) - after jetleaf_core

> In plain terms: The data layer now has a complete migration engine you can configure and override, a proper transaction manager hierarchy, a safer connection pool, and dialects that are easier to extend. The repository entry points were also reorganized.

> Suggested next version: **3.0.0** (major: repository entry points, migration engine contracts, dialect contracts and transaction defaults changed).

The repository entry points were moved and renamed. That is breaking for importers, so consider a major bump.

### Added (committed)

- Repository layers under `src/repository/core/`: `AbstractRepository`, `AbstractCrudRepository` and the concrete `SimpleJetleafRepository`.
- `ProxyableRepository` with the `_DispatchingCrudRepository` and `_QueryingRepository` parts.
- A `RepositoryExecutor` contract and the relocated `DefaultRepositoryExecutor`.
- `RepositoryFactorySupport` under `factory_support/`, with a pool-leasing client.
- `GeneratedRepositoryDescriptor` for generated repository metadata.
- `MigrationModels` alongside `Migration`.
- Paging refinements across `Page`, `Pageable`, `SimplePage`, `SlicedChunk`, `ScrollPosition`, `Limit` and a substantially expanded `Sort`.
- Query refinements: `CompositeCriterion.and` and `.or`, `QueryCriteria` helpers, `PartSubject`, and argument normalization on `ParameterBinder`.
- Tests for `SimplePage` and generated repository descriptors.

### Changed (committed)

- `repository_executor.dart` moved to `executor/repository_executor.dart`.
- `repository_factory_support.dart` moved to `factory_support/repository_factory_support.dart`.
- `internal/simple_jetleaf_repository.dart` became `core/abstract_crud_repository.dart`, with `core/abstract_repository.dart` and `core/simple_jetleaf_repository.dart` beside it.
- `DynamicRepositoryProxy` was replaced by `ProxyableRepository`.
- The public barrel was updated for the new paths.
- Entity metadata registry, repository context and the data exceptions were aligned with the new repository model.

### In progress (working tree, not committed)

#### Migration subsystem

- `MigrationAutoConfiguration`, `MigrationProperties` (`jetleaf.data.migration.*`) and `MigrationInitializer`, wired into the repository context so migrations run before `ddl-auto` on startup and hot reload.
- Replaceable SPI with defaults: `MigrationSource`, `MigrationResolver`, `MigrationHistoryRepository`, `MigrationLockManager`, `MigrationCallback`, `MigrationStrategy`, `MigrationNamingStrategy`, `MigrationChecksum`, `MigrationOperationsFactory`, `MigrationResourceLoader`, `SchemaSnapshotRepository`, `SchemaDiffer`, `MigrationScriptWriter`, `MigrationConfigurer` and `MigrationEngineFactory`.
- An engine hierarchy under `src/migration/engine/`: `MigrationEngine` → `MigrationExecutorEngine` / `MigrationMaintenanceEngine` / `MigrationGenerationEngine` → `ConfigurableMigrationEngine` → `AbstractMigrationEngine` → `DefaultMigrationEngine`.
- Flyway-parity operations: migrate, validate, info, baseline, repair, clean, undo and generate; repeatable and undo migrations; out-of-order, target, cherry-pick, placeholders, grouping, dry-run (with `dry-run-output`), table locking, failed-run history, lifecycle callbacks and init SQL.
- File-based SQL migrations: `FileMigrationSource`, a quote/comment/dollar-quote aware `SqlStatementSplitter`, filesystem/asset/composite resource loaders, `SqlScriptMigrationCallback`, configurable encoding and migration-name validation.
- Entity-driven migration generation: `SchemaSnapshot`, `SchemaDiffer`, `MigrationScriptWriter`, `EntityMigrationGenerator`, file/in-memory snapshot repositories and `DdlAutoMode.generate`, with destructive-change guardrails.
- SQL initialization through `SqlInitProperties`/`SqlInitRunner` (`jetleaf.data.sql.init.*`).
- `@SchemaMigration` (in `src/annotation/`) to register a `Migration` subclass as a pod.
- `SchemaGenerator`/`SchemaSynchronizer` contracts with `DefaultSchemaGenerator`, `AutoSchemaSynchronizer` and `SchemaSynchronizerFactory`, plus `SqlDialect` DDL helpers (`buildColumnType`, `buildDropColumnQuery`, `buildRenameColumnQuery`, `buildAlterColumnTypeQuery`, `buildAlterColumnNullabilityQuery`, `buildDropIndexQuery`).
- `Migration` hooks (`down`, `getType`, `getId`, `getDescription`, `checksumPayload`, `isRepeatable`, `isTransactional`), and `SqlMigration` undo statements and type.

#### Transactions

- A manager hierarchy: `PlatformTransactionManager` → `AbstractPlatformTransactionManager` (propagation, suspension, completion, timeout, global rollback, synchronization) → `DataSourceTransactionManager` (pooled resource only).
- `TransactionResource`/`PooledConnectionTransactionResource`, a standalone `TransactionContext`, and `TransactionSynchronization`/`TransactionSynchronizationManager` completion callbacks.
- `TransactionTemplate` for programmatic transactions and a `TransactionInterceptor` contract with `TransactionalMethodInterceptor` as the default.
- `Propagation.nested` with savepoints and `Isolation.defaultIsolation`.
- Driver capabilities for isolation levels and savepoints on `DatabaseClient`/`PooledConnection`.
- `UnexpectedRollbackException` and `TransactionTimedOutException`.
- A `PlatformTransactionManager` pod registered from an available `ConnectionFactory`.

#### Connection pooling and driver

- `AbstractConnectionPool` owns the pool algorithm and `DefaultConnectionPool` is its concrete implementation.
- `ConnectionPoolFactory`/`DefaultConnectionPoolFactory`, registered as a pod.
- `DatabaseExceptionTranslator`/`DefaultDatabaseExceptionTranslator` and `DatabaseTemplate` (parameter binding, row mapping, exception translation).
- `DatabaseClient` now composes the `SqlCapableClient`, `DocumentCapableClient`, `TransactionCapableClient` and `CloseableClient` capability contracts.
- `PoolConfiguration` gained `minIdle`, `idleTimeout`, `maxLifetime` and `leakDetectionThreshold`, with idle/lifetime eviction, min-idle maintenance, leak reporting and `closeGracefully`.
- The connection factory and pool contracts were expanded and documented: a caller leases a connection and closes it, the pool reuses validated idle connections, opens new ones while capacity remains, or queues the caller with a timeout. `ConnectionPool` adds sizing, introspection and validation.
- Row mapper and entity row mapper were updated to match the new mapping and pooling contracts.

#### Dialects

- A `TypeMapper` root contract in `dialect/base/type_mapper.dart`, implemented by the SQL and document type mappers and adopted by the Mongo, MySQL, PostgreSQL and SQLite dialects.
- `SqlTypeMapper` is now a template method: the base dispatches on the field type and each dialect overrides only its type names. Collections map to a JSON type (`JSONB`, `JSON` or `TEXT`).
- `DatabaseDialect` accepts an optional `EntityMetadataRegistry` and exposes `getMetadataRegistry()`, defaulting to the shared runtime registry, so a dialect can resolve related entities.
- `SqlDialect` is a contract; `AbstractSqlDialect` implements it through the `SqlQueryRendering`, `SqlDmlSupport` and `SqlDdlSupport` mixins, with named `SqlRenderContext`, `JoinPlan` and `Join` helpers.
- `AbstractDocumentDialect` between `DocumentDialect` and `MongoDialect`.
- Schema-qualified introspection queries for columns and indexes on every SQL engine.
- `DialectRegistry` gained `getDefaultDialect`; `ConfigurableDialectRegistry` gained `registerDialect`, `registerUrlPattern` and `setDefaultDialect`.

#### Repository context and exceptions

- `RepositoryTypeResolver`/`RepositoryTypeResolverRegistry` with built-in resolvers for the repository contracts.
- A `RepositoryContextParticipant` lifecycle SPI, with migration and schema-synchronization participants replacing direct dependencies from the repository context.
- `RepositoryContextDependencies` for centralized optional-pod resolution and `EntityTypeDiscoverer` for shared entity discovery.
- The single data-access exception file was split into concern-grouped files under `src/exception/` (`constraint`, `concurrency`, `result`, `resource`, `transaction`, `mapping`, `migration`), re-exported by the public barrel.

> The direction is a more modular data layer: migrations, transactions, pooling and dialects each have a hierarchical contract with replaceable defaults, and the repository context orchestrates them through participants instead of hard-coded calls.

### Fixed (working tree, not committed)

- A rollback-only participant no longer lets the outer transaction "commit" silently: the outer commit throws `UnexpectedRollbackException`. Transaction completion no longer casts to `DefaultTransactionStatus`, and a status cannot complete twice.
- Transaction timeouts are enforced, and a requested isolation level is applied or fails loudly instead of being ignored.
- `requiresNew` fails fast with a clear error when the pool has only one connection.
- Concurrent pool checkouts can no longer exceed the configured maximum; a timed-out waiter no longer steals the next released connection; pool validation no longer mutates the idle list while iterating; read-only/isolation state no longer leaks between borrowers.
- The asset migration resource loader resolves migrations through Jetleaf's `Asset`/`AssetPathResource` model instead of Spring-style location schemes.
- Failed migrations are recorded in the schema history; document history records complete rows and SQL history tolerates legacy four-column tables; repeatable migrations rerun only when their checksum changes.
- Schema synchronization no longer drops and recreates tables on hot reload, and repository method discovery no longer special-cases framework mixin method names.
- Empty `IN` renders a never-true predicate and empty `NOT IN` a never-false one; MySQL index creation is idempotent across restarts; schema introspection is schema-qualified.

### Changed (working tree, not committed)

- `MigrationEngine` is now an interface; construct `DefaultMigrationEngine`. `MigrationEvent` was renamed `MigrationCallbackContext`, and `DdlAutoMode` gained `generate`.
- `MigrationOperations` gained `query`/document operations and an optional `parameters` argument on `execute`.
- `MigrationRunner` is now a facade over the engine and validates on migrate; `SqlDialect` implementers should extend `AbstractSqlDialect`.
- `Isolation.defaultIsolation` replaces `readCommitted` as the default, and the declared `@Transactional` timeout is now enforced.
- `TransactionContext` moved to `status/transaction_context.dart` and now holds a `TransactionResource`; `TransactionStatus` gained savepoint, completion and read-only members.
- The driver package is organized into `client/`, `pool/`, `mapping/` and `template/`, and `PoolConfiguration`/`PooledConnection` behavior changed as described above.
- `DialectRegistry.register` moved to `ConfigurableDialectRegistry`; concrete dialects extend `AbstractSqlDialect`.
- `RepositoryType` enum values are lowerCamelCase and `DataRepositoryDefinition` uses named parameters.
- `TransactionManagerBinder` is an interface with `DefaultTransactionManagerBinder`; `core/` was reorganized into `configuration/`, `context/`, `definition/`, `interceptor/` and `zone/`.

### Effects to call out in the changelog

- Migrations now run automatically before `ddl-auto`; set `jetleaf.data.ddl-auto: none` when migration scripts own the schema.
- The default isolation follows the database instead of `readCommitted`, and the 30-second `@Transactional` timeout is enforced.
- Custom `MigrationOperations`, `SqlDialect`, `MigrationEngine` and `TransactionStatus` implementations must adopt the new contracts (`AbstractSqlDialect`, `DefaultMigrationEngine`).
- Pooled connections are reset between borrowers, so session state no longer survives a lease.

### Verification (working tree)

- `jetleaf_data`: `dart analyze` clean.
- Suites verified individually: dialects **56**, driver **18**, migration **55**, transaction **44**, `simple_jetleaf_repository_test` **34**.
- Running many suites in one command can still hit an unrelated AOT registry lookup (`Lookup failed: TestNoId` in `setUpAll`); each affected suite passes on its own.

## jetleaf (2.1.2) - after the packages above

> In plain terms: The main package only needs new dependency constraints once the others are published.

- No source changes. Update the dependency constraints and `CHANGELOG.md` if the root package should require the new releases.

No other packages have pending changes.