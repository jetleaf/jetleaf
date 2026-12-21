---
title: Extension contract
description: "PluginExtension, AbstractPluginExtension, phases, ordering, priorities and SPI version negotiation."
---

# Extension contract

An extension implements `PluginExtension`. `AbstractPluginExtension` supplies conservative defaults so most extensions override only `obtainId` and `run`.

## The contract

```dart
abstract interface class PluginExtension {
  String obtainId();
  String readVersion();
  PluginApiVersionRange readSupportedApiVersions();
  Set<PluginPhase> resolvePhases();
  List<String> resolveRunsAfter();
  int resolvePriority();
  bool isBestEffort();
  Future<void> run(PluginContext context);
}
```

| Member | Meaning | Default in `AbstractPluginExtension` |
| --- | --- | --- |
| `obtainId` | Stable unique id | required |
| `readVersion` | Extension version for diagnostics | `1.0.0` |
| `readSupportedApiVersions` | Host SPI range it supports | `PluginApiVersion.CURRENT_RANGE` |
| `resolvePhases` | Pipeline phases it joins | `{PluginPhase.generation}` |
| `resolveRunsAfter` | Ids that must run first | `[]` |
| `resolvePriority` | Tie-break, lower first | `0` |
| `isBestEffort` | Whether a failure aborts the build | `false` |
| `run` | The work | required |

## Ordering

Extensions are ordered deterministically:

1. **Phase**, in pipeline order.
2. **Dependency graph** from `resolveRunsAfter`. Unknown ids and cycles are rejected with the full path.
3. **Priority**, lower first.
4. **Id**, ascending, so the same input always produces the same order.

An extension that declares two phases runs once per phase. Dependencies that are not present in the same host run are dropped for that phase, so a partial run does not fail on a missing extension.

## Phases

| Phase | Where it runs | Typical use |
| --- | --- | --- |
| `discovery` | After sources and packages are discovered | Add locations or package roots |
| `analysis` | After declarations are built | Inspect the declaration model |
| `generation` | After analysis, before reachability | Write generated sources |
| `pruning` | After reachability | Inspect what survived |
| `persistence` | After pruning | Write manifests and caches |
| `registration` | Before the AOT registrar | Contribute pods and declarations |
| `finalization` | After registration | Report and clean up |

Generation must precede reachability: a file written in `generation` is re-indexed before the walk, so it is declared, cached, reachable and registered.

## Best effort

A non-best-effort extension that throws is reported and rethrown as `PluginExecutionException`, aborting the build. A best-effort extension is reported and the build continues. Use it only for optional analysis.

## Version negotiation

The host advertises `PluginApiVersion.CURRENT` through `PluginContext.readApiVersion()`. An extension declares a `PluginApiVersionRange`; a mismatch fails the build naming the extension, the host version and the supported range. The SPI is additive within a major version, so widen the range only when you know the extension works against both.

## A class-level extension

```dart
final class SeedExtension extends AbstractPluginExtension {
  const SeedExtension();

  @override
  String obtainId() => 'seed';

  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.generation};

  @override
  List<String> resolveRunsAfter() => const ['jetleaf.data.repository'];

  @override
  Future<void> run(PluginContext context) async {
    final artifacts = context.obtainArtifacts();
    await artifacts.write(
      relativePath: '.jetleaf/build/seed.sql',
      content: 'INSERT INTO app_users (email_address) VALUES (\\'seed@example.com\\');',
      owner: obtainId(),
    );
  }
}
```

Because it runs after the data repository extension and in the generation slot, the seed file is written before reachability and registration.
