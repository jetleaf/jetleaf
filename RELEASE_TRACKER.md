# Release Tracker

Pending changes per package. Update the package's `CHANGELOG.md` and bump its version before publishing, in the order below.

## jetleaf_core (2.1.0) - publish first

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

### Added

- `AotSdkTypeRegistryWriter` generates `registry_sdk_types.g.dart` from the installed Dart SDK sources using the analyzer, without `dart:mirrors`.
- `AotRegistrarWriter` adds the generated part and the SDK imports, and calls hierarchy registration during runtime initialization.
- `AotDataProxyWriter` emits the data proxy sources.
- A repository source pipeline: scan a repository contract, resolve its base kind, validate it with structured diagnostics, emit generated Dart, and write a JSON manifest. It introduces `RepositoryContractModel`, `RepositoryDiagnostic`, `SymbolId`, `TypeRef`, and scanner, resolver, validator, emitter and manifest writer contracts.
- Cache contracts split into a reader, a scanner and a writer, plus a shared source manifest.
- Regression tests for cache invalidation, runtime declaration cleanup, repository contract resolution, source validation and the AOT data proxy.

### Fixed

- The binary cache was written with an empty file manifest, so `CacheManager.isValid` always returned `true` and modified, added or deleted sources were never detected.
- Cache validation now compares the complete current file set with exact mtimes, without the 1000ms tolerance and including added files.
- `jl dev` retriggered its own warm forever because generated `lib/_jetleaf` writes were treated as source changes.
- File changes were dropped while a warm was running; they are now queued and replayed.
- Deleted files aborted the reload compile batch. They are filtered from compilation but kept in the delta.
- `jl run` could hang for ten minutes when the entry VM died before its command server was ready.
- Reload and restart reused stale runtime declarations. The isolate now clears and rescans them.
- Entry isolates dispatched through a stale AOT registry. Warm now regenerates both the main and test registries.
- The watcher ignored asset edits (`.yaml`, `.properties`, `.jtl`, `.html`, `.env`, ...). It now watches them.

### Changed

- Bump the `jetleaf_core` dependency once core is published.
- Repeated `'package:synthetic'` literals were replaced with `Constant.SYNTHETIC_PACKAGE`.
- Structural changes (constructor, hierarchy, members) reboot the entry isolate from a freshly compiled dill. Body-only edits keep the in-place hot reload. In-place structural reload produced mixed old and new code, so it is not enabled.

## jetleaf_data (2.2.0) - after jetleaf_core

The repository entry points were moved and renamed. That is breaking for importers, so consider a major bump. The migration subsystem was also reshaped around an engine hierarchy and concept-named folders: `MigrationEngine` is now an interface, `MigrationEvent` was renamed, and `DdlAutoMode` gained a value. The transaction layer gained a manager hierarchy and new status capabilities, and `Isolation`/`Propagation` gained values. Treat the release as major if importers touch those symbols.

### Added

- Repository layers under `src/repository/core/`: `AbstractRepository`, `AbstractCrudRepository` and the concrete `SimpleJetleafRepository`.
- `ProxyableRepository` with the `_DispatchingCrudRepository` and `_QueryingRepository` parts.
- A `RepositoryExecutor` contract and the relocated `DefaultRepositoryExecutor`.
- `RepositoryFactorySupport` under `factory_support/`, with a pool-leasing client.
- `GeneratedRepositoryDescriptor` for generated repository metadata.
- `MigrationModels` alongside `Migration`.
- Paging refinements across `Page`, `Pageable`, `SimplePage`, `SlicedChunk`, `ScrollPosition`, `Limit` and a substantially expanded `Sort`.
- Query refinements: `CompositeCriterion.and` and `.or`, `QueryCriteria` helpers, `PartSubject`, and argument normalization on `ParameterBinder`.
- A complete migration subsystem under `src/migration/`: `MigrationAutoConfiguration`, `MigrationProperties` (`jetleaf.data.migration.*`) and `MigrationInitializer`, wired into `DefaultRepositoryContext` so migrations run before `ddl-auto`.
- Migration SPI contracts with default implementations: `MigrationSource`, `MigrationResolver`, `MigrationHistoryRepository`, `MigrationLockManager`, `MigrationCallback`, `MigrationStrategy`, `MigrationNamingStrategy`, `MigrationChecksum`, `MigrationOperationsFactory`, `MigrationResourceLoader`, `SchemaSnapshotRepository`, `SchemaDiffer`, `MigrationScriptWriter`, `MigrationConfigurer` and `MigrationEngineFactory`.
- Flyway-parity engine operations: migrate, validate, info, baseline, repair, clean, undo and generate, with repeatable and undo migrations, out-of-order, target, cherry-pick, placeholders, grouping, dry-run, table locking, failed-run history and lifecycle callbacks.
- File-based SQL migrations: `FileMigrationSource`, `SqlStatementSplitter`, filesystem/asset/composite resource loaders, `SqlScriptMigrationCallback`, configurable encoding and migration-name validation.
- Entity-driven migration generation: `SchemaSnapshot`, `SchemaDiffer`, `MigrationScriptWriter`, `EntityMigrationGenerator`, file and in-memory snapshot repositories, and `DdlAutoMode.generate`, with destructive-change guardrails.
- SQL initialization through `SqlInitProperties`/`SqlInitRunner` (`jetleaf.data.sql.init.*`).
- `@SchemaMigration` under `src/annotation/`, registering a `Migration` subclass as a pod.
- `SchemaGenerator` and `SchemaSynchronizer` contracts with `DefaultSchemaGenerator`, `AutoSchemaSynchronizer` and `SchemaSynchronizerFactory`; the generator and factory are registered with `@ConditionalOnMissingPod`.
- An engine hierarchy under `src/migration/engine/`: `MigrationEngine`, `MigrationExecutorEngine`, `MigrationMaintenanceEngine`, `MigrationGenerationEngine`, `ConfigurableMigrationEngine`, `AbstractMigrationEngine` and `DefaultMigrationEngine`.
- `SqlDialect` DDL helpers: `buildColumnType`, `buildDropColumnQuery`, `buildRenameColumnQuery`, `buildAlterColumnTypeQuery`, `buildAlterColumnNullabilityQuery` and `buildDropIndexQuery`.
- `Migration` gains `down`, `getType`, `getId`, `getDescription`, `checksumPayload`, `isRepeatable` and `isTransactional`; `SqlMigration` gains undo statements and a migration type.
- Tests for the migration subsystem: engine operations, generation, file discovery, SQL initialization and legacy runner compatibility.
- A transaction manager hierarchy under `src/transaction/manager/`: `PlatformTransactionManager`, `AbstractPlatformTransactionManager` (propagation, suspension, completion, timeout, global rollback and synchronization) and `DataSourceTransactionManager` (pooled-connection resource only).
- `TransactionResource`/`PooledConnectionTransactionResource`, a standalone `TransactionContext`, and `TransactionSynchronization`/`TransactionSynchronizationManager` completion callbacks.
- `TransactionTemplate` for programmatic transactions and a `TransactionInterceptor` contract with `TransactionalMethodInterceptor` as its default.
- `Propagation.nested` with savepoint support and `Isolation.defaultIsolation`.
- Driver capabilities for isolation levels and savepoints on `DatabaseClient`/`PooledConnection`.
- `UnexpectedRollbackException` and `TransactionTimedOutException`.
- A `PlatformTransactionManager` pod registered from an available `ConnectionFactory`.
- Transaction tests for propagation, global rollback, nested transactions, isolation, timeout, synchronization and `TransactionTemplate`.
- An `AbstractConnectionPool` hierarchy with `DefaultConnectionPool` as its concrete implementation, sharing capacity reservation, waiter queueing, idle/lifetime eviction, leak reporting, min-idle maintenance and graceful shutdown.
- `ConnectionPoolFactory`/`DefaultConnectionPoolFactory`, registered as a pod.
- `DatabaseExceptionTranslator`/`DefaultDatabaseExceptionTranslator` and `DatabaseTemplate` (parameter binding, row mapping, exception translation).
- Capability contracts for `DatabaseClient`: `SqlCapableClient`, `DocumentCapableClient`, `TransactionCapableClient` and `CloseableClient`.
- Driver tests for pool capacity, waiter cancellation, concurrent validation, session reset, lifetime eviction, min-idle, leak reporting, graceful shutdown and the database template.

### Changed

- Migration files were reorganized into concept folders (`source/`, `history/`, `lock/`, `naming/`, `operations/`, `resource/`, `callback/`, `checksum/`, `resolver/`, `strategy/`, `helpers/`, `configuration/`, `engine/`, `schema/...`) instead of generic `api/` and `core/` buckets.
- `MigrationEngine(...)` construction was replaced by `DefaultMigrationEngine(...)`; the engine is now an interface hierarchy.
- `MigrationEvent` was renamed to `MigrationCallbackContext`.
- `MigrationRunner` is now a facade over the engine with injectable collaborators.
- `MigrationOperations.execute` accepts optional parameters, and the context gained `query` plus document-store operations.
- `DdlAutoMode` gained `generate`; exhaustive switches must handle it.
- Migration checksums are computed through `MigrationChecksum`/`FnV1aMigrationChecksum`, preserving existing values for versioned SQL migrations.
- `repository_executor.dart` moved to `executor/repository_executor.dart`.
- `repository_factory_support.dart` moved to `factory_support/repository_factory_support.dart`.
- `internal/simple_jetleaf_repository.dart` became `core/abstract_crud_repository.dart`, with `core/abstract_repository.dart` and `core/simple_jetleaf_repository.dart` beside it.
- `DynamicRepositoryProxy` was replaced by `ProxyableRepository`.
- The public barrel was updated for the new paths.
- Entity metadata registry, repository context and the data exceptions were aligned with the new repository model.
- The transaction package was reorganized into `definition/`, `status/`, `manager/`, `interceptor/`, `holder/` and `support/`.
- `TransactionContext` moved out of `transaction_status.dart` and now holds a `TransactionResource` instead of a `PooledConnection`.
- `TransactionStatus` gained `isNestedTransaction`, `hasSavepoint`, `getSavepointName`, `markCompleted`, `isReadOnly` and `getSuspendedResources`.
- `DefaultTransactionDefinition` and `@Transactional` now default to `Isolation.defaultIsolation` instead of `readCommitted`.
- `TransactionalMethodInterceptor` is the default `TransactionInterceptor` and is registered with `@ConditionalOnMissingPod`.
- The single data-access exception file was split into concern-grouped files under `src/exception/` (`constraint`, `concurrency`, `result`, `resource`, `transaction`, `mapping`, `migration`), with the public barrel re-exporting all of them.
- Driver code was reorganized into `client/`, `pool/`, `mapping/` and `template/`.
- `PoolConfiguration` gained `minIdle`, `idleTimeout`, `maxLifetime` and `leakDetectionThreshold`.
- `PooledConnection` resets session state when a lease is returned.

### Fixed

- The asset migration resource loader resolves migrations through Jetleaf's `Asset`/`AssetPathResource` model (`Runtime.getAllAssets()` first, then filesystem or bundled assets via `AssetLoaderInterface`) instead of Spring-style `classpath:`/`asset:` location schemes.
- Failed migrations are recorded in the schema history instead of only throwing.
- Document-store history records complete rows (`type`, `installed_by`, `execution_time`, `success`), and SQL history tolerates legacy four-column tables.
- Repeatable migrations rerun only when their checksum changes.
- A rollback-only participant no longer lets the outer transaction "commit" silently: the outer commit throws `UnexpectedRollbackException`.
- Transaction completion no longer casts to `DefaultTransactionStatus`, and a status cannot complete twice.
- Transaction timeouts are enforced, and a requested isolation level is applied or fails loudly instead of being ignored.
- `requiresNew` fails fast with a clear error when the pool has only one connection.
- Concurrent pool checkouts can no longer exceed the configured maximum capacity.
- A timed-out pool waiter no longer steals the next released connection.
- Pool validation no longer mutates the idle list while iterating it.
- Read-only and isolation state no longer leak from one borrower to the next.

## jetleaf (2.1.2) - after the packages above

- No source changes. Update the dependency constraints and `CHANGELOG.md` if the root package should require the new releases.

No other packages have pending changes.
