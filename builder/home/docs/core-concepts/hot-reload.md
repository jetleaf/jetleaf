---
title: Hot reload
description: Fast development loops with jl dev, the Jetleaf VM manager, RefreshablePod, and @RefreshScope.
---

# Hot reload and hot restart

Jetleaf's development mode keeps your application in a warm VM so you can edit code and see the result in well under a second, without losing the entire process.

## The pieces

- The **manager process** from `jl dev` owns discovery, watching and the warm VMs.
- A **warm VM** runs one entry point and keeps compiled libraries and long-lived resources alive.
- The **watcher** turns file changes into a `HotReloadDelta`.
- The **coordinator** decides between reload and restart.
- The **pod factory** refreshes affected singletons, runs processors and publishes events.

That is why a reload can be faster than a fresh `dart run`: most of the process never stops.

## Starting development mode

```bash
jl dev
```

The manager:

1. Discovers application and test entry points (`@JetleafEntry` / `void main()`, and `@JetleafTest`).
2. Warms the static scan cache and generated registries.
3. Boots one warm VM per entry point.
4. Watches sources; when files change it re-analyzes, regenerates the affected metadata, and applies a reload.
5. Publishes entry states to `.jetleaf/vm/state.json` and exposes control commands to `jl run`, `jl test`, `jl status`, and `jl stop`.

Useful flags:

| Flag | Effect |
| --- | --- |
| `--path <file>` | Scope the manager to one entry file (repeatable). |
| `--once` | Warm the cache and exit — useful in CI. |
| `--lazy` | Discover and warm now; boot entry VMs on first run. |
| `--verbose` | Stream scan logs to the terminal. |
| `--plain` | Drop timestamps and source prefixes from logs. |
| `--machine` | Emit JSON lines for editor or tool integration. |

## Hot reload vs hot restart

| Mode | What happens | State |
| --- | --- | --- |
| **Hot reload** | Modified classes are re-analyzed, caches refreshed, `@RefreshScope` pods rebuilt, lifecycle hooks re-run as needed. | Long-lived resources such as the listening socket and connection pools can be preserved. |
| **Hot restart** | Application contexts are restarted in the warm process; contexts receive `HotRestartEvent`. | In-memory application state is reset, but the VM process and compiled libraries stay warm. |

`jl dev` chooses the lightest mode that can apply your change and falls back to restart when required.

## How reload is coordinated

The runtime exposes reload primitives that infrastructure and user components can join:

```mermaid
flowchart LR
    FS["File change"] --> D["HotReloadDelta\n(modified classes, assets, removed)"]
    D --> F["PodFactory.refreshOnHotReload"]
    F --> RP["ReloadAwarePodProcessor hooks"]
    F --> RS["Refresh @RefreshScope singletons"]
    RS --> RF["RefreshablePod.onHotReload"]
    RF --> EV["Publish HotReloadEvent"]
    EV --> L["@EventListener(HotReloadEvent)"]
```

### `HotReloadDelta`

Describes what changed: modified class names, added or removed declarations, modified assets, and a reason. It is carried by `HotReloadEvent`.

### `@RefreshScope`

Pods in the refresh scope are recreated when they are affected by a reload. Use it for objects that cache configuration or derive values from code that may change:

```dart title="lib/feature_flags.dart"
@Service()
@RefreshScope()
class FeatureFlags {
  final Map<String, bool> _flags = {};

  bool isEnabled(String name) => _flags[name] ?? false;
}
```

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

### `ReloadAwarePodProcessor`

Processors implement `ReloadAwarePodProcessor` when they need to update generated definitions or hooks after reload. Framework subsystems such as routing, event listeners, scheduled tasks, and AOT registries use this hook to stay in sync with regenerated metadata.

### `HotRestartEvent`

When a restart is needed, the context publishes `HotRestartEvent` before triggering a full refresh. Components that need to flush state before losing it can listen with `@EventListener()`.

## When a restart is required

A reload patches what it can. Changes that alter the structure of the application, or that the runtime cannot apply safely, fall back to a restart:

- Dependency or `pubspec.yaml` changes.
- Changes that require regenerated structural metadata.
- A class that cannot be refreshed in place.
- A failed reload.

A restart keeps the VM warm but resets in-memory application state. If a change behaves strangely after a reload, restart before debugging it.

## What survives a reload

| Resource | Hot reload | Hot restart |
| --- | --- | --- |
| HTTP listening socket | Preserved where the server supports rebinding | Rebound |
| Singleton pods not in refresh scope | Kept | Recreated |
| `@RefreshScope` pods | Recreated | Recreated |
| In-memory fields on singletons | Kept (unless the class is refreshed) | Reset |
| Event listeners and routes | Re-registered from updated metadata | Re-registered |
| Scheduled tasks | Reconciled | Recreated |

## Guidelines for reload-friendly code

- Keep startup logic in lifecycle hooks rather than static initializers so it runs again when needed.
- Mark configuration caches with `@RefreshScope`.
- Avoid relying on instance identity across reloads in development-only code.
- For long-lived resources, implement `RefreshablePod` and update in place.

## Programmatic control

Application contexts expose `triggerHotReload(delta)` and `triggerHotRestart([delta])`, and coordinate through `HotReloadCoordinator`. The tooling calls these automatically; embedded hosts and custom runners can trigger them too.

## When reload misbehaves

| Symptom | Cause | Fix |
| --- | --- | --- |
| A change is not visible | Stale generated metadata, or the file is not watched | Restart `jl dev` |
| Old state still appears | A singleton kept its fields | Mark it `@RefreshScope` |
| A reload error is printed | The reload could not be applied | Read the log, then restart |
| The port changed | A restart rebound the socket | Expected; reload preserves it where supported |
| Memory grows over many reloads | Retained state in singletons | Restart periodically |
| A test entry is missing | No `@JetleafTest` | Annotate its `main` |
