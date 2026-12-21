---
title: Context and services
description: "Every member of PluginContext, the data views, the analyzer and package graph services, and the artifact and diagnostic sinks."
---

# Context and services

`PluginContext` is the only thing an extension receives besides its own constructor dependencies. It is deliberately narrow: no application object, no pod factory, no mutable global state. Everything is a method call with a naming convention:

- `read…` inspects data or a service.
- `resolve…` derives a value.
- `obtain…` acquires something owned by the run.
- `is…` answers a predicate.

## The members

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

| Member | Returns | Notes |
| --- | --- | --- |
| `readApiVersion` | `int` | The host SPI version, currently `PluginApiVersion.CURRENT`. |
| `resolveProjectRoot` | `Directory` | The package being built. Artifact paths are relative to it. |
| `resolvePackageName` | `String` | The root package name. |
| `resolveMode` | `PluginMode` | `build`, `test`, `proxy` or `dev`. |
| `isForTests` | `bool` | Shorthand for `resolveMode() == PluginMode.test`. |
| `readArguments` | `List<String>` | Raw command-line arguments. |
| `readLogger` | `Log` | The build logger. |
| `readFiles` | `PluginFileSet` | Sources and package metadata. |
| `readComponents` | `List<ClassDeclaration>` | The declaration model the registrar consumes. |
| `readAnalyzer` | `AnalyzerService` | Resolved-unit access. |
| `readPackages` | `PackageGraphService` | Package roots and ownership. |
| `obtainArtifacts` | `ArtifactSink` | Owner-scoped output. |
| `obtainDiagnostics` | `DiagnosticSink` | Warnings and errors. |
| `readReachability` | `PluginReachability?` | The import-graph result, or `null` before it runs. |

## The file set

`PluginFileSet` is implemented by the host's discovered files, so the SPI does not depend on the tool package.

```dart
abstract interface class PluginFileSet {
  Map<String, Uri> get packageUris;   // package name -> root URI
  Map<String, String> get packageNames; // file path -> owning package
  Set<File> getAnalyzableDartFiles();
  Set<File> getGeneratedDataProxyFiles();
}
```

- `packageUris` resolves `package:` imports.
- `packageNames` answers "which package owns this file?".
- `getAnalyzableDartFiles()` excludes `.dart_tool`, `build`, `_jetleaf` output and `.g.dart` files.
- `getGeneratedDataProxyFiles()` is the targeted exception for generated repository proxies, which must be visible to registration.

## Reachability

`PluginReachability` is the read-only view of the import-graph walk:

```dart
Set<String> get reachablePaths;  // normalized absolute paths
List<String> get roots;
List<String> get unresolvedImports;
List<String> get prunedPaths;
```

It is available from `PluginPhase.pruning` onward. Before that, `readReachability()` returns `null` - that is the signal that an extension is running in an early phase.

## Analyzer access

```dart
typedef Resolvable<R> = Future<R> Function(ResolvedUnitResult unit);

abstract interface class AnalyzerService {
  Future<R> withResolvedUnit<R>(String path, Resolvable<R> action);
  int readContextCount();
  Future<void> dispose();
}
```

The host shares one analysis context across extensions: an extension that never analyzes costs nothing, and adding a second analyzing extension does not create a second context.

```dart
final classes = await context.readAnalyzer().withResolvedUnit(
  path,
  (unit) => unit.unit.declarations.whereType<ClassDeclaration>().length,
);
```

## Package graph

```dart
abstract interface class PackageGraphService {
  Uri? resolvePackageRoot(String packageName);
  String? resolvePackageName(String path);
  List<String> readPackageNames();
}
```

Package ownership uses the longest matching root, so nested packages resolve correctly.

## Artifacts

```dart
abstract interface class ArtifactSink {
  Future<void> write({required String relativePath, required String content, required String owner});
  Future<bool> delete({required String relativePath, required String owner});
  Set<String> listOwned(String owner);
}
```

Paths are relative to the project root. An extension can only delete what it owns, which makes cleanup safe: the host can remove exactly one extension's output without touching another's.

The host ships an in-memory sink for tests and a file sink for real builds.

## Diagnostics

```dart
enum BuildDiagnosticSeverity { info, warning, error }

final class BuildSourceLocation { final String uri; final int offset; final int length; final int line; final int column; }
final class BuildDiagnostic { final String code; final BuildDiagnosticSeverity severity; final String message; final BuildSourceLocation? location; }

abstract interface class DiagnosticSink {
  void reportError(String code, String message, {PluginSourceLocation? location});
  void reportWarning(String code, String message, {PluginSourceLocation? location});
  void reportInfo(String code, String message, {PluginSourceLocation? location});
  List<PluginDiagnostic> readDiagnostics();
  bool hasErrors();
}
```

An `error` stops the build for a non-best-effort extension. `warning` and `info` never do. Codes are stable identifiers (`JDR101`, `GEN001`); do not encode them in prose that users must parse.

## Modes

`PluginMode` describes the intent of the run: a normal application build, a test-registry build, proxy-only generation, or development/hot reload. `--test` switches to `test` and makes `isForTests()` true. Extensions that write artifacts must respect the mode and let the sink resolve the roots rather than hardcoding production paths.
