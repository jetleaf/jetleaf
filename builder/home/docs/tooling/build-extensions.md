---
title: Build plugins
description: Extend the Jetleaf build with plugin extensions, using the plugin context, artifact sinks, phases and deterministic ordering.
---

# Build plugins

A **plugin extension** is a unit of work that joins the Jetleaf build pipeline without the pipeline knowing it by name. Extensions run during `jl build` and can generate files, inspect declarations, contribute registrations, or report diagnostics.

The SPI lives in **`jetleaf_plugin`**. `jetleaf_tools` supplies the host that loads, orders, and runs your extension.

There are two kinds:

1. **Built-in extensions** shipped with `jetleaf_tools`, selected from the command line.
2. **Project-provided extensions** written in your app or shipped by one of its dependencies (including dev dependencies). `jl build` discovers them, compiles them into a generated entrypoint, and runs them in your project's package context.

## Where plugin code lives

Plugin implementations belong under **`lib/_plugin/`** in the owning package:

```text
my_package/
  lib/
    _plugin/
      extension/
      contract/
      emitter/
      validator/
    my_package.dart   // runtime barrel: does not export _plugin
```

The leading underscore marks the tree as internal by convention. Applications import the SPI from `package:jetleaf_plugin/jetleaf_plugin.dart`, never from another package's `_plugin` directory. `PluginConventions` exposes the directory names for tooling.

## Running a built-in extension

```bash
dart run jetleaf_tools:jl build --extension=build-summary
```

`build-summary` writes `.jetleaf/build/build_summary.txt` with the package, mode, test flag and component/package counts. An unknown id fails the build and lists the available ids.

## Writing your own extension

Create a class that extends `AbstractPluginExtension` (or implements `PluginExtension`), give it a no-arg constructor, and leave it in `lib/`:

```dart title="lib/_plugin/extension/app_plugin_extension.dart"
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

final class AppPluginExtension extends AbstractPluginExtension {
  const AppPluginExtension();

  @override
  String obtainId() => 'app-build';

  @override
  Future<void> run(PluginContext context) async {
    await context.obtainArtifacts().write(
      relativePath: '.jetleaf/build/app_extension.txt',
      content: 'package: ${context.resolvePackageName()}\n'
          'mode: ${context.resolveMode().name}\n',
      owner: obtainId(),
    );
  }
}
```

Run a normal build:

```bash
dart run jetleaf_tools:jl build --test
```

The tool:

1. finds concrete `PluginExtension` implementations in the project and its resolved packages;
2. writes `.jetleaf/build/extension_entrypoint.dart`;
3. runs that entrypoint with `dart run` in your project;
4. the entrypoint calls the project extension runner, which rebuilds the declaration model, creates a `PluginContext` and runs the extension host.

The artifact appears at `.jetleaf/build/app_extension.txt`.

:::warning
Put extensions under `lib/` but **not** under build output directories. Discovery excludes generated output such as `lib/_jetleaf/`.
:::

### Extensions from packages

An extension does not have to live in the app. Any package in the build's package graph can provide one, including a dev dependency:

```dart title="my_extension_package/lib/_plugin/extension/my_plugin_extension.dart"
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

final class MyPluginExtension extends AbstractPluginExtension {
  const MyPluginExtension();

  @override
  String obtainId() => 'my-build';

  @override
  Future<void> run(PluginContext context) async {
    // write artifacts, inspect components, report diagnostics
  }
}
```

Once the package is a dependency of the app, `jl build` discovers the class, adds it to `.jetleaf/build/extension_entrypoint.dart` and runs it. Requirements:

- the class is concrete and its supertype chain reaches `PluginExtension`;
- it has an unnamed constructor callable with no arguments;
- its library is importable from the app's package context (a normal dependency or dev dependency);
- its library is not under `test/`, and it is not one of `jetleaf_tools`' own built-ins (those use `--extension=`).

Duplicate extension ids across packages fail the build with both ids reported.

## The extension contract

```dart
abstract interface class PluginExtension {
  String obtainId();
  String readVersion();
  PluginApiVersionRange readSupportedApiVersions();
  Set<PluginPhase> resolvePhases();
  List<String> resolveRunsAfter();
  int resolvePriority();
  bool isBestEffort();
  Future<void> run(PluginContext context);
}
```

`AbstractPluginExtension` supplies defaults:

| Member | Default |
| --- | --- |
| `readVersion` | `1.0.0` |
| `readSupportedApiVersions` | The host's current range |
| `resolvePhases` | `{PluginPhase.generation}` |
| `resolveRunsAfter` | Empty |
| `resolvePriority` | `0` |
| `isBestEffort` | `false` |

## Phases

| Phase | Meaning |
| --- | --- |
| `discovery` | Locating sources and packages. |
| `analysis` | Parsing and building declarations. |
| `generation` | Producing generated sources and metadata. |
| `pruning` | Deciding what survives reachability. |
| `persistence` | Writing caches and manifests. |
| `registration` | Emitting AOT registries. |
| `finalization` | Reporting, cleanup and post-build work. |

The host maps phases onto the real pipeline:

1. discovery and analysis;
2. proxy emission, then a re-index when proxies were written;
3. **early extensions** (`discovery`, `analysis`, `generation`) with files, components, analyzer, package graph, artifacts and diagnostics, but no reachability;
4. the project/dependency extension subprocess in the same early slot;
5. a **re-index** (discovery + analysis) when anything above ran, so generated files are declared, cached, reachable and registered;
6. reachability, cache, manifest and the AOT registrar;
7. **late extensions** (`pruning`, `persistence`, `registration`, `finalization`) with reachability available.

Within a phase, extensions are ordered by `runsAfter`, then higher `resolvePriority()`, then ascending id.

## The plugin context

`PluginContext` is capability-scoped: it exposes services and data, never the whole application object.

```dart
abstract interface class PluginContext {
  int readApiVersion();
  Directory resolveProjectRoot();
  String resolvePackageName();
  PluginMode resolveMode();
  bool isForTests();
  List<String> readArguments();
  Log readLogger();

  PluginFileSet readFiles();
  List<ClassDeclaration> readComponents();

  AnalyzerService readAnalyzer();
  PackageGraphService readPackages();

  ArtifactSink obtainArtifacts();
  DiagnosticSink obtainDiagnostics();

  PluginReachability? readReachability();
}
```

Accessors are methods, not getters: `obtain…` acquires a dependency, `read…` inspects data or a service, `resolve…` derives a value, `is…` is a predicate.

`readFiles()` returns a `PluginFileSet` (implemented by the tool's discovered files): package roots, package ownership, analyzable sources and generated data proxies. `readReachability()` returns a `PluginReachability` once the walk has run.

## Artifacts and diagnostics

```dart
abstract interface class ArtifactSink {
  Future<void> write({
    required String relativePath,
    required String content,
    required String owner,
  });

  Future<bool> delete({required String relativePath, required String owner});

  Set<String> listOwned(String owner);
}
```

Paths are relative to the project root. An extension can delete only what it owns. `FileArtifactSink` writes real files; `InMemoryArtifactSink` is for tests.

```dart
abstract interface class DiagnosticSink {
  void reportError(String code, String message, {PluginSourceLocation? location});
  void reportWarning(String code, String message, {PluginSourceLocation? location});
  void reportInfo(String code, String message, {PluginSourceLocation? location});
  List<PluginDiagnostic> readDiagnostics();
  bool hasErrors();
}
```

A non-best-effort extension that throws stops the build. A best-effort one is reported and the build continues.

## Shared analysis

`AnalyzerService` is created once per build and shared by every extension:

```dart
final count = await context.readAnalyzer().withResolvedUnit(
  path,
  (unit) async => unit.unit.declarations.length,
);
```

The service is lazy: an extension that never analyzes does not start an analysis context. Once needed, exactly one context serves all extensions, so adding an extension does not add an analyzer pass.

## Version compatibility

`PluginContext.readApiVersion()` reports the SPI version. An extension declares the range it supports with `PluginApiVersionRange`; a mismatch fails the build with both versions and the extension id. The SPI is additive within a major version.

## Test mode

`--test` sets `PluginContext.resolveMode()` to `PluginMode.test` and `isForTests()` to `true`. Test artifacts belong under `.jetleaf/test` and `lib/_jetleaf/test`; an extension must not hardcode production paths. The artifact sink resolves the roots for you.

## Testing an extension

Use the in-memory sinks and the context builder from `jetleaf_tools`:

```dart
final artifacts = InMemoryArtifactSink();
final diagnostics = CollectingDiagnosticSink();

final context = PluginContextBuilder()
    .setProjectRoot(Directory.current)
    .setPackageName('test_app')
    .setMode(PluginMode.test)
    .setArguments(const [])
    .setLogger(LogFactory.getLog('test'))
    .setFiles(DiscoveredFiles())
    .setComponents(const [])
    .setAnalyzer(analyzer)
    .setPackages(DefaultPackageGraphService(packageRoots: const {}))
    .setArtifacts(artifacts)
    .setDiagnostics(diagnostics)
    .build();

await const AppPluginExtension().run(context);
expect(artifacts.readAll(), isNotEmpty);
```

## Architecture for contributors

The SPI is public in `jetleaf_plugin`; the host is internal to `jetleaf_tools`.

| Contract (`jetleaf_plugin`) | Host implementation (`jetleaf_tools`) |
| --- | --- |
| `PluginExtension` | `AbstractPluginExtension` base; built-ins in `src/plugin/catalog/` |
| `PluginContext` | `PluginContextBuilder`, `DefaultPluginContext` |
| `AnalyzerService` | `SharedAnalyzerService` |
| `PackageGraphService` | `DefaultPackageGraphService` |
| `ArtifactSink` | `InMemoryArtifactSink`, `FileArtifactSink` |
| `DiagnosticSink` | `CollectingDiagnosticSink` |
| `PluginExtension` host | `PluginExtensionHost`, `PluginExtensionRegistry`, `PluginExtensionLoader`, `PluginExtensionOrderResolver` (all internal) |

Every collaborator is constructor-injected, so any layer can be replaced in a test or a specialized build.

## Current limits

- Extensions need an unnamed constructor callable with no arguments.
- Early extensions run before reachability, so `readReachability()` is `null` there; late extensions see it.
- Extensions are discovered in the root package and in dependencies and dev dependencies; `jetleaf_tools`' own built-ins and `test/` sources are excluded.
- Dependency-provided extensions run automatically. An explicit allowlist (`--allow-build-extensions`) is a planned follow-up.
- Running a project extension re-runs discovery and analysis once in the entrypoint process.
- Running project code at build time is trusted execution, like a dev dependency. Review extension packages as you would build scripts.
- Configuration currently comes from the command line (`--extension=<id>`) for built-ins; a project configuration file is a planned follow-up.

See the [extension roadmap](https://github.com/jetleaf/jetleaf/blob/main/roadmap/jetleaf_tools_extensions.md) for the design behind these rules.
