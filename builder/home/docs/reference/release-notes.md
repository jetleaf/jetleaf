---
title: Release notes
description: What changed in Jetleaf 2.x, from the unified core in 2.0.0 to hot reload, direct dart run and the 2.1.x tooling fixes.
---

# Release notes

Notes for the Jetleaf 2.x line, summarized from the package changelog. Each package publishes its own full changelog on pub.dev.

## 2.1.2

- Tooling bumped to `jetleaf_tools: ^1.1.3`. Package sources stay in the AOT reachability graph even when an application does not import them, fixing web boot for newly generated projects.
- No framework API changes.

## 2.1.1

- Tooling bumped to `jetleaf_tools: ^1.1.2`. The `1.1.0` and `1.1.1` archives omitted `lib/src/builder/`, which broke `jl build` in fresh projects.
- No framework API changes.

## 2.1.0

**Added**

- Hot reload and hot restart: `HotReloadDelta`, `HotReloadEvent`, `RefreshablePod`, `ReloadAwarePodProcessor`, `@RefreshScope`, `RefreshPodScope`, `HotReloadCoordinator`, `HotRestartEvent`, and `triggerHotReload` / `triggerHotRestart` on the context, with package hooks in web, data, scheduling and JTL.
- Direct `dart run` and IDE run/debug support. In development, `JetleafApplication` wires the generated registrar itself, so `jl run` is optional.
- `MissingAotRegistrarException`, thrown in production or AOT builds when no registrar is supplied.
- Clear diagnostics when a web app boots without `lib/_jetleaf/main.dart` or with a stale `.jetleaf/` cache.
- `--jetleaf.application.type=none` to boot a CLI application.
- Fail-fast context creation instead of silently downgrading a web app to a non-web context.
- Test VM AOT rehydration, so `jl test` registers `lib/_jetleaf/test.dart` in the test isolate.
- Test scan parity: test scans include test entries, production scans skip them.

**Fixed**

- Shutdown signal hooks are cancelled on context restart.
- `logging.steps` values wrapped in brackets are normalized.

**Changed**

- `JetleafApplication.run` now takes `{scanConfiguration, aotRegistrar}` as named optional parameters instead of positional ones.
- "dart:mirrors" and "mirror-free" were replaced by "runtime reflection" in the docs and comments.
- Dependency bumps across the Jetleaf packages.

## 2.0.0

**Breaking changes**

- The split runtime packages (`jetleaf_pod`, `jetleaf_lang`, `jetleaf_env`, `jetleaf_logging`, `jetleaf_convert`, `jetleaf_utils`) were unified into `jetleaf_core`.
- Library entry points are now `package:jetleaf/jetleaf.dart` and submodules such as `core.dart`, `pod.dart`, `env.dart`, `logging.dart`, `convert.dart`, `utils.dart` and `lang.dart`.
- `jetleaf_tools` replaced the legacy build runners with the AOT `jl build` and `jl dev` workflow.
- The minimum Dart SDK constraint is `^3.9.0`.

**Highlights**

- A unified `JetleafApplication` bootstrap with zero-config AST scanning through `runScan` and `RuntimeScannerConfiguration`.
- `ApplicationType.WEB` and `ApplicationType.NONE` for web, CLI and batch applications.
- Compile-time AOT synthesis of constructor and member dispatch tables that survive `dart compile exe`.
- Multi-package workspace support across the Jetleaf packages.
- Unified lifecycle processing for `@PostConstruct`, `@PreDestroy`, `@OnApplicationReady` and `@OnApplicationStarting`.
- Hierarchical configuration for properties, YAML, JSON, environment variables and CLI arguments, with profiles.
- Sample projects for CLI apps, resources and runtime scanning.

## Pending

Changes recorded in the release tracker but not yet published:

- `jetleaf_core`: `MaterializedLibrary` type-hierarchy APIs, SDK type registry metadata, and matching for synthesized Dart SDK error types in AOT.
- `jetleaf_tools`: SDK type registry generation with the analyzer, binary cache manifest validation, and several `jl dev` reload fixes.

## Upgrading

```bash title="terminal"
dart pub upgrade
jl build
dart test
dart compile exe bin/main.dart -o build/server
```

If something breaks after an upgrade, the usual causes are a version mismatch between packages, stale generated code, or a dependency that does not support AOT. Delete `.jetleaf/` and `lib/_jetleaf/` and rebuild before debugging the code.

Pin the dependency set with the workspace lockfile and commit it, so a deploy uses the versions that were tested.
