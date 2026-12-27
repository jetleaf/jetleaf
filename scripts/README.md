# Publishing scripts

## `publish-package.sh`

Publishes **one** package of the workspace. It temporarily strips the
`libraries/` and `packages/` rules from the root `.pubignore` (which
`dart pub publish` reads even inside a child package), publishes, then restores
the file.

```bash
scripts/publish-package.sh libraries/jetleaf_core --dry-run
scripts/publish-package.sh packages/jetleaf_security --force
```

## `publish_all.dart`

Publishes **every** publishable workspace package in dependency order.

```bash
dart run scripts/publish_all.dart            # dry runs, summary, then asks
dart run scripts/publish_all.dart --yes      # non-interactive
dart run scripts/publish_all.dart --dry-run  # dry runs + summary, then stops
```

### Flags

| Flag | Meaning |
| --- | --- |
| `-y`, `--yes` | Skip the `Run real publish? (y/N)` prompt. |
| `--dry-run` | Stop after the summary; never publish. |
| `-h`, `--help` | Print usage. |

### What it does

1. **Discovers** the workspace from the root `pubspec.yaml`: the root package
   plus every entry under `workspace:`. Members with `publish_to: none`
   (sample apps, `example`, `builder/server`) are skipped with their packages
   left out of the plan.
2. **Validates** that no Jetleaf dependency is still `any`. A bound like
   `jetleaf_core: any` cannot be published safely, so the run fails before any
   dry run and names each offending pubspec and section.
3. **Orders** packages with a topological sort over runtime `dependencies`
   (dev dependencies do not count). Dependencies come before dependents. Ties
   follow workspace declaration order, so the result is deterministic. A cycle
   fails with `IllegalStateException` naming the cycle path.
4. **Dry-runs** each package with `dart pub publish --dry-run`. The first
   failure aborts the whole run: nothing is ever published after a failed dry
   run.
5. **Detects already-published versions** by querying
   `https://pub.dev/api/packages/<name>`. A package whose current pubspec
   version is already listed is reported as `already published (skip)` and is
   never uploaded twice (pub.dev rejects duplicate versions anyway).
6. **Prints a summary** with the publish order, each version, and the skips,
   then asks `Run real publish? (y/N)`. Only `y` or `yes` proceeds.
7. **Publishes** each unpublished package with `dart pub publish --force`, in
   order. It stops on the first failure and reports which packages were
   published before it.

### Safety

- A real publish only starts after the confirmation (or `--yes`).
- Every package is dry-run before the first upload.
- Already-published versions are skipped.
- Failures stop the run instead of continuing with a broken dependency chain.
- Like `publish-package.sh`, it suspends the root `.pubignore` exclusions while
  packaging a child and always restores the file.

### Tests

The logic is split into small pieces (`WorkspaceDiscovery`, `DependencyGraph`,
`PubDevRegistryClient`/`RegistryClient`, `PublishOrchestrator`) so it can run
without the network or a real `dart pub`. The tests use a fake process runner,
a fake registry client and a fake console:

```bash
dart test scripts/test
```
