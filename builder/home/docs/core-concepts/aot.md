---
title: AOT compilation
description: How Jetleaf compiles dependency injection, routing, and metadata without dart:mirrors, and how to build native executables.
---

# Ahead-of-Time (AOT) compilation

Dart native executables (`dart compile exe`) do not support `dart:mirrors`. Tree-shaking removes code that is not statically referenced, including constructors and methods that a reflection-based container would look up by name.

Jetleaf treats this as a design constraint rather than a limitation. Instead of resolving types at runtime, Jetleaf tooling inspects your source with the Dart analyzer at build time and generates ordinary Dart code containing direct constructor calls, property setters, method invokers, and route metadata. Your application imports that generated code, so every reachable constructor and method is referenced statically.

## The build pipeline

`jl build` runs these steps in order:

1. **Parse.** Read `pubspec.yaml` for the package name.
2. **Discover.** `FileDiscovery` scans the project and its dependencies for Dart sources.
3. **Analyze.** The Dart analyzer resolves declarations.
4. **Proxy.** Interception proxies are written to `lib/_jetleaf/proxies/` (the directory is purged first), then discovery and analysis run again so the proxies are included.
5. **Tree-shake.** Unless `--skip-tree-shaking`, a reachability pass walks the import graph and writes `.jetleaf/build/reachability_report.json`.
6. **Filter.** Test sources are excluded unless `--test`; unreachable files are removed when the import graph resolved cleanly.
7. **Cache.** The scan cache and indexes are written to `.jetleaf/cache/main/` (or `test/`).
8. **Manifest.** The runtime manifest goes to `.jetleaf/project/runtime.json`, plus the sidecar `.jetleaf/main/registry.dart`.
9. **Generate.** `lib/_jetleaf/main/` (or `test/`) is deleted and regenerated: the master registry, its parts, the facade, and `.jetleaf/generated/jetleaf_aot.g.dart`.

`dart compile exe` then compiles the entry point that imports the facade.

## What the tooling generates

```text
.jetleaf/
├── project/runtime.json           # runtime manifest (also overwritten by --test)
├── main/registry.dart             # generated manifest sidecar
├── cache/
│   ├── main/                      # binary scan cache and index JSON
│   └── test/                      # written by --test, jl dev and jl test
├── generated/jetleaf_aot.g.dart    # re-export of the master registry
├── build/reachability_report.json # only when tree-shaking runs
└── vm/                            # state.json and manager.json (jl dev)

lib/_jetleaf/
├── main.dart                      # export-only facade
├── main/
│   ├── registry.g.dart
│   ├── registry_annotations.g.dart
│   ├── registry_sdk_types.g.dart   # when SDK throwables are used
│   └── <package>/                 # your package and every scanned dependency
│       ├── registry_pods.g.dart
│       ├── registry_types.g.dart
│       ├── registry_constructors.g.dart
│       ├── registry_fields.g.dart
│       └── registry_methods.g.dart
├── test.dart                      # test facade (--test)
├── test/                          # same shape for test registries
└── proxies/                       # $$JLInterfaced$$ proxies
```

What each part contains:

- **Constructors** - factory functions for every public pod class, registered under both a simple and a qualified name, including named constructors and argument wiring.
- **Fields** - getters and setters for every public field of public scanned classes (static fields included).
- **Methods** - invokers for every public instance method (getters, setters and operators included), with arbitrary parameter lists dispatched through `Function.apply`. Lifecycle method invokers are also written directly into pod definitions.
- **Pods** - definitions with type, instance supplier, init/destroy invokers, name, scope, primary and lazy flags. Qualifiers are used while wiring constructor arguments rather than stored as metadata.
- **Types** - `registerType(name, Type, qualifiedName)` for each public scanned class. Superclass and interface hierarchy is registered only for SDK throwables, in the SDK types part.
- **Annotations** - metadata records for annotations found on scanned declarations.
- **Proxies** - interception proxies, described below.

Only public declarations are registered; private declarations, `dart:` libraries, synthetic libraries and `.g.dart` files are skipped.

## MaterializedLibrary: the runtime registry

Type, constructor, field, method, annotation and SDK registries call into `MaterializedLibrary`, the AOT runtime table set. The pod registry instead registers into `DefaultListablePodFactory`; the master registrar initializes the runtime and then awaits the pod registration functions.

At a high level:

```dart
MaterializedLibrary.registerNamedConstructor('GreeterService', ([args]) {
  return GreeterService();
});

MaterializedLibrary.registerMethod('GreeterService.greet', (instance, args) {
  final greeter = instance as GreeterService;
  return greeter.greet(args.getPositionalArguments()[0] as String);
});
```

Framework consumers rarely call `MaterializedLibrary` directly, but the API is public and documented for advanced code generation. It covers type registration and hierarchy lookup (`registerType`, `registerTypeHierarchy`, `superClassOfType`, `interfacesOfType`, `qualifiedNameOfType`), constructors (`registerNamedConstructor`, `lookupNamedConstructor`), methods and fields (invokers, getters and setters), enum value resolution and annotation registration.

Type hierarchy metadata powers `Class<T>` and type matching:

```dart
final clazz = Class<HttpException>();
print(clazz.getName());                       // HttpException
print(MaterializedLibrary.qualifiedNameOfType(HttpException));
print(MaterializedLibrary.superClassOfType(HttpException));
```

`superClassOfType` returns the direct registered superclass only, and only for types registered with a hierarchy - in practice SDK throwables.

## Using the generated registrar

Development runs wire the generated metadata automatically. For production, import `package:my_app/_jetleaf/main.dart` and pass `registerGeneratedArtifacts` to `JetleafApplication.run`:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/_jetleaf/main.dart';
import 'package:my_app/my_app.dart';

Future<void> main(List<String> args) async {
  await JetleafApplication.run(
    MyApplication(),
    args,
    aotRegistrar: registerGeneratedArtifacts,
  );
}
```

The registrar is a plain Dart function table; nothing is loaded dynamically from disk at runtime. Its signature is `Future<void> registerGeneratedArtifacts([DefaultListablePodFactory? factory, bool force = false])`. The same registry also defines `reloadGeneratedArtifacts`, and the test facade defines `registerTestGeneratedArtifacts` and `reloadTestGeneratedArtifacts`, plus a generated `GeneratedAotApplicationModule` that calls the registrar with the context's pod factory.

:::caution
Importing `_jetleaf/main.dart` is what keeps generated constructors and methods reachable through tree-shaking. Do not remove the import from a production entry point. A production binary without a registrar throws `MissingAotRegistrarException` at startup.
:::

## What depends on generated code

| Feature | Generated artifact |
| --- | --- |
| Constructor and field injection | Constructors, fields |
| `@Value` and configuration binding | Fields, annotations |
| Routes and controller handlers | Methods, annotations |
| `@Transactional`, caching, retry, method security, `@Scheduled` | Proxies |
| `@EventListener` methods | Methods |
| `Class<T>` checks and exception matching | Types, SDK types |
| Pod definitions and scopes | Pods |

If a feature works in one build and not another, this table is the first place to look.

## Proxy generation

Proxies are written for root-package classes under `lib/` that carry a class-level stereotype whose simple name is one of `Service`, `Repository`, `Component`, `Configuration`, `AutoConfiguration`, `Controller`, `RestController`, `Pod`, `Workflow`, `Middleware` or `CommunityModerator`. Meta-annotated custom stereotypes are not matched.

A class is skipped when it is private, `final`, `sealed`, a `mixin class`, already `Interceptable`, has no instance members, inherits a public instance member it does not redeclare, or has an unresolvable supertype.

The proxy is a `final class $$JLInterfaced$$<Name> with Interceptable implements <Name>, ClassGettable<Name>`, written to `lib/_jetleaf/proxies/<origin>_<class_snake>.proxy.dart`. Crucially, only methods returning `void`, `Future`, `Future<T>`, `FutureOr` or `FutureOr<T>` are routed through interception; every other method is forwarded directly to the real object. An annotation on a synchronous value-returning method is therefore silently unguarded. A class annotated only `@Transactional` (with no stereotype) gets no proxy at all.

## Development versus production

There are three modes:

- **JIT development** (`dart run`): `JetleafApplication.create` calls `ensureDevelopmentRuntime` when the process is not AOT. It rebuilds the registry when the fingerprint, registry file or source mtimes are stale, and binds the registrar through the VM Service. This happens for any VM run, not only `jl dev`.
- **Warm VM** (`jl dev`): the manager keeps a warm VM per entry and regenerates both the main and test registries on every warm.
- **AOT production** (`dart compile exe`): the entry point must import the facade and pass the registrar; nothing is generated at runtime.

Tests are a fourth case. `jl test` runs `jl build --test` automatically, and `jl dev` writes both registries. For plain `dart test`, a test file must import `_jetleaf/test.dart` and call `registerTestGeneratedArtifacts` to be included; the generator skips test files that do not.

## Compiling

```bash
jl build
dart compile exe bin/main.dart -o build/server
./build/server
```

Expected characteristics:

- Startup is deterministic: no runtime reflection or classpath scanning of bytecode in a compiled build.
- The binary is self-contained with respect to the Dart SDK; the target machine does not need Dart installed. Configuration and resources are still read from disk at runtime.
- Generated registries are ordinary code and can be reviewed or diffed.
- `--test` on `jl build` includes test components, and it overwrites the same `.jetleaf/project/runtime.json` used by production.

## Tree-shaking semantics

Reachability is a file-level import-graph walk, not a per-metadata analysis:

- Roots are every file under `lib/` and `bin/` (and `test/` with `--test`), plus all sources of Jetleaf packages. User code is therefore rarely pruned.
- Components whose source file is unreachable are pruned. Individual metadata records are not.
- Nothing is pruned when there are no roots or when imports are unresolved.
- The manifest records `prunedPaths`, `unresolvedImports` and `treeShakingApplied`; `--skip-tree-shaking` disables both pruning and the report.

If a component is missing at runtime:

1. Ensure it is reachable from your entry point and scanned by the application.
2. Rerun `jl build` after refactors.
3. Inspect `.jetleaf/build/reachability_report.json` and `runtime.json`.
4. As a diagnostic, try `jl build --skip-tree-shaking` to see whether pruning excluded it.

## Scope of "reflection-free"

Jetleaf's runtime does not use `dart:mirrors`. That statement is about the framework's runtime and the metadata it generates. It says nothing about every dependency you add: a package that uses mirrors works on the VM and fails in an AOT build. Check a dependency before assuming it compiles.

## Why not `dart:mirrors`?

- `dart:mirrors` is unavailable in AOT executables.
- Reflection defeats tree-shaking, inflating binary size and startup time.
- Runtime name lookups move wiring errors from build time to request time.

## Troubleshooting generation

| Symptom | Cause | Fix |
| --- | --- | --- |
| A pod is missing | Not reachable or not scanned | Check the roots and rebuild |
| A route is missing | Stale registry | Run `jl build` |
| An annotation is ignored | No proxy, a non-proxyable class, or a synchronous non-void return type | Check the class and rebuild |
| The build fails in the analyzer | The source does not compile | Fix the source first |
| It works on the VM and fails in AOT | A dependency uses mirrors or unsupported code | Check the dependency |
| A test cannot find metadata | No test build, or the test does not import `_jetleaf/test.dart` | Run `jl build --test` and import the test facade |
| The binary is smaller but broken | Tree-shaking pruned a needed component | Read `reachability_report.json`, then try `--skip-tree-shaking` |
