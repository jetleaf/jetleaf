---
title: Dependency injection
description: Constructor, field, and factory injection, qualifiers, properties, and optional dependencies in Jetleaf.
---

# Dependency injection

Jetleaf supports constructor injection, field injection, property value injection, and factory-method injection. **Constructor injection is preferred**: it makes dependencies explicit, allows fields to be `final`, and keeps classes easy to test without the container.

## How the container builds the graph

At build time the scanner records every pod definition and its injection points: constructor parameters, annotated fields, `@Pod` method parameters and `@Value` expressions. At startup the context builds a dependency graph and instantiates singletons in dependency order. A missing or ambiguous edge fails there, before the application serves anything.

Three things change when a pod is created:

- Prototype pods are instantiated on each request for them, not once.
- `@Lazy` postpones a singleton until it is first requested.
- `ObjectProvider<T>` defers resolution to a call site without breaking the graph.

## Injection points at a glance

| Point | Syntax | Resolved |
| --- | --- | --- |
| Constructor | parameters | Automatically, or `@Autowired()` when there are several constructors |
| Field | `@Autowired()` or `@RequiredAll()` | After construction |
| Property | `@Value(\'#{key:default}\')` | From the environment, converted |
| Factory method | `@Pod()` parameters | Like constructor parameters |
| Collection | `List<T>` / `Iterable<T>` | All candidates, ordered |

## Constructor injection

If a component has a single constructor, Jetleaf resolves every parameter from the container automatically. No annotation is needed on the constructor or its parameters.

```dart
@Service()
class OrderService {
  final OrderRepository _orders;
  final PaymentGateway _payments;
  final InventoryService _inventory;

  OrderService(this._orders, this._payments, this._inventory);
}
```

When a class has more than one constructor, mark the one to use with `@Autowired()`:

```dart
@Service()
class ReportService {
  final Exporter _exporter;

  @Autowired()
  ReportService(this._exporter);

  ReportService.inMemory() : _exporter = MemoryExporter();
}
```

### Qualifiers

Use `@Qualifier` on a constructor parameter to select a pod by name:

```dart
@Service()
class NotificationService {
  final Notifier _notifier;

  NotificationService(@Qualifier('smsOtherNotifier') this._notifier);
}
```

### Optional dependencies

A nullable constructor parameter is treated as optional. If no matching pod exists, Jetleaf passes `null`:

```dart
@Service()
class MetricsReporter {
  final MetricsSink? _sink;

  MetricsReporter(this._sink);
}
```

### Config values in constructors

`@Value` works on constructor and method parameters as well:

```dart
@Configuration()
class HttpClientConfig {
  @Pod()
  HttpClient httpClient(
    @Value('#{http.timeout:5000}') int timeoutMs,
    @Value('#{http.base-url}') String baseUrl,
  ) {
    return HttpClient()..connectionTimeout = Duration(milliseconds: timeoutMs);
  }
}
```

## Field injection

Apply `@Autowired()` to a non-final field. Field injection is useful for optional or framework-style collaborators, but makes unit testing harder because fields cannot be passed through the constructor.

```dart
@Component()
class ReportGenerator {
  @Autowired()
  late DatabaseConnection _db;

  @Autowired()
  late ReportFormatter _formatter;
}
```

### Inject all fields with `@RequiredAll`

Instead of annotating every field individually, `@RequiredAll()` on the class injects all eligible non-primitive fields. Nullable fields are optional; primitive fields such as `String`, `int`, and `bool` are skipped unless explicitly configured.

```dart
@Service()
@RequiredAll()
class CheckoutFacade {
  late CartService cartService;
  late PricingService pricingService;
  late PaymentService? paymentService; // optional

  CheckoutFacade();
}
```

Use `@AutowiredIgnore()` to opt a field out:

```dart
@Service()
@RequiredAll()
class OrderWorkflow {
  late OrderService orderService;

  @AutowiredIgnore()
  late String debugLabel;

  OrderWorkflow();
}
```

## Resolving collections

Inject all candidates of an interface by declaring a list or iterable dependency. Jetleaf orders candidates using `@Order` when present:

```dart
@Service()
class AuditPipeline {
  final List<AuditSink> _sinks;

  AuditPipeline(this._sinks);
}

@Service('consoleSink')
@Order(1)
class ConsoleAuditSink implements AuditSink { /* ... */ }

@Service('fileSink')
@Order(2)
class FileAuditSink implements AuditSink { /* ... */ }
```

When a parameter type is `List<T>` or `Iterable<T>`, Jetleaf gathers every pod assignable to `T`. Add `@Qualifier` to narrow the set when only named candidates should be collected.

## Property injection with `@Value`

`@Value` binds a single configuration property or expression into a field or parameter. The general syntax is `#{property.key:defaultValue}`:

```dart
@Service()
class GreetingService {
  @Value('#{app.greeting:Hello}')
  late String prefix;

  @Value('#{server.port:8080}')
  late int port;

  String greet(String name) => '$prefix, $name!';
}
```

- `#{key}` resolves `key` from the environment.
- `#{key:default}` supplies a fallback when the key is missing.
- Nested keys use dots: `#{database.pool.max-size:10}`.
- Values are converted to the target Dart type using the conversion service.

For groups of related properties, prefer typed binding with `@ConfigurationProperty` — see [Configuration](./configuration.md).

## Factory-method injection with `@Pod`

Methods annotated with `@Pod` inside a `@Configuration` class contribute their return value as a pod. Method parameters are injected just like constructor parameters. `@Primary`, `@Lazy`, `@Scope`, and `@Qualifier` can be applied to the method or its return value.

```dart
@Configuration()
class AppConfig {
  @Pod()
  @Primary()
  DataSource dataSource(
    @Value('#{database.url}') String url,
    @Value('#{database.username}') String username,
    @Value('#{database.password}') String password,
  ) {
    return DataSource(url: url, username: username, password: password);
  }

  @Pod('createHttpClient')
  HttpClient httpClient(@Value('#{http.timeout:5000}') int timeoutMs) {
    return HttpClient()..connectionTimeout = Duration(milliseconds: timeoutMs);
  }
}
```

## How a dependency is resolved

Given an injection point of type `T`, Jetleaf resolves it in this order:

1. If `@Qualifier('name')` is present, look up the named pod and verify it is assignable to `T`.
2. Otherwise collect all pods whose type is assignable to `T`.
3. If exactly one candidate remains, use it.
4. If several remain and one is marked `@Primary`, use that one.
5. If several remain and no candidate is primary, fail with an ambiguity error.
6. If zero candidates remain and the injection point is nullable, inject `null`; otherwise fail with a missing pod error.

Failures happen during context refresh at startup — not lazily when a request arrives — so wiring errors are caught immediately.

## Circular dependencies

Constructor cycles (`A` needs `B`, `B` needs `A`) cannot be resolved and fail fast. Break cycles by:

- extracting the shared logic into a third component,
- injecting an `ObjectProvider<T>`/factory and resolving lazily, or
- switching one side to field injection with `@Lazy()`.

```dart
@Service()
class OrderService {
  final ObjectProvider<PaymentService> _payments;

  OrderService(this._payments);

  Future<void> pay(Order order) async {
    final payment = await _payments.getObject();
    await payment.charge(order);
  }
}
```

Prefer restructuring over breaking cycles with lazy injection; cyclic dependencies usually indicate a missing abstraction.

## Injection in tests

Because constructor injection keeps dependencies explicit, you can instantiate components directly in unit tests:

```dart
final service = OrderService(
  FakeOrderRepository(),
  FakePaymentGateway(),
  FakeInventoryService(),
);
```

For integration tests that need real container semantics, see [Testing](/guides/guide/testing).

## When injection fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| Missing pod | Not scanned, wrong type, or a false condition | Check package scope, condition and type |
| Ambiguous pod | Several candidates, none primary | Add `@Primary` or `@Qualifier` |
| Circular dependency | Constructor cycle | Restructure, use `ObjectProvider`, or `@Lazy` |
| `@Value` is empty | The key is missing and there is no default | Add `#{key:fallback}` |
| Injected field is null | It was lazy and never requested | Remove `@Lazy` or resolve it |
| Prototype state leaks | The class was expected to be a singleton | Check the scope |
| Test passes but the app fails | The test wired the graph by hand | Use a real context for integration tests |
