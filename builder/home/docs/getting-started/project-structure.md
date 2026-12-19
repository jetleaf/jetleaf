---
title: Project structure
description: Recommended directory layout and conventions for Jetleaf applications and workspaces.
---

# Project structure

Jetleaf does not enforce a rigid layout, but the tooling and auto-configuration assume a few conventions. This page describes the layout used by the Project Builder and by the sample applications in the repository.

## Principles

Three rules drive the layout:

- **Keep the public surface small.** The barrel exports what other packages may use. Everything else lives under `lib/src/`.
- **Separate generated from handwritten.** `lib/_jetleaf/` is build output, `.jetleaf/` is a cache. Neither is source.
- **Keep resources out of compiled source.** Files under `resources/`, `assets/`, `lib/resources/` or `lib/assets/` are read at runtime; plain `.dart` files in `lib/` are compiled into the package.

## Standard layout

```text
my_api/
├── bin/
│   └── main.dart                  # Entry point, calls JetleafApplication.run()
├── lib/
│   ├── my_api.dart                # Package exports
│   ├── _jetleaf/                  # Generated: do not edit by hand
│   │   ├── main.dart              # Facade: re-exports main/registry.g.dart
│   │   ├── test.dart              # Facade for the test registries
│   │   ├── main/
│   │   │   ├── registry.g.dart
│   │   │   ├── registry_annotations.g.dart
│   │   │   ├── registry_sdk_types.g.dart   # when SDK types are used
│   │   │   └── my_api/                     # one directory per scanned package
│   │   │       ├── registry_pods.g.dart
│   │   │       ├── registry_types.g.dart
│   │   │       ├── registry_constructors.g.dart
│   │   │       ├── registry_fields.g.dart
│   │   │       └── registry_methods.g.dart
│   │   ├── test/                  # The same shape for test registries
│   │   └── proxies/               # Generated interception proxies
│   └── src/
│       ├── config/
│       │   └── app_config.dart
│       ├── controllers/
│       │   └── task_controller.dart
│       ├── models/
│       │   └── task.dart
│       └── services/
│           ├── task_service.dart
│           └── in_memory_task_service.dart
├── resources/
│   ├── application.yaml           # Base configuration
│   ├── application-dev.yaml       # Profile-specific overrides
│   ├── application-prod.yaml
│   └── banners/
│       └── production.txt
├── test/
│   └── task_controller_test.dart
├── .jetleaf/                      # Build cache and VM state (ignored by git)
├── pubspec.yaml
└── pubspec.lock
```

## Source folder conventions

| Directory | Purpose |
| --- | --- |
| `lib/src/controllers/` | `@RestController` and `@Controller` classes. |
| `lib/src/services/` | `@Service` classes holding business logic. Interfaces are optional, but useful for testing and multiple implementations. |
| `lib/src/repositories/` | `@Repository` classes for persistence (with `jetleaf_data`). |
| `lib/src/models/` | DTOs and entities. Plain Dart classes with `toJson`/`fromJson` or Jetson annotations. |
| `lib/src/config/` | `@Configuration` classes and `@Pod` factory methods. |
| `lib/src/security/` | Security configuration and authentication providers. |

The `lib/my_api.dart` barrel file is the public surface of your package. The private `lib/src/` convention keeps internal classes out of the package's public API. A typical barrel file:

```dart title="lib/my_api.dart"
library;

export 'src/config/app_config.dart';
export 'src/controllers/task_controller.dart';
export 'src/models/task.dart';
export 'src/services/task_service.dart';
```

Entry points are discovered in `bin/`, `lib/` and `test/`. A `void main()` marked `@JetleafEntry()` or `@JetleafTest()` is an entry, and in `lib/` a file containing both `JetleafApplication.run(` and `JetleafApplicationStarter` is detected automatically. Importing the generated registrar from `package:my_api/_jetleaf/main.dart` is a convention for production entries, not a requirement.

## Where does a file go?

| File | Place |
| --- | --- |
| Entity or DTO | `lib/src/models/` |
| Controller | `lib/src/controllers/` |
| Service | `lib/src/services/` |
| Repository | `lib/src/repositories/` |
| Filter or interceptor | `lib/src/web/` |
| Exception advice | `lib/src/controllers/` or `lib/src/errors/` |
| Migration | `lib/src/migrations/` |
| Configuration class | `lib/src/config/` |
| JTL template | `resources/templates/` |
| Static asset | `resources/static/` |
| Test | `test/`, mirroring `lib/src/` |
| Tool entry point | `bin/` |

These are conventions, not restrictions. The tooling only assumes the generated directories and the resources root.

## Naming conventions

- Files and directories are `snake_case`.
- Classes are `PascalCase`.
- A pod's default name decapitalizes the class name but preserves leading acronyms: `TaskService` becomes `taskService`, and `URLService` stays `URLService`. A stereotype value (`@Service('x')`), `@Named`, or `@Pod` overrides it, with `@Named` taking precedence; duplicate names are disambiguated with a library alias.
- A generated proxy is named with the `$$JLInterfaced$$` prefix and lives under `lib/_jetleaf/proxies/`.

## Multiple entry points

A package can have more than one entry:

```text
bin/
├── main.dart      # web server
├── worker.dart    # scheduled worker
└── migrate.dart   # schema migration job
```

Each is its own `JetleafApplication`, and `ApplicationType` is detected per entry. The generated registry is per package, not per entry, so all three share `lib/_jetleaf/`.

## Configuration and resources

Jetleaf loads configuration from every resource root of the current package and its dependencies, primarily `resources/application.*`, plus profile-specific variants:

```text
resources/
├── application.yaml
├── application-dev.yaml      # or application_dev.yaml
├── application-prod.yaml
├── application.properties
└── banners/
    └── production.txt        # only used when banner.location points here
```

Supported formats are `.yaml`/`.yml`, `.json`, `.properties`, `application*.dart` and `.env` files. A file's profile is the last `-` or `_` segment of its name, so both separators work. The active profile comes from `jetleaf.profiles.active` (or `jetleaf.profiles.default`, or the environment/CLI), and `banner.location`, `banner.text` and `BannerMode` control the startup banner.

See [Configuration properties](../reference/configuration-properties.md) for the full resolution order and naming rules (that page is still a stub).

## Generated output

Two directories are written by Jetleaf tooling:

| Path | Contents | Commit? |
| --- | --- | --- |
| `.jetleaf/` | Scan cache, binary metadata, runtime manifests, VM state | No. Add to `.gitignore`. |
| `lib/_jetleaf/` | Generated Dart registry and proxy files imported by your app | Usually no. Regenerate on build or in CI before compiling. |

`jl build` writes the main registries (`main.dart` and `main/`). `jl build --test` also writes `test.dart` and `test/`. A test that imports `package:my_api/_jetleaf/main.dart` needs the main registry to exist as well.

The generated registry is ordinary Dart source and is stable for a given source tree, so teams that prefer committing generated code can do so, but the recommended workflow is to generate it during `jl build` and before `dart compile exe`. It is not byte-for-byte deterministic across years or filesystems: the header stamps the current year and library aliases follow discovery order.

```gitignore title=".gitignore"
**/.jetleaf/
**/_jetleaf/
**/build/
```

The globs matter in a workspace, where each member has its own `.jetleaf/` and `lib/_jetleaf/`.

:::tip
`jl build --root .` handles a pub workspace root and processes every member sequentially, each with its own `.jetleaf/` and `lib/_jetleaf/` output.
:::

## Larger applications and workspaces

Jetleaf supports Dart pub workspaces. A monorepo might look like this:

```text
storefront/
├── pubspec.yaml                  # declares `workspace:`
├── packages/
│   ├── catalog/
│   │   ├── pubspec.yaml
│   │   └── lib/
│   ├── orders/
│   │   ├── pubspec.yaml
│   │   └── lib/
│   └── shared/
│       ├── pubspec.yaml
│       └── lib/
└── apps/
    ├── api/
    │   ├── pubspec.yaml
    │   ├── bin/main.dart
    │   └── resources/application.yaml
    └── worker/
        ├── pubspec.yaml
        └── bin/main.dart
```

The root `pubspec.yaml`:

```yaml title="pubspec.yaml"
name: storefront_workspace
publish_to: none

environment:
  sdk: ^3.13.0

workspace:
  - packages/catalog
  - packages/orders
  - packages/shared
  - apps/api
  - apps/worker
```

Each application package remains an independent Jetleaf project with its own generated registry and resources. `@ComponentScan` in a given app scans that app's package; libraries like `catalog` contribute components when imported as dependencies and included in scan scope.

## Test layout

Tests mirror `lib/` under `test/`. Jetleaf test entries can be run through the `jl` warm VM for fast feedback:

```text
test/
├── task_controller_test.dart
└── unit/
    └── task_service_test.dart
```

Mark test entry points with `@JetleafTest()` to include them in the resident VM runner:

```dart
import 'package:jetleaf_core/lang.dart';
import 'package:test/test.dart';

@JetleafTest()
void main() {
  test('example', () {
    // ...
  });
}
```

See [Testing](/guides/guide/testing) for strategies and examples.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| A generated change disappears | `lib/_jetleaf/` was edited | Edit the source and rebuild |
| Configuration is not found at runtime | The file is outside every resource root | Move it to `resources/`, `lib/resources/`, `assets/` or `lib/assets/` |
| The public API keeps growing | Everything is exported | Export only the intended surface |
| A CLI entry starts a web server | One entry is used for both | Use separate entries |
| A test is hard to find | It does not mirror `lib/src` | Mirror the path under `test/` |
| Huge diffs in review | `.jetleaf/` is committed | Add it to `.gitignore` |
