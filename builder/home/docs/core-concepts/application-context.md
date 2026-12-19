---
title: Application context
description: Understand pods, the Jetleaf container, scopes, and how application contexts are assembled.
---

# Application context

The application context is the runtime that owns a Jetleaf application's pods, environment, event publication, message source and lifecycle. It is what `JetleafApplication.run()` returns and what the web server, the CLI runners and the scheduler are attached to.

At its centre is a **pod factory**, an Inversion of Control (IoC) container that creates, wires and manages your objects. Jetleaf calls these managed objects **pods** (the equivalent of Spring beans).

You rarely interact with the container directly. You declare components, and Jetleaf registers pod definitions, resolves dependencies, and hands you a fully initialized context.

## Pods and definitions

A pod is any object managed by the container. A **pod definition** describes how to create that object and how it should be scoped. Definitions come from several places:

1. **Component scanning** - classes annotated with stereotypes such as `@Component`, `@Service` or `@Repository` (and `@Controller`/`@RestController` when `jetleaf_web` is present), or custom stereotype annotations.
2. **Configuration classes** - methods annotated with `@Pod` inside a `@Configuration` class. `@ConfigurationProperty` is itself a specialized `@Configuration`.
3. **Imports and modules** - `@Import(...)` on configuration classes, auto-configuration, `PodRegistrar` implementations, `ApplicationModule.configure(context)`, and `PodFactoryCustomizer`s.
4. **Programmatic registration** - `registerPod`, `registerDefinition` or `registerSingleton` on the factory, for tests and advanced integration.

Every pod has:

- a **name**, by default the decapitalized class name (`greetingService`). Leading acronyms are preserved, so `URLService` stays `URLService`. A stereotype value, `@Named` (highest precedence) or `@Pod` overrides it, and duplicate names are disambiguated with a library alias.
- a **type**, the class or interface it satisfies.
- a **scope**, `singleton` by default, or `prototype`, or a custom named scope such as `refresh`.
- metadata such as `@Primary`, `@Lazy`, `@Order`, `@DependsOn`, `@Role`, `@Description` and `@Profile`.

Qualifiers are not pod metadata. `@Qualifier` is an injection-point annotation read while wiring.

## The `ApplicationContext` API

An `ApplicationContext` is a pod factory plus environment, events, a message source, and lifecycle management. `JetleafApplication.run()` returns a nullable `ConfigurableApplicationContext`, so check it:

```dart
final context = await JetleafApplication.run(MyApplication(), args);
if (context == null) return;

final greetingService = await context.getPod<GreetingService>('greetingService');
print(context.getDefinitionNames());
await context.close();
```

`ApplicationContext` (which is also a `PodRegistry`, a `MessageSource` and a `ConfigurableListablePodFactory`) declares:

| Method | Purpose |
| --- | --- |
| `getId()`, `getApplicationName()`, `getDisplayName()` | Identity. |
| `isActive()`, `isClosed()`, `getStartTime()` | State. |
| `getParent()` | Parent context, if any. |
| `supports(ApplicationType)` | Whether this context serves `WEB` or `NONE`. |
| `getEnvironment()`, `getSupportingEnvironment()` | Configuration access. |
| `getPodFactory()` | The underlying container. |
| `getLifecycleProcessor()` | Lifecycle driver. |
| `getMainApplicationClass()` | The entry application class. |
| `publishEvent(ApplicationEvent)` | Event publication. |
| `getMessage(code, {args, locale, defaultMessage})` | Message resolution (i18n). |

`ConfigurableApplicationContext` adds `addApplicationListener`, `setParent`, `setMainApplicationClass`, `setMessageSource`/`getMessageSource`, `setApplicationEventBus`/`getApplicationEventBus`, `addPodFactoryPostProcessor`, and `setup()`; it also implements `SmartLifecycle` (`start`, `stop`, `isRunning`, phase) and `Closeable` (`close`).

`ApplicationType` has exactly two values: `WEB` and `NONE` (CLI or worker).

### What the context owns

| Owns | What it means |
| --- | --- |
| Pods | Creation, wiring, scopes and destruction |
| Environment | Active profiles and property sources |
| Events | The application event bus |
| Message source | Internationalized messages |
| Lifecycle | Setup, start, stop and close |

Contexts can have a parent. A child resolves from itself first and then from its parent, which lets embedded hosts and tests scope overrides without duplicating the graph. Parent and child have separate pod factories and singleton caches; `getDefinitionNames()` is local, while `containsPod` walks the parent chain.

## Scopes

| Scope | Behaviour |
| --- | --- |
| `singleton` (default) | One instance per pod factory (effectively per context tree), cached and shared. Eagerly created at setup unless `@Lazy`. |
| `prototype` | A new instance on every request or injection. Not tracked for destruction. |
| `refresh` | Singleton-like cache that can be invalidated on hot reload; `@RefreshScope` is shorthand. Re-created lazily on next access. |
| custom | Any string name registered with `registerScope(name, scope)`. |

`ScopeType` only enumerates `SINGLETON` and `PROTOTYPE`. There are no built-in request or session scopes: implement `PodScope` and register one if you need them.

Collection lookups (`getPodsOf`, `getPodNames`) include singletons only by default and skip uninstantiated lazy pods unless `allowEagerInit: true`.

Destruction callbacks are registered for singletons and custom-scoped pods, not prototypes. A prototype is created and injected, but `@PreDestroy`, `@Cleanup` and `DisposablePod.onDestroy` do not run for it. Clean up explicitly.

```dart
@Service()
@Scope('prototype')
class RequestContext {
  final String id = DateTime.now().microsecondsSinceEpoch.toString();
}
```

## Choosing a pod with multiple candidates

When more than one pod satisfies an injection point, Jetleaf applies its tie-breakers (see [Dependency injection](./dependency-injection.md)) and fails with an ambiguity error only if none decides:

```dart
abstract interface class Notifier {
  void send(String message);
}

@Service('smsNotifier')
class SmsNotifier implements Notifier { /* ... */ }

@Service('emailNotifier')
@Primary()
class EmailNotifier implements Notifier { /* ... */ }

@Service()
class NotificationService {
  final Notifier _notifier;

  // Resolves to EmailNotifier because of @Primary.
  NotificationService(this._notifier);
}
```

- **`@Primary`** marks a preferred candidate when injecting by type.
- **`@Qualifier('name')`** selects a candidate by pod name at the injection point.
- **`@Order(n)`** defines precedence for ordered collections; lower values come first.
- **`@Lazy()`** is a class-level annotation that keeps a singleton out of eager pre-instantiation; it does not make an injection point lazy.

```dart
@Service()
class SmsOnlyService {
  final Notifier _notifier;

  SmsOnlyService(@Qualifier('smsNotifier') this._notifier);
}
```

For collections of all candidates, see [Dependency injection](./dependency-injection.md).

## Pod lifecycle

The container drives a deterministic lifecycle for every pod, not only singletons:

1. Instantiate the class or call the factory method, resolving constructor or factory arguments.
2. Populate: inject `@Autowired`/`@RequiredAll` fields, resolve `@Value`/`@Env`, and apply property values.
3. Run before-initialization processors: `*Aware` callbacks first, then `@PreConstruct`.
4. Run initialization methods: `InitializingPod.onReady()` (or the AOT init invoker), then custom init methods.
5. Run after-initialization processors: `@PostConstruct`. The pod is now ready.
6. After all singletons exist, `SmartInitializingSingleton.onSingletonReady()` runs once.

On destruction (singletons and custom scopes only):

1. `@PreDestroy` (before-destruction processor).
2. `DisposablePod.onDestroy()`.
3. Custom destroy methods (`destroy`, `close`, `shutdown`, `cancel`).
4. `Closeable.close()` / `StreamSubscription.cancel()`.
5. `@Cleanup` (after-destruction processor).

Application-level hooks such as `@OnApplicationStarting` and `@OnApplicationReady` run around the whole startup sequence. The full ordering is covered in [Lifecycle](./lifecycle.md).

## How the context is set up

`setup()` is the initialization entry point; `start()`, `stop()` and `close()` are separate operations.

1. `prepareSetup`: record the start time and mark the context active.
2. Create a fresh pod factory; prepare and post-process it; run `PodFactoryPostProcessor`s and `PodProcessor`s.
3. Initialize the message source, event bus and expression resolver; register listeners and customizers; run `ApplicationModule`s.
4. `preInstantiateSingletons()`: create eager singletons.
5. `finishSetup`: run `LifecycleProcessor.onRefresh()` (starting `Lifecycle` pods in phase order), publish `ContextSetupEvent`, then `ContextReadyEvent`.

If setup throws, already-created singletons are destroyed and the exception is rethrown.

```mermaid
sequenceDiagram
    participant App as JetleafApplication
    participant Ctx as ApplicationContext
    participant Scan as ClassPathPodDefinitionScanner
    participant Factory as PodFactory
    App->>Ctx: Create context (by ApplicationType)
    App->>Ctx: setup()
    Ctx->>Scan: Scan definitions
    Scan->>Factory: Register pod definitions
    Factory->>Factory: Instantiate and wire singletons
    Factory->>Factory: Init callbacks and Lifecycle.onRefresh
    Ctx->>Ctx: ContextSetupEvent, ContextReadyEvent
    App->>App: @OnApplicationStarted, runners, @OnApplicationReady
```

`start()` publishes `ContextStartedEvent`, `stop()` invokes `@OnApplicationStopping`, publishes `ContextStoppedEvent` and invokes `@OnApplicationStopped`, and `close()` is idempotent: it stops lifecycle pods, publishes `ContextClosedEvent`, destroys singletons in reverse order, resets caches and clears fields.

## How a pod is resolved

1. Transform the name (aliases, `&` factory dereference).
2. Check the singleton cache (only when no explicit constructor args were given), unwrapping providers.
3. Detect a prototype currently in creation (a circular-reference error).
4. If there is no local definition and a parent factory exists, delegate to the parent.
5. Merge the local definition, infer the type and validate it.
6. Resolve `@DependsOn` recursively.
7. Create it if needed: constructor or factory method with candidate/qualifier arguments, populate, initialize, and register a destruction handler.
8. For a prototype, create a new instance every time with no destruction handler. For a custom scope, ask the scope and register its destruction callback.
9. Verify the instance's type and return it.

## Context access in components

A pod can reach framework services by injecting them, or by implementing an `*Aware` interface: `ApplicationContextAware`, `EnvironmentAware`, `ApplicationEventBusAware`, `PodFactoryAware`, `PodNameAware`, `ConversionServiceAware`, `MessageSourceAware` and `EntryApplicationAware`. Prefer explicit injection; `*Aware` callbacks exist mainly for infrastructure components and third-party integration code.

```dart
@Service()
class StartupReport implements ApplicationContextAware {
  late ApplicationContext _context;

  @override
  void setApplicationContext(ApplicationContext context) {
    _context = context;
  }

  void printPods() {
    print(_context.getDefinitionNames());
  }
}
```

## When the context fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| Circular dependency at startup | Two constructors need each other | Extract a third component, inject a provider, or restructure |
| Missing pod | Not scanned, wrong type, or a false condition | Check the package scope, the condition and the qualifier |
| Ambiguous pod | Several candidates and no tie-breaker | Mark one `@Primary` or add `@Qualifier` |
| A lazy pod is missing from a list | Lazy pods are skipped in collections until instantiated | Resolve it first or remove the lazy flag |
| `@PostConstruct` never ran | Stale generated metadata | Rebuild with `jl build` |
| The process does not exit | A server, timer or pool is still alive | Close the context and stop its resources |
