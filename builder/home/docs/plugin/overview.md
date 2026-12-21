---
title: Plugin overview
description: "What jetleaf_plugin is, why the build is an ordered set of plugin extensions, and how the pieces fit together."
---

# Plugin overview

`jetleaf_plugin` is the small SPI that the Jetleaf build tool and Jetleaf packages share. It answers one question: *what does a unit of build-time work look like, and what can it see while it runs?*

The build is not one program. It is an ordered composition of **plugin extensions**. Each extension contributes one concern - discovering sources, analyzing declarations, generating code, pruning unreachable output, persisting caches, registering AOT entries - and the host runs them deterministically.

## Why an SPI package exists

Three parties need the same vocabulary:

| Party | Needs |
| --- | --- |
| `jetleaf_tools` | To load, order, validate and run extensions |
| `jetleaf_data` | To ship build behavior (repository generation) as an extension |
| Your application | To write its own extension in `lib/` and have `jl build` run it |

If the contract lived in `jetleaf_tools`, `jetleaf_data` would have to depend on the toolchain, and the toolchain already depends on data for its declaration model. `jetleaf_plugin` breaks that knot: both sides depend on a neutral contract, and the toolchain keeps only the host.

```
jetleaf_core
   ├── jetleaf_plugin   (SPI: contracts + context + AOT helpers)
   ├── jetleaf_tools    (host: discovery, ordering, execution)
   └── jetleaf_data     (implementation: DataRepositoryExtension)
```

## The mental model

Think of an extension as a **worker with a badge and a clipboard**:

- The **badge** says who it is (`obtainId`), what version it is (`readVersion`), and which host versions it can talk to (`readSupportedApiVersions`).
- The **schedule** says when it works (`resolvePhases`), what must finish first (`resolveRunsAfter`), and how to break ties (`resolvePriority`).
- The **clipboard** is `PluginContext`: a scoped set of services it may read and outputs it may write.
- The **work** is `run(context)`.

An extension never receives the whole application object. It gets exactly the capabilities listed in the context, which keeps extensions testable and prevents accidental coupling.

## The pieces

| Contract | Purpose |
| --- | --- |
| `PluginExtension` | The unit of work |
| `AbstractPluginExtension` | Convenience base with conservative defaults |
| `PluginContext` | Services and outputs for one run |
| `PluginPhase` | Where in the pipeline the extension runs |
| `PluginMode` | Application build, test build, proxy-only, or dev |
| `PluginApiVersion` / `PluginApiVersionRange` | Host/extension compatibility |
| `AnalyzerService` | Resolved-unit access |
| `PackageGraphService` | Package roots and ownership |
| `ArtifactSink` | Owner-scoped generated output |
| `DiagnosticSink` | Warnings and errors |
| `PluginFileSet` / `PluginReachability` | Host data views |
| `PluginException` family | Failures |
| `PluginConventions` | The `lib/_plugin/` layout |
| `AotSubRegistrarWriter` / `AotProjectWriter` | Shared AOT code-generation helpers |

## A minimal extension

```dart
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

final class BuildInfoExtension extends AbstractPluginExtension {
  const BuildInfoExtension();

  @override
  String obtainId() => 'build-info';

  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.persistence};

  @override
  Future<void> run(PluginContext context) async {
    await context.obtainArtifacts().write(
      relativePath: '.jetleaf/build/build_info.txt',
      content: 'package: ${context.resolvePackageName()}\n'
          'mode: ${context.resolveMode().name}\n',
      owner: obtainId(),
    );
  }
}
```

`jl build` discovers the class in your project, compiles it into a generated entrypoint, and runs it in your package context. See [Host and pipeline](./host-pipeline.md) for the exact slots.

## Continue reading

- [Extension contract](./extension-contract.md) - the members, defaults and ordering rules.
- [Context and services](./context.md) - everything an extension can read or write.
- [Host and pipeline](./host-pipeline.md) - discovery, phases and the subprocess.
- [Conventions and errors](./conventions-and-errors.md) - `lib/_plugin/`, exception types and the AOT helpers.
