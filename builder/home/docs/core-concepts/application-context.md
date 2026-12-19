---
title: Application context
description: Understand pods, the Jetleaf container, scopes, and how application contexts are assembled.
---

# Application context

The application context is the runtime that owns everything in a Jetleaf application: the pods, the environment, the event bus, resource loading and the lifecycle. It is what `JetleafApplication.run()` returns and what the web server, the CLI runners and the scheduler are attached to.

At its center is a **pod factory**, an Inversion of Control container that creates, wires and manages your objects. Jetleaf calls them **pods**.

At the center of Jetleaf is a **pod factory** — an Inversion of Control (IoC) container that creates, wires, configures, and manages the lifecycle of your application objects. Jetleaf calls these managed objects **pods** (the equivalent of Spring beans).

You rarely interact with the container directly. You declare components, and Jetleaf registers pod definitions, resolves dependencies, and hands you a fully initialized context.

## Pods and definitions

A pod is any object managed by the container. A **pod definition** describes how to create that object and how it should be scoped. Definitions come from three places:

1. **Component scanning** — classes annotated with stereotypes such as `@Component`, `@Service`, `@Repository`, `@Controller`, `@RestController`, or custom stereotype annotations.
2. **Configuration classes** — methods annotated with `@Pod` inside a `@Configuration` class, or classes annotated with `@ConfigurationProperty`.
3. **Programmatic registration** — definitions added directly to a factory for tests or advanced integration scenarios.

Every pod has:

- a **name** (by default the decapitalized class name, e.g. `greetingService`),
- a **type** (the class or interface it satisfies),
- a **scope** (`singleton` by default, or `prototype`),
- optional metadata such as `@Primary`, `@Lazy`, `@Order`, and qualifiers.

## Application context

An `ApplicationContext` is a pod factory plus environment, events, resource loading, and lifecycle management. Bootstrap creates one and returns it from `JetleafApplication.run()`:

```dart
final context = await JetleafApplication.run(MyApplication(), args);
```

From the context you can retrieve pods, inspect definitions, publish events, and close the application:

```dart
final greetingService = await context!.getPod<GreetingService>('greetingService');
print(context.getDefinitionNames());

await context.close();
```

Prefer constructor injection over service-locator lookups. Direct lookups are useful at the edges — entry points, tests, and integration code.

### What the context owns

| Owns | What it means |
| --- | --- |
| Pods | Creation, wiring, scopes and destruction |
| Environment | Active profiles and property sources |
| Events | The application event bus |
| Resources | Asset loading and type metadata |
| Lifecycle | Refresh, start, stop and close |

Contexts can have a parent. A child resolves from itself first and then from its parent, which is how embedded hosts and tests scope overrides without duplicating the whole graph.

## Scopes

### Singleton (default)

One instance is created per application context and shared across all injection points. Jetleaf eagerly instantiates singleton pods during context refresh unless they are marked `@Lazy(true)`.

```dart
@Service()
class PricingService {
  final Map<String, double> _cache = {};
}
```

### Prototype

A new instance is created every time the pod is requested or injected:

```dart
@Service()
@Scope('prototype')
class RequestContext {
  final String id = DateTime.now().microsecondsSinceEpoch.toString();
}
```

:::warning
Prototype pods are not tracked for destruction. The container creates them and injects their dependencies, but it does not call `@PreDestroy` on them. If a prototype owns resources, clean up explicitly.
:::

### Refresh scope

Pods annotated with `@RefreshScope` (the `refresh` scope) are rebuilt during hot reload. Use it for objects that cache configuration or derived state which should pick up edited classes or properties.

## Choosing a pod with multiple candidates

When more than one pod satisfies an injection point, Jetleaf fails fast with an ambiguity error unless you disambiguate:

```dart
abstract interface class Notifier {
  void send(String message);
}

@Service('smsNotifier')
class SmsNotifier implements Notifier {
  @override
  void send(String message) => print('SMS: $message');
}

@Service('emailNotifier')
@Primary()
class EmailNotifier implements Notifier {
  @override
  void send(String message) => print('Email: $message');
}

@Service()
class NotificationService {
  final Notifier _notifier;

  // Resolves to EmailNotifier because of @Primary.
  NotificationService(this._notifier);
}
```

- **`@Primary`** marks a preferred candidate when injecting by type.
- **`@Qualifier('name')`** selects a candidate by pod name at the injection point.
- **`@Order(n)`** defines precedence for ordered collections of pods; lower values come first.
- **`@Lazy()`** defers initialization of that pod until first use.

```dart
@Service()
class SmsOnlyService {
  final Notifier _notifier;

  SmsOnlyService(@Qualifier('smsNotifier') this._notifier);
}
```

For a collection of all candidates, see [Dependency injection](./dependency-injection.md).

## Pod lifecycle

The container drives a deterministic lifecycle. For each singleton pod:

1. Instantiate the class and resolve constructor dependencies.
2. Inject `@Autowired` and `@RequiredAll` fields, and resolve `@Value` expressions.
3. Invoke `@PostConstruct` methods (and `@PreConstruct` hooks).
4. Pod is ready for use.
5. On context close, invoke `@PreDestroy` methods (and `@Cleanup` hooks).

Application-level hooks such as `@OnApplicationStarting` and `@OnApplicationReady` run around the whole context refresh. The full ordering is covered in [Lifecycle](./lifecycle.md).

## How the context is refreshed

```mermaid
sequenceDiagram
    participant App as JetleafApplication
    participant Ctx as ApplicationContext
    participant Scan as Static Scanner
    participant Factory as PodFactory
    App->>Ctx: Load environment and profiles
    App->>Scan: Analyze components and configuration
    Scan->>Factory: Register pod definitions
    Factory->>Factory: Resolve dependencies and instantiate singletons
    Factory->>Factory: Invoke @PostConstruct
    App->>Ctx: Publish ContextReadyEvent and @OnApplicationReady
    App->>App: Run CommandLineRunner / start web server
```

## Context access in components

A pod can reach framework services by injecting them, or by implementing an `*Aware` interface such as `ApplicationContextAware`, `EnvironmentAware`, or `ApplicationEventBusAware`. Prefer explicit injection; `*Aware` callbacks exist mainly for infrastructure components and third-party integration code.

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
| Circular dependency at startup | Two constructors need each other | Extract a third component, inject a provider, or use `@Lazy` on one side |
| Missing pod | Not scanned, wrong type, or a false condition | Check the package scope, the condition and the qualifier |
| Ambiguous pod | Several candidates and none primary | Mark one `@Primary` or add `@Qualifier` |
| Pod is null when injected | It was marked `@Lazy` and never requested | Resolve it or remove the lazy flag |
| `@PostConstruct` never ran | Stale generated metadata | Rebuild with `jl build` |
| The process does not exit | A server, timer or pool is still alive | Close the context and stop its resources |
