## [2.1.5] - 2026-12-23

### Changed

- **Workspace expansion**: the extracted data packages are now workspace members - `jetleaf_data_sql`, `jetleaf_data_mongo`, the PostgreSQL, MySQL, SQLite and MongoDB drivers, `jetleaf_data_supabase`, `jetleaf_data_firebase` and `jetleaf_data_firebase_driver`.
- **Dependency alignment**: released alongside `jetleaf_core 2.3.0`, `jetleaf_data 2.4.0` and refreshed `jetleaf_*` modules. All workspace dependencies now use explicit caret constraints instead of `any`. No framework API changes.

## [2.1.4]

### Changed

- **Dependency alignment**: released alongside `jetleaf_core 2.2.0`, `jetleaf_tools 1.3.0` and the new `jetleaf_plugin` SPI library. No framework API changes.

## [2.1.3]

### Changed

- **Dependency alignment**: the existing caret ranges already allow `jetleaf_core 2.2.0` and `jetleaf_tools 1.2.0`, so no constraint change was required.
- No framework API changes.

## [2.1.2]

### Changed

- **Dependency bump**: `jetleaf_tools: ^1.1.3`. The tooling release keeps Jetleaf package sources in the AOT reachability graph even when an application does not import them, fixing web boot for newly generated projects. No framework API changes.

## [2.1.1]

### Changed

- **Dependency bump**: `jetleaf_tools: ^1.1.2` (the `1.1.0`/`1.1.1` published archives omitted `lib/src/builder/`, breaking `jl build` in fresh projects). No framework API changes.

## [2.1.0]

### Added

- **Hot Reload & Hot Restart Infrastructure**: Full 4-tier Hot Reload (`HotReloadDelta`, `HotReloadEvent`, `RefreshablePod`, `ReloadAwarePodProcessor`, `@RefreshScope`, `RefreshPodScope`, `HotReloadCoordinator`) and Hot Restart (`HotRestartEvent`, `AbstractApplicationContext.triggerHotReload` / `triggerHotRestart`) with `AotRegistrarWriter` re-binding (`reloadGeneratedArtifacts`) and package hooks across `jetleaf_web`, `jetleaf_data`, `jetleaf_scheduling`, and `jtl`.
- **Direct `dart run` / IDE Run & Debug support**: `JetleafApplication` invokes `ensureDevelopmentRuntime` and `getBoundAotRegistrar()` in development mode so applications can be launched directly via `dart run` or IDE Run & Debug without requiring `jl run` or manual `_jetleaf/main.dart` imports.
- **`MissingAotRegistrarException`**: Production and AOT-compiled builds (`!isDevelopmentMode()` or `isRunningAot()`) now fail fast with `MissingAotRegistrarException` when no `AotRegistrar` is provided, explaining how to build with `jl build` and pass `registerGeneratedArtifacts`.
- **Loud, actionable diagnostics for web apps**: Booting a web application without `lib/_jetleaf/main.dart` (or stale `.jetleaf/` cache) now fails fast with a specific remediation hint — `cli flag`, `jl run`, `jl dev`, or `-Djetleaf.application.type=none`.
- **CLI application type override**: `--jetleaf.application.type=none` boots as a non-web application; previously CLI arguments were ignored and the framework always auto-detected `WEB` (because `jetleaf_web` is always on the classpath), so web apps always attempted web boot and then crashed when the AOT registry was absent.
- **Fail-fast instead of silent downgrade**: `DefaultApplicationContextFactory` no longer silently instantiates an `AnnotationConfigApplicationContext` for web applications when the registry is missing or the context can't be constructed — it throws `IllegalStateException` with the remediation the user needs.
- **Test VM AOT Rehydration**: The Jetleaf VM test runner (`jl test`) now imports and registers `lib/_jetleaf/test.dart` (when present) inside the test-driver isolate before declaring tests, so the generated dispatch tables are populated for framework method invocations in warm test VMs.
- **Test-runtime Scan Parity**: `jl build`/`jl dev` now pass `skipTests: false` for test scans and `skipTests: true` for production scans, keeping test entries visible to the warm test runtime.

### Fixed

- **Shutdown signal hook cleanup**: `ApplicationShutdownHandlerHook` now tracks `SIGINT` and `SIGTERM` stream subscriptions and cancels them cleanly via `_cancelProcessSignalHooks()`, preventing leaked signal listeners across context restarts.
- **Logging Steps Parsing**: `logging.*.steps` values wrapped in brackets (e.g. `steps: [thread,location]`) are now normalised — bracket characters are stripped and empty entries dropped before converting to `LogStep`.

### Changed

- **Named optional parameters on `JetleafApplication.run`**: Changed `JetleafApplication.run` signature from positional optional `[scanConfiguration, aotRegistrar]` to named optional `{scanConfiguration, aotRegistrar}`.
- **Compile-time terminology refresh**: "dart:mirrors" / "mirror(-free)" → "runtime reflection" throughout the framework.
- **README/Documents**: Updated to the unified `_jetleaf/main/registry.g.dart` and `_jetleaf/test/registry.g.dart` layout; legacy `_jetleaf/aot_registry.g.dart` / `_jetleaf/proxies/` paths removed; wording refreshed.
- **Dependency Bumps**: `jetleaf_core: ^2.1.0`, `jetleaf_data: ^2.1.0`, `jetson: ^2.1.1`, `jtl: ^2.1.0`, `jetson` collection adapters, and `jetleaf_tools: ^1.1.2`.

---

## [2.0.0]

### Breaking Changes

- **Unified Core Architecture**: Replaced separate split runtime packages (`jetleaf_pod`, `jetleaf_lang`, `jetleaf_env`, `jetleaf_logging`, `jetleaf_convert`, `jetleaf_utils`) with the unified `jetleaf_core` package (`version: ^2.0.0`).
- **Modern Export Submodules**: Modular library imports are now exposed directly through `package:jetleaf/jetleaf.dart` or submodules (`package:jetleaf/core.dart`, `package:jetleaf/pod.dart`, `package:jetleaf/env.dart`, `package:jetleaf/logging.dart`, `package:jetleaf/convert.dart`, `package:jetleaf/utils.dart`, `package:jetleaf/lang.dart`).
- **AOT Tooling Unification**: Integrated `jetleaf_tools` (`jl build`, `jl dev`) replacing legacy build runners with native, reflection-free Ahead-Of-Time (AOT) compile-time registries.
- **Dart SDK Constraint**: Bumped minimum Dart SDK constraint to `^3.9.0`.

### Added

- **Unified `JetleafApplication` Bootstrap**: Streamlined application bootstrap with `JetleafApplication.run` supporting automatic AOT registrar integration and zero-config AST scanning via `runScan` and `RuntimeScannerConfiguration` from `jetleaf_tools`.
- **Application Types**: Native support for `ApplicationType.WEB` (HTTP web servers) and `ApplicationType.NONE` (CLI utilities and batch applications).
- **Compile-Time AOT Synthesis**: Ahead-Of-Time code synthesis generates zero-reflection constructor and member dispatch tables in `_jetleaf/` that survive `dart compile exe` tree-shaking.
- **Full Workspace Integration**: Multi-project workspace support across all official Jetleaf packages (`jetleaf_core`, `jetleaf_tools`, `jetleaf_web`, `jetleaf_resource`, `jetleaf_scheduling`, `jetleaf_retry`, `jetleaf_validation`, `jetleaf_actuator`, `jetson`, `jtl`).
- **Comprehensive Lifecycle Support**: Fully unified lifecycle processors for `@PostConstruct`, `@PreDestroy`, `@OnApplicationReady`, and `@OnApplicationStarting`.
- **Hierarchical Configuration & Profiles**: Unified property loading for `.properties`, `.yaml`, `.json`, environment variables, and CLI arguments with profile activation (`--jetleaf.profiles.active=...`).
- **Extensive Sample Projects**:
  - `sample_projects/cli_app` — CLI applications with `CommandLineRunner`, `ApplicationRunner`, and custom exit code generators.
  - `sample_projects/resource_app` — Multi-profile resource resolution, `@Value` expression injection, and `@ConfigurationProperties`.
  - `sample_projects/scanner_app` — Pure runtime scanning and execution without pre-compiled AOT registrars.
  - `sample_projects/ultimate` — Complete enterprise integration suite testing complex circular dependencies, deep 4-level annotations, fault tolerance, caching, and streaming web pipelines.

### Changed

- Re-engineered framework internals to use unified `jetleaf_core` abstractions.
- All internal classes now cleanly separate framework concerns with zero circular runtime dependencies.

---

## [1.2.1]

### Changed

- Updated dependencies: `jetleaf_core`, `jetleaf_pod` and `jetleaf_convert`.

---

## [1.2.0]

### Changed

- Updated dependencies: all.

**NOTE** This is the current stable version of jetleaf recommended for all environments.

---

## [1.1.2]

### Changed

- Updated dependencies: `jetleaf_core`, `jetleaf_pod`.

---

## [1.1.1]

### Changed

- Updated dependencies: all.

---

## [1.1.0]

### Changed

- Updated dependencies: all.

---

## [1.0.9]

### Changed

- Updated dependencies: all.

---

## [1.0.8]

### Changed

- Updated dependencies: all.

---

## [1.0.7]

### Changed

- Updated dependencies: `jetleaf_env`, `jetleaf_core`.

### Added

- `JetleafPropertySourceOrderRule` to match the new API from `jetleaf_env`.

---

## [1.0.6]

### Changed

- Updated dependencies.

### Fixed

- Fixed environment listener issues with property source sorting.
- Moved exception reporting logic to `ExceptionReporterManager`.
- Separated internal packages into specified libraries.

---

## [1.0.5]

### Changed

- Updated dependencies.

---

## [1.0.4]

### Added

- Added support for custom property sources.

---

## [1.0.3]

### Changed

- Updated dependencies.

---

## [1.0.2]

### Changed

- Performance improvements and bug fixes.

---

## [1.0.1]

### Changed

- Documentation updates and formatting improvements.

---

## [1.0.0]

### Added

- Initial release of the Jetleaf backend framework.
- Core IoC container with dependency injection.
- Application bootstrap and lifecycle management.
- Configuration and environment management.
- Logging, type conversion, and utility modules.