# `jetleaf_tools`: Build Extension Architecture

> **Status:** Proposed
> **Package:** `libraries/jetleaf_tools`
> **Scope:** Extensibility SPI, abstraction hierarchy and loading for the Jetleaf build pipeline
> **Explicit non-goal:** `jetleaf_data` AOT generation is **not** refactored by this plan.
> It stays exactly as implemented; it is only the motivating example of why extensions are needed.

---

## 1. Summary

`jl build` is currently a fixed sequence of steps in `build_command.dart`. Every new
build capability means editing that sequence. This plan introduces an extension SPI so a
capability can plug into named phases, receive a controlled build context, and own its
generated artifacts and diagnostics without the pipeline knowing it by name.

The design follows the Jetleaf layering conventions used across the framework:

- a pure **API layer** of interfaces and immutable value types;
- an **abstract layer** providing reusable default behavior;
- a **default implementation layer** that can be replaced through constructor injection;
- a **host** that composes the pieces and owns ordering, failure policy and the manifest.

The plan is incremental: prove the SPI with built-in extensions first, add a generated
entrypoint for arbitrary user extensions later. Data AOT is not migrated.

---

## 2. Jetleaf API conventions

Every API in this design follows these rules.

| Rule | Applied form |
| --- | --- |
| No getters in contracts | `String obtainId();`, `PackageGraphService readPackages();`, `bool isForTests();` |
| Interfaces for every collaborator | `abstract interface class` in the API layer |
| Reusable behavior in an abstract base | `abstract class AbstractBuildExtension implements BuildExtension` |
| Swappable defaults | `final class DefaultBuildExtensionHost implements BuildExtensionHost` |
| Constructor injection only | No global singletons inside services |
| One concern per file | Contracts, defaults, sinks, loaders and ordering live in separate files |
| Private implementation in parts | `part '_default_build_extension_host.dart';` where the body is not API |
| Value semantics | `with EqualsAndHashCode, ToString` for models |
| Fail-closed exceptions | A shared `BuildExtensionException` hierarchy with descriptive subtypes |
| Documented templates | `{@template ...}` / `{@macro ...}` on every public contract |
| Reflective handles | `static final Class<T> CLASS = Class<T>(...);` where runtime lookup is needed |

Naming vocabulary is chosen per method, not applied uniformly: `obtain…` acquires a
dependency, `read…` inspects data or a service, `resolve…` derives a value from
configuration or the type graph, `is…`/`has…` are predicates, `find…` is an optional
lookup, `list…` enumerates, `create…` is a factory and `write…`/`delete…` are side
effects. The verb describes the method; there is no single required prefix.

---

## 3. Current pipeline

From `lib/src/cache/indexer/build_command.dart`:

```text
discovery
  → declaration analysis
  → interceptor proxy generation
  → data repository generation
  → reachability analysis
  → cache write
  → runtime manifest
  → AOT registrar
```

Every stage is called directly: no registry, no ordering metadata, no shared service
object. Extensions attach to these phases rather than replacing the pipeline.

---

## 4. Design principles

| Principle | Meaning |
| --- | --- |
| Fail closed | An extension error stops the build unless it declared `isBestEffort()`. |
| Deterministic | Ordering, file walks and output are reproducible; no wall-clock output. |
| Ownership | Every written file belongs to exactly one extension and is recorded in the manifest. |
| Capability-scoped context | Extensions receive services, not the whole application object. |
| Shared analyzer | One resolved-unit service per build, never one analyzer context per extension. |
| Coarse phases | Extensions join phases; they do not wrap arbitrary middleware around each other. |
| Opt-in code execution | Running user code at build time requires explicit configuration and trust. |
| Swappable everything | Every collaborator has an interface and an injectable default. |

---

## 5. Core API

All declarations below live in the API layer and are pure contracts.

### 5.1 Phases and modes

```dart
enum BuildPhase {
  discovery,
  analysis,
  generation,
  pruning,
  persistence,
  registration,
  finalization,
}

enum BuildMode { build, test, proxy, dev }
```

### 5.2 Extension contract

```dart
abstract interface class BuildExtension {
  /// Stable identifier, unique across the build (for example `license-headers`).
  String obtainId();

  /// Extension version, recorded in the manifest for reproducibility.
  String readVersion();

  /// SPI versions this extension supports.
  VersionRange readSupportedApiVersions();

  /// Phases this extension participates in.
  Set<BuildPhase> resolvePhases();

  /// Ids that must run before this extension in the same phase.
  List<String> resolveRunsAfter();

  /// Whether a failure is reported but does not stop the build.
  bool isBestEffort();

  Future<void> run(BuildContext context);
}
```

### 5.3 Abstract extension base

Reusable defaults live in one abstract class; concrete extensions only override what they
need.

```dart
abstract class AbstractBuildExtension implements BuildExtension {
  const AbstractBuildExtension();

  @override
  String readVersion() => '1.0.0';

  @override
  VersionRange readSupportedApiVersions() => BuildApiVersion.CURRENT_RANGE;

  @override
  Set<BuildPhase> resolvePhases() => const {BuildPhase.generation};

  @override
  List<String> resolveRunsAfter() => const [];

  @override
  bool isBestEffort() => false;

  @override
  Future<void> run(BuildContext context);
}
```

### 5.4 Build context

```dart
abstract interface class BuildContext {
  /// SPI version the host implements.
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

The default context is immutable and created by a builder:

```dart
final class DefaultBuildContext implements BuildContext { ... }

final class BuildContextBuilder {
  BuildContextBuilder setProjectRoot(Directory root);
  BuildContextBuilder setPackageName(String name);
  BuildContextBuilder setMode(BuildMode mode);
  BuildContextBuilder setAnalyzer(AnalyzerService service);
  BuildContextBuilder setPackages(PackageGraphService service);
  BuildContextBuilder setArtifacts(ArtifactSink sink);
  BuildContextBuilder setDiagnostics(DiagnosticSink sink);
  BuildContext build();
}
```

### 5.5 Sinks

```dart
abstract interface class ArtifactSink {
  /// Writes a file owned by [owner]. Relative paths are under the project root.
  Future<void> write({
    required String relativePath,
    required String content,
    required String owner,
  });

  /// Deletes an artifact previously owned by [owner].
  Future<bool> delete({required String relativePath, required String owner});

  /// Paths currently owned by [owner].
  Set<String> listOwned(String owner);
}

abstract interface class DiagnosticSink {
  void reportError(String code, String message, {SourceLocation? location});
  void reportWarning(String code, String message, {SourceLocation? location});
  void reportInfo(String code, String message, {SourceLocation? location});
  List<BuildDiagnostic> readDiagnostics();
  bool hasErrors();
}
```

### 5.6 Services

```dart
abstract interface class AnalyzerService {
  /// Runs [action] with the resolved unit at [path] and releases it afterwards.
  Future<R> withResolvedUnit<R>(
    String path,
    Future<R> Function(ResolvedUnitResult unit) action,
  );

  /// Number of analysis contexts owned by the service (always one in production).
  int readContextCount();

  Future<void> dispose();
}

abstract interface class PackageGraphService {
  /// Package root URI by package name, or `null`.
  Uri? resolvePackageRoot(String packageName);

  /// Package name that owns [path], or `null`.
  String? resolvePackageName(String path);

  /// Every package in the graph, sorted by name.
  List<String> readPackageNames();
}
```

---

## 6. Abstraction and swappability

Every collaborator is an interface with a default implementation. The host receives them
through its constructor, so a project (or a test) can replace any layer.

| Contract | Default implementation | Replaced when |
| --- | --- | --- |
| `BuildExtensionHost` | `DefaultBuildExtensionHost` | Custom failure policy or reporting |
| `BuildExtensionRegistry` | `DefaultBuildExtensionRegistry` | Configuration comes from a different source |
| `BuildExtensionLoader` | `BuiltInExtensionLoader`, `GeneratedEntrypointLoader` | Discovery model changes |
| `BuildExtensionOrderResolver` | `DefaultBuildExtensionOrderResolver` | Different tie-break policy |
| `AnalyzerService` | `SharedAnalyzerService` | Tests or alternative analysis backends |
| `PackageGraphService` | `DefaultPackageGraphService` | Different package resolution |
| `ArtifactSink` | `ManifestArtifactSink`, `InMemoryArtifactSink` | Tests or alternate manifests |
| `DiagnosticSink` | `CollectingDiagnosticSink` | CI integrations |
| `BuildContext` | `DefaultBuildContext` | Specialized contexts |

### 6.1 Host contract

```dart
abstract interface class BuildExtensionHost {
  Future<BuildExtensionOutcome> run(BuildContext context);
}

final class DefaultBuildExtensionHost implements BuildExtensionHost {
  DefaultBuildExtensionHost({
    required BuildExtensionRegistry registry,
    required BuildExtensionOrderResolver orderResolver,
    required ArtifactSink artifacts,
  });

  @override
  Future<BuildExtensionOutcome> run(BuildContext context) async { ... }
}
```

### 6.2 Ordering contract

```dart
abstract interface class BuildExtensionOrderResolver {
  /// Returns extensions grouped by phase in deterministic order.
  Map<BuildPhase, List<BuildExtension>> resolve(
    List<BuildExtension> extensions,
  );
}

final class DefaultBuildExtensionOrderResolver
    implements BuildExtensionOrderResolver { ... }
```

### 6.3 Registry and loader contracts

```dart
abstract interface class BuildExtensionRegistry {
  List<BuildExtension> readExtensions();
}

abstract interface class BuildExtensionLoader {
  Future<List<BuildExtension>> load(BuildContext context);
}
```

### 6.4 Hierarchy

```text
BuildExtension                       (API)
  └─ AbstractBuildExtension          (reusable defaults)
       ├─ LicenseHeaderExtension     (concrete extension)
       └─ BuildInfoExtension         (concrete extension)

BuildExtensionHost                   (API)
  └─ DefaultBuildExtensionHost       (default)

BuildExtensionOrderResolver          (API)
  └─ DefaultBuildExtensionOrderResolver

AnalyzerService                      (API)
  └─ SharedAnalyzerService

PackageGraphService                  (API)
  └─ DefaultPackageGraphService

ArtifactSink                         (API)
  ├─ ManifestArtifactSink
  └─ InMemoryArtifactSink
```

### 6.5 File layout

```text
libraries/jetleaf_tools/lib/src/extension/
├── api/
│   ├── build_extension.dart
│   ├── build_context.dart
│   ├── build_phase.dart
│   ├── build_mode.dart
│   ├── artifact_sink.dart
│   ├── diagnostic_sink.dart
│   ├── analyzer_service.dart
│   └── package_graph_service.dart
├── base/
│   └── abstract_build_extension.dart
├── host/
│   ├── build_extension_host.dart
│   ├── default_build_extension_host.dart
│   └── _default_build_extension_host.dart
├── ordering/
│   ├── build_extension_order_resolver.dart
│   └── default_build_extension_order_resolver.dart
├── registry/
│   ├── build_extension_registry.dart
│   └── default_build_extension_registry.dart
├── loader/
│   ├── build_extension_loader.dart
│   ├── built_in_extension_loader.dart
│   └── generated_entrypoint_loader.dart
├── analyzer/
│   ├── analyzer_service.dart
│   └── shared_analyzer_service.dart
├── packages/
│   ├── package_graph_service.dart
│   └── default_package_graph_service.dart
├── sink/
│   ├── manifest_artifact_sink.dart
│   ├── in_memory_artifact_sink.dart
│   └── collecting_diagnostic_sink.dart
└── exceptions.dart
```

Interfaces and their defaults are never in the same file, mirroring
`repository/resolver/`, `repository/emitter/`, `repository/manifest/` and
`repository/scanner/` in the data generator.

---

## 7. Loading user extensions

Dart has no runtime class loading, so this is the decisive constraint.

### Model A: generated entrypoint (build_runner model)

The project declares extensions in `pubspec.yaml`:

```yaml
jetleaf_tools:
  extensions:
    - package: my_jetleaf_extension
      class: MyBuildExtension
```

`jl build` generates an entrypoint in the project and runs it in the project's package
context:

```dart
// .jetleaf/build/entrypoint.dart
import 'package:my_jetleaf_extension/my_jetleaf_extension.dart' as ext0;
import 'package:jetleaf_tools/jetleaf_tools.dart';

Future<void> main(List<String> args) => runBuildWithExtensions(args, [
  ext0.MyBuildExtension(),
]);
```

### Model B: built-in registry configured by the project

Extensions ship inside `jetleaf_tools` or packages it already depends on. The project
enables and configures them by id:

```yaml
jetleaf_tools:
  extensions:
    license-headers:
      enabled: true
    build-info:
      enabled: true
```

### Model C: process plugins

The tool spawns a user script and talks JSON over stdin/stdout. Language-agnostic and
sandboxable, but slower and unable to share the analyzed object model in memory.

### Recommendation

```text
M0–M2: Model B (built-in registry)
M3:    Model A (generated entrypoint), opt-in
M4:    Model C only if sandboxing becomes a requirement
```

---

## 8. Risk register

Each risk lists the failure, the design mitigation and the evidence that the mitigation
works. These are acceptance criteria.

### 8.1 Analyzer duplication and memory

**Failure:** every extension builds its own `AnalysisContextCollection`, so build time and
memory grow with the number of extensions.

**Mitigation:**
- `AnalyzerService` is created once by the host and exposed through
  `BuildContext.readAnalyzer()`.
- `SharedAnalyzerService` owns a single `AnalysisContextCollection` for the project.
- Resolved units are cached per path and disposed by the host.
- Extensions use `withResolvedUnit(path, action)`, so references cannot outlive the
  callback.
- `BuildContext.readComponents()` shares the declaration model; extensions must not
  re-run `DeclarationBuilder`.
- No extension may create its own analyzer context. `AnalyzerService` is the only API;
  review plus a benchmark guard the rule.

**Evidence:**
- A pipeline test with three extensions asserts `readContextCount() == 1` and one
  resolution per file.
- A benchmark records time and peak memory for 1, 3 and 5 no-op extensions.

### 8.2 Ordering ambiguity

**Failure:** two extensions write the same phase in an undefined order, or `runsAfter`
contains a cycle.

**Mitigation:**
- `DefaultBuildExtensionOrderResolver` is a pure function: topological sort, then
  priority, then id.
- Kahn's algorithm detects cycles and throws
  `BuildExtensionCycleException: a -> b -> c -> a`.
- Unknown `runsAfter` ids and duplicate ids are hard errors that list known ids.
- The resolved order is logged and persisted in the manifest.

**Evidence:**
- 3-cycle test asserts the exception message and that nothing ran.
- Diamond test asserts the same order across repeated runs.
- Unknown-dependency test asserts the error.

### 8.3 Silent extension loss

**Failure:** a configured extension is missing from the package graph and the build
silently skips it, producing stale output.

**Mitigation:**
- Model B: the registry is a closed map; an unknown id is an error.
- Model A: the generated entrypoint imports each extension directly, so a missing package
  is a compile error.
- The host compares configured ids with constructed and executed ids.
- Extension loading has no swallowing `try/catch`, unlike the current
  `ApplicationModule` discovery loop that warns and continues.
- The manifest lists the extensions that ran.

**Evidence:**
- Removed extension package fails with a message naming the package and config entry.
- Misspelled class name fails with the same detail.

### 8.4 Version skew

**Failure:** an extension compiled against another SPI version loads into the host.

**Mitigation:**
- `BuildContext.readApiVersion()` is owned by `jetleaf_tools`.
- Every extension declares `readSupportedApiVersions()`.
- The host validates before instantiation and reports both versions and the extension id.
- The SPI is additive within a major version; breaking changes bump it.
- Extension version and SPI version are recorded in the manifest.

**Evidence:**
- Unsupported range is rejected with a precise message.
- Supported range runs and records both versions.

### 8.5 Test mode

**Failure:** an extension works for production but writes to `main` paths or ignores
`isForTests()`, breaking the test registry.

**Mitigation:**
- `BuildContext.isForTests()` and `resolveMode()` are first-class.
- The host creates test-specific roots (`.jetleaf/test`, `lib/_jetleaf/test`) and passes
  them through the artifact sink.
- Extensions must not hardcode `main`.
- The contract harness runs every extension in both modes.
- Extensions may declare `Set<BuildPhase> resolveTestPhases()` to opt out where a phase is
  meaningless, but cannot ignore the mode silently.

**Evidence:**
- Harness asserts written paths in both modes.
- A deliberately main-only extension fails the harness.

### 8.6 Security

**Failure:** Model A executes arbitrary project code with full process permissions.

**Mitigation:**
- Opt-in only: explicitly listed packages run; no transitive auto-discovery.
- `--allow-build-extensions` or a checked-in lockfile is required in CI.
- The host logs every extension id, package and version before running it.
- The context exposes no secrets; environment access is explicit.
- In-process sandboxing is impossible and is documented: extensions are trusted like dev
  dependencies.
- Model C is the path if OS-level sandboxing is required.
- The manifest records what ran, so unexpected extensions are visible in review.

**Evidence:**
- A configured but not allowed extension is refused with a clear message.
- The manifest records id, package and version.
- The security section ships in the extension author guide.

### 8.7 Manifest growth

**Failure:** one flat manifest grows forever and cleanup deletes another extension's
files.

**Mitigation:**
- Namespaced manifest:
  ```json
  {
    "schemaVersion": 2,
    "extensions": {
      "license-headers": {
        "version": "1.0.0",
        "artifacts": ["lib/generated/license_headers.dart"]
      }
    }
  }
  ```
- `ArtifactSink` is owner-scoped: an extension can delete only paths it wrote.
- The host removes a namespace only when its extension is no longer configured, logging
  every deletion.
- Readers tolerate unknown namespaces.

**Evidence:**
- Run A and B, remove A: only A's artifacts are deleted.
- An extension attempting to delete B's path is rejected.
- Unknown namespace round-trips.

---

## 9. Extension lifecycle

```text
configure
  → validate (id, api version, dependencies, duplicates)
  → order (per phase)
  → instantiate
  → run phase by phase
      → collect diagnostics
      → record artifacts
      → record timing
  → finalize manifest
  → report
```

Per-extension logging includes id, version, phase, duration and artifact count.

---

## 10. What an extension may do

Extensions are coarse-grained participants, not middleware:

- register writers or generators for a phase;
- post-process declarations (for example add synthetic components);
- add validators or diagnostics;
- contribute manifest metadata;
- request a reachability re-run through the context, not by editing files.

Extensions cannot:

- create their own analyzer context;
- delete files they do not own;
- mutate another extension's artifacts;
- swallow another extension's errors;
- bypass the host's ordering.

---

## 11. Delivery plan

| Milestone | Work | Exit criteria |
| --- | --- | --- |
| M0 | API layer + abstract base + default host/order resolver + in-repo test extensions | Two ordered extensions run; ordering, version and manifest tests pass |
| M1 | Built-in registry (Model B) + `SharedAnalyzerService` + `DefaultPackageGraphService` | Three built-in extensions run in the real pipeline; context count is one |
| M2 | Test-mode harness + owner-scoped cleanup + author docs | Every extension runs in both modes; cleanup test passes |
| M3 | Generated entrypoint (Model A) + `--allow-build-extensions` | Project extension package runs; missing package fails loudly |
| M4 | Process transport (Model C), only if sandboxing is required | JSON protocol and isolation tests |

No milestone changes `jetleaf_data` AOT generation.

---

## 12. Test strategy

Contract tests live in `libraries/jetleaf_tools/test/extension/`:

| Test | Guards |
| --- | --- |
| `ordering_test.dart` | Determinism, diamond order, cycle message, unknown dependency |
| `version_test.dart` | API range acceptance/rejection, manifest versions |
| `analyzer_service_test.dart` | One context, one resolution per file, cache disposal |
| `artifact_ownership_test.dart` | Scoped writes/deletes, manifest namespacing |
| `missing_extension_test.dart` | Missing package/class fails loudly |
| `test_mode_test.dart` | Production vs test roots |
| `security_test.dart` | Opt-in enforcement and logging |
| `host_failure_test.dart` | Best-effort vs fail-closed aggregation |

---

## 13. Open decisions

1. Model A from day one, or Model B first? (Recommended: B first.)
2. `pubspec.yaml` or `jetleaf_tools.yaml` for configuration?
3. Reuse `repository_manifest.json` with a schema bump, or a host-owned
   `build_manifest.json`? (Recommended: host-owned, leaving the data manifest untouched.)
4. Is `isBestEffort()` acceptable for code generation, or only reports?
   (Recommended: reports only.)
5. Do extensions need direct data passing, or typed namespaced context results?
   (Recommended: no direct passing.)
