---
title: CLI reference
description: Every jl command and flag, the arguments passed through to your app, and how jl maps to dart run, dart test and dart compile.
---

# CLI reference

`jl` is the executable shipped by `jetleaf_tools`.

```bash
jl <command> [options]
```

It can be invoked three ways:

```bash title="terminal"
jl build                          # after dart pub global activate jetleaf_tools
dart run jetleaf_tools build      # through the package
dart run jetleaf_tools:jl build   # explicit executable
```

## Commands

| Command | Usage | Purpose |
| --- | --- | --- |
| `build` | `jl build [options]` | Generate metadata, registries, proxies and the manifest. |
| `dev` | `jl dev [options]` | Run the resident VM manager. |
| `run` | `jl run <file> [args...] [options]` | Run an entry inside its warm VM. |
| `test` | `jl test [<file>\|--all] [options]` | Run test entries in warm VMs. |
| `proxy` | `jl proxy [options]` | Generate proxies only. |
| `daemon` | `jl daemon` | Run the builder daemon for IDE and toolchain integration. |
| `status` | `jl status [options]` | Show warm VM state. |
| `stop` | `jl stop [file] [options]` | Stop one entry VM, or everything. |
| `version` | `jl version` | Print the installed tools version. |
| `help` | `jl help [command]` | Show overview or command help. |

## Flags

### Shared

| Flag | Commands | Meaning |
| --- | --- | --- |
| `--root <dir>` | build, dev, run, test, proxy, status, stop | Project root. Defaults to the current directory. |
| `-h`, `--help` | all | Print help. |

### `jl build`

| Flag | Meaning |
| --- | --- |
| `--test` | Include test declarations in the generated metadata. |
| `--skip-tree-shaking` | Generate everything. Diagnostic only. |

### `jl dev`

| Flag | Meaning |
| --- | --- |
| `--path <file>` | Scope the manager to one entry. Repeatable. |
| `--verbose` | Stream scan logs. |
| `--plain` | No timestamps or source prefixes. |
| `--once` | Warm once and exit. For CI. |
| `--lazy` | Discover and warm now, boot on first run. |
| `--machine` | JSON lines for tooling. |

### `jl proxy`

| Flag | Meaning |
| --- | --- |
| `--verbose` | Stream scan and generation logs. |

## Passing arguments to your application

Everything after the entry file is forwarded. Use `--` to separate `jl` options from application arguments:

```bash title="terminal"
jl run lib/main.dart -- --server.port=9090
```

## jl versus the dart commands

| Task | Without jl | With jl |
| --- | --- | --- |
| Run the app | `dart run bin/main.dart` | `jl run lib/main.dart` (warm VM, needs `jl dev`) |
| Run tests | `dart test` | `jl test --all` (warm VMs, needs `jl dev`) |
| Build metadata | none | `jl build` |
| Compile a binary | `dart compile exe bin/main.dart` | `jl build`, then `dart compile exe` |
| Watch and reload | none | `jl dev` |

`jl` does not replace the Dart SDK commands. It adds generation and the resident VM on top of them.

## Workspaces

From a directory whose `pubspec.yaml` declares `workspace:`:

- `jl build` builds every member.
- `jl dev` starts one manager per member.
- `jl status` and `jl stop` cover every member.
- `jl run <file>` finds the member that owns the file.

## Files written

`jl build` writes `.jetleaf/build/`, `lib/_jetleaf/main/` and `lib/_jetleaf/proxies/`. `jl dev` writes `.jetleaf/vm/` and `.jetleaf/entries/`. See the [CLI guide](../getting-started/cli.md) for the full layout and daily workflows.
