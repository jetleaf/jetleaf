<div align="center">

# jetleaf_plugin

**The build-time plugin SPI shared by the Jetleaf build tool and packages that contribute build behavior.**

[![pub package](https://img.shields.io/pub/v/jetleaf_plugin.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_plugin)
[![Dart](https://img.shields.io/badge/dart-%5E3.13.0-blue.svg?logo=dart)](https://pub.dev/packages/jetleaf_plugin)
[![license](https://img.shields.io/badge/license-BSD--2--Clause-blue.svg)](LICENSE)

</div>

<p align="left">
  <a href="#features">Features</a> •
  <a href="#installation">Installation</a> •
  <a href="#quick-start">Quick Start</a> •
  <a href="#core-concepts">Core Concepts</a> •
  <a href="#examples">Examples</a> •
  <a href="#caveats-and-limitations">Caveats</a> •
  <a href="#testing">Testing</a> •
  <a href="#resources">Resources</a>
</p>

---

`jetleaf_plugin` defines the contracts an extension implements to take part in the Jetleaf build pipeline. The host that discovers, orders and runs extensions is `jetleaf_tools`; this package defines what an extension is, what it can read and write, and how it is versioned. A package that ships build-time behavior depends on `jetleaf_plugin`, keeps its implementation under `lib/_plugin/`, and leaves the runtime barrel free of build code.

```dart
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
```

The package targets Dart `^3.13.0`.

---

## Features

- **Extension contract** — `PluginExtension` and `AbstractPluginExtension` with a stable id, extension version, supported SPI range, declared phases, ordering dependencies, priority and best-effort flag.
- **Invocation context** — `PluginContext` exposes the project root, root package name, build mode, arguments, logger, discovered files, declaration model, analyzer, package graph, reachability view, artifact sink and diagnostic sink.
- **Pipeline phases** — `PluginPhase` with `discovery`, `analysis`, `generation`, `pruning`, `persistence`, `registration` and `finalization`, in pipeline order.
- **Build modes** — `PluginMode` with `build`, `test`, `proxy` and `dev`.
- **SPI versioning** — `PluginApiVersion` (`CURRENT`, `CURRENT_RANGE`) and `PluginApiVersionRange` with inclusive bounds.
- **Host data views** — `PluginFileSet` (analyzable sources, generated data proxies, package roots and ownership) and `PluginReachability` (reachable paths, roots, pruned paths, unresolved imports).
- **Services** — `AnalyzerService.withResolvedUnit(...)` over a shared analysis context, and `PackageGraphService` for package roots and file ownership.
- **Outputs** — owner-scoped `ArtifactSink` and `DiagnosticSink` with error, warning and info reports.
- **AOT writer base** — `AotSubRegistrarWriter` with shared helpers for registry headers, identifier validation, naming, component-scan roots and collection type signatures.
- **Errors** — `PluginException` and the cycle, unknown dependency, duplicate id, unsupported API version, missing extension and execution subclasses.
- **Conventions** — `PluginConventions` describing the `lib/_plugin/` layout.

---

## Installation

Add the package to the `dependencies` of a package that contributes build behavior:

```yaml
dependencies:
  jetleaf_plugin: ^1.0.0
```

Then fetch it:

```sh
dart pub get
```

An application does not usually depend on this package directly. It gets the SPI transitively through the packages whose extensions it uses, and runs them with the `jl` tooling from `jetleaf_tools`.

---

## Quick Start

```dart
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

final class OpenApiExtension extends AbstractPluginExtension {
  @override
  String obtainId() => 'openapi';

  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.generation};

  @override
  Future<void> run(PluginContext context) async {
    context
        .obtainDiagnostics()
        .reportInfo('GEN001', 'generating for ${context.resolvePackageName()}');

    await context.obtainArtifacts().write(
          relativePath: 'openapi.json',
          content: '{}',
          owner: obtainId(),
        );
  }
}
```

The extension declares one phase, writes one artifact under its own id, and reports one informational diagnostic. It inherits the defaults of `AbstractPluginExtension`: version `1.0.0`, the current SPI range, no ordering dependencies, priority `0` and non-best-effort.

---

## Core Concepts

### The extension contract

`PluginExtension` has one required identity and one required action:

| Member | Purpose | `AbstractPluginExtension` default |
|:---|:---|:---|
| `obtainId()` | Stable, unique id used for ordering, diagnostics and artifact ownership | required |
| `readVersion()` | The extension's own version, for manifests and errors | `1.0.0` |
| `readSupportedApiVersions()` | Inclusive SPI range the extension supports | `PluginApiVersion.CURRENT_RANGE` |
| `resolvePhases()` | Pipeline phases to join | `{PluginPhase.generation}` |
| `resolveRunsAfter()` | Ids that must run first in the same phase | `[]` |
| `resolvePriority()` | Tie-breaker inside a phase; lower runs first | `0` |
| `isBestEffort()` | Whether a failure aborts the build | `false` |
| `run(context)` | The work | required |

### The pipeline

Phases run in declaration order, and an extension runs once per phase it declares. A phase sees the results of earlier phases.

| Phase | Runs after | Typical use |
|:---|:---|:---|
| `discovery` | source and package discovery | add locations or package roots |
| `analysis` | declaration building | inspect the declaration model |
| `generation` | analysis | write generated sources |
| `pruning` | reachability | inspect the reachable set |
| `persistence` | pruning | write manifests and caches |
| `registration` | persistence | contribute pods and declarations |
| `finalization` | registration | cleanup and reporting |

### Ordering

The host orders extensions in stages: the dependency graph from `resolveRunsAfter()` first, then `resolvePriority()`, then ascending id for determinism. An unknown id is an error (`PluginUnknownDependencyException`) and a cycle is reported with the full path (`PluginCycleException`).

### Version negotiation

The SPI is versioned as a single integer. Before running an extension the host checks `PluginApiVersion.CURRENT` against the range returned by `readSupportedApiVersions()`, and rejects a mismatch with `PluginUnsupportedApiVersionException`.

### Context capabilities

`PluginContext` is scoped to one invocation and one phase. Read-only views are always available; `readReachability()` returns `null` until the reachability walk has run.

- **Invocation** — `resolveProjectRoot()`, `resolvePackageName()`, `resolveMode()`, `isForTests()`, `readArguments()`.
- **Build data** — `readLogger()`, `readFiles()`, `readComponents()`, `readAnalyzer()`, `readPackages()`, `readReachability()`.
- **Outputs** — `obtainArtifacts()`, `obtainDiagnostics()`.

### Ownership and conventions

Every artifact write records the owner id. `delete` only removes a path from the owner that wrote it, and `listOwned` returns exactly what an owner holds. Plugin implementations live under `lib/_plugin/`, which the package's runtime barrel does not export:

```text
my_package/
  lib/
    _plugin/
      extension/
      contract/
      emitter/
      manifest/
      scanner/
      validator/
    my_package.dart
```

---

## Examples

### Ordering, priority and best effort

```dart
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

final class ManifestExtension extends AbstractPluginExtension {
  @override
  String obtainId() => 'manifest';

  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.persistence};

  @override
  List<String> resolveRunsAfter() => const ['openapi'];

  @override
  int resolvePriority() => 10;

  @override
  bool isBestEffort() => true;

  @override
  Future<void> run(PluginContext context) async {
    final reachability = context.readReachability();
    if (reachability == null) return;

    await context.obtainArtifacts().write(
          relativePath: 'reachability.txt',
          content: reachability.roots.join('\n'),
          owner: obtainId(),
        );
  }
}
```

`isBestEffort() => true` means a failure is recorded as a diagnostic instead of stopping the build. This extension is a good fit for that: its output is a report, not something a later phase requires.

### Version negotiation and conventions

```dart
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

void main() {
  const range = PluginApiVersionRange(minimum: 1, maximum: 1);
  print(range.includes(PluginApiVersion.CURRENT)); // true

  print(PluginConventions.path('extension'));            // lib/_plugin/extension
  print(PluginConventions.isPluginPath('lib/_plugin/extension')); // true
  print(PluginConventions.isPluginPath('lib/_plugin'));  // false
}
```

`PluginApiVersionRange` does not validate its bounds, so an inverted range is constructible but matches nothing. Return a wider range only when the extension is known to work across those versions.

### Inspecting a resolved unit

```dart
import 'package:analyzer/dart/ast/ast.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

Future<int> countClasses(PluginContext context, String path) {
  return context.readAnalyzer().withResolvedUnit(
        path,
        (unit) async => unit.unit.declarations.whereType<ClassDeclaration>().length,
      );
}

Future<String?> ownerOf(PluginContext context, String path) async {
  return context.readPackages().resolvePackageName(path);
}
```

The analyzer service is shared for the whole run, so resolving the same file twice is cheap. Do not dispose it from an extension; the host does that when the build finishes.

### Generating part of an AOT sub-registry

```dart
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

class GreetingWriter extends AotSubRegistrarWriter {
  const GreetingWriter();

  void generate(StringBuffer buffer) {
    writeNestedPartHeader(buffer, 'Greeting Sub-Registry');
    final safeName = sanitizePackageIdentifier('my_package');
    buffer.writeln('void _registerGreeting_$safeName() {}');
  }
}
```

`AotSubRegistrarWriter` is the shared base used by registry generators. It provides static helpers (`packageNameFromUri`, `escapeDartStringLiteral`, `isValidDartIdentifier`, `sanitizePackageIdentifier`, `camelCase`, `isPrimitiveType`, `renderCollectionTypeSignature`) and instance helpers (`resolveComponentScanRoots`, `resolveEffectiveComponentScanRoots`, `isComponentScanned`, `writeGeneratedHeader`, `writeNestedPartHeader`, `writeRootPartHeader`).

---

## Caveats and Limitations

- **Reachability is null early.** `readReachability()` returns `null` before the pruning phase. Guard for it if an extension can run in an earlier phase.
- **Artifact ownership is in-memory per sink.** A new sink instance cannot delete files written by a previous build, even though the files still exist on disk.
- **The host is not exported.** Discovery, loading, registry, ordering and the project-extension runner live in `jetleaf_tools` and are internal. Depend on this SPI package, not on host internals.
- **The SPI version is one integer.** `PluginApiVersion.CURRENT` is `1` in this release. Ranges are inclusive, and the range constructor does not check that `minimum <= maximum`.
- **`PluginConventions.isPluginPath` needs a trailing segment.** `lib/_plugin` does not match; `lib/_plugin/extension` does. The check is textual and does not resolve `..` or symlinks.
- **Phases are opt-in.** An extension that declares no phases never runs. `AbstractPluginExtension` defaults to `{PluginPhase.generation}`.
- **This package has no `example/` directory.** The examples above and the API documentation are the reference.

---

## Testing

Run the package tests:

```sh
dart test
```

`test/all_tests.dart` runs the AOT writer, conventions, exceptions, extension defaults, API version, pipeline vocabulary and diagnostic sink suites.

---

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Plugin docs | [jetleaf.hapnium.com/docs/plugin](https://jetleaf.hapnium.com/docs/plugin) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |
| Package | [pub.dev/packages/jetleaf_plugin](https://pub.dev/packages/jetleaf_plugin) |

---

## License

BSD 2-Clause License. See [LICENSE](LICENSE) for the full text.

Copyright © 2025 Jetleaf.
