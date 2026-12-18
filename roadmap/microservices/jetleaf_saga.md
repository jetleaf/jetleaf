# `jetleaf_saga`: Architectural Specification & Implementation Roadmap

> **Saga Orchestration, Compensation and Durable State for Distributed Workflows in Dart**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_saga`  
> Depends on: `jetleaf_messaging`, `jetleaf_data`, `jetleaf_core`  
> Architectural Benchmark: Saga pattern (orchestration and choreography)

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_saga` coordinates multi-service business transactions that cannot use a single ACID transaction. Each step has an action and a compensation; a durable log records progress so a saga can resume after a crash.
- **Durable Execution Log**: step boundaries are persisted before and after the action.
- **Forward and Reverse Recovery**: a crashed saga resumes forward or keeps compensating.
- **Explicit Compensation**: compensations run in reverse completion order.
- **Idempotent Steps by Contract**: the key is `sagaId + stepName`, forwarded to participants.
- **Isolate-Safe**: the repository is the only source of truth; isolates share no memory.

### 1.2 Separation of Concerns & DRY Principles
```
┌────────────────────────────────────────────────────────────────────────┐
│                    APPLICATION / DOMAIN SERVICES                      │
│       OrderService, InventoryClient, PaymentClient (participants)     │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│              SAGA DEFINITION + ORCHESTRATION LAYER                    │
│   SagaDefinition │ SagaStep │ SagaContext │ Forward │ Compensate       │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                DURABLE STATE, MESSAGING & OBSERVABILITY                │
│   SagaRepository (memory | SQL) │ Choreography │ Recovery │ Actuator  │
└────────────────────────────────────────────────────────────────────────┘
```

Each layer depends only on the layer below it: a step never knows how state is persisted, a repository never knows how steps are retried. The orchestrator composes them, so the same engine runs against the in-memory repository in tests and SQL in production.

### 1.3 Non-Goals
- Distributed transactions (two-phase commit or XA participants).
- A workflow designer UI.
- Long-running human approvals in v1: `manual` raises an alert, not an approval inbox.
- Exactly-once execution of business actions: at-least-once with idempotency keys, consistency window documented.
- Sharing in-memory saga state between isolates.

---

## 2. Package File Structure (`packages/jetleaf_saga`)

```text
packages/jetleaf_saga/
├── pubspec.yaml
├── lib/
│   ├── jetleaf_saga.dart              # Root barrel; hides the @SagaStep annotation
│   └── src/
│       ├── core/                      # SagaContext, SagaStep, SagaState, SagaResult
│       │   ├── saga_context.dart
│       │   ├── saga_definition.dart
│       │   ├── saga_state.dart
│       │   └── exceptions.dart
│       ├── orchestrator/              # Execution engine
│       │   ├── saga_orchestrator.dart
│       │   ├── default_saga_orchestrator.dart
│       │   ├── compensation_engine.dart
│       │   └── saga_recovery_service.dart
│       ├── repository/                # Durable state
│       │   ├── saga_repository.dart
│       │   ├── in_memory_saga_repository.dart
│       │   └── sql_saga_repository.dart
│       ├── annotation/
│       │   └── saga_annotations.dart   # @EnableSaga, @Saga, @SagaStep, @Compensate
│       ├── messaging/
│       │   └── choreography_bridge.dart
│       ├── config/
│       │   └── saga_properties.dart
│       └── config/
│           └── saga_properties.dart
└── test/
    ├── orchestrator/
    │   ├── forward_execution_test.dart
    │   ├── compensation_test.dart
    │   └── recovery_test.dart
    ├── repository/
    │   └── sql_saga_repository_test.dart
    └── integration/
        └── crash_resume_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Saga Context

```dart
final class SagaContext {
  final String sagaId;
  final Map<String, Object?> data;
  final Map<String, Object?> stepResults;
  const SagaContext({required this.sagaId, this.data = const {}, this.stepResults = const {}});

  Object? get(String key) => data[key] ?? stepResults[key]; // input first, then results
  T require<T>(String key) => get(key) as T;
  SagaContext withResult(String stepName, Object? result) =>
      SagaContext(sagaId: sagaId, data: data, stepResults: {...stepResults, stepName: result});

  /// Forwarded to participants as an idempotency header.
  String idempotencyKeyFor(String stepName) => '$sagaId:$stepName';
}
```

### 3.2 Steps, Definitions and Status

```dart
final class SagaStep {
  final String name;
  final Future<Object?> Function(SagaContext) action;
  final Future<void> Function(SagaContext) compensation;
  final Duration timeout;
  const SagaStep({required this.name, required this.action, required this.compensation,
      this.timeout = const Duration(seconds: 30)});
}

final class SagaDefinition {
  final String name;
  final List<SagaStep> steps;
  const SagaDefinition({required this.name, required this.steps});
}

enum SagaStatus { started, completed, compensating, compensated, failed, manual }
```

`SagaStatus` exposes `isTerminal` and `needsRecovery`. `SagaState` is immutable and persisted with `id`, `definition`, `status`, `currentStep`, `compensationIndex` (steps still to compensate), `context`, `version` (optimistic lock), `lastError` and `updatedAt`. `SagaResult` carries `sagaId`, terminal `status`, an optional `result` and the `failure` that triggered compensation.

### 3.3 Annotations and Exceptions

```dart
@Target({TargetKind.classType})
final class Saga extends ReflectableAnnotation {
  final String? name;
  const Saga({this.name});
}

/// Exposed as [SagaStepAnnotation]: the execution type owns the name.
@Target({TargetKind.method})
final class SagaStep extends ReflectableAnnotation {
  final int? order;
  const SagaStep({this.order});
}

typedef SagaStepAnnotation = SagaStep;

sealed class SagaException implements Exception {
  final String sagaId;
  final String message;
  const SagaException(this.sagaId, this.message);
}

final class SagaStepFailedException extends SagaException {
  SagaStepFailedException(String sagaId, String step, Object cause)
      : super(sagaId, 'Step "$step" failed: $cause');
}
```

`@EnableSaga` activates the module and `@Compensate(forStep: ...)` pairs a compensation method with its action. `SagaCompensationException`, `SagaTimeoutException`, `SagaOptimisticLockException` and `SagaNotFoundException` complete the sealed hierarchy.

---

## 4. Abstraction Hierarchy

```dart
abstract interface class SagaOrchestrator {
  Future<SagaResult> execute(SagaDefinition definition, SagaContext context);
  Future<SagaResult> resume(String sagaId);
}

abstract interface class SagaRepository {
  Future<void> save(SagaState state);
  Future<SagaState?> find(String sagaId);
  Future<List<SagaState>> findIncomplete();
  Future<bool> tryClaim(String sagaId, Duration lease); // one recovery worker wins
  Future<void> release(String sagaId);
}

abstract interface class SagaStepInvoker {
  Future<Object?> invoke(SagaStep step, SagaContext context);
}

/// AOT-safe JSON conversion, no mirrors.
abstract interface class SagaStateCodec {
  String encode(Map<String, Object?> context);
  Map<String, Object?> decode(String payload);
}

final class SagaResult {
  final String sagaId;
  final SagaStatus status;
  final Object? result;
  final Object? failure;
  const SagaResult({required this.sagaId, required this.status, this.result, this.failure});
  bool get isSuccess => status == SagaStatus.completed;
}
```

---

## 5. Orchestration & Compensation Engine

### 5.1 State Machine

```text
              ┌───────────┐
  execute ───▶│  STARTED  │────── all steps ok ──────▶ ┌───────────┐
              └─────┬─────┘                            │ COMPLETED │
                    │ step failed                      └───────────┘
                    ▼
              ┌──────────────┐── all compensations ok ──▶ ┌─────────────┐
              │ COMPENSATING │                           │ COMPENSATED │
              └──────┬───────┘                           └─────────────┘
                     │ exhausted
                     ▼
               ┌───────────┐
               │  MANUAL   │
               └───────────┘
```

### 5.2 Forward Execution

```dart
Future<SagaResult> _run(SagaDefinition definition, SagaContext context, SagaState state) async {
  var current = state;
  var working = context;
  for (var index = current.currentStep; index < definition.steps.length; index++) {
    final step = definition.steps[index];
    current = current.copyWith(currentStep: index, updatedAt: DateTime.now());
    await _repository.save(current); // write-ahead: the step may now run
    try {
      final result = await _invoker.invoke(step, working);
      working = working.withResult(step.name, result);
      current = current.copyWith(currentStep: index + 1, context: working.toJson(),
          updatedAt: DateTime.now());
      await _repository.save(current); // checkpoint: the step is done
    } catch (error, stackTrace) {
      return _compensation.run(definition, working, current, error, stackTrace);
    }
  }

  current = current.copyWith(status: SagaStatus.completed, updatedAt: DateTime.now());
  await _repository.save(current);
  return SagaResult(sagaId: current.id, status: SagaStatus.completed);
}
```

`resume(sagaId)` loads the state, returns terminal results unchanged, hands `compensating` sagas to the compensation engine, and otherwise restarts the loop at `currentStep`.

### 5.3 Compensation

```dart
Future<SagaResult> _drain(SagaDefinition definition, SagaContext context, SagaState state) async {
  var current = state;

  while (current.compensationIndex > 0) {
    final step = definition.steps[current.compensationIndex - 1];
    var attempt = 0;
    while (true) {
      try {
        await step.compensation(context);
        break;
      } catch (error) {
        if (++attempt >= _maxAttempts) {
          current = current.copyWith(status: SagaStatus.manual, lastError: '$error');
          await _repository.save(current);
          return SagaResult(sagaId: current.id, status: SagaStatus.manual);
        }
        await Future.delayed(_retryPolicy.delayFor(attempt));
      }
    }
    current = current.copyWith(compensationIndex: current.compensationIndex - 1);
    await _repository.save(current);
  }

  final status = current.currentStep == 0 ? SagaStatus.failed : SagaStatus.compensated;
  await _repository.save(current.copyWith(status: status));
  return SagaResult(sagaId: current.id, status: status);
}
```

Because `compensationIndex` is persisted after every successful compensation, resuming a compensating saga never undoes a step twice.

### 5.4 Retry, Timeout and Idempotency

Retry and timeout are decorators around `SagaStepInvoker` (`RetryingSagaStepInvoker`, `TimeoutSagaStepInvoker`), so action and compensation policies stay independent and no subclassing is needed. `ExponentialRetryPolicy` computes `initialDelay * multiplier^(attempt-1)` capped at `maxDelay`. A step that calls another service forwards `context.idempotencyKeyFor(step.name)` as an `Idempotency-Key` header (HTTP) or `jl_idempotency_key` metadata (gRPC), so an at-least-once retry is deduplicated by the participant.

### 5.5 Behavioural Rules

1. Before each step the index and status are persisted; after the step its result is persisted. A crash replays at most one step.
2. Steps are retried by policy and must be idempotent keyed by `sagaId + stepName`.
3. On failure the orchestrator enters `compensating` and runs compensations in reverse order for completed steps only.
4. Compensation failures retry with backoff; exhaustion moves the saga to `manual` and raises an alert.
5. `resume(sagaId)` continues from persisted state after a crash, forward or compensating.
6. Timeouts are per step and per saga; a timed-out step is a failure.
7. Orchestration is the v1 model; choreography through messaging is an optional later mode.
8. A saga is **not** a distributed transaction: the consistency window and idempotency keys are documented per saga.
9. Isolates share no memory: a recovery worker resumes through the repository, never through in-process state.
10. Delivery is at-least-once; the framework supplies the key, the participant enforces idempotency.

---

## 6. Persistence & Transport Architecture

### 6.1 Repository Backends

`InMemorySagaRepository` is an isolate-local `Map` (tests and single-isolate tools) implementing the same contract, leases included. `SqlSagaRepository` persists through `jetleaf_data` in a `jetleaf_saga` table keyed by `id`, with `status`, `current_step`, `compensation_index`, `context`, `version`, `lease_until` and `updated_at` columns.

Saves are optimistic: `UPDATE ... SET version = version + 1 WHERE id = ? AND version = ?`; zero rows with a non-zero version throws `SagaOptimisticLockException`, while version `0` falls through to `INSERT`.

### 6.2 Messaging, Recovery and AOT

Choreography events are at-least-once messages, correlated by `jl_saga_id` and deduplicated by `jl_idempotency_key`. `SagaRecoveryService.scan()` iterates incomplete sagas, filters by `shouldRecover`, calls `tryClaim(id, leaseFor(state))`, then `resume(id)`; a failed resume releases the lease. The task runs on the Jetleaf scheduler in every instance, and the lease makes that safe. The default `JsonSagaStateCodec` is JSON only, no mirrors, and therefore AOT-safe; `dart:mirrors` is never used.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Data | `SagaRepository` persisted through `jetleaf_data` |
| Messaging | Optional choreography events and step invocations |
| Scheduling | Recovery task scans incomplete sagas |
| Actuator | Active, completed, compensated, manual, oldest active saga |
| Tracing | One trace per saga, child spans per step and compensation |
| Security | Saga context may carry the caller identity; steps re-authorize |
| Lifecycle | Recovery starts on `ContextStartedEvent`, stops on `ContextClosedEvent` |

```yaml
jetleaf:
  saga:
    enabled: true
    repository: sql            # memory | sql
    default-timeout: 30s
    max-step-retries: 3
    compensation-retries: 5
    recovery:
      enabled: true
      interval: 30s
      stale-threshold: 5m
      lease-duration: 1m
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class SagaConfig {
  @Pod()
  SagaRepository sagaRepository(JlSagaDao dao) => SqlSagaRepository(dao);

  @Pod()
  SagaStep inventoryStep(InventoryClient inventory) => SagaStep(
        name: 'reserve-inventory',
        action: (context) => inventory.reserve(
          context.require<String>('orderId'),
          idempotencyKey: context.idempotencyKeyFor('reserve-inventory'),
        ),
        compensation: (context) => inventory.release(context.require<String>('orderId')),
      );

  @Pod()
  SagaStateCodec sagaStateCodec() => JsonSagaStateCodec();
}
```

Declaring a Pod of any of these types replaces the default because the defaults are declared with `@ConditionalOnMissingPod`.

---

## 9. Verification & Testing Strategy

1. **Forward Path**: A three-step saga completes; each step result is in the context; the repository saw one write-ahead record and one checkpoint per step.
2. **Compensation Prefix**: A failure at each step index compensates exactly the completed prefix in reverse order, never the failed or later steps.
3. **Compensation Exhaustion**: A compensation that always throws ends in `manual`, not an infinite loop, and increments the manual metric.
4. **Crash/Resume**: Kill the isolate between action and checkpoint; resume replays the step; a fake participant records one business effect because the idempotency key is honoured.
5. **Resume Compensating**: Crash during compensation; resume continues from `compensationIndex` without re-running undone steps.
6. **Concurrent Recovery**: Two workers scanning the same stale saga run it once because only one `tryClaim` succeeds.
7. **Optimistic Locking**: Two saves of the same version: the second throws.
8. **Codec Round-Trip**: `SagaContext` and `SagaState` survive JSON encode/decode; non-JSON values are rejected.

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Domain model + in-memory repository + orchestrator | Success and compensation tests green |
| 2 | SQL repository + resume | Crash/restart tests green |
| 3 | Recovery, metrics, messaging hooks | Stale saga recovery proven |

Risks: non-idempotent steps → enforced keys and docs; compensation cannot always undo → `manual` state and alarms; long-running sagas → timeouts and recovery; state growth → retention; concurrent recovery → leases; at-least-once replay → idempotent participants.
