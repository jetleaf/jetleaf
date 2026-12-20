---
title: Package discovery and reachability
description: "How jl build decides which libraries enter the AOT registry, why Jetleaf packages are seeded as roots, and how a package opts out with jetleaf.discovery: on-import."
---

# Package discovery and reachability

The AOT registry only contains what the build includes. `jl build` cannot compile every library in the universe, so it walks your import graph and keeps what your application can actually reach. That works for your code. It does not work for the framework's own code, because Jetleaf chooses much of its infrastructure at runtime.

This page explains the rule, and the pubspec marker that lets a package opt out of it.

## The problem: code selected at runtime has no importer

Consider `ServerWebApplicationContext`, an auto-configuration pod, a web filter, or a dialect. Your application may never write:

```dart
import 'package:jetleaf_web/...';
```

The framework picks them from configuration, from annotations, or from what is registered in the application context. If the build pruned every Jetleaf library nobody imports, the registry would be empty of exactly the classes needed to boot.

So `jl build` treats Jetleaf-ecosystem packages specially: **they are seeded as roots whether or not anything imports them**. `ReachabilityAnalyzer.isJetleafPackage` recognizes the family:

| Package | Seeded |
| --- | --- |
| `jetleaf` | yes |
| `jetleaf_*` (for example `jetleaf_web`, `jetleaf_data`) | yes |
| `jetson` | yes |
| `jtl` | yes |
| anything else (`my_app`, `http`) | no, follows the import graph |

## How reachability is computed

`ReachabilityAnalyzer.analyze` performs a conservative walk:

1. Index every analyzable Dart file, plus generated data repository proxies.
2. Select roots: your project's `lib/` and `bin/` files, `test/` when tests are included, and every seeded Jetleaf package file.
3. Walk `import`, `export`, and `part` directives depth-first, resolving `package:` URIs through the package configuration and relative URIs against the importing file.
4. Skip `dart:` libraries: SDK sources are not project files.
5. Everything indexed but never reached is **pruned**.

A file is marked reachable *before* it is parsed, so an unreadable or unparsable source is never pruned by accident.

If there are no roots at all (a pure library package with no entrypoint), nothing is pruned and all dependencies stay intact.

The result is written to `.jetleaf/build/reachability_report.json`:

```json title=".jetleaf/build/reachability_report.json"
{
  "roots": ["lib/main.dart", "..."],
  "reachable": ["/abs/path/lib/main.dart", "..."],
  "pruned": ["/abs/path/deps/http/lib/client.dart"],
  "unresolvedImports": [],
  "conservative": true
}
```

`conservative` is always `true`: `pruned` is safe to delete, but it is not an exact dependency graph.

## Opting a package out

A Jetleaf package can say: *do not seed me; include me only when I am actually imported.* Add this to its `pubspec.yaml`:

```yaml title="pubspec.yaml"
name: jetleaf_optional_integration

jetleaf:
  discovery: on-import
```

The default is `auto`, which keeps the current behavior:

| Value | Meaning |
| --- | --- |
| `auto` (default) | Seed the package as a root, imported or not. |
| `on-import` | Seed it only when the import graph reaches it. |

Accepted spellings for `on-import` are `on-import`, `on_import`, and `import` (case-insensitive). Unknown values fall back to `auto`, so existing projects are unaffected.

The inline form works too:

```yaml
jetleaf: { discovery: on-import }
```

Only a **top-level** `jetleaf:` section is read. A dependency named `jetleaf` under `dependencies:` is not the marker.

### What "on-import" means precisely

With `on-import`, the package is treated like any other dependency: it is kept when some root reaches it through an import (directly, or transitively through another reachable library), and pruned otherwise. The application's own `lib/` and `bin/` are always roots, so the marker never prunes the project that declares it.

## When to use it

Use `on-import` for a package that:

- is a leaf integration your app imports explicitly when it wants it;
- is optional or dev/test-only;
- has no runtime-selected infrastructure that must exist without an importer.

Do **not** use it for a package that provides:

- application contexts or bootstrap code;
- auto-configuration classes;
- filters, interceptors, or listeners discovered from configuration;
- dialects or pods resolved by type from the context.

If those are pruned, the application compiles but fails to boot with missing types. When in doubt, leave the default.

## Using the policy in code

`PackageDiscovery` is the policy value, `PackageDiscoveryPolicy` reads it from a pubspec, and `ReachablePackageResolver` is the abstract policy layer extended by `ReachabilityAnalyzer`:

```dart
final policy = PackageDiscoveryPolicy.readFromPubspec(File('pubspec.yaml'));
if (policy == PackageDiscovery.onImport) {
  // only discover this package through imports
}

final analyzer = ReachabilityAnalyzer(projectRoot: root, files: discovered);
final packagePolicy = analyzer.resolve('jetleaf_web'); // reads and caches
final seeded = analyzer.shouldSeed('jetleaf_web');      // false for on-import
```

`ReachablePackageResolver` declares `projectRoot` and `packageUris`, caches one policy per package name, and exposes:

- `resolve(String packageName)` → `PackageDiscovery`
- `shouldSeed(String packageName)` → `true` unless the package is `on-import`

`ReachabilityAnalyzer` supplies `packageUris` from `DiscoveredFiles.packageUris` and adds the import walk on top.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| A class is missing from the AOT registry at runtime | Its package was pruned as unreachable | Add an import, or remove `on-import` from that package's pubspec |
| A Jetleaf integration is unexpectedly pruned | It declares `discovery: on-import` and nothing imports it | Import it, or set `discovery: auto` |
| An unrelated dependency is kept | It is reached by an import or is part of `test/` | Expected; inspect `reachability_report.json` |
| Everything is pruned | No entrypoint roots were found | Add a `lib/` or `bin/` entrypoint, or a `test/` file when testing |
| A generated repository is missing | The proxy is outside the generated data proxy directory | Check that `jl build` generated it under `_jetleaf/proxies/data/` |

## Reference

```dart
enum PackageDiscovery { auto, onImport }

abstract class ReachablePackageResolver {
  Directory get projectRoot;
  Map<String, Uri> get packageUris;

  PackageDiscovery resolve(String packageName);
  bool shouldSeed(String packageName);
}

final class ReachabilityAnalyzer extends ReachablePackageResolver {
  final DiscoveredFiles files;

  ReachabilityAnalyzer({required Directory projectRoot, required DiscoveredFiles files});

  static bool isJetleafPackage(String packageName);

  Future<ReachabilityResult> analyze({required bool includeTests});
}
```

`ReachabilityResult` exposes `reachablePaths`, `roots`, `unresolvedImports`, and `prunedPaths`, and `writeReachabilityReport` persists it.
