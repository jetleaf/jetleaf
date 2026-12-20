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

> In plain terms: The build tool now understands more of the project, generates the extra code the framework needs, and no longer reuses stale caches.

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

- `SharedAnalyzerService`: one analyzer service shared by build extensions instead of each extension starting its own analysis context.
- `FileArtifactSink`: an artifact sink that writes extension output to files and records which extension owns each path.
- `BuildSummaryExtension` (`build-summary`): a build extension that writes a summary artifact.

> Together these are a new extension layer: shared analysis, artifact output and a build report.

## jetleaf_data (2.2.0) - after jetleaf_core

> In plain terms: The data layer's building blocks were reorganized into clearer layers, and the sorting, querying and connection-pooling APIs grew.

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

- A `TypeMapper` contract in `dialect/base/type_mapper.dart`, adopted by the SQL, document, Mongo, MySQL, PostgreSQL and SQLite dialects and their type mappers.
- `DatabaseDialect` now accepts an optional `EntityMetadataRegistry` and exposes `getMetadataRegistry()`, defaulting to the shared runtime registry, so a dialect can resolve related entities.
- The connection factory and pool contracts were expanded and documented: a caller leases a connection and closes it, the pool reuses validated idle connections, opens new ones while capacity remains, or queues the caller with a timeout. `ConnectionPool` adds sizing, introspection and validation, and the default pool implementation was updated.
- Row mapper and entity row mapper were updated to match the new mapping and pooling contracts.

> The direction is a more modular data layer: each database engine plugs in through a common type mapper, a dialect can look up entity metadata, and connection borrowing has an explicit contract.

## jetleaf (2.1.2) - after the packages above

> In plain terms: The main package only needs new dependency constraints once the others are published.

- No source changes. Update the dependency constraints and `CHANGELOG.md` if the root package should require the new releases.

No other packages have pending changes.
