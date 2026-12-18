---
title: Project structure
description: Recommended directory layout and conventions for Jetleaf applications and workspaces.
---

# Project structure

Jetleaf does not enforce a rigid layout, but the tooling and auto-configuration assume a few conventions. This page describes the layout used by the Project Builder and by the sample applications in the repository.

## Standard layout

```text
my_api/
├── bin/
│   └── main.dart                  # Entry point, calls JetleafApplication.run()
├── lib/
│   ├── my_api.dart                # Package exports
│   ├── _jetleaf/                  # Generated: do not edit by hand
│   │   ├── main.dart              # Generated AOT registrar
│   │   └── main/
│   │       ├── registry.g.dart
│   │       └── my_api/
│   │           ├── registry_constructors.g.dart
│   │           ├── registry_fields.g.dart
│   │           ├── registry_methods.g.dart
│   │           └── registry_types.g.dart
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

Entry points live in `bin/` and import the generated registrar from `package:my_api/_jetleaf/main.dart`.

## Configuration and resources

By default Jetleaf loads configuration from `resources/application.*` in the working directory, plus profile-specific variants:

```text
resources/
├── application.yaml
├── application-dev.yaml
├── application-prod.yaml
├── application.properties
└── banners/
    └── production.txt
```

See [Configuration properties](../reference/configuration-properties.md) for the full resolution order and naming rules.

## Generated output

Two directories are written by Jetleaf tooling:

| Path | Contents | Commit? |
| --- | --- | --- |
| `.jetleaf/` | Scan cache, binary metadata, runtime manifests, VM state | No. Add to `.gitignore`. |
| `lib/_jetleaf/` | Generated Dart registry and proxy files imported by your app | Usually no. Regenerate on build or in CI before compiling. |

The generated registry is ordinary Dart source. It is deterministic for a given source tree, so teams that prefer committing generated code can do so, but the recommended workflow is to generate it during `jl build` and before `dart compile exe`.

```gitignore title=".gitignore"
.jetleaf/
lib/_jetleaf/
build/
```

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
@JetleafTest()
void main() {
  // ...
}
```

See [Testing](../guides/testing.md) for strategies and examples.

## Next steps

- [Installation](./installation.md)
- [jl CLI](./cli.md)
- [Configuration](../core-concepts/configuration.md)
