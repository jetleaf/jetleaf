---
title: Lifecycle
description: Pod initialization and destruction hooks, application lifecycle events, runners, and graceful shutdown.
---

# Lifecycle

Jetleaf drives a deterministic startup and shutdown sequence. Understanding the order helps you place initialization, warm-up, and cleanup logic in the right place.

## How the lifecycle is driven

The application runs a fixed sequence of phases. Each phase publishes an event and invokes the matching hooks on every discovered component. Pod creation happens inside that sequence: definitions are loaded, singletons are instantiated and wired, post-construct hooks run, then the runners and the server start.

Shutdown is the reverse, with destruction in reverse dependency order. Hooks are awaited, so an async `@PostConstruct` delays the rest of startup. Long work belongs in `@OnApplicationReady` or a runner when it does not need to block readiness.

## Pod lifecycle hooks

These annotations run for individual pods at well-defined points:

| Hook | When it runs | Typical use |
| --- | --- | --- |
| `@PreConstruct` | Before dependency injection completes on the pod. | Rare; early validation or defaults. |
| `@PostConstruct` | After all dependencies are injected, before the pod is used. | Warm caches, open connections, validate configuration. |
| `@PreDestroy` | During context close, before the pod is discarded. | Flush buffers, close clients, stop background workers. |
| `@Cleanup` | During destruction, after `@PreDestroy` methods. | Release auxiliary resources. |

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

Hook methods may be synchronous or asynchronous. Jetleaf awaits `Future` results before advancing to the next phase.

You can also implement interfaces instead of (or in addition to) annotations:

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

When both an annotation and the interface are present, the container orders hooks consistently and avoids duplicate execution.

## Application lifecycle phases

Application-level hooks run once per application context. They are discovered on any component or on the starter class itself.

| Phase | Annotation | Semantics |
| --- | --- | --- |
| Environment prepared | `@OnEnvironmentPrepared` | Profiles and property sources are loaded; environment can still be adjusted. |
| Starting | `@OnApplicationStarting` | Bootstrap context exists; no pods yet. |
| Context loaded | `@OnContextLoaded` | Pod definitions are registered. |
| Context prepared | `@OnContextPrepared` | Last chance to inspect or customize definitions before instantiation. |
| Started | `@OnApplicationStarted` | Singletons are initialized; web server and runners are about to start. |
| Ready | `@OnApplicationReady` | Application is fully started and serving. |
| Stopping | `@OnApplicationStopping` | Shutdown has been requested; requests drain. |
| Stopped | `@OnApplicationStopped` | Context is closed. |
| Failed | `@OnApplicationFailed` | Startup failed with an error. |

`@OnApplicationStarting` methods may accept no arguments, a `ConfigurableBootstrapContext`, the main `Class<Object>`, or both. `@OnApplicationStarted` methods may accept a context and startup `Duration`.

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

  @OnApplicationStopping()
  void onStopping() => print('Shutting down...');

  @OnApplicationFailed()
  void onFailed(Object error) => print('Startup failed: $error');
}
```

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
@JetleafApplicationStarter()
class MigrationApplication implements CommandLineRunner {
  final MigrationService _migrations;

  MigrationApplication(this._migrations);

  @override
  Future<void> run(List<String> args) async {
    await _migrations.applyPending();
    print('Migrations complete.');
  }
}
```

Use `@Order(n)` to sequence multiple runners. Lower values run first. Runners receive the application arguments after profile and property switches have been parsed.

For a pure CLI application, select `ApplicationType.NONE`:

```dart title="bin/main.dart"
final app = JetleafApplication(CliTask());
app.setApplicationType(ApplicationType.NONE);
await app.create(args, null);
```

With `ApplicationType.WEB`, the embedded HTTP server starts and keeps the process alive until shutdown.

## Graceful shutdown

On `SIGINT` or `SIGTERM`, `JetleafApplication` initiates an orderly shutdown:

1. Stops accepting new requests and stops scheduled task submission.
2. Publishes stopping events and invokes `@OnApplicationStopping`.
3. Destroys singleton pods, invoking `@PreDestroy` and `DisposablePod.onDestroy` in reverse dependency order.
4. Publishes stopped events and invokes `@OnApplicationStopped`.
5. Closes the logging subsystem and completes.

```dart title="bin/main.dart"
final context = await JetleafApplication.run(MyApplication(), args);
// context is running...

// Programmatic shutdown when embedding Jetleaf in another host:
await context?.close();
```

You can also exit through `JetleafApplication.exit(context, generators)` from tests or embedded hosts. It collects `ExitCodeGenerator` results, publishes `ExitCodeEvent`, closes the context, and returns the exit code.

## Failure handling

If startup throws, the context cleans up already-created singletons, invokes `@OnApplicationFailed` hooks, logs the failure with stack trace, and rethrows so the process exits non-zero. Keep initialization logic idempotent and close partial resources in `try`/`catch` inside hooks where necessary.

For exception handling during request processing, see [Error handling](../web/error-handling.md).

## When a hook does not run

| Symptom | Cause | Fix |
| --- | --- | --- |
| `@PostConstruct` never runs | Stale build, or the pod was never created because it is lazy | Rebuild, or resolve the pod |
| `@PreDestroy` is skipped | The process was killed with `SIGKILL` | Send `SIGTERM` and keep cleanup short |
| A runner is not called | It is not a registered pod | Check scanning and the class |
| A hook runs twice | Both the annotation and the interface are present | Keep one |
| Startup hangs | A long async `@PostConstruct` | Move the work to ready or a runner |
| `@OnApplicationReady` never fires | Startup failed | Read the failure log and `@OnApplicationFailed` |
