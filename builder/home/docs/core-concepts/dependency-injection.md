---
title: Dependency injection
description: Constructor, field, and factory injection, qualifiers, properties, and optional dependencies in Jetleaf.
---

# Dependency injection

Jetleaf supports constructor injection, field injection, property value injection, and factory-method injection. **Constructor injection is preferred**: it makes dependencies explicit, allows fields to be `final`, and keeps classes easy to test without the container.

## How the container builds the graph

The scanner records every pod definition and its injection points: constructor parameters, annotated fields, `@Pod` method parameters and `@Value` expressions. At startup the context builds a dependency graph and instantiates eager singletons in dependency order. A missing or ambiguous edge for an eager singleton fails there, before the application serves anything. Lazy singletons, prototypes and request-scoped pods are created later, when requested.

Three things change when a pod is created:

- Prototype pods are instantiated on each request for them, not once.
- `@Lazy` (a class-level annotation) postpones a singleton until it is first requested.
- `ObjectProvider<T>` defers resolution to a call site without breaking the graph.

## Injection points at a glance

| Point | Syntax | Resolved |
| --- | --- | --- |
| Constructor | parameters | Automatically; there is no constructor annotation |
| Field | `@Autowired()`, `@Value(...)`, `@Env(...)`, or `@RequiredAll()` on the class | After construction |
| Property | `@Value('#{key:default}')` | From the environment, converted |
| Factory method | `@Pod()` parameters | Like constructor parameters |
| Collection | `List<T>`, `Set<T>`, `Stream<T>`, `Map<String, T>` | All candidates, ordered |
| Deferred | `Optional<T>`, `ObjectProvider<T>`, `ObjectFactory<T>` | On demand |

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

With several constructors, Jetleaf uses the first one whose non-primitive parameter types are all resolvable, then falls back to the class's best, default or no-argument constructor. There is no annotation for choosing a constructor; `@Autowired` targets fields only.

```dart
@Service()
class ReportService {
  final Exporter _exporter;

  ReportService(this._exporter);

  ReportService.inMemory() : _exporter = MemoryExporter();
}
```

If none of the constructors can be satisfied, pod creation fails with `PodCreationException`.

### Qualifiers

`@Qualifier('name')` on a constructor parameter selects a pod by name:

```dart
@Service()
class NotificationService {
  final Notifier _notifier;

  NotificationService(@Qualifier('smsNotifier') this._notifier);
}
```

The qualifier handling is not strict. It only runs when at least one parameter carries `@Qualifier`, and then every parameter is resolved by type with the qualifier lookup tried first. If the named pod is missing or not assignable, resolution silently falls back to the type-based candidate. A typo therefore does not fail; it picks another candidate.

### Optional dependencies

Only these forms are optional:

- `Optional<T>`.
- `ObjectProvider<T>` and `ObjectFactory<T>`.
- A nullable **optional positional or named** constructor parameter (`[T? value]` or `{T? value}`), which receives `null` when no pod exists.

A nullable field, or a nullable required positional parameter (`T? value` without brackets), is **not** optional. A missing pod throws, and a nullable field annotated with `@Autowired` or covered by `@RequiredAll` also throws. Ambiguity is never suppressed by nullability: several candidates throw `NoUniquePodDefinitionException`.

```dart
@Service()
class MetricsReporter {
  final MetricsSink? _sink;

  MetricsReporter({this._sink}); // optional named parameter
}
```

Prefer `Optional<T>` when you want an explicit, testable absence:

```dart
@Service()
class MetricsReporter {
  final Optional<MetricsSink> _sink;

  MetricsReporter(this._sink);

  void report(String metric) => _sink.ifPresent((sink) => sink.write(metric));
}
```

### Config values in constructors

`@Value` on constructor and `@Pod` method parameters is bound by AOT-generated suppliers in a compiled application. The reflective runtime used by tests and `dart run` does not read `@Value` from parameters, so a primitive parameter there is unresolved. For code that must work in both modes, inject a `@ConfigurationProperty` object or use `@Value` on a field:

```dart
@Configuration()
class HttpClientConfig {
  @Value('#{http.timeout:5000}')
  late int timeoutMs;

  @Pod()
  HttpClient httpClient() =>
      HttpClient()..connectionTimeout = Duration(milliseconds: timeoutMs);
}
```

## Field injection

Apply `@Autowired()` to a writable field. Field injection is useful for optional or framework-style collaborators, but it makes unit testing harder because fields cannot be passed through the constructor.

```dart
@Component()
class ReportGenerator {
  @Autowired()
  late DatabaseConnection db;

  @Autowired()
  late ReportFormatter formatter;
}
```

The rules the container applies:

- Only public fields are writable. A private field is silently skipped.
- `late final` is writable; an initialized `final` field is not.
- Primitive fields (`String`, `int`, `bool`, ...) are skipped by `@Autowired`.
- A field that already has a non-null value is left alone, so an inline initializer wins.
- An assignment failure is logged, and only rethrown in debug builds; in release the field can stay unset.

### Inject all fields with `@RequiredAll`

`@RequiredAll()` on the class injects every writable non-primitive field, without annotating each one:

```dart
@Service()
@RequiredAll()
class CheckoutFacade {
  late CartService cartService;
  late PricingService pricingService;
  late PaymentService paymentService;
}
```

Notes:

- It overwrites fields that already have values and re-resolves fields that also had `@Autowired`.
- A nullable field is still required: if no pod exists, injection throws.
- Primitive fields are skipped by this loop, but `@Value`/`@Env` on them is handled by the per-field pass.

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

`@AutowiredIgnore` only affects the `@RequiredAll` loop; a field that also has `@Autowired` is still injected.

## Resolving collections

Inject all candidates of an interface by declaring `List<T>`, `Set<T>`, `Stream<T>` or `Map<String, T>`:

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

Candidates are ordered by `@Order`/`PriorityOrdered`. `Map<String, T>` requires the key type to be `String` and maps pod names to instances. `Iterable<T>` is **not** a supported collection injection point.

`@Qualifier` does not narrow a collection: every pod assignable to the element type is collected. If the qualifier names a pod that is itself assignable to the collection type, you get that single pod instead.

Generic element types can be supplied with `@TargetType<T>()`, and map key/value types with `@KeyValueOf<K, V>()`.

## Property injection with `@Value`

`@Value` binds a configuration value or expression into a field or parameter. The general syntax is `#{property.key:defaultValue}`:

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
- Values are converted to the target Dart type by the conversion service.
- `@{podName}` references a pod, and `&{expression}` evaluates a registered pod expression.
- `@Env('KEY', defaultValue: ...)` binds an environment value with the same machinery.

A literal with no placeholder, such as `@Value('hello')`, throws `IllegalArgumentException`.

For groups of related properties, prefer typed binding with `@ConfigurationProperty`; see [Configuration](./configuration.md).

## Factory-method injection with `@Pod`

Methods annotated with `@Pod` inside a `@Configuration` class contribute their return value as a pod. Method parameters are injected like constructor parameters.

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

  @Pod(value: 'createHttpClient')
  HttpClient httpClient() => HttpClient();
}
```

`@Pod` options are `value` (the pod name), `autowireMode` (`NO`, `BY_NAME`, `BY_TYPE`), `initMethods`, `destroyMethods`, `enforceInitMethods` and `enforceDestroyMethods`. `@Primary` and `@Scope` may be placed on the method; `@Lazy` and `@Qualifier` target classes, fields or parameters, not methods. Static `@Pod` methods are rejected.

## How a dependency is resolved

Given an injection point of type `T`, Jetleaf resolves it in this order:

1. `ObjectFactory<T>` → an object factory.
2. `ObjectProvider<T>` → an object provider.
3. `Optional<T>` → an optional wrapper.
4. If `@Qualifier('name')` is present and that pod matches the type, is an autowire candidate and is not the requester itself, use it. Otherwise fall through.
5. `Stream<T>`, `GenericStream<T>`, `Set<T>`, `List<T>`/array, `Map<String, T>`.
6. Registered resolvable dependencies (`PodFactory`, `ApplicationContext`, `ApplicationEventBus`).
7. Type-based candidates.
8. If there are none, throw `NoSuchPodDefinitionException`.
9. If there is one, use it.
10. If there are several, choose by `@Primary`, then a candidate matching the injection point's pod name, then one matching its property name, then the highest-priority candidate (`PriorityOrdered`/`@Order`), then a registered resolvable dependency.
11. If still undecided, throw `NoUniquePodDefinitionException` unless the type is `Optional`.

The main error types are `NoSuchPodDefinitionException` (missing), `NoUniquePodDefinitionException` (ambiguous), `PodNotOfRequiredTypeException` (wrong type), and `PodCurrentlyInCreationException` (cycle).

## Circular dependencies

Constructor cycles (`A` needs `B`, `B` needs `A`) cannot be resolved and fail fast with `PodCurrentlyInCreationException`. Field and setter cycles can be resolved because the container exposes early singleton references.

Break a cycle by:

- extracting the shared logic into a third component,
- injecting an `ObjectProvider<T>` and resolving it lazily, or
- switching one side to plain field injection (not `@Lazy`, which targets classes).

```dart
@Service()
class OrderService {
  final ObjectProvider<PaymentService> _payments;

  OrderService(this._payments);

  Future<void> pay(Order order) async {
    final payment = (await _payments.get()).getValue();
    await payment.charge(order);
  }
}
```

`ObjectProvider` also offers `getIfAvailable`, `getIfUnique`, `ifAvailable`, `ifUnique`, `stream`, `toList` and `isEmpty`. Prefer restructuring over breaking cycles; a cycle usually indicates a missing abstraction.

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
| Circular dependency | Constructor cycle | Restructure, use `ObjectProvider`, or field injection |
| `@Value` throws | The key is missing and there is no default; a literal was used | Add `#{key:fallback}` or a placeholder |
| Annotated field is null | Private, final, primitive, already initialized, or an assignment failed in release mode | Make it a public writable non-primitive field |
| Nullable field is still required | Nullability does not make a field optional | Use `Optional<T>` or a provider |
| Prototype state leaks | The class was expected to be a singleton | Check the scope |
| Test passes but the app fails | The test wired the graph by hand | Use a real context for integration tests |
