## 1.3.0

### Added

- `jetleaf_plugin` dependency: the build extension SPI now lives in the new `jetleaf_plugin` package (`PluginExtension`, `PluginContext`, `PluginPhase`, `PluginMode`, `PluginApiVersion`, the artifact and diagnostic sinks, the analyzer and package graph contracts, and the plugin exceptions).
- Phase-aware extension pipeline: extensions declaring `discovery`/`analysis`/`generation` run before reachability and AOT registration, the project/dependency extension subprocess runs in the same early slot, the project is re-indexed after anything runs, and `pruning`/`persistence`/`registration`/`finalization` extensions run after registration with reachability available.
- Reachability discovery policy (`PackageDiscovery`, `PackageDiscoveryPolicy`, `ReachablePackageResolver`) so a package can opt into `on-import` discovery.

### Changed

- `AotSubRegistrarWriter` moved to `jetleaf_plugin`.
- Extension contracts were renamed to the `Plugin*` family, and `src/extension/` became `src/plugin/`.
- The host, loader, registry, order resolver and catalog are internal: they are no longer exported. Consumers depend on `jetleaf_plugin` instead.
- `ProjectExtensionEntrypointWriter` now emits imports of `jetleaf_plugin` and the internal project extension runner.

### Removed

- The declarative data repository AOT generation (contract resolver, emitter, scanner, validators, manifest writer and data proxy writer) moved to `jetleaf_data` as `DataRepositoryExtension` under `lib/_plugin/`.
- The `jetleaf_data` dependency.

### Post-release updates

- Build pipeline refinements across `AotProxyWriter`, package discovery, the runtime manifest writer and the cache-aware scanner (`CacheAwareScanner`, `_CacheableScanner`), keeping generated artifacts in sync with the workspace cache.
- Workspace and file-loading utilities (`utils/workspace.dart`, `AbstractFileLoaderUtility`) updated for the expanded multi-package workspace.
- VM support updated: `JetleafVm`, entry writer, reload hooks and discoverable helpers track the current AOT registry layout.
- README rewritten and condensed.

## 1.2.0

### Added

- **Declarative repository generation** (`AotDataProxyWriter`): abstract
  `@Repository` contracts are resolved with the analyzer and emitted as concrete
  implementations under `lib/_jetleaf/proxies/data/`, then registered as pods by the
  existing AOT registrar.
- **Contract resolver** (`RepositoryContractResolver` and its default): root matching
  by canonical library identity, generic substitution through `allSupertypes`,
  entity/identifier unification across roots, concrete-type checks, and a complete
  contract model (`JDR001`–`JDR006`).
- **Method validation**: derived query names are validated with the runtime
  `PartTree` against analyzer-built entity metadata (`JDR101`, `JDR102`).
- **Source recovery**: emitter for interface and abstract-class contracts, including
  DTO and interface projections, fragments, constructor forwarding, pod semantics,
  typed `Page`/`Slice`, `Stream` methods, and fail-closed member classification
  (`JDR301`–`JDR303`).
- **Generated-source validation**: `RepositorySourceValidator` with syntax-only and
  resolved-analyzer implementations (`JDR402`); invalid files are deleted and removed
  from the manifest.
- **Manifest**: `.jetleaf/proxy/repository_manifest.json` records every generated
  artifact.
- `jetleaf_data` is now a dependency for the shared query parser and metadata model.

- **Build extension architecture**: a `BuildExtension` SPI with `AbstractBuildExtension`, `BuildPhase`, `BuildMode`, `BuildApiVersion`/`BuildApiVersionRange`; `BuildContext`/`DefaultBuildContext`; `ArtifactSink` (`InMemoryArtifactSink`, `FileArtifactSink`); `DiagnosticSink`; `AnalyzerService`/`SharedAnalyzerService`; `PackageGraphService`; `BuildExtensionHost`; `BuildExtensionOrderResolver`; `BuildExtensionRegistry`/`BuildExtensionLoader`; `BuildExtensionCatalog`; and project-defined extensions discovered and run through `ProjectExtensionDiscoverer`/`runProjectExtensions`.
- **Plugin SPI extraction**: the build extension contracts now live in the new `jetleaf_plugin` package (`PluginExtension`, `PluginContext`, `PluginPhase`, `PluginMode`, `PluginApiVersion`, the sinks, the analyzer/package graph contracts and the plugin exceptions). `jetleaf_tools` keeps the host, loader, registry, ordering, catalog and project-extension machinery, which are no longer exported: consumers depend on the SPI instead.

- **Reachability discovery policy**: `PackageDiscovery` (`auto`, `onImport`), `PackageDiscoveryPolicy` (reads the top-level `jetleaf.discovery` pubspec key with a line-based parser, no YAML dependency), and `ReachablePackageResolver` (the abstract policy layer extended by `ReachabilityAnalyzer`). `auto` keeps seeding `jetleaf`, `jetleaf_*`, `jetson` and `jtl` as roots; `on-import` seeds a package only when the import graph reaches it. `jetson` and `jtl` opt into `on-import`.

### Fixed

- Generated data proxies were excluded from declarations, reachability and the AOT registrar; they are now included through a targeted `_jetleaf/proxies/data` exception.
- The pod classifier confused the `Repository<T, ID>` contract with the `@Repository` annotation; a direct pod stereotype now wins over the annotation heuristic.
- Repository root identities pointed at the `repository.dart` barrel instead of the libraries declaring each contract.
- Shape diagnostics were reported for unrelated abstract classes; they now apply only after a contract root matches.
- Repository generation was scoped to the project being built instead of every workspace dependency.
- Generated proxies imported `/src/` libraries; type libraries are normalized to public barrels.
- Fragment delegation injected the fragment interface into the repository itself; it now binds `<Fragment>Impl`.
- Derived `Page<T>` results could not be cast from `SimplePage<dynamic>`; typed pages are built by the reified repository instance.


## 1.1.3

### Fixed

- **AOT reachability for Jetleaf packages**: sources owned by `jetleaf`, `jetleaf_*`, `jetson` and `jtl` are now always reachable during `jl build`, regardless of whether application code imports them. Framework infrastructure selected dynamically at runtime (for example `ServerWebApplicationContext` and auto-configuration pods) is no longer pruned from the generated registry, so freshly generated projects boot without requiring a manual `jetleaf_web` import. Unrelated packages still follow normal import-based pruning.

## 1.1.2

### Fixed

- **Published archive completeness**: `1.1.1` still omitted `lib/src/builder/` because the monorepo root `.pubignore` used an unanchored `builder/` rule that matched the nested tool source directory. The rule is now anchored to the repository root, so this release publishes the full `lib/src/builder/` tree (`runtime_builder.dart`, `runtime_manifest.dart`, `reachability.dart`, `build_arg.dart`) and `jl build` works from a fresh install. No API changes.

## 1.1.1

### Fixed

- **Published archive completeness**: The `1.1.0` artifact published to pub.dev was missing the entire `lib/src/builder/` directory (`reachability.dart`, `runtime_builder.dart`, `runtime_manifest.dart`) and related types, so `dart run jetleaf_tools:jl build` failed in fresh projects with missing-file and undefined-type errors. That release still excluded the nested directory; `1.1.2` is the corrected republish.

## 1.1.0

### Added & Improvements

- **Hot Reload & AOT Re-binding**: `AotRegistrarWriter` now emits `force` parameter support on `registerGeneratedArtifacts` / `_initRuntime` plus `reloadGeneratedArtifacts(...)` / `reloadTestGeneratedArtifacts(...)`, and `JetleafVM` invokes `HotReloadCoordinator.notifyReload(...)` after `vmService.reloadSources(...)`.

- **Development runtime registrar (`src/runner/registrar.dart`)**: Extracted and exported `isDevelopmentRuntime`, `AotRegistrar`, `bindAotRegistrar`, `getBoundAotRegistrar`, `resolveProjectRoot`, and `ensureDevelopmentRuntime` for both `runScan` and `runTestScan` (`forTests: true`). Automatic building and binding only run in development mode (disabled in production/AOT builds), with a bootstrapped child-process fallback (`SIGINT`/`SIGTERM` forwarding) when `_jetleaf/main.dart` is not imported directly.
- **Test AOT partitioning**: `AotRegistrarWriter` and `TestCommand` partition main and test AOT artifacts cleanly across `aot_pod_registry_writer.dart`, `aot_proxy_writer.dart`, `aot_sub_registrar_writer.dart`, `aot_type_registry_writer.dart`, `build_command.dart`, and `entry_commands.dart`.
- **Pub Workspace support**: `jl dev`, `jl run`, `jl test`, `jl build`, `jl status` and `jl stop` now fan out to pub-workspace members when invoked at a workspace root (`pubspec.yaml` with a top-level `workspace:` list). Running inside a member directory is unchanged. Workspace member detection walks the root's `pubspec.yaml` and each member's `resolution: workspace` flag.
- **`jl proxy`**: New subcommand emits interceptable AOT proxies for stereotype-annotated components to `lib/_jetleaf/proxies/` without rebuilding caches or the AOT registry (useful for inspecting generated proxies between builds).
- **Test Runner AOT Registration**: `jl test` stubs now import and invoke `lib/_jetleaf/test.dart` (as `aot.registerTestGeneratedArtifacts()`) before any `@JetleafTest` entry runs — framework method dispatches through the generated dispatch tables now resolve correctly in warm test VMs instead of failing with `MethodNotFoundException`.
- **Test-scan Parity**: `jl build` / `jl dev` test scans request `skipTests: false`; production scans request `skipTests: true`.
- **Pod Definition `@Pod` Factory-method AOT Emission**: `jl build` emits configuration `@Pod` factory methods statically into generated registries (matching `AnnotatedPodMethodBuilder` naming exactly — `@Named` > `@Pod('value')` > bare method name), unwraps `Future<X>` return types to their completeness type `X`, honours `@Primary` on factory methods, and registers `<configClass>`-qualified pod names alongside the bare name when both are free to avoid duplicate names.
- **`.jetleaf` Project Detection**: `isJetLeafBuildProject` now recognises projects with a `.jetleaf/` state directory (how in-repo framework packages are detected).
- **Annotation Constructor Calls**: The generated annotation-registry writer resolves `Clazz.namedCtor(...)` / `const Clazz.namedCtor(...)` constructor references, normalises list-like annotation arguments to `List<dynamic>`, and drops spurious empty-constructor `constructByName` lookups that previously produced invalid annotation instances.

### Changed

- **Workspace & constant consolidation**: Refactored `workspace.dart` into `final class Workspace` with static methods (`Workspace.membersFromPubspec`, `Workspace.isRoot`, `Workspace.members`, `Workspace.memberOwning`), removed the duplicate `lib/src/utils/constant.dart` in favor of `Constant` from `jetleaf_core`, and updated `AotRegistrarWriter` and `registrar.dart` to use `Constant` function name fields.
- **AOT registry layout**: `lib/_jetleaf/main/registry.g.dart`, `lib/_jetleaf/test/registry.g.dart` and `lib/_jetleaf/proxies/` consolidate the previously scattered `lib/_jetleaf_test/`, `lib/_proxies/` and root-level `lib/_jetleaf/` directories. Master file renamed `aot_registry.g.dart` → `main/registry.g.dart`; registrar renamed `registerGeneratedAotPods` → `registerGeneratedArtifacts` (main) and `registerGeneratedTestAotPods` → `registerTestGeneratedArtifacts` (test).
- **Workspace CLI**: `jl` family reworked for workspace fan-out; each command understands both a single-project root and a workspace root.
- **Mirror removal**: `dart:mirrors` mentions eliminated throughout documentation and doc comments (`hasMirrorImport`/`_mirrorImportRegex` helpers removed); `runtime reflection` vocabulary throughout.
- **Package discovery**: `packageUris` propagation now preserves workspace package orderings across dependency buttons consistently.

---

## 1.0.2

### Architecture & Tooling Refinement
* **Inverted Tooling Dependency**: `jetleaf_tools` now cleanly depends on `jetleaf_core: ^2.0.1` as a build and code-generation toolchain.
* **Separation of Concerns**: Moved runtime data models, reflective declarations, binary buffer serialization, and core exceptions into `jetleaf_core`.
* **No Core Re-Exports**: Removed all runtime re-exports from `jetleaf_tools` so it functions strictly as a compiler, scanner, and CLI development toolchain.

## 1.0.1

### Fixes & Improvements
* **Resolved Circular Dependency**: Removed unintended runtime dependency on `jetleaf_core` to establish `jetleaf_tools` as a strictly independent, standalone tooling package.
* **Pub.dev Packaging Compliance**:
  * Moved `package:meta` from `dev_dependencies` to runtime `dependencies` to satisfy pub.dev validation requirements for annotations used across `lib/src/`.
  * Added root `LICENSE` file for pub.dev distribution.

## 1.0.0

### Initial Release
* **Unified Tooling Architecture**: Initial standalone release of `jetleaf_tools`, consolidating compiler infrastructure, static analysis, code generation, and the `jl` CLI toolchain for the Jetleaf ecosystem.
* **AOT Code Generation & Reflection Registry**:
  * Automated synthesis of static metadata registries (`registry.g.dart`) without runtime reflection.
  * Direct method invocation and constructor dispatch mapping to preserve tree-shaking while enabling full metaprogramming capabilities.
  * Annotation reflection generation for runtime introspection.
* **Incremental Build & Cache System**:
  * High-speed AST analyzer caching via `CacheableManager` and binary disk serialization.
  * Dependency graph reachability analysis to strip unreferenced runtime declarations during production builds.
* **Developer CLI (`jl`)**:
  * `jl dev` — Zero-configuration hot-reloading development server powered by Dart VM Service and the frontend compiler.
  * `jl build` — Production compilation pipeline generating optimized `.dill` kernel artifacts or standalone native binaries (`dart compile exe`).
  * `jl run` — Production kernel execution runner.
  * `jl proxy` — Proxy-only emission: writes `$$JLInterfaced$$` interceptable proxies for stereotype-annotated components to `lib/_jetleaf/proxies/` without rebuilding caches or the AOT registry (useful for inspecting generated proxies between builds).
* **Runtime Scanning**:
  * Parallel codebase scanning (`runScan`) for annotations, pods, configurations, and component discovery.
  * Test scanner (`runTestScan`) for rapid integration testing without code generation overhead.