---
title: The jl toolchain
description: "What jl does as a tool: one-shot builds, the resident VM manager, the integration daemon, generated output, and how it differs from the dart commands."
---

# The jl toolchain

`jl` is the executable shipped by `jetleaf_tools`. It ties together the analyzer, the code generator, the proxy pass, the resident development VM and the build daemon.

This page is about how those pieces work. For command syntax read the [CLI guide](../getting-started/cli.md) and the [CLI reference](../reference/cli.md).

## Three modes

| Mode | Commands | Lifetime |
| --- | --- | --- |
| One-shot build | `jl build`, `jl proxy` | Exits when generation finishes |
| Resident runtime | `jl dev`, then `jl run`, `jl test`, `jl status`, `jl stop` | The manager stays alive |
| Integration | `jl daemon` | Serves editors and external tools |

Most confusion comes from mixing the modes. `jl test` needs a running `jl dev`; `jl build` never does.

## The resident VM lifecycle

1. `jl dev` discovers entry points: `@JetleafEntry`, `@JetleafTest` and `void main()`.
2. It warms the scan cache and generated registries.
3. It boots one warm VM per entry.
4. It watches sources and regenerates affected metadata.
5. It applies a hot reload, or a hot restart when the change requires it.
6. It publishes state to `.jetleaf/vm/state.json` and accepts commands from `jl run`, `jl test`, `jl status` and `jl stop`.

A reload keeps long-lived resources where it can. A restart resets in-memory state but keeps the process and compiled libraries warm.

## What jl generates

| Output | Written by |
| --- | --- |
| `.jetleaf/build/` manifest and reachability report | `jl build` |
| `.jetleaf/vm/` state | `jl dev` |
| `lib/_jetleaf/main/` registries | `jl build` |
| `lib/_jetleaf/test/` test registries | `jl build --test` |
| `lib/_jetleaf/proxies/` proxies | `jl build`, `jl proxy` |

These are build outputs. Do not edit them. Regenerate them instead.

## jl in CI

```bash title="terminal"
jl build --test
dart test
jl build
dart compile exe bin/main.dart -o build/app
```

Do not start the resident manager in CI. Use `jl dev --once` only if you need the warm cache and no VMs.

## jl versus the dart commands

| Task | dart | jl |
| --- | --- | --- |
| Generate metadata | none | `jl build` |
| Run the app | `dart run bin/main.dart` | `jl run lib/main.dart` (warm) |
| Run tests | `dart test` | `jl test --all` (warm) |
| Compile | `dart compile exe` | `jl build`, then `dart compile exe` |
| Watch and reload | none | `jl dev` |

`jl` adds generation and the resident runtime. The Dart SDK still owns running and compiling.

## Workspaces

In a pub workspace, `jl build` fans out across members, `jl dev` boots one manager per member, and `jl run` resolves the member that owns the entry file.
