<div align="center">

# jetleaf_tools

**The build pipeline, static scanner, Ahead-of-Time registry generator and `jl` developer CLI for Jetleaf.**

[![pub package](https://img.shields.io/pub/v/jetleaf_tools.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_tools)
[![Dart](https://img.shields.io/badge/dart-%5E3.13.0-blue.svg?logo=dart)](https://pub.dev/packages/jetleaf_tools)
[![license](https://img.shields.io/badge/license-BSD--2--Clause-blue.svg)](LICENSE)

</div>

<p align="left">
  <a href="#features">Features</a> •
  <a href="#installation">Installation</a> •
  <a href="#quick-start">Quick Start</a> •
  <a href="#the-jl-cli">The jl CLI</a> •
  <a href="#core-concepts">Core Concepts</a> •
  <a href="#examples">Examples</a> •
  <a href="#caveats-and-limitations">Caveats</a> •
  <a href="#testing">Testing</a> •
  <a href="#resources">Resources</a>
</p>

---

`jetleaf_tools` turns Dart source into the runtime model Jetleaf needs without runtime reflection. It scans packages with the Dart analyzer, indexes declarations, computes reachability from entry points, synthesizes the Ahead-of-Time dispatch registries that `jetleaf_core` consumes, and writes a runtime manifest. It also ships the `jl` command-line interface and the host that runs build extensions written against `jetleaf_plugin`.

```dart
import 'package:jetleaf_tools/jetleaf_tools.dart';
```

The package targets Dart `^3.13.0` and declares the `jl` executable.

---

## Features

- **`jl` developer CLI** — `build`, `dev`, `run`, `test`, `status`, `stop`, `proxy`, `daemon`, `version` and `help`, with pub-workspace fan-out at a workspace root.
- **AOT registry synthesis** — generates `lib/_jetleaf/main/registry.g.dart`, the test registry and proxy sources from scanned declarations.
- **Static scanning** — `runScan` and `runTestScan` populate the in-isolate runtime model from real packages.
- **Incremental caching** — binary declaration caches under `.jetleaf/cache/` with file fingerprints, so unchanged sources are skipped.
- **Reachability analysis** — walks imports, exports and parts from project roots and Jetleaf package roots, and reports the paths a build may prune.
- **Package discovery policy** — `jetleaf.discovery: auto` (default) or `on-import` in a package's `pubspec.yaml`.
- **Runtime manifest** — `RuntimeManifest` with `toJson` / `fromJson`, and `RuntimeManifestStore` to read and write it.
- **Build extension host** — discovers and runs `PluginExtension` implementations from the project and its dependencies (the host classes are internal; extensions use `jetleaf_plugin`).
- **Warm-VM development** — `jl dev` discovers `@JetleafEntry` / `@JetleafTest` entries, warms the cache, boots one VM per entry and stays resident, with hot reload and hot restart.

---

## Installation

Add the tooling as a dev dependency:

```yaml
dev_dependencies:
  jetleaf_tools: ^1.3.0
```

Fetch it:

```sh
dart pub get
```

Install the `jl` executable globally:

```sh
dart pub global activate jetleaf_tools
```

Or run it through `dart run`:

```sh
dart run jetleaf_tools:jl --help
```

---

## Quick Start

```sh
# One-time: install the CLI
dart pub global activate jetleaf_tools

# Generate the AOT registries and runtime manifest
jl build

# Start the warm development VMs
jl dev
```

In a project checked out without generated files, `jl build` writes `lib/_jetleaf/` and `.jetleaf/`. `jl dev` discovers entries, warms the cache, and keeps VMs resident so `jl run` and `jl test` are fast.

---

## The `jl` CLI

| Command | What it does |
|:---|:---|
| `jl build` | Builds declaration metadata, indexes, runtime hints, the AOT registries and the production runtime manifest. |
| `jl dev` | Discovers entries, warms the cache, boots one VM per entry and stays resident. |
| `jl run <file>` | Runs an app entry in its warm VM; falls back to a direct build and run when the manager is unreachable. |
| `jl test [<file>\|--all]` | Runs test entries in warm VMs; falls back to a direct build and run when the manager is unreachable. |
| `jl status` | Shows entry VM states. |
| `jl stop` | Stops entry VMs, or everything. |
| `jl proxy` | Emits interceptable proxies only, without rebuilding caches or the registry. |
| `jl daemon` | Runs the builder daemon for IDEs and toolchains over JSON lines on stdin/stdout. |
| `jl version` | Prints the `jetleaf_tools` version. |
| `jl help [name]` | Prints general or per-command help. |

Common options:

- `--root <dir>` on most commands, to target another project or a workspace member.
- `--test` on `jl build` to include test declarations.
- `--skip-tree-shaking` on `jl build` to generate a complete manifest without pruning.
- `--show-extension-logs[=true|<extensionId>]` on `jl build` to print extension logs.
- `--path <file>` (repeatable), `--verbose`, `--plain`, `--once`, `--lazy` and `--machine` on `jl dev`.

At a pub workspace root (`pubspec.yaml` with a top-level `workspace:` list), the `jl` commands fan out to every member. Running inside a member behaves as usual.

---

## Core Concepts

### The build pipeline

1. **Discovery** — find Dart sources and package roots.
2. **Analysis** — build declarations with the analyzer and index members, annotations, assets and runtime hints.
3. **Reachability** — walk imports, exports and parts from roots and mark unreachable files for pruning.
4. **Registry synthesis** — emit constructor, method, field, type, pod and proxy registries.
5. **Manifest** — record the fingerprint, components, libraries, packages, assets, subclass index, annotated methods and runtime hints.

### Generated layout

| Path | Contents |
|:---|:---|
| `lib/_jetleaf/main/registry.g.dart` | Production AOT registry |
| `lib/_jetleaf/test/registry.g.dart` | Test AOT registry |
| `lib/_jetleaf/proxies/` | Interceptable proxies |
| `.jetleaf/cache/main/`, `.jetleaf/cache/test/` | Binary declaration caches and fingerprints |
| `.jetleaf/project/runtime.json` | Runtime manifest |
| `.jetleaf/build/` | Build output, including the reachability report |
| `.jetleaf/vm/state.json` | Entry VM states published by `jl dev` |

### Reachability and discovery

The build prunes dependency files the import graph never reaches. Jetleaf packages are seeded as roots by default because the framework selects classes dynamically at runtime. A package can opt into import-based seeding:

```yaml
jetleaf:
  discovery: on-import
```

`PackageDiscoveryPolicy.readFromPubspec` reads this line-based setting (no YAML dependency). Unknown values fall back to `auto`.

### Caching

The cache stores serialized declarations plus a fingerprint. When the fingerprint matches and a reload is not requested, the scanner reuses the cached declarations instead of rescanning the sources. The cache lives under `.jetleaf/cache/` and can be rebuilt safely by deleting it.

### Runtime manifest

`RuntimeManifest` is the build's record of what was compiled. `RuntimeManifestStore.write` persists it and a registry sidecar; `RuntimeManifestStore.load` returns `null` when the file is missing, unparsable, or does not match a supplied fingerprint or test flag.

### Extensions

Packages contribute build behavior with `PluginExtension` implementations from `jetleaf_plugin`. The host, loader, registry and order resolver in this package are internal and are not exported; extensions depend on the SPI package. See the `jetleaf_plugin` documentation for the extension contract.

---

## Examples

### Build and inspect a production output

```sh
jl build
jl build --skip-tree-shaking
jl build --test --show-extension-logs
```

The first command prunes unreachable declarations. The second keeps everything, which is useful when diagnosing a missing type. The third includes test declarations and prints extension logs.

### Development loop

```sh
jl dev                 # start resident VMs
jl status              # inspect entry states
jl run lib/main.dart   # run in the warm VM
jl test --all          # run every @JetleafTest entry
jl stop                # shut the VMs down
```

To scan once and exit (for CI), use `jl dev --once`. To boot entry VMs only when first used, use `jl dev --lazy`.

### Programmatic scan and manifest access

```dart
import 'dart:io';

import 'package:jetleaf_tools/jetleaf_tools.dart';

Future<void> main() async {
  final summary = await runScan(
    config: RuntimeScannerConfiguration(
      packagesToScan: ['my_app'],
      skipTests: true,
    ),
  );

  for (final info in summary.getInfos()) {
    print(info);
  }
  print(summary.getGeneratedFiles().keys);

  final loaded = RuntimeManifestStore.load(Directory.current);
  print(loaded?.fingerprint);
}
```

`runScan` merges the configuration with production-safe defaults and registers the discovered declarations into the in-isolate runtime as a side effect. `runTestScan` is the test-oriented variant. The summary exposes `getBuildTime`, `getErrors`, `getWarnings`, `getInfos`, `getLogsAsIs` and `getGeneratedFiles`; it does not expose a discovered-class count.

### Read a package's discovery policy

```dart
import 'dart:io';

import 'package:jetleaf_tools/jetleaf_tools.dart';

void main() {
  final policy = PackageDiscoveryPolicy.readFromPubspec(File('pubspec.yaml'));
  print(policy); // PackageDiscovery.auto or PackageDiscovery.onImport
}
```

### Drive the CLI from Dart

```dart
import 'package:jetleaf_tools/jetleaf_tools.dart';

Future<void> main() async {
  final exitCode = await JlCli().run(['version']);
  print(exitCode);
}
```

`JlCli.run` dispatches to the same subcommands as the executable and returns the process exit code.

---

## Caveats and Limitations

- **`jl build` does not produce a native executable.** It generates metadata, registries and the runtime manifest. To produce a standalone binary, run `dart compile exe bin/main.dart` after the registries exist.
- **`jl run` and `jl test` prefer a running manager.** They send requests to the `jl dev` manager and fall back to a direct build and run only when it is unreachable. Starting `jl dev` first gives the warm-VM behavior.
- **The summary has no class count.** `RuntimeScannerSummary` reports errors, warnings, infos, logs and generated files, not discovered classes.
- **The extension host is internal.** `PluginExtensionHost`, the registry, the loader and the order resolver are not exported from this package. Write extensions against `jetleaf_plugin`.
- **Reachability is conservative.** Unresolved imports are skipped rather than failing, which can keep more files than necessary but never prunes a file that was reached. `PluginReachability.unresolvedImports` is empty in the current walk.
- **The SDK floor is Dart `^3.13.0`.** The `jetleaf_core` package alone supports `^3.9.0`, but the tooling requires `3.13`.
- **The test runner uses the source compiler.** `dart_test.yaml` sets `compilers: [vm:source]` because the shared incremental kernel cache can hand a later suite a library missing a class. Keep that setting if you run the suite.
- **Workspace fan-out changes the target.** At a workspace root, commands apply to every member; pass `--root` or run inside the member to target one project.

---

## Testing

Run the package tests:

```sh
dart test
```

`test/all_tests.dart` aggregates the AOT writer, builder, cache, CLI, declaration, extension, indexer, runtime, VM and helper suites.

---

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Tools docs | [jetleaf.hapnium.com/docs/tools](https://jetleaf.hapnium.com/docs/tools) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |
| Package | [pub.dev/packages/jetleaf_tools](https://pub.dev/packages/jetleaf_tools) |

---

## License

BSD 2-Clause License. See [LICENSE](LICENSE) for the full text.

Copyright © 2025 Jetleaf.
