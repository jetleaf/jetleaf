<div align="center">

# jetleaf_core

**The runtime engine behind Jetleaf: dependency injection, application context, environment and properties, type conversion, logging and the Dart language layer.**

[![pub package](https://img.shields.io/pub/v/jetleaf_core.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_core)
[![Dart](https://img.shields.io/badge/dart-%5E3.9.0-blue.svg?logo=dart)](https://pub.dev/packages/jetleaf_core)
[![license](https://img.shields.io/badge/license-BSD--2--Clause-blue.svg)](LICENSE)

</div>

<p align="left">
  <a href="#features">Features</a> •
  <a href="#installation">Installation</a> •
  <a href="#quick-start">Quick Start</a> •
  <a href="#entry-points">Entry Points</a> •
  <a href="#core-concepts">Core Concepts</a> •
  <a href="#examples">Examples</a> •
  <a href="#caveats-and-limitations">Caveats</a> •
  <a href="#testing">Testing</a> •
  <a href="#resources">Resources</a>
</p>

---

`jetleaf_core` is the foundation package of the Jetleaf framework. It provides the application context and pod (component) container, declarative dependency injection, hierarchical property resolution with profiles, a bidirectional type conversion service, a leveled logging pipeline, and a Dart language layer with reflection-free type metadata, specialized collections, functional streams and I/O.

```dart
import 'package:jetleaf_core/jetleaf_core.dart';
```

The package targets Dart `^3.9.0` and is built to run under Ahead-of-Time compilation. It does not use `dart:mirrors`; type metadata and dispatch come from the framework's `Class<T>` model and generated registries.

---

## Features

- **Application context lifecycle** — `ApplicationContext`, `AbstractApplicationContext`, `GenericApplicationContext` and the concrete `AnnotationConfigApplicationContext`, with `setup()` and `close()` phases.
- **Pod container and dependency injection** — `DefaultListablePodFactory` with singleton and prototype scopes, lazy and primary candidates, constructor/field/method injection, and `InitializingPod` / `DisposablePod` callbacks.
- **Declarative annotations** — `@Component`, `@Service`, `@Repository`, `@Controller`, `@Configuration`, `@Pod`, `@Autowired`, `@Value`, `@Qualifier`, `@Primary`, `@Order`, `@Lazy`, `@Scope`, `@PostConstruct`, `@PreDestroy`, `@Profile`, `@Conditional` and related conditionals.
- **Environment and properties** — `Environment`, `ApplicationEnvironment`, `MutablePropertySources`, map and system property sources, active profiles, and `${key:default}` placeholder resolution.
- **Type conversion** — `DefaultConversionService` and `ConverterRegistry` with converters for primitives, collections, maps, time types, enums and objects, plus custom `Converter<S, T>` registration.
- **Logging** — leveled `Logger`, global `console`, pluggable `LoggingListener` and printers (`SimplePrinter`, `PrettyPrinter`, `FmtPrinter`, `FlatPrinter`, and structured variants).
- **Event bus** — `ApplicationEvent`, `ApplicationEventListener`, `SimpleApplicationEventBus` and the `@EventListener` method annotation.
- **Method interception** — `Interceptable`, `MethodInterceptor` family (`AroundMethodInterceptor`, `MethodBeforeInterceptor`, `AfterReturningInterceptor`, `AfterThrowingInterceptor`, `AfterInvocationInterceptor`), `MethodInvocation.proceed()` and `@RunBefore` / `@RunAfter`.
- **Language layer** — `Class<T>` metaprogramming, specialized collections (`ArrayList`, `LinkedList`, `Stack`, `Queue`, `HashMap`, `CaseInsensitiveMap`), functional streams (`GenericStream`, `IntStream`, `DoubleStream`), byte and character I/O, time types, `BigDecimal` / `BigInteger`, `Optional`, `Uuid`, `Locale`, `Currency`, threads and synchronization.
- **Utilities** — parsers for YAML, JSON, XML, Properties, ENV and Dart, stack-trace parsing, `Assert` guards, `StringUtils` and placeholder helpers.

---

## Installation

Add the package to your `pubspec.yaml`:

```yaml
dependencies:
  jetleaf_core: ^2.2.0
```

Fetch it:

```sh
dart pub get
```

To build Ahead-of-Time registries for an application, add the tooling as a dev dependency:

```yaml
dev_dependencies:
  jetleaf_tools: ^1.3.0
```

`jetleaf_tools` requires Dart `^3.13.0`, while `jetleaf_core` itself supports `^3.9.0`. The package is a Dart library: it declares no executables and has no command-line interface.

---

## Quick Start

The example below builds a small container by hand. It wires a repository and a service through `DefaultListablePodFactory`, reads configuration from `ApplicationEnvironment`, converts a property, and releases everything at the end.

```dart
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_core/property.dart';

class UserRepository implements InitializingPod, DisposablePod {
  final Map<String, String> _users = {};

  @override
  String getPackageName() => 'my_app';

  @override
  Future<void> onReady() async {
    _users['usr_01'] = 'admin@jetleaf.dev';
  }

  void save(String id, String email) => _users[id] = email;
  String? find(String id) => _users[id];

  @override
  Future<void> onDestroy() async => _users.clear();
}

class UserService {
  final UserRepository repository;
  UserService(this.repository);

  String? emailOf(String id) => repository.find(id);
}

void main() async {
  final env = ApplicationEnvironment();
  env.getPropertySources().addLast(MapPropertySource('app', {
    'app.timeout': '5s',
    'app.maxUsers': 100,
  }));

  final conversions = DefaultConversionService();
  final timeout = conversions.convert(env.getProperty('app.timeout', '1s'), Class<Duration>());
  final maxUsers = env.getPropertyAs<int>('app.maxUsers', Class<int>(), 10);

  final factory = DefaultListablePodFactory();
  await factory.registerDefinition('userRepository', RootPodDefinition(
    type: Class<UserRepository>(),
    instanceSupplier: (f) => UserRepository(),
  ));
  await factory.registerDefinition('userService', RootPodDefinition(
    type: Class<UserService>(),
    instanceSupplier: (f) async {
      final repository = await f.getPod<UserRepository>('userRepository');
      return UserService(repository);
    },
  ));

  await factory.preInstantiateSingletons();

  final service = await factory.getPod<UserService>('userService');
  service.repository.save('usr_02', 'developer@jetleaf.dev');

  console.info('timeout=$timeout maxUsers=$maxUsers email=${service.emailOf('usr_02')}');

  await factory.destroySingletons();
}
```

`preInstantiateSingletons()` creates the singletons and calls `onReady()`, so `UserRepository` is seeded before the service reads it. `destroySingletons()` calls `onDestroy()`.

---

## Entry Points

The umbrella import pulls in everything. Focused imports keep a file to one subsystem:

| Import | Provides |
|:---|:---|
| `package:jetleaf_core/jetleaf_core.dart` | Everything below |
| `package:jetleaf_core/core.dart` | Context base types, availability, conditions, diagnostics, scopes |
| `package:jetleaf_core/context.dart` | Application contexts, `ApplicationEnvironment`, events, lifecycle processors, type filters, `@Configuration` processing |
| `package:jetleaf_core/pod.dart` | Pod factory, definitions, scopes, singletons, lifecycle contracts |
| `package:jetleaf_core/annotation.dart` | Declarative annotations |
| `package:jetleaf_core/env.dart` | Environment, profiles, command-line arguments |
| `package:jetleaf_core/property.dart` | Property sources, resolvers, configuration properties |
| `package:jetleaf_core/convert.dart` | Conversion service, registry, built-in converters |
| `package:jetleaf_core/logging.dart`, `printers.dart` | Logging API and printers |
| `package:jetleaf_core/lang.dart`, `design.dart`, `collections.dart`, `io.dart` | Language layer: `Class<T>`, primitives, collections, streams, I/O |
| `package:jetleaf_core/utils.dart` | Parsers, placeholders, stack traces, assertions, string utilities |
| `package:jetleaf_core/intercept.dart`, `message.dart`, `format.dart`, `cache.dart`, `declaration.dart` | Interception, i18n messages, formatting, cache paths and binary I/O, declaration model |

---

## Core Concepts

### Application context

An `ApplicationContext` owns the pod factory, the environment and the event bus. `AbstractApplicationContext` implements the lifecycle: `setup()` prepares the factory, instantiates singletons and publishes the context events; `close()` destroys pods and releases resources. `GenericApplicationContext` is the base for contexts backed by one `DefaultListablePodFactory` and is abstract. Use `AnnotationConfigApplicationContext` when you register annotated classes.

```dart
final context = AnnotationConfigApplicationContext();
await context.registerClass(classes: [Class<AppConfiguration>()]);
await context.setup();
// ...
await context.close();
```

### Pods and dependency injection

A pod is a managed object. You describe it with a `PodDefinition` (for example `RootPodDefinition`) or with annotations, and the factory creates, wires and disposes it. Pods are retrieved by name with `getPod<T>(name)` or by type with `get<T>(Class<T>())`. `getPodsOf<T>(Class<T>())` returns every candidate by type.

- **Scopes** — singleton (one instance) and prototype (a new instance per request).
- **Selection** — `@Qualifier` picks a named candidate; `@Primary` marks the default when several match; `@Order` sets ordering.
- **Lifecycle** — implement `InitializingPod.onReady()` and `DisposablePod.onDestroy()`, or annotate methods with `@PostConstruct` and `@PreDestroy`.

### Environment, profiles and property sources

`Environment` reads properties from an ordered list of `PropertySource` objects and tracks active and default profiles. `MutablePropertySources` controls precedence with `addFirst`, `addLast`, `addBefore` and `addAfter`. `resolvePlaceholders` expands `${key}` and `${key:default}` against the same sources.

```dart
final env = ApplicationEnvironment();
env.getPropertySources().addLast(MapPropertySource('app', {
  'server.host': 'localhost',
  'server.port': 8080,
}));
env.setActiveProfiles(['prod']);

final port = env.getPropertyAs<int>('server.port', Class<int>(), 3000);
final url = env.resolvePlaceholders(r'http://${server.host}:${server.port}');
final isProd = env.matchesProfiles(['prod']);
```

### Type conversion

`DefaultConversionService` converts between source and target types. It ships converters for strings, numbers, booleans, durations, dates, enums, collections, maps and objects. Register your own with `addConverter`, passing explicit source and target `Class` handles when the generic types are not enough.

### Logging

`Logger` writes leveled records through a `LoggingListener`, which formats them with a `LogPrinter`. `console` is a ready-made global `Logger`.

### Language layer

`Class<T>` describes a Dart type at runtime without mirrors. It carries the type name, package and generic information and is the handle the rest of the framework passes around. The same library provides the collections and stream types used by the framework.

---

## Examples

### Declarative components

```dart
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';

@Configuration()
class AppConfiguration {
  @Pod()
  Greeter greeter() => Greeter('Hello');
}

class Greeter {
  final String prefix;
  Greeter(this.prefix);
  String greet(String name) => '$prefix, $name';
}

void main() async {
  final context = AnnotationConfigApplicationContext();
  await context.registerClass(classes: [Class<AppConfiguration>()]);
  await context.setup();

  final greeter = await context.getPod<Greeter>('greeter');
  print(greeter.greet('Ada'));

  await context.close();
}
```

### Events

```dart
import 'package:jetleaf_core/context.dart';

class OrderPlacedEvent extends ApplicationEvent {
  final String orderId;

  OrderPlacedEvent(super.source, this.orderId);

  @override
  String getPackageName() => 'my_app';
}

class OrderListener extends ApplicationEventListener<OrderPlacedEvent> {
  @override
  Future<void> onApplicationEvent(OrderPlacedEvent event) async {
    print('order ${event.orderId} placed');
  }
}

void main() async {
  final bus = SimpleApplicationEventBus(null);
  await bus.addApplicationListener(listener: OrderListener());
  await bus.onEvent(OrderPlacedEvent('order-service', 'ORD-1'));
}
```

Extend `ApplicationEventListener` rather than implementing it: `supportsEventOf` has a default implementation that only inheritance provides.

### Custom converter

```dart
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/lang.dart';

class CsvToIntListConverter implements Converter<String, List<int>> {
  @override
  String getPackageName() => 'my_app';

  @override
  List<int> convert(String source) => source.split(',').map(int.parse).toList();
}

void main() {
  final service = DefaultConversionService();
  service.addConverter(
    CsvToIntListConverter(),
    sourceType: Class<String>(),
    targetType: Class<List<int>>(),
  );

  print(service.convert('1,2,3', Class<List<int>>())); // [1, 2, 3]
}
```

### Collections and streams

```dart
import 'package:jetleaf_core/lang.dart';

void main() {
  final headers = CaseInsensitiveMap<String>();
  headers['Content-Type'] = 'application/json';
  print(headers['content-type']); // application/json

  final list = ArrayList<int>.from([10, 20, 30]);
  print(list.fold<int>(0, (sum, value) => sum + value)); // 60

  final evens = (StreamBuilder<int>()..addAll([1, 2, 3, 4, 5, 6]))
      .build()
      .filter((n) => n.isEven)
      .map((n) => n * 10)
      .toList();
  print(evens); // [20, 40, 60]
}
```

---

## Caveats and Limitations

- **Annotated pods need generated dispatch.** When a pod definition has no `instanceSupplier`, the container instantiates it through constructor and method dispatch tables. Those tables are generated by `jetleaf_tools`. In development, the runtime helper can build and bind them; in a compiled build, call the generated registrar (`registerGeneratedArtifacts`) before creating the context. Supplying an explicit `instanceSupplier` (as in the quick start) avoids this requirement.
- **Log level filtering is inverted relative to severity.** A record passes when the configured level's numeric value is greater than or equal to the record's (`value >= level.value`). With the default `LogLevel.INFO`, `TRACE`, `DEBUG` and `INFO` print while `WARN`, `ERROR` and `FATAL` are suppressed. Set the level to the highest severity you want to display; `LogLevel.OFF` enables everything. Check this before relying on a level to hide noise.
- **Some inline documentation in the source predates the API.** The current names are `setup()` (not `refresh()`), `registerClass(classes: ...)` (not `register(...)`) and `getPod<T>(name)` (not `get<T>()`). `GenericApplicationContext` is abstract; instantiate `AnnotationConfigApplicationContext` or a subclass.
- **Configuration binding uses `@ConfigurationProperty(prefix: ...)`.** There is no `@ConfigurationProperties` annotation.
- **`ArrayList` has a `from` constructor, not `of`.** Use `ArrayList<int>.from([...])`.
- **Pod lookup by type needs a class handle.** `get<T>(Class<T>())` resolves one candidate; `getPodsOf<T>(Class<T>())` returns a map of all candidates.
- **`CaseInsensitiveMap` preserves the original key casing.** Lookups ignore case, but iteration returns the keys as first written.
- **Platform scope.** The package imports `dart:io`, so it targets the Dart VM (servers, command-line tools and desktop) and does not run in the browser. HTTP and web-server behavior lives in separate packages.

---

## Testing

Run the package test suite:

```sh
dart test
```

`test/all_tests.dart` aggregates the convert, core, env, lang, logging, pod and utils suites:

```sh
dart test test/all_tests.dart
```

---

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Core docs | [jetleaf.hapnium.com/docs/core](https://jetleaf.hapnium.com/docs/core) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |
| Package | [pub.dev/packages/jetleaf_core](https://pub.dev/packages/jetleaf_core) |

---

## License

BSD 2-Clause License. See [LICENSE](LICENSE) for the full text.

Copyright © 2025 Jetleaf.
