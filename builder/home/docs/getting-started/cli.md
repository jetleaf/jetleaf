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

- **Build-time:** `jl build` and `jl proxy` read your sources and write generated registries and proxies; only `jl build` produces the manifest used by a compiled binary. They exit when done.
- **Development runtime:** `jl dev` starts a resident manager. `jl run`, `jl test`, `jl status` and `jl stop` talk to that manager.
- **Integration:** `jl daemon` serves editors and external toolchains.

That split explains most errors. Only `jl status` and `jl stop` require a running manager. `jl run` and `jl test` use one when reachable but fall back to a direct build plus `dart run`/`dart test`, while `jl build` and `jl proxy` never need one.

## Command overview

| Command | Purpose | Needs `jl dev`? |
| --- | --- | --- |
| `jl build` | Build caches, indexes, generated registries, proxies, and the production runtime manifest. | No |
| `jl dev` | Run the resident Jetleaf VM manager: discover entries, warm caches, boot VMs, stay alive for fast reloads. | Starts it |
| `jl run <file>` | Run an application entry point inside a warm VM managed by `jl dev`. | Optional; falls back |
| `jl test [file]` | Run test entries in warm VMs, or everything with `--all`. | Optional; falls back |
| `jl daemon` | Run the builder daemon for IDE integrations and external toolchains. | No |
| `jl proxy` | Emit `JLInterfaced` proxies for stereotype-annotated components without a full build. | No |
| `jl status` | Show warm VM states for the current project or workspace. | Yes |
| `jl stop [file]` | Stop one entry VM, or all VMs and the manager. | Yes |
| `jl version` | Print the installed `jetleaf_tools` version, as `jl <version>`. | No |
| `jl help [command]` | Show overview or command help. | No |

Global behaviour: bare `jl`, `jl -h` and `jl --help` print the overview; `jl -v` and `jl --version` print the version (checked on any argument list, so `jl dev -v` prints the version). `jl help <command>` and `jl <command> --help` are equivalent. An unknown command prints an error and exits `1`; success is `0`, and build/run/test exit codes are propagated. The `--root=<dir>` form works wherever `--root <dir>` does.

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

- `.jetleaf/cache/main/` (and `.jetleaf/cache/test/` with `--test`) — declaration metadata, indexes, runtime hints, fingerprints and the package/asset maps.
- `.jetleaf/project/runtime.json` — the production runtime manifest.
- `.jetleaf/main/registry.dart` — the generated const registry read by launchers.
- `.jetleaf/build/reachability_report.json` — written only when tree shaking runs.
- `lib/_jetleaf/main.dart` and `lib/_jetleaf/main/` — generated registrar and per-package registries for constructors, fields, methods, annotations, and types.
- `lib/_jetleaf/test.dart` and `lib/_jetleaf/test/` with `--test` — the same for test entries.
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

How the manager works:

- It opens a loopback control socket on an ephemeral port and records it, with the pid and state, in `.jetleaf/vm/manager.json`. `state.json` is the human-readable entry list. Both are deleted on a clean stop.
- `jl run`, `jl test`, `jl status` and `jl stop` send one control request per connection (`runApp`, `runTest`, `boot`, `reload`, `restart`, `status`, `stop`).
- Entry states move `discovered → warming → parked → running → parked`, or to `failed`/`stopped`.
- `--once` warms the cache and exits without booting VMs or writing state, so `--path` is ignored with it.
- `--path` is repeatable and scopes a resident run to specific entry files.
- It appends `.jetleaf/` to `.gitignore` automatically; `lib/_jetleaf/` is not added.
- It requires a Jetleaf project: a `.jetleaf/` directory, a Jetleaf state file, or a `jetleaf`/`jetleaf_core`/`jetleaf_tools`/`jetleaf_build` dependency.
- There is no single-instance lock. Two `jl dev` processes overwrite each other's manager files, so stop the old one (by its pid in `manager.json`) before starting another.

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

Arguments are forwarded to the application only after `--`: `jl run lib/main.dart -- --port 8080` works, while `jl run lib/main.dart foo` drops `foo`. In a workspace, `jl run` resolves the member that owns the entry file and rewrites the path relative to it.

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

With a running manager, `--all` replays the discovered `@JetleafTest` entries. Without one, `jl test` builds the test registry and runs `dart test`, so `--all` covers every `*_test.dart` file, not only annotated entries. When no file is given and the project has both registry-based and plain tests, it runs them in two passes.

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

Proxies are emitted on every `jl build` and every `jl dev` warm. `jl proxy` runs only the proxy pass, which is useful when inspecting or diffing generated proxies. It purges the proxy directory before regenerating and requires a `pubspec.yaml` in the target directory.

## `jl status`, `jl stop`, `jl daemon`

```bash
jl status                 # show entry VM states
jl status --root ./my_app
jl stop                   # stop all VMs and the manager
jl stop lib/main.dart     # stop one entry VM
jl daemon                 # run the builder daemon (IDE/toolchain integration)
```

`jl daemon` speaks JSON lines over stdin/stdout: it announces `{"type":"ready"}`, then accepts `build`, `file_changed`, `status` and `stop` requests and answers with `build_started`, `build_progress`, `build_complete`, `build_error`, `status_response`, `stopped` or `error`. It always uses the current directory; there is no `--root`.

## What it writes

| Path | Written by | Purpose |
| --- | --- | --- |
| `.jetleaf/cache/main/` (and `test/`) | `jl build`, `jl dev` | Declarations, indexes, runtime hints, fingerprints |
| `.jetleaf/project/runtime.json` | `jl build` | Production runtime manifest |
| `.jetleaf/main/registry.dart` | `jl build` | Launcher registry |
| `.jetleaf/build/` | `jl build` | `reachability_report.json` (tree shaking only) |
| `.jetleaf/vm/` | `jl dev` | `state.json`, `manager.json`, entry snapshots (`.dill`) |
| `.jetleaf/generated/entries/` | `jl dev` | Entry stubs |
| `lib/_jetleaf/main/` | `jl build`, `jl dev` | Generated registries |
| `lib/_jetleaf/test/` | `jl build --test`, `jl dev` | Test registries |
| `lib/_jetleaf/proxies/` | `jl build`, `jl proxy`, `jl dev` | Interception proxies |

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

- `jl build` and `jl proxy` process every member sequentially and return `1` if any member fails.
- `jl dev` boots one manager per member, sequentially, waiting for each to report ready before starting the next; `--once` warms them in turn.
- `jl status` prints a heading per member, and `jl stop` stops every member when no file is given.
- `jl run` and `jl test` resolve the member that owns the entry file (longest path prefix) and rewrite the path relative to it.
- `jl test --all` runs each member's tests.

Only members that exist on disk and contain a `pubspec.yaml` are used.

## When a command misbehaves

| Symptom | Cause | Fix |
| --- | --- | --- |
| `jl: command not found` | The pub cache bin is not on `PATH` | Add it and restart the shell |
| `jl dev` cannot start | Another manager is already running (there is no lock) | Stop the process in `manager.json`, then run `jl dev` |
| `jl run` falls back to `dart run` | No manager is running | Start `jl dev` (the fallback is expected) |
| `jl test --all` runs more than expected | No manager, so it falls back to `dart test` | Start `jl dev` to replay only `@JetleafTest` entries |
| A new route is missing | Stale generated registry | Restart `jl dev` or run `jl build` |
| The binary includes everything | The build used `--skip-tree-shaking` | Rebuild normally |
| `jl status` prints "jl dev is not running" | No manager for the project | Start `jl dev` |
