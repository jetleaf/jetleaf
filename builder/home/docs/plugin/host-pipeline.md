---
title: Host and pipeline
description: "How jetleaf_tools discovers, orders and runs extensions, where each phase executes in the build, and the subprocess used for project extensions."
---

# Host and pipeline

`jetleaf_plugin` defines the contracts. `jetleaf_tools` owns the host that finds, orders and runs them. This page describes the runtime side.

## Who runs what

| Class | Responsibility |
| --- | --- |
| `PluginExtensionHost` | Runs a set of extensions in order and aggregates outcomes |
| `PluginExtensionRegistry` | Holds the configured extension set |
| `PluginExtensionLoader` | Produces extensions (built-in catalog or project discovery) |
| `PluginExtensionOrderResolver` | Groups by phase, resolves dependencies, rejects duplicates and cycles |
| `PluginExtensionCatalog` | The built-in extensions selectable with `--extension=<id>` |
| `PluginContextBuilder` | Assembles a `PluginContext` |
| `DefaultPluginContext` | The immutable context |

These are internal to `jetleaf_tools`; applications depend on `jetleaf_plugin` for the SPI, not on the host.

## Discovery

There are two entry paths.

**Built-in extensions** live in `jetleaf_tools` and are opt-in:

```bash
dart run jetleaf_tools:jl build --extension=build-summary
```

An unknown id fails the build with the available ids listed.

**Project and dependency extensions** are discovered automatically. `ProjectExtensionDiscoverer` scans the declarations of the project and of every resolved package, and keeps a class when:

- it is concrete;
- its supertype chain reaches `PluginExtension`;
- it has an unnamed constructor callable with no arguments;
- its library is not part of `jetleaf_tools` (built-ins are explicit);
- it is not under `test/`.

That means an extension shipped by a dependency - including one in `lib/_plugin/` - runs without the app writing anything.

## The pipeline slots

Phases are not just labels; they map to real positions:

```
1. discovery + analysis
2. proxy emission (+ re-index when proxies were written)
3. EARLY extensions: discovery, analysis, generation
   - in-process built-ins
   - project/dependency extension subprocess
4. re-index (discovery + analysis) when anything above ran
5. reachability
6. cache + runtime manifest + AOT registrar
7. LATE extensions: pruning, persistence, registration, finalization
```

The early slot is what makes generation useful: a file written there is discovered, declared, considered by reachability, cached and registered. The late slot is for work that needs the reachability result.

Within a slot, extensions run phase by phase. A single extension that declares both an early and a late phase runs once in each.

## The project extension subprocess

Project code is not loaded into the tool's process. `jl build` writes `.jetleaf/build/extension_entrypoint.dart`, which imports each discovered extension and calls the project extension runner. The runner:

1. re-discovers the project sources;
2. rebuilds the declaration model;
3. constructs a `PluginContext` (files, components, analyzer, package graph, artifacts, diagnostics);
4. runs the host.

The entrypoint is compiled and executed with `dart run` in the project's package context, which is how extension code is loaded without mirrors. Running project code at build time is trusted execution - treat an extension package like a build script or a dev dependency.

## Ordering

Inside a phase:

1. `resolveRunsAfter()` dependencies.
2. `resolvePriority()`, lower first.
3. `obtainId()`, ascending.

The resolver rejects:

- duplicate ids (`PluginDuplicateIdException`);
- dependencies on unknown ids (`PluginUnknownDependencyException`);
- cycles (`PluginCycleException`, with the full path).

## Failure policy

- `isBestEffort() == true`: the error is reported as a diagnostic and the build continues.
- otherwise: the error is reported and rethrown as `PluginExecutionException`, aborting the build.

## Version checks

Before running, the host checks that `PluginApiVersion.CURRENT` is inside each extension's `PluginApiVersionRange`. A mismatch names the extension, the host version and the supported range.

## Modes in practice

| Invocation | Mode | Notes |
| --- | --- | --- |
| `jl build` | `build` | Production artifacts |
| `jl build --test` | `test` | Test registry under `.jetleaf/test` and `lib/_jetleaf/test` |
| `jl proxy` | `proxy` | Proxy-only generation |
| `jl dev` | `dev` | Watch and hot reload |
