---
title: AOT compilation
description: How Jetleaf compiles dependency injection, routing, and metadata without dart:mirrors, and how to build native executables.
---

# Ahead-of-Time (AOT) compilation

Dart native executables (`dart compile exe`) do not support `dart:mirrors`. Tree-shaking removes code that is not statically referenced, including constructors and methods that a reflection-based container would look up by name.

Jetleaf treats this as a design constraint rather than a limitation. Instead of resolving types at runtime, Jetleaf tooling inspects your source with the Dart analyzer at build time and generates ordinary Dart code containing direct constructor calls, property setters, method invokers, and route metadata. Your application imports that generated code, so every reachable constructor and method is referenced statically.

## The build pipeline

1. **Analyze.** The Dart analyzer parses the package and resolves types for it and its dependencies.
2. **Discover.** Components, annotations, constructors, fields, methods and supertypes are collected.
3. **Register.** A call to `MaterializedLibrary` is emitted for every scanned declaration.
4. **Generate.** The master registry and the `registerGeneratedArtifacts` entry point are written.
5. **Proxy.** Interception proxies are emitted for components that need them.
6. **Tree-shake.** Metadata unreachable from the application roots is pruned, and the manifest and reachability report are written.

`dart compile exe` then compiles the entry point that imports the registrar.

## What the tooling generates

Running `jl build` analyzes your package and writes:

```text
.jetleaf/
├── build/
│   ├── manifest.json            # build verification manifest
│   ├── reachability_report.json # what survived analysis and why
│   └── cache/                   # binary scan metadata
└── ...                          # VM state for development

lib/_jetleaf/
├── main.dart                    # registerGeneratedArtifacts()
├── main/
│   ├── registry.g.dart          # master registry exported as `jl:registry`
│   ├── registry_annotations.g.dart
│   └── [package]/
│       ├── registry_constructors.g.dart
│       ├── registry_fields.g.dart
│       ├── registry_methods.g.dart
│       ├── registry_pods.g.dart
│       ├── registry_types.g.dart
│       └── registry_sdk_types.g.dart
└── proxies/
    └── ...                      # JLInterfaced proxies for proxiable components
```

- **Constructors** — factory functions that instantiate every pod class, including named constructors and parameter wiring hints.
- **Fields** — direct setters for `@Autowired`, `@RequiredAll`, and `@Value` injection points.
- **Methods** — invokers for lifecycle hooks, `@EventListener` methods, scheduled tasks, retryable methods, and controller handlers.
- **Pods** — definitions, scopes, qualifiers, and ordering metadata for every discovered component.
- **Types and SDK types** — hierarchical metadata (superclasses, interfaces, qualified names) including standard SDK `Error` and `Exception` types, so `Class<T>` queries and exception matching work without mirrors.
- **Annotations** — metadata records for every annotation found on scanned declarations.
- **Proxies** — interception proxies for components that need method-level advice.

## MaterializedLibrary: the runtime registry

Generated files register their data into `MaterializedLibrary`, the AOT runtime table set. At a high level:

```dart
MaterializedLibrary.registerNamedConstructor('GreeterService', ([args]) {
  return GreeterService();
});

MaterializedLibrary.registerMethod('GreeterService.greet', (instance, args) {
  final greeter = instance as GreeterService;
  return greeter.greet(args.getPositionalArguments()[0] as String);
});
```

The generated registry calls APIs like these for every scanned declaration. Framework consumers rarely call `MaterializedLibrary` directly, but the API is public and documented for advanced code generation.

Type hierarchy metadata powers `Class<T>` and type matching:

```dart
final clazz = Class<HttpException>();
print(clazz.getName());                        // HttpException
print(MaterializedLibrary.getQualifiedNameOfType(HttpException));
print(MaterializedLibrary.getSuperClassOfType(HttpException));
```

## Using the generated registrar

Development mode wires the generated metadata automatically. For production, import `package:my_app/_jetleaf/main.dart` and pass `registerGeneratedArtifacts` to `JetleafApplication.run`:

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

The registrar is a plain Dart function pointer table; nothing is loaded dynamically from disk at runtime.

:::caution
Importing `_jetleaf/main.dart` is what keeps generated constructors and methods reachable through tree-shaking. Do not remove the import from a production entry point.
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

## Development versus production

On the Dart VM, `jl dev` regenerates metadata and wires the registrar automatically. A production entry point has to import it explicitly, as shown above. Tests are a third case: they need `jl build --test` so test classes are registered too.

## Compiling

```bash
jl build
dart compile exe bin/main.dart -o build/server
./build/server
```

Expected characteristics:

- Startup is deterministic: no runtime reflection or classpath scanning of bytecode.
- The binary is self-contained; the target machine does not need Dart installed.
- Generated registries are ordinary code and can be reviewed or diffed.
- `--test` on `jl build` includes test entries when generating manifest metadata.

## Tree-shaking safeguards

The generator computes reachability from your application roots (entry points, controllers, components) and prunes unused metadata. If a component is missing at runtime:

1. Ensure it is reachable from your entry point and scanned by the application.
2. Rerun `jl build` after refactors.
3. Inspect `.jetleaf/build/reachability_report.json`.
4. As a diagnostic, try `jl build --skip-tree-shaking` to see whether pruning excluded it.

## Scope of "reflection-free"

Jetleaf's runtime does not use `dart:mirrors`. That statement is about the framework's runtime and the metadata it generates. It says nothing about every dependency you add: a package that uses mirrors works on the VM and fails in an AOT build. Check a dependency before assuming it compiles.

## Why not `dart:mirrors`?

- `dart:mirrors` is unavailable in AOT executables.
- Reflection defeats tree-shaking, inflating binary size and startup time.
- Runtime name lookups move wiring errors from build time to request time. Jetleaf's generated registries make missing dependencies and duplicate routes startup errors.

## Troubleshooting generation

| Symptom | Cause | Fix |
| --- | --- | --- |
| A pod is missing | Not reachable or not scanned | Check the roots and rebuild |
| A route is missing | Stale registry | Run `jl build` |
| An annotation is ignored | No proxy, or the class is not proxyable | Check the class and rebuild |
| The build fails in the analyzer | The source does not compile | Fix the source first |
| It works on the VM and fails in AOT | A dependency uses mirrors or unsupported code | Check the dependency |
| A test cannot find metadata | No test build | `jl build --test` |
| The binary is smaller but broken | Tree-shaking pruned needed metadata | Read `reachability_report.json`, then try `--skip-tree-shaking` |
