# `jetleaf_resilience`

> **Circuit breaker, bulkhead, time limiter and retry composition**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_resilience`  
> Depends on: `jetleaf_retry`, `jetleaf_resource`, `jetleaf_reactor` (optional), `jetleaf_core`  
> Benchmark: Resilience4j

---

## 1. Executive Summary & Core Philosophy

### 1.1 Objective

`jetleaf_resilience` protects a service from its dependencies and itself. It supplies the missing fault-tolerance primitives on top of `jetleaf_retry` (retry/backoff) and `jetleaf_resource` (rate limiting):

- **Circuit breaker** with `CLOSED`/`OPEN`/`HALF_OPEN`, sliding windows, failure-rate and slow-call thresholds.
- **Bulkhead** with a bounded concurrency semaphore.
- **Time limiter** that cancels (or detaches from) work exceeding a deadline.
- **Composition** with a documented order and per-annotation overrides.

Every primitive wraps a `Future<T> Function()` and returns a `Future<T>`. Nothing here knows about HTTP, a database driver or a broker, so the same breaker protects a repository call, a publisher and an outbound request, and is tested without any of them.

### 1.2 Separation of Concerns & DRY Principles

```
┌──────────────────────────────────────────────────────────────────────┐
│                     APPLICATION SERVICE LAYER                        │
│       @CircuitBreaker @Bulkhead @TimeLimiter annotated methods        │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                    RESILIENCE AOP INTERCEPTOR                        │
│   Annotation metadata │ Named instance resolution │ Policy assembly  │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                 RESILIENCE REGISTRY (one per isolate)                │
│    CircuitBreaker │ Bulkhead │ TimeLimiter │ Named configuration     │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                      COMPOSITION PIPELINE                            │
│  RateLimit → Retry → CircuitBreaker → Bulkhead → TimeLimiter → Call  │
└─────────────────────────────────┬────────────────────────────────────┘
```

The interceptor understands annotations, not window arithmetic. The registry owns names, not routes. Each decorator implements exactly one concern: the breaker never retries, the bulkhead never measures time, the time limiter never judges an outcome. Retry and rate limiting are delegated to `jetleaf_retry` and `jetleaf_resource` so each policy exists once. Annotated methods, programmatic calls and tests resolve the same named instance and run the same pipeline.

### 1.3 Non-Goals

- Distributed breaker state by default; a breaker is local until a store is configured.
- Chaos engineering, fault injection or traffic shadowing.
- Admission control at the server boundary (connection limits, load shedding).
- Sharing state between isolates: Dart isolates share no memory.
- Cancelling arbitrary futures: a `Future` is not cancellable, so the limiter only detaches the caller.
- Reimplementing retry, backoff or rate-limit algorithms.

---

## 2. Package File Structure (`packages/jetleaf_resilience`)

```text
packages/jetleaf_resilience/
├── pubspec.yaml
├── lib/
│   ├── jetleaf_resilience.dart
│   └── src/
│       ├── core/        # policy, registry, decorators, exceptions
│       ├── circuit/     # state machine, windows, store, events
│       ├── bulkhead/    # semaphore bulkhead
│       ├── timelimiter/ # deadline wrapper
│       ├── annotation/  # @CircuitBreaker, @Bulkhead, @TimeLimiter
│       ├── config/      # ResilienceProperties
│       ├── metrics/     # calls, failures, rejections
│       └── health/      # circuit health indicator
└── test/
    ├── circuit/
    │   ├── state_machine_test.dart
    │   └── sliding_window_test.dart
    ├── bulkhead/
    │   └── semaphore_bulkhead_test.dart
    ├── timelimiter/
    │   └── time_limiter_test.dart
    └── core/
        └── composition_order_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Circuit State & Configuration

```dart
enum CircuitState { closed, open, halfOpen }

/// How outcomes are aggregated: a ring of N calls, or N seconds of buckets.
enum SlidingWindowType { countBased, timeBased }

final class CircuitBreakerConfig {
  final int slidingWindowSize;
  final int minimumCalls;
  final double failureRateThreshold;
  final double slowCallRateThreshold;
  final Duration slowCallDuration;
  final Duration openDuration;
  final int halfOpenPermits;
  final SlidingWindowType slidingWindowType;

  const CircuitBreakerConfig({
    this.slidingWindowSize = 100, this.minimumCalls = 20,
    this.failureRateThreshold = 0.5, this.slowCallRateThreshold = 0.5,
    this.slowCallDuration = const Duration(seconds: 2),
    this.openDuration = const Duration(seconds: 30),
    this.halfOpenPermits = 5,
    this.slidingWindowType = SlidingWindowType.countBased,
  });
}
```

Thresholds are fractions in `[0, 1]`, not percentages. Out-of-range values fail configuration binding rather than being silently clamped.

### 3.2 Bulkhead, Time Limiter & Annotations

```dart
final class BulkheadConfig {
  final int maxConcurrentCalls;
  final int maxQueueSize;         // 0 = reject immediately
  final Duration maxWaitDuration; // 0 = do not wait
  const BulkheadConfig({
    this.maxConcurrentCalls = 25, this.maxQueueSize = 0,
    this.maxWaitDuration = Duration.zero,
  });
}

@Target({TargetKind.method})
final class CircuitBreakerAnnotation extends ReflectableAnnotation {
  final String name;
  final CircuitBreakerConfig? config;
  const CircuitBreakerAnnotation(this.name, {this.config});

  @override
  Type get annotationType => CircuitBreakerAnnotation;
}

// @Bulkhead(name, {BulkheadConfig? config}) and @TimeLimiter(name, {Duration? timeout})
// follow the same pattern, as does @EnableResilience on a configuration class.
```

Several annotations on one method are collected into one `ResiliencePolicy` and executed in the configured composition order, never in declaration order.

### 3.3 Exceptions

```dart
sealed class ResilienceException implements Exception {
  final String message;
  const ResilienceException(this.message);
  @override
  String toString() => '$runtimeType: $message';
}

final class CircuitOpenException extends ResilienceException {
  final String circuitName;
  const CircuitOpenException(this.circuitName)
      : super('Circuit "$circuitName" is open; the call was not permitted.');
}

final class BulkheadFullException extends ResilienceException {
  final String bulkheadName;
  const BulkheadFullException(this.bulkheadName)
      : super('Bulkhead "$bulkheadName" is saturated.');
}

/// A TimeoutException subtype, so standard catches keep working.
final class TimeLimitExceededException extends TimeoutException {
  const TimeLimitExceededException(super.message, super.duration);
}
```

---

## 4. Abstraction Hierarchy

```dart
abstract interface class CircuitBreaker {
  CircuitState get state;
  Future<T> execute<T>(Future<T> Function() action);
  void reset();
}

abstract interface class Bulkhead {
  int get availablePermits;
  Future<T> execute<T>(Future<T> Function() action);
}

abstract interface class TimeLimiter {
  Future<T> execute<T>(Future<T> Function() action, Duration timeout);
}

/// One step of the pipeline; built-ins and user decorators share this contract.
abstract interface class ResilienceDecorator {
  String get id;
  Future<T> decorate<T>(Future<T> Function() next);
}
```

`execute` is not declared `async`: an implementation may run synchronously up to the first await, which is what lets a permit be acquired before the action starts rather than after a microtask. The optional cross-isolate `CircuitBreakerStore` uses keys of the form `jl:cb:{namespace}:{name}` and compare-and-set on a versioned snapshot.

---

## 5. Circuit Breaker, Bulkhead & Time Limiter Engines

### 5.1 Breaker State Machine

```
                 failureRate >= threshold
                 && totalCalls >= minimumCalls
  ┌─────────┐  ─────────────────────────────▶  ┌─────────┐
  │ CLOSED  │                                  │  OPEN   │
  └─────────┘  ◀─────────────────────────────  └─────────┘
       ▲          halfOpenPermits successes          │
       │                                          │ openDuration elapsed
       │                                          ▼
       │                                   ┌────────────┐
       └───────────────────────────────────│ HALF_OPEN  │
             halfOpenPermits successes     └────────────┘
                                                │ any failure
                                                └──────▶ OPEN (timer reset)
```

- `CLOSED → OPEN` when either rate crosses its threshold with at least `minimumCalls` recorded; `openedAt` is set and an event is published.
- `OPEN → HALF_OPEN` once `now - openedAt >= openDuration`.
- `HALF_OPEN` admits at most `halfOpenPermits` concurrent probes; one failure reopens the circuit and resets the timer, while enough successes close it and reset the window.

### 5.2 Sliding Windows

The count-based window is a ring buffer; eviction happens on write, so rates are O(1) and allocation-free.

```dart
enum CallOutcome { success, failure, slowSuccess }

final class CountBasedSlidingWindow {
  final int capacity;
  final List<CallOutcome?> _ring;
  int _cursor = 0, _size = 0, _failures = 0, _slowCalls = 0;

  CountBasedSlidingWindow(this.capacity)
      : _ring = List<CallOutcome?>.filled(capacity, null);

  double get failureRate => _size == 0 ? 0 : _failures / _size;

  void record(CallOutcome outcome) {
    final evicted = _ring[_cursor];
    if (evicted != null) {
      _size--;
      if (evicted == CallOutcome.failure) _failures--;
      if (evicted == CallOutcome.slowSuccess) _slowCalls--;
    }
    _ring[_cursor] = outcome;
    _cursor = (_cursor + 1) % capacity;
    _size++;
    if (outcome == CallOutcome.failure) _failures++;
    if (outcome == CallOutcome.slowSuccess) _slowCalls++;
  }
}
```

The time-based window keeps one bucket per second in a ring and discards buckets older than the window lazily on read, so a quiet dependency returns to a zero failure rate. Both implement `SlidingWindow`, and the breaker is agnostic to which it holds. A success longer than `slowCallDuration` is `slowSuccess`; a slow failure counts once, as a failure.

### 5.3 Permission & Outcome Algorithm

`execute` refreshes `OPEN → HALF_OPEN` when the open duration elapsed, then tries to acquire a permission: unlimited in `CLOSED`, none in `OPEN`, at most `halfOpenPermits` concurrent probes in `HALF_OPEN`. A rejected call increments the rejection metric and throws `CircuitOpenException`. An admitted call is timed; its outcome (success, failure, slow) is recorded in the window, the probe permit is released in `finally`, and the action's exception propagates unchanged.

### 5.4 Bulkhead Semaphore

`_acquire` takes a permit when `_inFlight < maxConcurrentCalls`; otherwise it enqueues a `Completer` while the queue is below `maxQueueSize`, or throws `BulkheadFullException`. With a positive `maxWaitDuration` the waiter's future is raced against a timeout that removes the waiter on expiry. `_release` runs in `finally`: it hands the permit directly to the oldest waiter, or decrements `_inFlight`. Handing over avoids a lost-permit window and a failing action never leaks one.

### 5.5 Time Limiter Semantics

The limiter races the action against a single `Timer` and completes a `Completer` with the first outcome. Dart futures cannot be cancelled. On timeout the caller receives a `TimeoutException`, the timer fires once, and the action's late result is ignored. The action keeps running, so a bulkhead permit it holds is released when the action finishes, not when the caller gives up: the bulkhead bounds real work, and the work is still real. Cooperative actions may accept a `CancellationToken` and stop early.

### 5.6 Behavioural Rules

1. Composition order is explicit and configurable: `rate limit → retry → circuit breaker → bulkhead → time limiter → action`.
2. The breaker's sliding window counts final outcomes (after retries), so a retried success is a success.
3. `OPEN` rejects immediately with `CircuitOpenException`; after `openDuration`, `HALF_OPEN` allows `halfOpenPermits` probes.
4. A half-open failure reopens the circuit and resets the open timer; enough successes close it and reset the window.
5. Slow calls count toward `slowCallRateThreshold` even when they succeed.
6. The bulkhead rejects when no permit is free (`BulkheadFullException`) rather than queueing without bound; an optional bounded queue is configurable.
7. The time limiter completes the caller with a `TimeoutException`; whether the underlying future is cancelled depends on whether it is cancellable, and that is documented.
8. State is per isolate by default. An `ExternalCircuitBreakerStore` (Redis/DB) is an opt-in for a shared view.
9. Every transition publishes an event and updates metrics.

---

## 6. Backend & Transport Architecture

**Isolate model.** Each server worker isolate owns its registry, windows, permits and timers, so `failureRateThreshold` is enforced per isolate, not per process: four workers may admit four times the configured probes. Actuator metrics are aggregated by the metrics registry. This is the honest default; a global view needs the store.

**External store protocol.** `jl:cb:{namespace}:{name}` holds a JSON snapshot with a TTL of at least four open durations. The breaker reads before a call with a short local cache, writes only on transitions and periodic counter flushes, and updates with compare-and-set on `version` (Redis `WATCH`/`MULTI` or Lua; SQL `UPDATE ... WHERE version = ?`). A CAS conflict refreshes the snapshot; the business call is never retried because of it. If the store is unavailable the breaker keeps working locally, never blocks a call on the network, and never silently flips to always-allow. Readers clamp the remaining open time to `[0, openDuration]` to tolerate clock skew.

**Events and Reactor.** `CircuitBreakerStateChangedEvent` goes to the local `ApplicationEventBus`, where tracing and metrics listeners consume it. With `jetleaf_reactor`, the same decorators wrap `Mono`/`Flux` through `defer` and `onErrorResume`, never by blocking a scheduler.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Retry | Reuses `jetleaf_retry` policies and backoff |
| Rate limit | Reuses `jetleaf_resource` rate limiting |
| Annotations | `@CircuitBreaker`, `@Bulkhead`, `@TimeLimiter` scanned by `jetleaf_tools` |
| Actuator | State, failure rate, slow-call rate, rejected calls, available permits |
| Tracing | Span attributes for state transitions and rejections |
| Reactor | Operators wrap publishers without blocking |

```yaml
jetleaf:
  resilience:
    circuit-breaker:
      default:
        sliding-window-size: 100
        minimum-calls: 20
        failure-rate-threshold: 0.5
        slow-call-rate-threshold: 0.5
        slow-call-duration: 2s
        open-duration: 30s
        half-open-permits: 5
      instances:
        payment-service:
          failure-rate-threshold: 0.6
          open-duration: 60s
    bulkhead:
      default:
        max-concurrent-calls: 25
        max-wait-duration: 0s
    time-limiter:
      default:
        timeout: 5s
    composition-order: [rateLimit, retry, circuitBreaker, bulkhead, timeLimiter]
```

Named instances inherit from `default` and override only declared keys. An annotation referencing an unknown instance fails at startup, not on first call.

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class ResilienceConfig {
  @Pod()
  CircuitBreakerStore circuitBreakerStore(RedisClient redis) =>
      RedisCircuitBreakerStore(redis);

  @Pod()
  CircuitBreakerEventPublisher eventPublisher(ApplicationEventBus bus) =>
      ApplicationEventCircuitBreakerPublisher(bus);

  @Pod()
  ResilienceDecorator tenantTagging() => const TenantTaggingDecorator('acme');
}
```

A decorator is any Pod implementing `ResilienceDecorator`. It is placed at the position its `id` occupies in `composition-order`, so inserting or replacing behaviour is configuration, not a fork. Zone values are per isolate and per async chain, so a tenant tag never leaks across requests.

---

## 9. Verification & Testing Strategy

1. **State machine transitions** with `fake_async`: `CLOSED → OPEN` exactly at the threshold, `OPEN → HALF_OPEN` after `openDuration`, `HALF_OPEN → CLOSED` after the probe successes, and `HALF_OPEN → OPEN` on a failed probe with the timer reset.
2. **Minimum calls gate**: ten failures in ten calls do not open a breaker with `minimumCalls: 20`.
3. **Sliding window arithmetic**: ring eviction, failure and slow rates, reset on close, and time-based bucket expiry in virtual time.
4. **Half-open permits**: only `halfOpenPermits` probes run concurrently; the rest receive `CircuitOpenException`.
5. **Bulkhead saturation**: permit count, bounded queue, `maxWaitDuration` expiry, and release after both success and failure.
6. **Time limiter**: the timeout fires once, a late result is ignored, errors propagate, and no timer remains pending.
7. **Composition order**: rate-limit rejections record no breaker outcome, a retried call records one final success, and bulkhead rejections are not breaker failures.
8. **External store**: CAS conflicts converge, stale snapshots refresh, and an unavailable store leaves local behaviour intact.
9. **Metrics and events**: one event per transition; counters equal executed, failed, slow and rejected calls.
10. **Concurrency stress**: 10,000 concurrent calls in one isolate with stable memory and no unbounded waiter growth.

### 9.1 Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Circuit breaker + registry | State machine tests green |
| 2 | Bulkhead + time limiter | Saturation and timeout tests green |
| 3 | Annotations + composition + metrics | End-to-end annotated service test green |

### 9.2 Risks

- **Hidden retry amplification** → composition order is explicit and retries sit outside the breaker.
- **Per-isolate state** → the external store is documented and degradation is tested.
- **Non-cancellable futures** → timeout semantics are documented; permits are released by the action.
- **Metric cardinality** → instance names are bounded and validated at startup.
