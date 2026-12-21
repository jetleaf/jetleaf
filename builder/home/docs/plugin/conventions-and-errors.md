---
title: Conventions and errors
description: "Where plugin code lives, the Jetleaf coding conventions it follows, the exception types, and the shared AOT writer helpers."
---

# Conventions and errors

## Where plugin code lives

Plugin implementations belong under **`lib/_plugin/`** in the owning package:

```text
my_package/
  lib/
    _plugin/
      extension/   extension entry points
      contract/    contract resolution
      emitter/     source emission
      manifest/    artifact manifests
      scanner/     source scanning
      validator/   generated-source validation
    my_package.dart   // runtime barrel: does not export _plugin
```

The leading underscore marks the tree as internal by convention. `PluginConventions` exposes the names:

```dart
abstract final class PluginConventions {
  static const String DIRECTORY = '_plugin';
  static const String LIBRARY_PATH = 'lib/_plugin';
  static String path(String relative);
  static bool isPluginPath(String path);
}
```

Applications import the SPI from `package:jetleaf_plugin/jetleaf_plugin.dart`, never from another package's `_plugin` directory.

## Coding conventions

Jetleaf plugin code follows the same rules as the rest of the framework:

- **Hierarchy**: a contract is an `abstract interface class`; behavior lives in an `abstract class` base; the concrete `Default…` or engine implementation extends it. Do not put an algorithm in a leaf class with no abstraction above it.
- **Class handles**: every public type has `static final Class<T> CLASS = Class<T>(null, PackageNames.…);`.
- **Value semantics**: value types mix in `EqualsAndHashCode` and implement `equalizedProperties()`.
- **Accessors are methods**: `getName()`, not `name`; `read…`, `resolve…`, `obtain…` and `is…` carry meaning.
- **Exceptions**: throw Jetleaf exception classes, never Dart core errors. In this package that means the `PluginException` family; in `jetleaf_data` it means the `DataAccessException` family.
- **Documentation**: every public class gets `{@template}`/`{@endtemplate}`; reusable members use `{@macro}`.
- **Exports**: only `lib/*.dart` barrels export. A file under `lib/src/` never contains an `export` directive.

## Exceptions

| Type | When |
| --- | --- |
| `PluginException` | Base type for every plugin failure |
| `PluginCycleException` | The ordering graph has a cycle (`cycle` holds the path) |
| `PluginUnknownDependencyException` | An extension runs after an id that does not exist |
| `PluginDuplicateIdException` | Two extensions share an id |
| `PluginUnsupportedApiVersionException` | The host SPI version is outside the extension's range |
| `PluginMissingException` | A configured extension id has no registered factory |
| `PluginExecutionException` | A non-best-effort extension failed |

```dart
try {
  await host.run(context);
} on PluginDuplicateIdException catch (error) {
  // two extensions claim ${error.id}
} on PluginException catch (error) {
  // any other plugin failure, with the original error as the cause
}
```

All of them extend `RuntimeException` through `PluginException`, so the original error is preserved as the cause.

## AOT writer helpers

`AotSubRegistrarWriter` is the shared base for code that emits AOT registry files. It provides:

| Helper | Purpose |
| --- | --- |
| `writeGeneratedHeader(buffer, description, {partOf})` | Standard lint suppressions, ASCII banner, license and optional `part of` |
| `writeNestedPartHeader` / `writeRootPartHeader` | `part of` headers for package sub-registries and root registries |
| `escapeDartStringLiteral` | Escapes `\`, `'` and `$` inside single-quoted generated literals |
| `isValidDartIdentifier` | Rejects operators and symbols as dispatch targets |
| `sanitizePackageIdentifier` | Turns `jetleaf-core.v2` into a valid identifier suffix |
| `camelCase` | `UserService` → `userService` for default pod names |
| `isPrimitiveType` | Distinguishes scalars from resolvable pod types |
| `renderCollectionTypeSignature` | Renders `List<CascadeType>` only when type arguments are concrete |
| `packageNameFromUri` | `package:pkg/lib/x.dart` → `pkg` |
| `resolveComponentScanRoots` | Reads `@ComponentScan` roots from declarations |

Use these instead of re-implementing string escaping or header boilerplate; generated code that differs from the rest of the registry is a maintenance trap.

## Testing an extension

Construct a context with the builder and use the in-memory sinks:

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

await const MyExtension().run(context);
expect(artifacts.readAll(), isNotEmpty);
```

Assert on the artifact contents and on `diagnostics.readDiagnostics()` rather than on printed output.
