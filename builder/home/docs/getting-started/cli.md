---
title: jl CLI
description: "Command reference for the Jetleaf tooling CLI: build, dev, run, test, daemon, proxy, status, and stop."
---

# The `jl` CLI

`jetleaf_tools` ships the `jl` command-line interface. It scans Dart sources, builds the AOT cache, manages warm VMs for development, runs tests, and emits interceptable proxies for proxiable components.

There are three ways to invoke it:

```bash
# Global installation (recommended for daily use)
dart pub global activate jetleaf_tools
jl build

# Per-project invocation through the package executable
dart run jetleaf_tools build

# Explicit executable
dart run jetleaf_tools:jl build
```

## How the commands relate

The commands fall into three groups:

- **Build-time:** `jl build` and `jl proxy` read your sources, write generated registries and proxies, and produce the manifest used by a compiled binary. They exit when done.
- **Development runtime:** `jl dev` starts a resident manager. `jl run`, `jl test`, `jl status` and `jl stop` talk to that manager.
- **Integration:** `jl daemon` serves editors and external toolchains.

That split explains most errors. `jl test` without a running `jl dev` has no manager to talk to, while `jl build` never needs one.

## Command overview

| Command | Purpose |
| --- | --- |
| `jl build` | Build caches, indexes, generated registries, proxies, and the production runtime manifest. |
| `jl dev` | Run the resident Jetleaf VM manager: discover entries, warm caches, boot VMs, stay alive for fast reloads. |
| `jl run <file>` | Run an application entry point inside a warm VM managed by `jl dev`. |
| `jl test [file]` | Run test entries in warm VMs, or everything with `--all`. |
| `jl daemon` | Run the builder daemon for IDE integrations and external toolchains. |
| `jl proxy` | Emit `JLInterfaced` proxies for stereotype-annotated components without a full build. |
| `jl status` | Show warm VM states for the current project or workspace. |
| `jl stop [file]` | Stop one entry VM, or all VMs and the manager. |
| `jl version` | Print the installed `jetleaf_tools` version. |
| `jl help [command]` | Show overview or command help. |

## `jl build`

```text
Usage: jl build [options]

Builds declaration metadata, indexes, runtime hints, and a production
runtime manifest under .jetleaf/build/.

Options:
  --root <dir>          Project root (default: current directory). A pub
                        workspace root (pubspec.yaml declares `workspace:`)
                        builds every member in sequence.
  --test                Include test declarations in the manifest.
  --skip-tree-shaking   Generate a complete manifest without optimization.
  -h, --help            Show this help.
```

What gets produced:

- `.jetleaf/build/` — declaration metadata, indexes, runtime hints, manifest, reachability report.
- `lib/_jetleaf/main.dart` and `lib/_jetleaf/main/` — generated registrar and per-package registries for constructors, fields, methods, annotations, and types.
- `lib/_jetleaf/proxies/` — generated proxies for proxiable components when interception applies.

Use `--skip-tree-shaking` only for debugging. By default the build prunes metadata that is unreachable from your application, keeping the binary small.

## `jl dev`

```text
Usage: jl dev [options]

Description:
  Run the JetleafVM manager for this project.

  Discovers @JetleafEntry / @JetleafTest on void main(), warms the
  shared cache, boots one VM per entry and stays resident.
  Entry states are published to ./.jetleaf/vm/state.json.

Options:
  --root <dir>     Project root (default: current directory). A pub
                   workspace root (pubspec.yaml declares `workspace:`)
                   boots one manager per member instead.
  --path <file>    Scoped run: only boot this entry file (repeatable).
  --verbose        Stream in-isolate scan logs ([scan] …) to the terminal.
  --plain          Do not add timestamps and source prefixes to log lines.
  --once           Warm once and exit (no VMs, for CI).
  --lazy           Discover + warm now, boot entry VMs on first run.
  --machine        Emit JSON lines instead of human-readable output.
  -h, --help       Show this help.

Examples:
  jl dev
  jl dev --root ./my_app
  jl dev --path test/app_test.dart
  jl dev --once
```

`jl dev` is what gives you sub-second development loops. It keeps a manager process alive, watches your sources, rewrites caches, and routes reloads to the app VM while preserving process identity where supported.

## `jl run`

```text
Usage: jl run <file> [args...] [options]

Description:
  Run an app entry in its warm VM.
  Requires `jl dev` running for the project.

Options:
  --root <dir>     Project root (default: current directory).
  -h, --help       Show this help.

Examples:
  jl run lib/main.dart
  jl run lib/main.dart -- --port 8080
```

If the manager is not reachable, `jl run` falls back to a direct build followed by `dart run` of the entry file.

## `jl test`

```text
Usage: jl test [<file>|--all] [options]

Description:
  Run test entries in warm VMs.
  Requires `jl dev` running for the project.

Options:
  --root <dir>     Project root (default: current directory).
  --all            Run every discovered @JetleafTest entry.
  -h, --help       Show this help.

Examples:
  jl test test/app_test.dart
  jl test --all
```

## `jl proxy`

```text
Usage: jl proxy [options]

Discovers stereotype-annotated classes (e.g. @Service, @RestController,
@Configuration) under lib/ and writes one JLInterfaced proxy per proxiable
class into <projectRoot>/lib/_jetleaf/proxies/.

Options:
  --root <dir>     Project directory (default: current directory).
  --verbose        Stream scan and generation logs.
  -h, --help       Show this help.
```

Proxies are normally emitted on every build. `jl proxy` runs only the proxy pass, which is useful when inspecting or diffing generated proxies.

## `jl status`, `jl stop`, `jl daemon`

```bash
jl status                 # show entry VM states
jl status --root ./my_app
jl stop                   # stop all VMs and the manager
jl stop lib/main.dart     # stop one entry VM
jl daemon                 # run the builder daemon (IDE/toolchain integration)
```

## What it writes

| Path | Written by | Purpose |
| --- | --- | --- |
| `.jetleaf/build/` | `jl build` | Manifest, indexes, runtime hints, reachability report |
| `.jetleaf/vm/` | `jl dev` | Entry state and manager metadata |
| `.jetleaf/entries/` | `jl dev` | Entry stubs and snapshots |
| `lib/_jetleaf/main/` | `jl build` | Generated registries |
| `lib/_jetleaf/test/` | `jl build --test` | Test registries |
| `lib/_jetleaf/proxies/` | `jl build`, `jl proxy` | Interception proxies |

None of it is source. Add `.jetleaf/` and `lib/_jetleaf/` to `.gitignore` unless your team deliberately commits generated code.

## Typical workflows

First setup:

```bash
dart pub get
jl build
```

Daily development, in one terminal:

```bash
jl dev
```

Then in another:

```bash
jl run lib/main.dart
jl test --all
```

Continuous integration:

```bash
jl build --test
dart test
jl build
dart compile exe bin/main.dart -o build/app
```

Debugging generated code:

```bash
jl proxy --verbose
jl build --skip-tree-shaking
```

## Workspace behaviour

When the current directory (or `--root`) contains a `pubspec.yaml` with a `workspace:` section, most commands fan out across members:

- `jl build` builds every member sequentially.
- `jl dev` boots one manager per member.
- `jl status` prints status for every member.
- `jl stop` stops every member when no file is given.
- `jl run` resolves the member that owns the entry file and runs there.

## When a command misbehaves

| Symptom | Cause | Fix |
| --- | --- | --- |
| `jl: command not found` | The pub cache bin is not on `PATH` | Add it and restart the shell |
| `jl dev` cannot start | A stale manager holds the project | `jl stop`, then `jl dev` |
| `jl run` falls back to `dart run` | No manager is running | Start `jl dev` |
| `jl test` finds no metadata | No test build | `jl build --test` or use `jl dev` |
| A new route is missing | Stale generated registry | Restart `jl dev` or run `jl build` |
| The binary includes everything | The build used `--skip-tree-shaking` | Rebuild normally |
| `jl status` is empty | No manager for the project | Start `jl dev` |
