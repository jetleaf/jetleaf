---
title: Lifecycle
description: Pod initialization and destruction hooks, application lifecycle events, runners, and graceful shutdown.
---

# Lifecycle

Jetleaf drives a deterministic startup and shutdown sequence. Understanding the order helps you place initialization, warm-up, and cleanup logic in the right place.

## How the lifecycle is driven

The application runs a fixed sequence of phases. Each phase publishes an event and invokes the matching hooks on every discovered component. Pod creation happens inside that sequence: definitions are loaded, singletons are instantiated and wired, initialization hooks run, the lifecycle processor starts `Lifecycle` pods, and then the runners execute. For a web application the HTTP server starts inside context setup, before runners.

Shutdown is the reverse, with destruction in reverse dependency order. Hooks are awaited, so an async `@PostConstruct` delays the rest of startup. Long work belongs in `@OnApplicationReady` or a runner when it does not need to block readiness.

## Pod lifecycle hooks

| Hook | When it runs | Typical use |
| --- | --- | --- |
| `@PreConstruct` | After dependency injection and property population, before initialization callbacks. | Rare; early validation or defaults. |
| `@PostConstruct` | After all dependencies are injected and after `InitializingPod.onReady()` and custom init methods. | Warm caches, open connections, validate configuration. |
| `@PreDestroy` | During context close, before the pod is discarded. | Flush buffers, close clients, stop background workers. |
| `@Cleanup` | During destruction, after `@PreDestroy` methods and destroy callbacks. | Release auxiliary resources. |

```dart title="lib/cache_manager.dart"
@Component()
class CacheManager {
  final Map<String, Object?> _entries = {};

  @PostConstruct()
  Future<void> initialize() async {
    print('Initializing in-memory cache...');
  }

  @PreDestroy()
  Future<void> cleanup() async {
    _entries.clear();
    print('Cache flushed and disposed.');
  }
}
```

Hook methods may be synchronous or asynchronous. Jetleaf awaits `Future` results before advancing.

You can also implement interfaces instead of, or in addition to, annotations:

```dart title="lib/payment_gateway.dart"
@Service()
class PaymentGateway implements InitializingPod, DisposablePod {
  bool _connected = false;

  @override
  Future<void> onReady() async {
    _connected = true;
  }

  @override
  Future<void> onDestroy() async {
    _connected = false;
  }
}
```

When both an annotation and the interface are present, both run. There is no deduplication: they are distinct hooks.

The actual per-pod order is:

- Initialization: `@PreConstruct` → `InitializingPod.onReady()` → custom init methods → `@PostConstruct`.
- Destruction: `@PreDestroy` → `DisposablePod.onDestroy()`, `StreamSubscription.cancel()`, `Closeable.close()` → custom destroy methods (`destroy`, `close`, `shutdown`, `cancel`, taking zero arguments or one `bool`) → `@Cleanup`.

## Lifecycle interfaces

| Interface | Members | Role |
| --- | --- | --- |
| `InitializingPod` | `Future<void> onReady()` | Runs during pod creation. |
| `DisposablePod` | `Future<void> onDestroy()` | Runs during destruction. |
| `SmartInitializingSingleton` | `Future<void> onSingletonReady()` | Runs once after all singletons exist. |
| `Lifecycle` | `start()`, `stop([Runnable? callback])`, `isRunning()` | Started on refresh, stopped on close. |
| `Phased` | `int getPhase()` | Lower phases start first and stop last. |
| `SmartLifecycle` | `Lifecycle` + `Phased` + `isAutoStartup()` | Auto-started on refresh when `isAutoStartup()` is true. |
| `LifecycleProcessor` | `onRefresh()`, `onClose()` | Drives all `Lifecycle` pods. |

Phases are plain integers, not an enum (`SmartLifecycle.DEFAULT_PHASE` is `0`).

## Application lifecycle phases

Application-level hooks run once per application context. They are discovered on any loaded type, not only on components.

| Phase | Annotation | Semantics |
| --- | --- | --- |
| Environment prepared | `@OnEnvironmentPrepared` | Profiles and property sources are loaded; the environment can still be adjusted. |
| Starting | `@OnApplicationStarting` | Bootstrap context exists; no pods yet. |
| Context prepared | `@OnContextPrepared` | Definitions exist; last chance to inspect them. |
| Context loaded | `@OnContextLoaded` | The pod factory is set up. |
| Started | `@OnApplicationStarted` | Setup is complete: singletons exist and, for web apps, the server is already listening. Runners are next. |
| Ready | `@OnApplicationReady` | Runners finished and the application is fully started. |
| Stopping | `@OnApplicationStopping` | Only on an explicit `context.stop()`. |
| Stopped | `@OnApplicationStopped` | Only on an explicit `context.stop()`. |
| Failed | `@OnApplicationFailed` | Startup failed with an error. |

`ContextSetupEvent` is published at the end of setup, after singletons are instantiated, not before refresh.

Parameter forms:

- `@OnApplicationStarting`: none, `ConfigurableBootstrapContext`, `Class<Object>`, or both.
- `@OnEnvironmentPrepared`: none, `ConfigurableEnvironment`, `ConfigurableBootstrapContext`, or both.
- `@OnApplicationStarted` / `@OnApplicationReady`: none, `ConfigurableApplicationContext`, `Duration`, or both.
- `@OnApplicationStopped`: none or `ApplicationContext`.
- `@OnApplicationFailed`: none, `Object`, `ConfigurableApplicationContext?`, or both.

```dart title="lib/startup_reporter.dart"
@Service()
class StartupReporter {
  @OnApplicationStarting()
  void onStarting() => print('Starting...');

  @OnApplicationStarted()
  void onStarted(ConfigurableApplicationContext context, Duration duration) {
    print('Started in ${duration.inMilliseconds} ms');
  }

  @OnApplicationReady()
  void onReady() => print('Ready to serve traffic');

  @OnApplicationFailed()
  void onFailed(Object error) => print('Startup failed: $error');
}
```

Note that `@OnApplicationStarting`, `@OnEnvironmentPrepared`, `@OnContextPrepared`, `@OnContextLoaded` and `@OnApplicationFailed` hooks may be invoked on a newly constructed instance rather than the registered pod, so do not rely on injected fields there.

## Where to put what

| Goal | Hook |
| --- | --- |
| Validate configuration | `@PostConstruct` |
| Warm a cache | `@PostConstruct` or `@OnApplicationReady` |
| Start consuming a queue | `@OnApplicationReady` or a runner |
| Run a migration | `CommandLineRunner` |
| Record a startup metric | `@OnApplicationStarted` |
| Flush buffers | `@PreDestroy` |
| Stop a worker | `@PreDestroy` or `DisposablePod` |
| Report a startup failure | `@OnApplicationFailed` |

## Runners

Batch and CLI applications can execute logic after the context is ready by implementing `CommandLineRunner` or `ApplicationRunner`. Both run before the process exits; when a web server is present they run after it starts listening.

```dart title="bin/migrate.dart"
@Service()
class MigrationRunner implements CommandLineRunner {
  final MigrationService _migrations;

  MigrationRunner(this._migrations);

  @override
  Future<void> run(List<String> args) async {
    await _migrations.applyPending();
    print('Migrations complete.');
  }
}
```

`ApplicationRunner` receives an `ApplicationArguments` object instead of the raw list, with `getSourceArgs()`, `getOptionNames()`, `containsOption(name)`, `getOptionValues(name)` and `getNonOptionArgs()`.

Runners implement `Runner extends PriorityOrdered`, so sequencing uses `int getOrder()`, not the `@Order` annotation. Lower values run first. Runners receive the application arguments after profile and property switches have been parsed.

For a pure CLI application, select `ApplicationType.NONE`:

```dart title="bin/main.dart"
final app = JetleafApplication(CliTask());
app.setApplicationType(ApplicationType.NONE);
await app.create(args, null);
```

With `ApplicationType.WEB`, the embedded HTTP server starts and keeps the process alive until shutdown.

## Graceful shutdown

`context.close()` is the main path. `SIGINT`/`SIGTERM` trigger it through the shutdown hook:

1. The hook publishes an availability event marking readiness as refusing traffic.
2. `context.close()` runs `LifecycleProcessor.onClose()`, stopping lifecycle pods in reverse phase order (for a web app this stops the server).
3. `ContextClosedEvent` is published.
4. Singleton pods are destroyed, invoking the destruction hooks above in reverse dependency order.
5. Caches reset and the environment logging listener is disposed.

`context.stop()` is a separate path. It publishes `ContextStoppedEvent` and invokes `@OnApplicationStopping`/`@OnApplicationStopped`, then stops lifecycle pods. The signal-driven `close()` path does not call it, so those two annotations do not run on `SIGTERM`.

```dart title="bin/main.dart"
final context = await JetleafApplication.run(MyApplication(), args);
// context is running...

// Programmatic shutdown when embedding Jetleaf in another host:
await context?.close();
```

You can also exit through `JetleafApplication.exit(context, generators)` from tests or embedded hosts. It collects `ExitCodeGenerator` results, publishes `ExitCodeEvent`, closes the context, and returns the exit code.

## Failure handling

If startup throws, the context cleans up already-created singletons, invokes `@OnApplicationFailed` hooks, logs the failure with a stack trace, and rethrows so the process exits non-zero. Keep initialization logic idempotent and close partial resources in `try`/`catch` inside hooks where necessary.

For exception handling during request processing, see [Error handling](../web/error-handling.md).

## When a hook does not run

| Symptom | Cause | Fix |
| --- | --- | --- |
| `@PostConstruct` never runs | Stale build, or the pod was never created because it is lazy | Rebuild, or resolve the pod |
| `@PreDestroy` is skipped | The process was killed with `SIGKILL` | Send `SIGTERM` and keep cleanup short |
| A runner is not called | It is not a registered pod | Add a stereotype and check scanning |
| Both an annotation and an interface hook run | That is by design; they are distinct hooks | Keep both, or remove one deliberately |
| `@OnApplicationStopping` does not run on `SIGTERM` | It is only invoked by `context.stop()` | Call `stop()` explicitly if you need it |
| A listener runs twice | It was registered both as a mapped listener and through the bus | Register it once |
| Startup hangs | A long async `@PostConstruct` | Move the work to ready or a runner |
| `@OnApplicationReady` never fires | Startup failed | Read the failure log and `@OnApplicationFailed` |
