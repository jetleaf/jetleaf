---
title: Hot reload
description: Fast development loops with jl dev, the Jetleaf VM manager, RefreshablePod, and @RefreshScope.
---

# Hot reload and hot restart

Jetleaf's development mode keeps your application in a warm VM so you can edit code and see the result quickly, without losing the entire process.

## The pieces

- The **manager process** from `jl dev` owns discovery, watching and the warm VMs.
- A **warm VM** runs one entry point and keeps compiled libraries and long-lived resources alive.
- The **watcher** debounces file changes and reports changed paths.
- The **VM** compares structural signatures to decide between a reload and a full reboot.
- The **coordinator** inside the running isolate turns changed URIs into a `HotReloadDelta`.
- The **application context** applies the delta: refresh scope, refreshable pods and events.
- The **pod factory** invalidates affected singletons and runs processors.

That is why a reload can be faster than a fresh `dart run`: most of the process never stops.

## Starting development mode

```bash
jl dev
```

The manager:

1. Discovers entries: `main()` annotated with `@JetleafEntry` or `@JetleafTest`, or, for `lib/` files, a file containing both `JetleafApplication.run(` and `JetleafApplicationStarter`. A bare `void main()` is not an entry.
2. Warms the static scan cache and generated registries.
3. Boots one warm VM per entry and parks it.
4. Watches sources (debounced). On a change it re-discovers and fully re-warms the project, then reloads or reboots.
5. Publishes entry states to `.jetleaf/vm/state.json` and exposes control commands to `jl run`, `jl test`, `jl status`, and `jl stop`.

Useful flags:

| Flag | Effect |
| --- | --- |
| `--path <file>` | Scope the manager to one entry file (repeatable). |
| `--once` | Warm the cache and exit - useful in CI. Ignores `--path`. |
| `--lazy` | Discover and warm now; boot entry VMs on first run. |
| `--verbose` | Stream scan logs to the terminal. |
| `--plain` | Drop timestamps and source prefixes from logs. |
| `--machine` | Emit JSON lines for editor or tool integration. |

Entry states are `discovered`, `warming`, `parked`, `running`, `failed` and `stopped`. `state.json` records `file`, `kind`, `state`, `pid`, `vmServiceUri`, `snapshot`, `fingerprint`, `lastRunAt` and `lastError` per entry; `manager.json` records `pid`, `projectRoot`, `controlPort`, `state` and `startedAt`. The control protocol accepts `runApp`, `runTest`, `boot`, `reload`, `restart`, `status` and `stop`, though the CLI only exposes `run`, `test`, `status` and `stop`.

## Hot reload, hot restart and reboot

| Mode | What happens | State |
| --- | --- | --- |
| **Hot reload** | Sources are recompiled and reloaded, the coordinator sends a delta, and the context refreshes scope and pods, then publishes `HotReloadEvent`. | The context and long-lived resources stay alive. |
| **Hot restart (explicit)** | `triggerHotRestart` publishes `HotRestartEvent`, closes the context, and the VM re-runs the entry's `main` in the same process. | In-memory application state is reset; the VM process stays warm. |
| **VM reboot (automatic)** | A structural change makes the VM dispose its service, frontend and process and boot a fresh VM. | Everything is gone; this is not a warm in-process restart. |

`jl dev` chooses a reload when the structural signature is unchanged, and reboots when it changed. An explicit restart is a separate command path.

## How reload is coordinated

```mermaid
flowchart LR
    FS["File change"] --> V["JetleafVM: structural check"]
    V -->|unchanged| R["reloadSources + reload command"]
    R --> C["HotReloadCoordinator.notifyReload(uris)"]
    C --> D["HotReloadDelta"]
    D --> CTX["context.triggerHotReload(delta)"]
    CTX --> RS["refreshOnHotReload: invalidate refresh scope"]
    CTX --> RP["RefreshablePod.onHotReload"]
    CTX --> EV["Publish HotReloadEvent"]
    V -->|changed| RB["Reboot the VM process"]
```

### `HotReloadDelta`

It carries `modifiedClasses`, `addedPodNames`, `modifiedPodNames`, `removedPodNames`, `modifiedAssetPaths` and `structuralChange`. The automatic tooling populates only `modifiedClasses` and `modifiedAssetPaths`; the pod-name sets and `structuralChange` are set when a caller constructs a delta itself. There is no `reason` field.

### `@RefreshScope`

`@RefreshScope()` is shorthand for refresh-scoped pods. It targets classes and methods and takes no arguments. Pods in the refresh scope are **invalidated lazily** and re-instantiated on next access, not eagerly recreated.

```dart title="lib/feature_flags.dart"
@Service()
@RefreshScope()
class FeatureFlags {
  final Map<String, bool> _flags = {};

  bool isEnabled(String name) => _flags[name] ?? false;
}
```

Invalidation rules: on a configuration-asset change or a structural change, all refresh-scope pods are invalidated. Otherwise only the pod names in `modifiedPodNames`/`removedPodNames` are invalidated. Because the automatic delta carries only modified classes and assets, a changed Dart class does **not** invalidate refresh-scope pods; a changed configuration asset does.

### `RefreshablePod`

Long-lived infrastructure implements `RefreshablePod` to apply changes in place rather than being recreated:

```dart title="lib/route_registry.dart"
@Service()
class RouteRegistry implements RefreshablePod {
  @override
  Future<void> onHotReload(HotReloadDelta delta, ApplicationContext context) async {
    // re-register routes discovered from the updated registry
  }
}
```

`onHotReload` is called for **every** initialized `RefreshablePod` singleton on every reload, whether or not it appears in the delta.

### `ReloadAwarePodProcessor`

Processors implement `ReloadAwarePodProcessor.processOnHotReload(pod, podClass, name, delta)` to update generated definitions after a reload. It runs only for singletons whose class is in `delta.modifiedClasses`. No framework implementation exists yet - the only implementation in the repository is a test fake - so treat processor-driven resync of listeners and scheduled tasks as intended behavior rather than verified behavior. The annotated web handler mapping is a `RefreshablePod`, not a reload-aware processor.

### `HotRestartEvent`

On an explicit restart the context publishes `HotRestartEvent` and then closes; the VM re-runs the entry afterwards. Components that must flush state can listen with `@EventListener()`.

## When a reboot or restart happens

A reload patches what it can. A **structural change** (a different set of classes, members or pod structure, as compared by the VM's signature) triggers a VM reboot. Dependency or `pubspec.yaml` changes are watched, but they only reboot if they change that signature; otherwise they are applied as a reload. A failed reload is logged and does not trigger a restart automatically.

A restart resets in-memory application state. If a change behaves strangely after a reload, restart before debugging it.

## What survives

| Resource | Hot reload | Hot restart |
| --- | --- | --- |
| HTTP listening socket | Preserved where supported | Rebound |
| Singleton pods not in refresh scope | Kept | Recreated |
| `@RefreshScope` pods | Lazily recreated on next access | Recreated |
| In-memory fields on singletons | Kept (unless the class is refreshed) | Reset |
| Event listeners and routes | Intended to be re-registered; only the web handler mapping is verified refreshable | Re-registered |
| Scheduled tasks | Intended to be reconciled; not currently implemented by a reload-aware processor | Recreated |

## Guidelines for reload-friendly code

- Keep startup logic in lifecycle hooks rather than static initializers so it runs again when needed.
- Mark configuration caches with `@RefreshScope` and validate them after a config change.
- Avoid relying on instance identity across reloads in development-only code.
- For long-lived resources, implement `RefreshablePod` and update in place.

## Programmatic control

`AbstractApplicationContext` exposes `triggerHotReload(delta)` and `triggerHotRestart([delta])`, and coordinates through `HotReloadCoordinator`. They are not declared on the `ApplicationContext` interface, so a variable typed as the interface needs a cast. The tooling calls them automatically; embedded hosts and custom runners can too.

## When reload misbehaves

| Symptom | Cause | Fix |
| --- | --- | --- |
| A change is not visible | Stale generated metadata, or the file is not watched | Restart `jl dev` |
| Old state still appears | A singleton kept its fields | Mark it `@RefreshScope` and trigger a config or structural change |
| A reload error is printed | The reload could not be applied | Read the log, then restart |
| The port changed | The VM rebooted and rebound the socket | Expected for a structural change |
| Memory grows over many reloads | Retained state in singletons | Restart periodically |
| A test entry is missing | No `@JetleafTest` | Annotate its `main` |
