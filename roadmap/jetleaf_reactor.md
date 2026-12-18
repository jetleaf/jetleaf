# `jetleaf_reactor`: Architectural Specification & Implementation Roadmap

> **Reactive Streams, Isolate-Backed Scheduling and Non-Blocking Web Runtime for Dart**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_reactor`  
> Author: Jetleaf Engineering  
> Architectural Benchmark: Project Reactor (Reactive Streams), Spring WebFlux, Netty Event Loop, Serverpod Isolate Workers

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective

`jetleaf_reactor` is the canonical asynchronous execution framework for the Jetleaf ecosystem. It provides Dart developers with an enterprise-grade reactive model equivalent to **Project Reactor / Spring WebFlux**, adapted to Dart's isolate and `Stream` semantics rather than transliterated from Java:

- **Reactive Composition**: `Mono<T>` and `Flux<T>` with a first-class cancellation model (`Disposable`) and an explicit demand protocol (`request(n)`).
- **Backpressure-Aware Pipelines**: Fast sources cannot silently overwhelm slow consumers; overflow is a defined outcome, not a memory leak.
- **Scheduler Abstraction**: Work runs on microtasks, timers, virtual time, or long-lived isolate worker pools through one uniform `Scheduler` contract.
- **Bounded Web Runtime**: Admission control, queueing and CPU offload for the existing HTTP server, which today accepts unbounded concurrent requests.
- **Streaming HTTP**: Server-Sent Events, chunked and NDJSON responses driven directly by `Flux<T>`, plus streaming request bodies.
- **Enterprise Observability**: Actuator metrics for subscriptions, queues, in-flight requests, worker utilisation and rejections.
- **Strict IoC Extensibility**: Every scheduler, operator, admission policy and web adapter is replaceable through Jetleaf Pods without forking the framework.

### 1.2 Separation of Concerns & DRY Principles

```
┌────────────────────────────────────────────────────────────────────────┐
│                        APPLICATION / WEB LAYER                         │
│        Controllers, Filters, Services, Repository adapters             │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     REACTIVE COMPOSITION LAYER                         │
│      Mono<T>, Flux<T>, Sinks, Operators, Context, Disposable           │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                   DEMAND & CANCELLATION ENGINE                         │
│      request(n) protocol, backpressure, error propagation, tests       │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                          SCHEDULER LAYER                               │
│   microtask │ timer │ virtual time │ isolate worker pool               │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     RUNTIME & TRANSPORT LAYER                          │
│  AdmissionController, HttpServer listener, SSE writer, Actuator        │
└────────────────────────────────────────────────────────────────────────┘
```

The layering is strict: `jetleaf_reactor` depends on `jetleaf_core` (Pods, lifecycle, `Thread`/isolate utilities, property system) and on nothing in `jetleaf_web` or `jetleaf_data`. Web and data adapters depend inward on the reactor, never the reverse. This keeps the reactive core usable in CLI applications, background workers and tests without pulling in an HTTP stack.

### 1.3 What Already Exists

The specification builds on real framework infrastructure:

- `packages/jetleaf_web/lib/src/io/io_web_server.dart` binds a single `HttpServer` and listens with an unbounded async callback. Every accepted request immediately becomes a concurrent `Future`; there is no admission control or backpressure.
- `packages/jetleaf_web/lib/src/server/return_value_handler/return_value_handler.dart` defines the `ReturnValueHandler` contract that the reactive web adapter must implement.
- `packages/jetleaf_web/lib/src/server/dispatcher/abstract_server_dispatcher.dart` owns the `Future<void>` dispatch pipeline and exception resolution.
- `libraries/jetleaf_core/lib/src/lang/thread/thread.dart` already wraps `Isolate.spawn` in a Java-style `Thread`.
- `libraries/jetleaf_core/lib/src/core/context/event/simple_application_event_bus.dart` provides application events.
- `packages/jetleaf_scheduling` already models tasks and triggers.
- `packages/jetleaf_data` has `ZoneTransactionHolder` for binding transactions to a `Zone`.
- `packages/jetleaf_actuator` is the home for reactor metrics.

What is missing is the contract connecting these pieces: cancellation, demand, scheduling, admission and observability.

### 1.4 Non-Goals

- Replacing the Dart event loop. `dart:io` is already non-blocking; the reactor schedules and bounds work, it does not reimplement the VM.
- Full Project Reactor operator parity. v1 ships the catalogue in §5.3; additional operators require a use case and tests.
- Runtime reflection. All reactor annotations are discovered by `jetleaf_tools` like every other Jetleaf annotation.
- Shared-memory concurrency. Dart isolates do not share a heap, and this specification never pretends they do.
- Turning blocking database drivers into reactive drivers. Blocking calls are offloaded to isolates; native reactive drivers are a separate, driver-by-driver effort.

---

## 2. Package File Structure (`packages/jetleaf_reactor`)

```text
packages/jetleaf_reactor/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── LICENSE
├── lib/
│   ├── jetleaf_reactor.dart              # Unified root export
│   └── src/
│       ├── core/                        # Protocols and shared primitives
│       │   ├── publisher.dart
│       │   ├── subscriber.dart
│       │   ├── subscription.dart
│       │   ├── processor.dart
│       │   ├── disposable.dart
│       │   ├── context.dart
│       │   └── exceptions.dart
│       ├── publisher/                   # Mono, Flux, Sinks, ConnectableFlux
│       │   ├── mono.dart
│       │   ├── flux.dart
│       │   ├── sink.dart
│       │   ├── connectable_flux.dart
│       │   └── internal/
│       │       ├── array_flux.dart
│       │       ├── callable_mono.dart
│       │       ├── future_mono.dart
│       │       ├── stream_flux.dart
│       │       ├── error_flux.dart
│       │       ├── never_flux.dart
│       │       └── sink_many.dart
│       ├── operators/                   # Operator implementations
│       │   ├── transform/               # map, cast, scan, flatMap, concatMap, switchMap
│       │   ├── filter/                  # filter, distinct, take, skip, takeWhile
│       │   ├── combine/                 # merge, concat, zip, combineLatest, startWith
│       │   ├── time/                    # delay, debounce, timeout, interval, timer
│       │   ├── error/                   # onError*, retry, retryWhen, repeat
│       │   └── utility/                 # doOn*, materialize, cache, share, publish, replay
│       ├── scheduler/                   # Execution contexts
│       │   ├── scheduler.dart
│       │   ├── worker.dart
│       │   ├── schedulers.dart
│       │   ├── immediate_scheduler.dart
│       │   ├── microtask_scheduler.dart
│       │   ├── timer_scheduler.dart
│       │   ├── virtual_time_scheduler.dart
│       │   └── isolate_scheduler.dart
│       ├── runtime/                     # Runtime orchestration
│       │   ├── reactor.dart
│       │   ├── reactor_properties.dart
│       │   ├── admission_controller.dart
│       │   ├── admission_policy.dart
│       │   ├── rejection_policy.dart
│       │   ├── isolate_worker_pool.dart
│       │   └── subscription_registry.dart
│       ├── annotation/                  # Jetleaf annotations
│       │   ├── enable_reactor.dart
│       │   ├── reactor_component.dart
│       │   └── reactor_scheduler.dart
│       └── testing/                     # Verification kit
│           ├── step_verifier.dart
│           ├── test_publisher.dart
│           └── virtual_time_extension.dart
├── benchmark/
│   └── reactor_benchmark.dart
└── test/
    ├── core/
    │   ├── publisher_contract_test.dart
    │   └── context_test.dart
    ├── operators/
    │   ├── transform_test.dart
    │   ├── error_test.dart
    │   └── time_test.dart
    ├── scheduler/
    │   ├── isolate_scheduler_test.dart
    │   └── virtual_time_test.dart
    ├── runtime/
    │   ├── admission_control_test.dart
    │   └── worker_pool_test.dart
    └── testing/
        └── step_verifier_test.dart
```

Register the package in the root `pubspec.yaml` workspace list, and update `publishable.md` and `RELEASE_TRACKER.md` like every other shippable package. Keep `environment.sdk` aligned with the root (`^3.9.0`) unless a Dart feature forces a higher floor.

---

## 3. Reactive Domain Modeling Specification

### 3.1 Core Protocol Definitions

The four protocols are the entire reactive contract; everything else is a combinator over them.

```dart
/// A source of 0..n values that respects downstream demand.
abstract interface class Publisher<T> {
  void subscribe(Subscriber<T> subscriber);
}

/// A consumer of a [Publisher]'s signals.
abstract interface class Subscriber<T> {
  void onSubscribe(Subscription subscription);
  void onNext(T value);
  void onError(Object error, StackTrace stackTrace);
  void onComplete();
}

/// The demand and cancellation handle shared by a Publisher and Subscriber.
abstract interface class Subscription {
  /// Requests [n] more values. A non-positive request is a protocol violation:
  /// it terminates the subscription with an argument error. [Demand.unbounded]
  /// means no limit.
  void request(int n);

  /// Cancels the subscription and releases upstream resources.
  void cancel();
}

/// A handle to anything that must be released.
abstract interface class Disposable {
  void dispose();
  bool isDisposed();
}

/// Sentinel for "request everything".
abstract final class Demand {
  static const int unbounded = 0x7fffffff;
}
```

Protocol invariants, enforced by contract tests rather than documentation alone:

1. `onSubscribe` is called exactly once and before any other signal.
2. `onNext` is only delivered after demand was requested.
3. `onError` and `onComplete` are terminal and mutually exclusive.
4. No signal is delivered after `cancel()`.
5. Errors always carry a `StackTrace`; no error is swallowed.
6. A `Publisher` must never throw synchronously from `subscribe`; it signals through `onError`.

### 3.2 Annotations Definition

```dart
@Target({TargetKind.classType})
final class EnableReactor extends ReflectableAnnotation {
  /// The runtime topology used when the web server starts.
  final ReactorTopology topology;

  const EnableReactor({this.topology = ReactorTopology.singleListener});

  @override
  Type get annotationType => EnableReactor;
}

enum ReactorTopology {
  /// One HTTP listener plus an isolate offload pool. Default.
  singleListener,

  /// Every worker isolate binds the same port with `HttpServer.bind(shared: true)`.
  sharedPort,
}

@Target({TargetKind.classType})
final class ReactorComponent extends ReflectableAnnotation {
  const ReactorComponent();

  @override
  Type get annotationType => ReactorComponent;
}

@Target({TargetKind.method, TargetKind.field})
final class ReactorScheduler extends ReflectableAnnotation {
  final SchedulerKind kind;

  const ReactorScheduler(this.kind);

  @override
  Type get annotationType => ReactorScheduler;
}

enum SchedulerKind {
  immediate,
  microtask,
  timer,
  virtualTime,
  isolate,
}
```

`@EnableReactor` is the opt-in switch. `@ReactorComponent` marks a class participating in the reactive lifecycle. `@ReactorScheduler` binds a `Scheduler` Pod to a named kind.

### 3.3 Exception Taxonomy

```dart
sealed class ReactorException implements Exception {
  final String message;
  const ReactorException(this.message);

  @override
  String toString() => '$runtimeType: $message';
}

final class OverflowException extends ReactorException {
  const OverflowException()
      : super('The downstream consumer cannot keep up with the source.');
}

final class CancellationException extends ReactorException {
  const CancellationException()
      : super('The subscription was cancelled.');
}

final class RejectedExecutionException extends ReactorException {
  const RejectedExecutionException()
      : super('The scheduler or admission queue is full.');
}

final class InvalidReactiveOperationException extends ReactorException {
  const InvalidReactiveOperationException(super.message);
}

final class IsolateTaskException extends ReactorException {
  final String remoteStackTrace;
  const IsolateTaskException(super.message, this.remoteStackTrace);
}
```

---

## 4. Publisher Abstraction Hierarchy

### 4.1 Mono and Flux

`Mono<T>` models 0..1 values. `Flux<T>` models 0..n. Both are thin facades over internal publishers so that every operator is independently testable.

```dart
/// A [Publisher] of 0..n values.
abstract class Flux<T> implements Publisher<T> {
  // ── Factories ──────────────────────────────────────────────────────────
  static Flux<T> just<T>(T value) => ArrayFlux<T>([value]);
  static Flux<T> fromIterable<T>(Iterable<T> values) => ArrayFlux<T>(values);
  static Flux<T> fromStream<T>(Stream<T> stream) => StreamFlux<T>(stream);
  static Flux<T> fromFuture<T>(Future<T> future) => FutureFlux<T>(future);
  static Flux<T> error<T>(Object error, [StackTrace? stackTrace]) =>
      ErrorFlux<T>(error, stackTrace ?? StackTrace.current);
  static Flux<T> empty<T>() => ArrayFlux<T>(const []);
  static Flux<T> never<T>() => NeverFlux<T>();
  static Flux<T> defer<T>(Flux<T> Function() factory) => DeferFlux<T>(factory);
  static Flux<int> range(int start, int count) =>
      ArrayFlux<int>(List<int>.generate(count, (i) => start + i));
  static Flux<int> interval(Duration period) => IntervalFlux(period);
  static Flux<int> timer(Duration delay) => TimerFlux(delay);

  // ── Transform ─────────────────────────────────────────────────────────
  Flux<R> map<R>(R Function(T value) mapper);
  Flux<R> cast<R>();
  Flux<R> scan<R>(R Function(R accumulator, T value) accumulator, R seed);
  Flux<R> flatMap<R>(Publisher<R> Function(T value) mapper, {int concurrency = 16});
  Flux<R> concatMap<R>(Publisher<R> Function(T value) mapper);
  Flux<R> switchMap<R>(Publisher<R> Function(T value) mapper);

  // ── Filter ────────────────────────────────────────────────────────────
  Flux<T> filter(bool Function(T value) predicate);
  Flux<T> distinct();
  Flux<T> take(int n);
  Flux<T> takeWhile(bool Function(T value) predicate);
  Flux<T> skip(int n);
  Flux<T> skipWhile(bool Function(T value) predicate);

  // ── Combining & Reduction ──────────────────────────────────────────────
  Flux<T> mergeWith(Publisher<T> other);
  Flux<T> concatWith(Publisher<T> other);
  Flux<T> startWith(T value);
  Flux<(T, A)> zipWith<A>(Publisher<A> other);
  Flux<R> combineLatest<A, R>(Publisher<A> other, R Function(T a, A b) combiner);
  Mono<R> reduce<R>(R initial, R Function(R accumulator, T value) reducer);

  // ── Scheduling (in-isolate schedulers; see §6.3 for isolate offload) ──
  Flux<T> subscribeOn(Scheduler scheduler);
  Flux<T> publishOn(Scheduler scheduler);

  // ── Time ──────────────────────────────────────────────────────────────
  Flux<T> delay(Duration duration);
  Flux<T> debounce(Duration timeout);
  Flux<T> timeout(Duration timeout);

  // ── Error ─────────────────────────────────────────────────────────────
  Flux<T> onErrorReturn(T fallback);
  Flux<T> onErrorResume(Publisher<T> Function(Object error, StackTrace st) fallback);
  Flux<T> onErrorMap(Object Function(Object error) mapper);
  Flux<T> retry([int maxAttempts = 3]);
  Flux<T> retryWhen(Publisher<Object> Function(Flux<Object> errors) handler);
  Flux<T> repeat([int count = 1]);

  // ── Utility ───────────────────────────────────────────────────────────
  Flux<T> doOnNext(void Function(T value) callback);
  Flux<T> doOnError(void Function(Object error, StackTrace st) callback);
  Flux<T> doOnComplete(void Function() callback);
  Flux<T> doOnSubscribe(void Function(Subscription subscription) callback);
  Flux<T> doOnCancel(void Function() callback);
  Flux<T> defaultIfEmpty(T fallback);
  Flux<T> switchIfEmpty(Publisher<T> fallback);
  Flux<T> cache();
  Flux<T> share();
  ConnectableFlux<T> publish();
  ConnectableFlux<T> replay();
  Flux<Notification<T>> materialize();
  Flux<T> dematerialize();
  Flux<R> transform<R>(Publisher<R> Function(Publisher<T> upstream) transformer);

  // ── Terminals ─────────────────────────────────────────────────────────
  Future<List<T>> collectList();
  Future<Map<K, T>> collectMap<K>(K Function(T value) keySelector);
  Future<void> forEach(void Function(T value) consumer);
  Future<T?> firstOrNull();
  Stream<T> toStream();
  /// Callback convenience wrapper (distinct from `Publisher.subscribe(Subscriber<T>)`
  /// because Dart does not support method overloading).
  Disposable listen({
    void Function(T value)? onNext,
    void Function(Object error, StackTrace st)? onError,
    void Function()? onComplete,
  });
}

/// A [Publisher] of 0..1 values.
abstract class Mono<T> implements Publisher<T> {
  static Mono<T> just<T>(T value) => CallableMono<T>(() => value);
  static Mono<T> empty<T>() => EmptyMono<T>();
  static Mono<T> error<T>(Object error, [StackTrace? stackTrace]) =>
      ErrorMono<T>(error, stackTrace ?? StackTrace.current);
  static Mono<T> fromFuture<T>(Future<T> future) => FutureMono<T>(future);
  static Mono<T> fromCallable<T>(T Function() supplier) => CallableMono<T>(supplier);
  static Mono<T> fromStream<T>(Stream<T> stream) =>
      Mono<T>.fromFuture(stream.first);
  static Mono<T> defer<T>(Mono<T> Function() factory) => DeferMono<T>(factory);
  static Mono<void> delay(Duration duration) =>
      Mono<void>.fromFuture(Future<void>.delayed(duration));

  Mono<R> map<R>(R Function(T value) mapper);
  Mono<T> filter(bool Function(T value) predicate);
  Mono<R> flatMap<R>(Mono<R> Function(T value) mapper);
  Mono<T> defaultIfEmpty(T fallback);
  Mono<T> switchIfEmpty(Mono<T> fallback);
  Mono<T> doOnNext(void Function(T value) callback);
  Mono<T> doOnError(void Function(Object error, StackTrace st) callback);
  Mono<T> onErrorResume(Mono<T> Function(Object error, StackTrace st) fallback);
  Mono<T> retry([int maxAttempts = 3]);
  Mono<T> subscribeOn(Scheduler scheduler);
  Mono<T> publishOn(Scheduler scheduler);
  Future<T?> toFuture();
  Disposable listen({
    void Function(T value)? onNext,
    void Function(Object error, StackTrace st)? onError,
    void Function()? onComplete,
  });
}
```

`blockFirst`/`blockLast` are intentionally absent from the public API: blocking an event loop is the exact failure mode this package exists to prevent. Tests use `StepVerifier` or `toFuture()`.

### 4.2 Sinks

A `Sink` is a hot `Publisher` plus its emitting side. Emission outcomes are explicit so a slow consumer is never silently ignored.

```dart
/// Factory facade for hot sinks (top-level `ManySink` / `OneSink` are used
/// because Dart does not support nested/dotted class declarations).
abstract final class Sinks {
  static ManySink<T> many<T>({OverflowStrategy strategy = OverflowStrategy.error}) =>
      SinkMany<T>(strategy);
  static OneSink<T> one<T>() => SinkOne<T>();
}

enum OverflowStrategy { error, drop, latest, buffer }

enum EmissionResult { ok, overflow, failTerminated, failCancelled }

abstract interface class ManySink<T> {
  Flux<T> asFlux();
  EmissionResult emitNext(T value);
  EmissionResult emitError(Object error, StackTrace stackTrace);
  EmissionResult emitComplete();
}

abstract interface class OneSink<T> {
  Mono<T> asMono();
  EmissionResult emitValue(T value);
  EmissionResult emitError(Object error, StackTrace stackTrace);
}
```

Default overflow policy is `error`. `drop` and `latest` are explicit opt-ins for telemetry-style flows where losing an event is acceptable.

### 4.3 Processor and ConnectableFlux

```dart
/// A [Publisher] that is also a [Subscriber], bridging two pipelines.
abstract class Processor<T, R> implements Publisher<R>, Subscriber<T> {}

/// A [Flux] that emits only after [connect] is called.
abstract class ConnectableFlux<T> extends Flux<T> {
  /// Connects when [minSubscribers] are attached, once.
  Flux<T> autoConnect([int minSubscribers = 1]);

  /// Explicitly starts the source. Dispose to disconnect.
  Disposable connect();

  /// Connects while there is at least one subscriber and disconnects at zero.
  Flux<T> refCount([int minSubscribers = 1]);
}
```

### 4.4 Factory Catalogue

| Factory | Returns | Behaviour |
|---|---|---|
| `Flux.just` | Flux | Emits one value then completes |
| `Flux.fromIterable` | Flux | Emits each element, honours demand |
| `Flux.fromStream` | Flux | Bridges a Dart `Stream` with a prefetch window |
| `Flux.fromFuture` | Flux | Emits the future's value or error |
| `Flux.defer` | Flux | Creates a fresh source per subscription |
| `Flux.interval` | Flux | Infinite periodic counter on the timer scheduler |
| `Flux.range` | Flux | Integer sequence |
| `Mono.just` / `Mono.empty` | Mono | One value / no value |
| `Mono.fromFuture` | Mono | Future bridge |
| `Mono.fromCallable` | Mono | Lazy synchronous supplier |
| `Mono.defer` | Mono | Fresh source per subscription |
| `Sinks.many` / `Sinks.one` | Sink | Hot source with an emitting side |

---

## 5. Demand & Operator Engine

### 5.1 Backpressure Protocol Rules

The engine implements a strict demand accounting model:

1. A subscription starts with demand `0`.
2. `request(n)` adds `n` to outstanding demand (`unbounded` saturates).
3. The source emits at most outstanding demand values.
4. Reentrant `request` calls made inside `onNext` are queued, not executed recursively.
5. `cancel()` is idempotent and immediately visible to upstream.
6. Overflow of an internal buffer invokes `onError(OverflowException)` (or the sink's configured policy).
7. Every operator must be tested with a source faster than its subscriber.

Dart's `Stream` only offers binary `pause`/`resume`, so the bridge approximates demand with a bounded prefetch window. Inside `jetleaf_reactor`, `request(n)` is exact; at the `Stream` boundary it is documented as approximate.

### 5.2 Stream Interop

```dart
extension StreamReactiveExtensions<T> on Stream<T> {
  /// Bridges to a [Flux] with a bounded prefetch window (default 32).
  Flux<T> toFlux({int prefetch = 32});
}

extension FluxStreamExtensions<T> on Flux<T> {
  /// Bridges to a Dart [Stream]. Pause/resume map to demand.
  Stream<T> toStream({int prefetch = 32});
}
```

- `Stream → Flux`: the stream is paused when outstanding demand is exhausted and resumed on `request`.
- `Flux → Stream`: the stream subscription requests `prefetch`, pauses on downstream pause, and cancels the upstream subscription when the stream is cancelled.
- Errors preserve their stack trace across the boundary.

### 5.3 Operator Catalogue & Composition Examples

| Category | Operators (v1) |
|---|---|
| Transform | `map`, `cast`, `scan`, `flatMap`, `concatMap`, `switchMap`, `transform` |
| Filter | `filter`, `distinct`, `take`, `takeWhile`, `skip`, `skipWhile` |
| Combine | `merge`, `mergeWith`, `concat`, `concatWith`, `zip`, `zipWith`, `combineLatest`, `startWith` |
| Time | `delay`, `debounce`, `timeout`, `interval`, `timer` |
| Error | `onErrorReturn`, `onErrorResume`, `onErrorMap`, `retry`, `retryWhen`, `repeat` |
| Utility | `doOnNext`, `doOnError`, `doOnComplete`, `doOnSubscribe`, `doOnCancel`, `materialize`, `dematerialize`, `cache`, `share`, `publish`, `replay`, `defaultIfEmpty`, `switchIfEmpty` |
| Terminal | `toFuture`, `toStream`, `collectList`, `collectMap`, `reduce`, `forEach`, `listen`, `subscribe` |

Composition examples:

```dart
// Transform + filter + take: a bounded pipeline over a lazy source.
final names = Flux.fromIterable(users)
    .filter((user) => user.active)
    .map((user) => user.name)
    .distinct()
    .take(10);

// Concurrent asynchronous fan-out with bounded concurrency.
final enriched = Flux.fromIterable(orders)
    .flatMap(
      (order) => Mono.fromFuture(paymentClient.capture(order))
          .map((receipt) => order.withReceipt(receipt)),
      concurrency: 8,
    );

// Error recovery with a fallback source.
final resilient = remoteInventory()
    .retry(3)
    .onErrorResume((error, stackTrace) => Flux.just(cachedInventory()));
```

### 5.4 Error Propagation

- Errors travel downstream as `onError(error, stackTrace)` and terminate the sequence.
- Operators that recover (`onErrorReturn`, `onErrorResume`, `retry`) resubscribe or substitute upstream.
- Errors thrown inside user callbacks (`map`, `filter`, ...) are caught and signalled downstream; they never escape into the scheduler.
- `onErrorMap` preserves the original error as the cause when the mapped error exposes it.
- Fatal errors (`Error` subclasses such as `OutOfMemoryError` equivalents) are still delivered as `onError`; the runtime logs them at error level.

### 5.5 StepVerifier

Every operator is specified as a script of expected signals:

```dart
StepVerifier.create(Flux.fromIterable([1, 2, 3]).map((n) => n * 10))
    .expectNext(10)
    .expectNext(20)
    .expectNext(30)
    .expectComplete()
    .verify();

// Time-based operators use virtual time, never sleep().
StepVerifier.create(
      Flux.interval(const Duration(seconds: 1)).take(3),
      virtualTime: true,
    )
    .thenAwait(const Duration(seconds: 3))
    .expectNextCount(3)
    .expectComplete()
    .verify();
```

`StepVerifier` also asserts that a sequence never emits more than requested when `.expectNoEvent()` and `.thenRequest(n)` are used.

---

## 6. Scheduler & Isolate Architecture

### 6.1 The Scheduler Abstraction

Every execution context implements one contract:

```dart
abstract interface class Scheduler extends Disposable {
  Disposable schedule(void Function() task);
  Disposable scheduleDelayed(void Function() task, Duration delay);
  Disposable schedulePeriodically(
    void Function() task,
    Duration initialDelay,
    Duration period,
  );
  Worker createWorker();
}

/// A serialised execution lane inside a [Scheduler].
abstract interface class Worker implements Disposable {
  Disposable schedule(void Function() task);
  Disposable scheduleDelayed(void Function() task, Duration delay);
  Disposable schedulePeriodically(
    void Function() task,
    Duration initialDelay,
    Duration period,
  );
}
```

A `Worker` guarantees that tasks it accepts run one at a time, in order. Operators that need serialisation (`concatMap`, `publishOn`) create a worker rather than relying on the global scheduler.

### 6.2 Built-in Schedulers

| Scheduler | Implementation | Primary use |
|---|---|---|
| `Schedulers.immediate()` | Runs inline | Deterministic tests, trivial operators |
| `Schedulers.microtask()` | `scheduleMicrotask` | Cheap async hops, subscription hand-off |
| `Schedulers.timer()` | `Timer` / `Timer.periodic` | Delays, debounce, intervals, timeouts |
| `Schedulers.virtualTime()` | Manual clock advanced by `StepVerifier` | Deterministic time-based tests |
| `Schedulers.isolate()` | Bounded isolate worker pool | CPU-bound work and blocking calls |
| `Schedulers.parallel()` | Facade over bounded isolate-task dispatch in v1 | Used by explicit `Mono.fromIsolateTask`; it does not transfer arbitrary closures |

`Schedulers` is a facade with settable defaults, not hidden mutable global state: `Schedulers.setDefault(Scheduler scheduler)` exists for applications and tests to override the facade explicitly.

### 6.3 Isolate Worker Pool

```
┌──────────────────────┐      IsolateJob       ┌────────────────────────┐
│  Main isolate        │ ────────────────────► │  Worker isolate        │
│  IsolateScheduler    │                       │  - runs top-level task │
│  - bounded queue     │ ◄──────────────────── │  - returns reply       │
│  - cancellation set  │   IsolateReply        │  - never dies silently │
└──────────────────────┘                       └────────────────────────┘
```

The job envelope:

```dart
/// A registered, top-level worker entry point. Arbitrary operator closures and
/// Pods are never sent across an isolate boundary.
final class IsolateTaskDescriptor {
  final String taskId;
  final Object? argument;
  const IsolateTaskDescriptor({required this.taskId, this.argument});
}

final class IsolateJob {
  final int id;
  final IsolateTaskDescriptor task;
  final SendPort replyPort;
  final bool cancellable;

  const IsolateJob({
    required this.id,
    required this.task,
    required this.replyPort,
    this.cancellable = true,
  });
}

sealed class IsolateReply {
  final int id;
  const IsolateReply(this.id);
}

final class IsolateSuccess extends IsolateReply {
  final Object? value;
  const IsolateSuccess(super.id, this.value);
}

final class IsolateFailure extends IsolateReply {
  final String error;
  final String stackTrace;
  const IsolateFailure(super.id, this.error, this.stackTrace);
}
```

The worker entry point is a top-level function:

```dart
void isolateWorkerEntry(SendPort readyPort) {
  final inbox = ReceivePort();
  readyPort.send(inbox.sendPort);

  inbox.listen((message) async {
    if (message is! IsolateJob) return;

    try {
      final value = await IsolateTaskRegistry.invoke(
        message.task.taskId,
        message.task.argument,
      );
      message.replyPort.send(IsolateSuccess(message.id, value));
    } catch (error, stackTrace) {
      message.replyPort.send(
        IsolateFailure(message.id, error.toString(), stackTrace.toString()),
      );
    }
  });
}
```

Sendability rules, validated before a job is queued:

1. A task is identified by an AOT-generated registry key whose implementation is a top-level/static entry point; a function object is never part of the message envelope.
2. `argument` and the return value MUST use the documented isolate-safe codec (primitives, `String`, typed data, lists/maps of those values, or generated DTOs). The runtime validates/encodes them before dispatch.
3. Closures, Pods, open resources and arbitrary Dart objects are rejected before queueing with `InvalidReactiveOperationException`.
4. A worker isolate does **not** share the main isolate's Pod container. A task must receive everything it needs as arguments, or boot its own minimal context explicitly.
5. Cancellation removes queued jobs; a running job is allowed to finish and its result is discarded.

`subscribeOn(Schedulers.isolate())` is therefore not supported in v1: an arbitrary pipeline contains closures and cannot be moved safely to another isolate (only in-isolate schedulers such as `immediate`, `microtask`, `timer`, and `virtualTime` are valid arguments to `subscribeOn`/`publishOn`). CPU work is offloaded explicitly through `Mono.fromIsolateTask(IsolateTaskDescriptor(...))`. A future API may offer `subscribeOn` for a generated, isolate-safe pipeline, but must not imply that ordinary closures are transferable.

### 6.4 Virtual Time

`VirtualTimeScheduler` owns a logical clock:

```dart
final scheduler = VirtualTimeScheduler();
final flux = Flux.interval(const Duration(seconds: 1)).take(3).subscribeOn(scheduler);
final results = <int>[];
flux.listen(onNext: results.add);

scheduler.advanceTime(const Duration(seconds: 3));
expect(results, [0, 1, 2]);
```

Time-based operators use whatever `Scheduler` is provided; they never call `Future.delayed` directly. This is what makes the entire time-based test suite deterministic and fast.

---

## 7. Reactor Runtime & Web Integration

### 7.1 Admission Control

The controller turns unbounded request fan-out into a bounded system.

```dart
enum RejectionPolicy { abort, drop, callRunnable }

final class AdmissionController {
  final int _maxInFlight;
  final int _queueCapacity;
  final RejectionPolicy _policy;
  final Queue<Completer<AdmissionPermit>> _waiters = Queue<Completer<AdmissionPermit>>();
  int _inFlight = 0;

  AdmissionController({
    required int maxInFlight,
    required int queueCapacity,
    required RejectionPolicy policy,
  })  : _maxInFlight = maxInFlight,
        _queueCapacity = queueCapacity,
        _policy = policy;

  int get inFlight => _inFlight;
  int get queued => _waiters.length;

  Future<AdmissionPermit> acquire() {
    if (_inFlight < _maxInFlight) {
      _inFlight++;
      return Future.value(AdmissionPermit._(this));
    }

    if (_waiters.length >= _queueCapacity) {
      switch (_policy) {
        case RejectionPolicy.abort:
          return Future.error(const RejectedExecutionException());
        case RejectionPolicy.drop:
          return Future.error(const RejectedExecutionException());
        case RejectionPolicy.callRunnable:
          return Future.value(AdmissionPermit._unlimited());
      }
    }

    final waiter = Completer<AdmissionPermit>();
    _waiters.add(waiter);
    return waiter.future;
  }

  void _release() {
    _inFlight--;
    if (_waiters.isNotEmpty) {
      final next = _waiters.removeFirst();
      _inFlight++;
      next.complete(AdmissionPermit._(this));
    }
  }
}

final class AdmissionPermit implements Disposable {
  final AdmissionController? _controller;
  bool _disposed = false;

  AdmissionPermit._(this._controller);
  AdmissionPermit._unlimited() : _controller = null;

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _controller?._release();
  }

  @override
  bool isDisposed() => _disposed;
}
```

Policy semantics:

- `abort`: respond `503 Service Unavailable` with `Retry-After: 1`.
- `drop`: close the connection without a body (only for idempotent or health traffic).
- `callRunnable`: dispatch anyway. Opt-in compatibility mode; it defeats the bound.

Permits are released in a `finally` block on every request path. Metrics record acquired, queued, rejected and wait time.

### 7.2 Runtime Topology & the Container-per-Isolate Constraint

Two topologies are in scope, staged deliberately.

**Topology A: one HTTP listener + offload pool (default, v1).**

```
main isolate
├─ HttpServer (single listener, existing behaviour)
├─ Dispatcher + Pod container
├─ AdmissionController
└─ IsolateScheduler ──► worker isolates (CPU-bound / blocking work)
```

This preserves the single Pod container and request-scoped state, while fixing the worst failure mode: one blocking handler starving every other request.

**Topology B: shared-port listeners (experimental, later).**

```
process
├─ coordinator isolate (lifecycle, signals, metrics)
├─ worker isolate 1 ── HttpServer.bind(shared: true) ── own Pod container
├─ worker isolate 2 ── HttpServer.bind(shared: true) ── own Pod container
└─ worker isolate N ── HttpServer.bind(shared: true) ── own Pod container
```

`HttpServer.bind(host, port, shared: true)` lets all workers bind the same port and the OS distributes connections. The price must be stated plainly:

- Every worker boots its **own ApplicationContext and Pod container**; singletons are duplicated.
- Database pools, in-memory caches and metrics registries are per worker. Cross-worker consistency requires external resources or invalidation.
- Graceful shutdown must drain every worker.
- Hot reload is substantially harder.
- Request-scoped state does not cross workers.

Topology B is therefore an opt-in flag only after Topology A ships and is benchmarked. It is not the default.

### 7.3 Configuration Properties

```yaml
jetleaf:
  reactor:
    enabled: true
    topology: single-listener      # single-listener | shared-port (experimental)
    worker-count: 4
    queue-capacity: 1024
    max-in-flight: 256
    rejection-policy: abort        # abort | drop | call-runnable
    worker-idle-timeout: 60s
    shutdown-timeout: 30s
    scheduler:
      prefetch: 32
      metrics-enabled: true
```

Bound through `@Value` (or a `ConfigurationProperty` subclass):

```dart
@Pod()
final class ReactorProperties {
  final bool enabled;
  final ReactorTopology topology;
  final int workerCount;
  final int queueCapacity;
  final int maxInFlight;
  final RejectionPolicy rejectionPolicy;
  final Duration workerIdleTimeout;
  final Duration shutdownTimeout;
  final int prefetch;

  ReactorProperties({
    @Value('#{jetleaf.reactor.enabled:true}') this.enabled = true,
    @Value('#{jetleaf.reactor.topology:single-listener}') this.topology = ReactorTopology.singleListener,
    @Value('#{jetleaf.reactor.worker-count:4}') this.workerCount = 4,
    @Value('#{jetleaf.reactor.queue-capacity:1024}') this.queueCapacity = 1024,
    @Value('#{jetleaf.reactor.max-in-flight:256}') this.maxInFlight = 256,
    @Value('#{jetleaf.reactor.rejection-policy:abort}') this.rejectionPolicy = RejectionPolicy.abort,
    @Value('#{jetleaf.reactor.worker-idle-timeout:60s}') this.workerIdleTimeout = const Duration(seconds: 60),
    @Value('#{jetleaf.reactor.shutdown-timeout:30s}') this.shutdownTimeout = const Duration(seconds: 30),
    @Value('#{jetleaf.reactor.scheduler.prefetch:32}') this.prefetch = 32,
  });
}
```

### 7.4 Streaming Response Architecture

The reactive web adapter implements the existing `ReturnValueHandler` contract from `packages/jetleaf_web/lib/src/server/return_value_handler/return_value_handler.dart`:

```dart
@Component()
final class ReactiveReturnValueHandler implements ReturnValueHandler {
  @override
  bool canHandle(Method? method, Object? returnValue, ServerHttpRequest request) =>
      returnValue is Publisher;

  @override
  List<MediaType> getSupportedMediaTypes() => [
        MediaType.APPLICATION_JSON,
        MediaType('text', 'event-stream'), // add TEXT_EVENT_STREAM constant to jetleaf_web
        MediaType.APPLICATION_NDJSON,
      ];

  @override
  Future<void> handleReturnValue(
    Object? returnValue,
    Method? method,
    ServerHttpRequest request,
    ServerHttpResponse response,
    HandlerMethod? hm,
  ) async {
    switch (returnValue) {
      case Flux<ServerSentEvent> events:
        await _writeEvents(events, request, response);
      case Flux<Object?> flux:
        await _writeStream(flux, request, response);
      case Mono<Object?> mono:
        await _writeMono(mono, request, response);
      case null:
        response.setStatus(HttpStatus.NO_CONTENT);
      case _:
        throw InvalidReactiveOperationException(
          'ReactiveReturnValueHandler received a non-reactive value: ${returnValue.runtimeType}',
        );
    }
  }
}
```

Usage:

```dart
@RestController()
final class EventController {
  @GetMapping(path: '/events', produces: 'text/event-stream')
  Flux<ServerSentEvent> events() =>
      Flux.interval(const Duration(seconds: 1))
          .map((tick) => ServerSentEvent(data: 'tick $tick'));

  @GetMapping(path: '/users/{id}')
  Mono<User> user(@PathVariable('id') String id) =>
      Mono.fromFuture(userService.find(id));
}
```

`ServerSentEvent`:

```dart
final class ServerSentEvent {
  final String? id;
  final String? event;
  final String? data;
  final Duration? retry;

  const ServerSentEvent({this.id, this.event, this.data, this.retry});

  String encode() {
    final buffer = StringBuffer();
    if (id != null) buffer.write('id: $id\n');
    if (event != null) buffer.write('event: $event\n');
    if (retry != null) buffer.write('retry: ${retry!.inMilliseconds}\n');
    if (data != null) {
      for (final line in data!.split('\n')) {
        buffer.write('data: $line\n');
      }
    }
    buffer.write('\n');
    return buffer.toString();
  }
}
```

Response rules:

- Content type is set before the first write.
- An unbounded `Flux` is never buffered; a `max-buffer-bytes` guard aborts with a logged error.
- When the client disconnects (`HttpResponse.done` completes), the subscription is cancelled immediately.
- `Flux<T>` with a JSON element type defaults to NDJSON; a JSON array is buffered only on request and within the size guard.
- A `Mono` that completes empty yields `204 No Content`; a `Mono` error is routed through the dispatcher's exception resolvers.

### 7.5 Request Body Streaming

```dart
@PostMapping(path: '/upload')
Mono<UploadResult> upload(Flux<Uint8List> body) =>
    body.map((chunk) => chunk.length)
        .reduce(0, (total, length) => total + length)
        .map((total) => UploadResult(total));
```

- `Flux<Uint8List>` adapts `HttpRequest`, preserving chunk boundaries and applying pause/resume when the consumer is slow.
- JSON body parsing remains buffered in v1 with a size limit.
- Multipart streaming is a later phase and reuses `packages/jetleaf_web/lib/src/io/multipart_parser.dart`.

### 7.6 Backpressure to the Socket

`HttpResponse` exposes `add()` and `flush()`; it does not expose the kernel buffer occupancy. The writer therefore implements application-level backpressure:

```
Flux<T> → converter → ByteBuffer → watermark check → HttpResponse.add
                                          │
                                          └── await flush() at high watermark
                                                       │
                                                       ▼
                                              request more upstream
```

Watermarks (`low`, `high`, `maxBufferBytes`) are configurable. The README states plainly that this bounds application memory, not the kernel socket buffer, and the benchmark measures peak memory under a deliberately slow client.

### 7.7 Error Handling Bridge

Errors from `Mono`/`Flux` are routed into the existing dispatcher exception resolvers, so `@ExceptionHandler` and `@ControllerAdvice` keep working unchanged. If the response has already started streaming, the connection is closed and the error is logged; the adapter never attempts to write a second JSON envelope into an SSE stream.

### 7.8 Lifecycle & Hot Reload

- `Reactor` and `IsolateWorkerPool` are singleton Pods implementing `InitializingPod` and `DisposablePod`.
- All long-lived subscriptions are tracked in a `SubscriptionRegistry` that implements `Disposable` and `@PreDestroy`.
- On `HotReloadEvent`, the registry disposes old subscriptions before refreshed Pods resubscribe.
- Worker isolates cannot be hot-reloaded. Changing pool configuration requires a hot restart, enforced by a diagnostic.
- `KeepAlive` from `jetleaf_core` keeps the application alive while the HTTP listener or workers are active.

### 7.9 Actuator Metrics

When `jetleaf_actuator` is present:

| Metric | Type | Description |
|---|---|---|
| `reactor.subscriptions.active` | gauge | Live subscriptions |
| `reactor.requests.inFlight` | gauge | Requests holding admission permits |
| `reactor.requests.queued` | gauge | Waiters in the admission queue |
| `reactor.requests.rejected` | counter | Rejections by policy |
| `reactor.admission.wait` | timer | Time waiting for a permit |
| `reactor.worker.utilisation` | gauge | Busy workers / total workers |
| `reactor.worker.queue.depth` | gauge | Pending isolate jobs |
| `reactor.scheduler.queue.depth` | gauge | Per-scheduler queue depth |
| `reactor.overflow` | counter | Sink/buffer overflows |

A health indicator reports `DOWN` when the worker pool is dead or the admission queue has been saturated longer than a configurable threshold.

---

## 8. Extensibility: Overriding Built-In Implementations

### 8.1 Custom Scheduler

Any `Scheduler` can be supplied as a Pod and selected by name:

```dart
@Configuration()
final class CustomSchedulerConfig {
  @Pod()
  @ReactorScheduler(SchedulerKind.timer)
  Scheduler auditScheduler() => TimerScheduler(debugName: 'audit');
}
```

```dart
final pipeline = auditEvents().subscribeOn(injectedAuditScheduler);
```

Because operators take a `Scheduler` argument or are parameterised by one, no global state needs to change.

### 8.2 Custom Operator

Operators are just publishers; `transform` exposes the pipeline without forking the library:

```dart
extension MetricsFlux<T> on Flux<T> {
  Flux<T> measure(String name, MeterRegistry registry) => transform(
        (upstream) => MetricsPublisher<T>(upstream, name, registry),
      );
}

final measured = orderStream.measure('orders.processed', meterRegistry);
```

### 8.3 Custom Admission Policy

The built-in policies cover the common cases, but the controller accepts a strategy for enterprise needs (for example, tenant-aware queueing):

```dart
abstract interface class AdmissionPolicy {
  /// Called when the queue is full. Must either throw or return a permit.
  Future<AdmissionPermit> onRejected(AdmissionController controller);
}

@Configuration()
final class TenantAwareAdmissionConfig {
  @Pod()
  AdmissionPolicy tenantAwarePolicy() => TenantAwareAdmissionPolicy();
}
```

### 8.4 Custom Return-Value Handler

Any custom reactive wrapper can participate by implementing `ReturnValueHandler`:

```dart
@Component()
final class CsvStreamReturnValueHandler implements ReturnValueHandler {
  @override
  bool canHandle(Method? method, Object? returnValue, ServerHttpRequest request) =>
      returnValue is Flux<List<String>> &&
      request.getHeaders().getAccept().any((type) => type.includes(MediaType('text', 'csv')));

  @override
  List<MediaType> getSupportedMediaTypes() => [MediaType('text', 'csv')];

  @override
  Future<void> handleReturnValue(
    Object? returnValue,
    Method? method,
    ServerHttpRequest request,
    ServerHttpResponse response,
    HandlerMethod? hm,
  ) async {
    response.getHeaders().setContentType(MediaType('text', 'csv'));
    final body = response.getBody();
    await for (final row in (returnValue as Flux<List<String>>).toStream()) {
      await body.writeString('${row.join(',')}\n');
      await body.flush();
    }
  }
}
```

---

## 9. Verification & Testing Strategy

1. **Protocol Contract Tests**: Assert all six invariants of §3.1 for every built-in publisher, including cancellation, terminal-signal exclusivity and demand accounting.
2. **Operator Tests**: Every operator in §5.3 has a `StepVerifier` script covering normal completion, empty source, error source, cancellation mid-stream and demand-limited consumption.
3. **Backpressure Tests**: A fast source is paired with a slow subscriber; peak buffered items and memory must remain bounded, and overflow must produce the documented outcome.
4. **Stream Interop Tests**: Round-trip `Stream → Flux → Stream`, including pause/resume behaviour and error stack-trace preservation.
5. **Scheduler Tests**: Virtual-time tests for every time-based operator; isolate tests for error round-trip, cancellation of queued jobs, worker replacement and rejection of non-sendable arguments.
6. **Admission Control Tests**: `maxInFlight` is never exceeded, the queue bound is respected, each rejection policy behaves as specified, and permits are released on both success and error paths.
7. **Web Integration Tests**: In `jetleaf_web`, verify `Mono`/`Flux` return values, SSE framing, NDJSON, `204` for empty `Mono`, exception-resolver integration, and that a client disconnect cancels upstream.
8. **Leak Tests**: After application shutdown or hot reload, no subscription, timer, sink or isolate remains; `SubscriptionRegistry` is empty.
9. **Benchmarks**: Compare the current `Future`-based server with the reactor server for throughput, p99 latency and peak memory, including a slow-client SSE scenario. Results and methodology are committed under `benchmark/`.

---

## Appendix A: Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 0 | Design record and spike | Protocols, package location and API naming approved; baseline benchmark recorded |
| 1 | Core protocols, `Mono`, `Flux`, `Sinks`, `Disposable` | Contract tests green; `fromStream`/`toStream` interop works |
| 2 | Operator catalogue and `StepVerifier` | All v1 operators tested with virtual time; no leaks |
| 3 | Schedulers: immediate, microtask, timer, virtual time | Deterministic time tests pass; no pending timers after dispose |
| 4 | Isolate scheduler and worker pool | Error/cancel/sendability tests pass; pool and queue are bounded |
| 5 | Reactor runtime, admission control, config, actuator | In-flight cap proven under load; metrics visible |
| 6 | Web integration: `Mono`/`Flux` handlers, SSE | End-to-end SSE test; client disconnect cancels upstream |
| 7 | Request-body streaming and response backpressure | Slow-client test stays under the memory budget |
| 8 | Data/transaction integration and experimental shared-port topology | Transaction survives scheduler hops; shared-port mode behind a flag |
| 9 | Hardening, docs, benchmarks, release | Definition of done met |

## Appendix B: Risk Register

| Risk | Impact | Mitigation |
|---|---|---|
| Reinventing `Stream` with worse semantics | Adoption failure | Adapters are first-class; benchmark against plain `Stream`; drop operators that add no value |
| Backpressure at `HttpResponse` is approximate | Memory growth with slow clients | Watermarks + `flush()`, bounded buffers, stress test, documented limits |
| Worker isolates cannot share Pods | Duplicated state in shared-port mode | Ship Topology A first; keep shared-port experimental; document per-worker pools |
| Non-sendable closures sent to workers | Runtime failures | Static sendability validation, clear errors, examples of top-level entry points |
| Cancellation leaks | Memory and CPU leaks | `SubscriptionRegistry`, `@PreDestroy`, leak tests in CI |
| Zone/context overhead | Latency regression | Explicit `Context` by default; `Zone` only at the web boundary; benchmark both |
| Hot reload leaves subscriptions alive | Development-mode leaks | Registry disposes on `HotReloadEvent`; reload test in the tools suite |
| Operator surface creep | Never ships | v1 catalogue is closed; new operators need a use case and tests |
| Blocking code still blocks an isolate | Latency spikes | Admission control plus explicit, registered isolate tasks; document the transfer boundary |

## Appendix C: Open Decisions

| Decision | Options | Recommendation |
|---|---|---|
| Package location | `packages/` vs `libraries/` | `packages/jetleaf_reactor` |
| API shape | `Mono` + `Flux` vs `Flux` only | Both: `Mono` carries intent and enables `204`/`404` semantics |
| Default web mode | On by default vs `@EnableReactor` opt-in | Opt-in for v1, default after benchmarks |
| Web adapter location | In `jetleaf_web` vs `jetleaf_reactor_web` | `jetleaf_web` for v1; split if layering becomes awkward |
| Worker topology | Single listener + pool vs shared port | Single listener + pool first; shared port experimental |
| Sink overflow default | `error` vs `drop` vs `latest` | `error`; lossy behaviour is explicit opt-in |
