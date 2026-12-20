---
title: Build extensions
description: Extend the Jetleaf build with built-in or project-defined extensions, using the build context, artifact sinks, phases and deterministic ordering.
---

# Build extensions

A **build extension** is a unit of work that joins the Jetleaf build pipeline
without the pipeline knowing it by name. Extensions run during `jl build`,
after discovery and analysis, and can generate files, inspect declarations or
report diagnostics.

There are two kinds:

1. **Built-in extensions** shipped with `jetleaf_tools`, selected from the
   command line.
2. **Project-defined extensions** written inside your own app. `jl build`
   discovers them, compiles them into a generated entrypoint and runs them in
   your project's package context.

## Running a built-in extension

```bash
dart run jetleaf_tools:jl build --extension=build-summary
```

`build-summary` writes `.jetleaf/build/build_summary.txt` with the package,
mode, test flag and component/package counts. An unknown id fails the build and
lists the available ids.

## Writing your own extension

Create a class in your app that extends `AbstractBuildExtension` (or implements
`BuildExtension`), give it a no-arg constructor, and leave it in `lib/`:

```dart title="lib/extensions/app_build_extension.dart"
import 'package:jetleaf_tools/jetleaf_tools.dart';

final class AppBuildExtension extends AbstractBuildExtension {
  const AppBuildExtension();

  @override
  String obtainId() => 'app-build';

  @override
  Future<void> run(BuildContext context) async {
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

1. finds concrete `BuildExtension` implementations in `package:<your_app>/`;
2. writes `.jetleaf/build/extension_entrypoint.dart`;
3. runs that entrypoint with `dart run` in your project;
4. the entrypoint calls `runProjectExtensions`, which rebuilds the declaration
   model, creates a `BuildContext` and runs the extension host.

The artifact appears at `.jetleaf/build/app_extension.txt`.

:::warning
Put extensions under `lib/` but **not** under `lib/build/`. Discovery excludes
build output directories.
:::

## The extension contract

```dart
abstract interface class BuildExtension {
  String obtainId();
  String readVersion();
  BuildApiVersionRange readSupportedApiVersions();
  Set<BuildPhase> resolvePhases();
  List<String> resolveRunsAfter();
  int resolvePriority();
  bool isBestEffort();
  Future<void> run(BuildContext context);
}
```

`AbstractBuildExtension` supplies defaults:

| Member | Default |
| --- | --- |
| `readVersion` | `1.0.0` |
| `readSupportedApiVersions` | The host's current range |
| `resolvePhases` | `{BuildPhase.generation}` |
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

Phases run in declaration order. Within a phase, extensions are ordered by
`runsAfter`, then higher `resolvePriority()`, then ascending id.

## The build context

`BuildContext` is capability-scoped: it exposes services and data, never the
whole application object.

```dart
abstract interface class BuildContext {
  int readApiVersion();
  Directory resolveProjectRoot();
  String resolvePackageName();
  BuildMode resolveMode();
  bool isForTests();
  List<String> readArguments();
  Log readLogger();

  DiscoveredFiles readFiles();
  List<ClassDeclaration> readComponents();

  AnalyzerService readAnalyzer();
  PackageGraphService readPackages();

  ArtifactSink obtainArtifacts();
  DiagnosticSink obtainDiagnostics();

  ReachabilityResult? readReachability();
}
```

Accessors are methods, not getters: `obtain…` acquires a dependency, `read…`
inspects data or a service, `resolve…` derives a value, `is…` is a predicate.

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

Paths are relative to the project root. An extension can delete only what it
owns. `FileArtifactSink` writes real files; `InMemoryArtifactSink` is for tests.

```dart
abstract interface class DiagnosticSink {
  void reportError(String code, String message, {BuildSourceLocation? location});
  void reportWarning(String code, String message, {BuildSourceLocation? location});
  void reportInfo(String code, String message, {BuildSourceLocation? location});
  List<BuildDiagnostic> readDiagnostics();
  bool hasErrors();
}
```

A non-best-effort extension that throws stops the build. A best-effort one is
reported and the build continues.

## Shared analysis

`AnalyzerService` is created once per build and shared by every extension:

```dart
final unit = await context.readAnalyzer().withResolvedUnit(
  path,
  (resolved) async => resolved.unit.declarations.length,
);
```

The service is lazy: an extension that never analyzes does not start an
analysis context. Once needed, exactly one context serves all extensions, so
adding an extension does not add an analyzer pass.

## Version compatibility

`BuildContext.readApiVersion()` reports the SPI version. An extension declares
the range it supports; a mismatch fails the build with both versions and the
extension id. The SPI is additive within a major version.

## Test mode

`--test` sets `BuildContext.resolveMode()` to `BuildMode.test` and
`isForTests()` to `true`. Test artifacts belong under `.jetleaf/test` and
`lib/_jetleaf/test`; an extension must not hardcode production paths. The
artifact sink resolves the roots for you.

## Testing an extension

Use the in-memory sinks and a context builder:

```dart
final artifacts = InMemoryArtifactSink();
final diagnostics = CollectingDiagnosticSink();

final context = BuildContextBuilder()
    .setProjectRoot(Directory.current)
    .setPackageName('test_app')
    .setMode(BuildMode.test)
    .setArguments(const [])
    .setLogger(LogFactory.getLog('test'))
    .setFiles(DiscoveredFiles())
    .setComponents(const [])
    .setAnalyzer(analyzer)
    .setPackages(DefaultPackageGraphService(packageRoots: const {}))
    .setArtifacts(artifacts)
    .setDiagnostics(diagnostics)
    .build();

await const AppBuildExtension().run(context);
expect(artifacts.readAll(), isNotEmpty);
```

## Architecture for contributors

The extension system is layered like the rest of Jetleaf:

| Contract | Default |
| --- | --- |
| `BuildExtension` | `AbstractBuildExtension` (reusable base) |
| `BuildExtensionHost` | `DefaultBuildExtensionHost` |
| `BuildExtensionOrderResolver` | `DefaultBuildExtensionOrderResolver` |
| `BuildExtensionRegistry` | `DefaultBuildExtensionRegistry` |
| `BuildExtensionLoader` | `BuiltInExtensionLoader` |
| `AnalyzerService` | `SharedAnalyzerService` |
| `PackageGraphService` | `DefaultPackageGraphService` |
| `ArtifactSink` | `InMemoryArtifactSink`, `FileArtifactSink` |
| `DiagnosticSink` | `CollectingDiagnosticSink` |
| `BuildContext` | `DefaultBuildContext` |

Every collaborator is constructor-injected, so any layer can be replaced in a
test or a specialized build.

## Current limits

- Extensions need an unnamed constructor callable with no arguments.
- Project-defined extensions run after the normal build finishes; they cannot
  change the cache or the AOT registrar that was already written.
- Only the root package's extensions are auto-run; dependency extensions are
  not re-executed.
- Running a project extension re-runs discovery and analysis once in the
  entrypoint process.
- Running project code at build time is trusted execution, like a dev
  dependency. Review extension packages as you would build scripts.
- Configuration currently comes from the command line (`--extension=<id>`) for
  built-ins; a project configuration file is a planned follow-up.

See the [extension roadmap](https://github.com/jetleaf/jetleaf/blob/main/roadmap/jetleaf_tools_extensions.md)
for the design behind these rules.
