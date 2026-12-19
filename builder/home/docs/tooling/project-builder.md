---
title: Project Builder
description: "What create.jetleaf.hapnium.com scaffolds, how it relates to the jl CLI and the package catalogue, and what to do with the project after you download it."
---

# Project Builder

The Project Builder at [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) is a browser application that scaffolds a Jetleaf project. You choose the shape and the Jetleaf packages, and it produces a downloadable project.

It is a starting point, not a runtime dependency. Once you download the project, it is an ordinary Dart package that you own and build with `jl`.

## What it produces

- A `pubspec.yaml` with the SDK constraint and the Jetleaf packages you selected.
- The standard source layout: `bin/main.dart`, `lib/` with an application class, and `resources/application.yaml`.
- A README and the usual project files.

The package selection is the part that matters most. The builder reads the published Jetleaf package catalogue, so the versions it writes are real published versions rather than hand-typed ones.

## How it relates to the other tools

| Tool | Use it when |
| --- | --- |
| Project Builder | You want a ready project with selected packages and no local setup. |
| `dart create` | You want an empty package and will add Jetleaf yourself. |
| `jl build` | You have a project and need generated metadata. |
| `jl dev` | You are developing and want a warm VM. |
| `dart compile exe` | You are shipping a binary. |

The builder does not replace the CLI. It ends where the CLI begins.

## After you download

```bash title="terminal"
unzip my_app.zip && cd my_app
dart pub get
jl build
jl dev
```

Check that `lib/_jetleaf/` appears after `jl build`. If it does not, the project has no entry point or the tooling is not installed.

Then read `resources/application.yaml`. The builder writes the profile and server settings it assumes. Adjust them for your environment before deploying.

## What it does not decide for you

- Your architecture and package boundaries.
- Your database client and dialect.
- Your security configuration.
- Your deployment target.

It gives you a working skeleton. Those decisions are yours.

## When it goes wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| `dart pub get` fails | A selected package version does not resolve with your SDK | Upgrade the SDK or change the selection |
| `jl build` writes nothing | No entry point or no Jetleaf tooling | Check `bin/main.dart` and install `jetleaf_tools` |
| A package is missing after download | It was not selected | Add it with `dart pub add` |
| The app starts on an unexpected port | The generated `application.yaml` | Change `server.port` |
| Generated files conflict | The project was copied over an existing one | Start from a clean directory |

For the CLI commands themselves see [jl CLI](../getting-started/cli.md), and for a hand-built project see [Your first application](../getting-started/first-application.md).
