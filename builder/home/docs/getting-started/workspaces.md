---
title: Workspaces
description: "Structure a multi-package Jetleaf project with a Dart pub workspace: members, shared resolution, per-member generated output and workspace-aware jl commands."
---

# Workspaces

A Dart pub workspace is one root package that resolves several member packages together. It has a single lockfile and a single dependency resolution, so every member agrees on `jetleaf_core`, `jetson` and the rest.

Jetleaf uses workspaces for anything with more than one package: a server plus a shared model package, a server plus a Flutter app, several services in one repository, or an application split into libraries.

## When to use one

- A server and a client that share a package.
- Several services that must use the same Jetleaf version.
- An application split into domain, data and web packages.
- A repository with examples and integration tests.

A single application package does not need a workspace. Start one when you have two things that must resolve together.

## The layout

```text title="workspace layout"
storefront/
├── pubspec.yaml              # declares the workspace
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

Each member opts in:

```yaml title="apps/api/pubspec.yaml"
name: storefront_api

environment:
  sdk: ^3.13.0

resolution: workspace

dependencies:
  jetleaf: ^2.1.2
  jetleaf_web: ^2.1.2
  shared: ^0.1.0
```

`resolution: workspace` is what makes the member part of the shared resolution; pub rejects a listed member without it. The `jl` tooling only reads the `workspace:` list, so it will still build a member that pub would reject.

Resolve once, from the root:

```bash title="terminal"
dart pub get
```

## How jl behaves in a workspace

When the current directory or `--root` contains a `pubspec.yaml` with a `workspace:` section, the commands fan out:

| Command | Behavior |
| --- | --- |
| `jl build` | Builds every member sequentially and returns `1` if any fails. |
| `jl proxy` | Emits proxies for every member. |
| `jl dev` | Boots one manager per member, sequentially, waiting for each to be ready. |
| `jl status` | Prints a heading and status for every member. |
| `jl stop` | Stops every member when no file is given. |
| `jl run <file>` | Resolves the member that owns the entry file and runs there. |
| `jl test --all` | Runs every member's tests in sequence. |
| `jl test <file>` | Routes the file to its owning member. |

Two caveats:

- `jl build` at the root does not build the root package itself, only the members listed under `workspace:`.
- `jl daemon` is not workspace-aware, and bare `jl test` (without `--all` or a file) does not fan out.

Each member keeps its own `.jetleaf/` and `lib/_jetleaf/`. Generated output is never shared across members, because each has its own source tree.

## How members are detected

The root is any `pubspec.yaml` with a `workspace:` section. The tooling reads that list with a simple line parser: an indented `- entry` block list, or an inline `[a, b]` list, with comments and quotes accepted. Glob patterns are not expanded, and an entry that does not exist on disk or has no `pubspec.yaml` is silently skipped. Running inside a member is treated as a single-project run.

## Dependency direction

Keep the graph acyclic and shallow:

- `shared` depends on neither the server nor the client.
- `catalog` and `orders` may depend on `shared`.
- `api` and `worker` depend on the domain packages.
- Nothing depends on an application package.

A cycle means two packages should be one, or a piece belongs in `shared`.

## CI

Resolve and build from the root so one command covers the workspace:

```bash title="terminal"
dart pub get
jl build --test
# dart test only covers the package in the current directory:
for member in packages/* apps/*; do (cd "$member" && dart test); done
jl build
```

Then compile each deployable entry separately. A workspace has one resolution but several binaries.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| A member resolves an old package | It lacks `resolution: workspace` | Add it |
| Two lockfiles disagree | A member lacks `resolution: workspace`, or a pre-workspace lockfile remains | Add `resolution: workspace` and resolve once at the root |
| `jl build` builds only one app | It was run inside a member | Run it at the workspace root |
| A shared package imports Jetleaf | The dependency direction is inverted | Move the code to the server |
| Generated code collides | Members share a directory | Give each member its own `lib/_jetleaf/` |
| Tests pass in one member only | The root resolution was not used | Resolve from the root |

For the per-application layout see [Project structure](./project-structure.md), and for workspace-aware build commands see the [jl CLI](./cli.md).
