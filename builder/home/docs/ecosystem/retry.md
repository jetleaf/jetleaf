---
title: Retry
description: Wrap flaky operations with @Retryable, exponential and fixed backoff, exception filters, listeners, and @Recover fallbacks.
---

# Retry

`jetleaf_retry` adds declarative resilience to pod methods. Annotate a method with `@Retryable` to retry failed calls according to a backoff policy; annotate a companion method with `@Recover` to supply fallback behavior when attempts are exhausted.

## How an attempt is retried

1. The proxied method is called. Statistics count a start and `RetryListener.onOpen` runs.
2. On success, the value is returned, success is counted and `onClose(context, null)` runs.
3. On an `Exception`, it is registered in the context and `onError` runs. `noRetryFor` wins over `retryFor`, and a type in neither list is not retried.
4. The retry policy decides whether an attempt remains (`canRetry`).
5. If it does, the backoff policy computes the delay, with jitter when `random` is true, and the loop waits before retrying.
6. After the loop, an exhaustion is counted. If a matching `@Recover` exists it runs and its value is returned; otherwise `RetryExhaustedException` is thrown, with the last failure as `cause` and the context attached.

A Dart `Error` is not an `Exception`: the executor only catches `Exception`, so an `Error` bypasses the retry loop and is rethrown (the annotation path wraps it as `IllegalStateException` first). Recovery runs not only on exhaustion but also when the failure is not retryable at all.

## Idempotency

Retrying is only safe when repeating the operation is safe. `GET`, `PUT` and `DELETE` are idempotent by contract. `POST` usually is not.

If you retry a `POST`, give the request an idempotency key the server honors, or move the retry inside the operation so the side effect happens once.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_retry: ^2.1.0
```

```dart
import 'package:jetleaf_retry/jetleaf_retry.dart';
```

The package is auto-configured when present. Annotation metadata for `@Retryable` and `@Recover` methods is generated during `jl build`.

## `@Retryable`

```dart title="lib/directory_client.dart"
@Service()
@RequiredAll()
class DirectoryClient {
  final RestClient _rest;

  DirectoryClient(this._rest);

  @Retryable(
    maxAttempts: 4,
    backoff: Backoff(
      delay: 200,
      multiplier: 2.0,
      maxDelay: 5000,
      random: true,
    ),
    retryFor: [TimeoutException, SocketException],
    label: 'directory-lookup',
  )
  Future<DirectoryUser> lookup(String id) async {
    final user = await _rest
        .get()
        .uri('https://directory.internal/api/users/{id}', variables: {'id': id})
        .execute((response) async {
          final text = await response.getBody().readAsString();
          return DirectoryUser.fromJson(jsonDecode(text));
        });
    return user!;
  }

  @Recover(label: 'directory-lookup')
  Future<DirectoryUser> lookupFallback(Exception error, String id) async {
    return DirectoryUser.unknown(id);
  }
}
```

| Attribute | Default | Meaning |
| --- | --- | --- |
| `maxAttempts` | `3` | Total number of attempts including the first call. |
| `backoff` | `const Backoff()` | Backoff configuration between attempts. |
| `retryFor` | `const []` | Types to retry. List the transient exception types explicitly; exceptions not covered are not retried. |
| `noRetryFor` | `const []` | Types that must never be retried. |
| `label` | `null` | Identifier linking the method to its `@Recover` fallback. |
| `listeners` | `const []` | Retry listener objects that observe attempts and exhaustion. |

### Backoff

`Backoff` configures the delay between attempts:

| Field | Default | Description |
| --- | --- | --- |
| `delay` | `1000` | Initial delay in milliseconds. |
| `multiplier` | `2.0` | Factor applied to the delay after each attempt. |
| `maxDelay` | `30000` | Upper bound for any delay, in milliseconds. |
| `random` | `false` | Adds ±25% jitter. Only `ExponentialBackoffPolicy` honors it; `FixedBackoffPolicy` uses `delay` alone. |

Examples:

```dart
// Exponential: 200ms, 400ms, 800ms, ... capped at 5s
Backoff(delay: 200, multiplier: 2.0, maxDelay: 5000)

// Constant delay: 500ms every time
Backoff(delay: 500, multiplier: 1.0, maxDelay: 500)

// Exponential with jitter for distributed clients
Backoff(delay: 300, multiplier: 2.0, maxDelay: 10000, random: true)
```

### Choosing what to retry

Retry only failures that are likely to be transient. A retried call should be safe to repeat, or the downstream operation should be idempotent.

- Retry connection resets, timeouts, and `503`/`429` responses.
- Do not retry validation errors, authorization failures, or deterministic `4xx` errors.
- List specific types in `retryFor` and exclusions in `noRetryFor`. When a type matches both, `noRetryFor` wins.
- Always set `retryFor` to the transient failures you expect; leaving it empty does not classify exceptions as retryable.

## `@Recover`

A recovery method runs after the retry loop ends, whether attempts were exhausted or the failure was never retryable. Link it to the retryable method with a matching `label`:

```dart title="lib/directory_client.dart"
@Recover(label: 'directory-lookup')
Future<DirectoryUser> lookupFallback(Exception error, String id) async {
  return DirectoryUser.unknown(id);
}
```

Matching rules:

- A labeled `@Retryable` matches only a `@Recover` with the same label. An unlabeled `@Retryable` matches only an unlabeled `@Recover`.
- The recovery method must be on the same class, return a type assignable to the retryable method's return type, and take at least one parameter assignable from `Exception`/`Error`.
- The first parameter receives the last failure. The remaining parameters receive the original positional arguments, and the original named arguments are passed by name, so the recovery signature must accept all of them.
- Only the first matching recovery method is used; there is no specificity ordering.

Without `@Recover`, the caller receives `RetryExhaustedException`, whose `cause` is the last failure and whose `context` has the attempt count. Catch that type, not the original exception.

Recovery is for graceful degradation: returning cached or partial data, logging, or converting the failure to a domain error. If callers must know the operation failed, let the exception propagate instead.

## Listeners and events

The package defines a retry event and listener contracts so observability can be attached without changing business code:

| Type | Role |
| --- | --- |
| `RetryListener` | Callbacks `onOpen`, `onRetry`, `onError` and `onClose`. Implementations must be thread-safe. |
| `RetryEvent` / `InvocationRetryEvent` | An application event wrapping the `MethodInvocation`, published before each attempt by the annotation path. |
| `RetryStatistics` / `InMemoryStatistics` | Track started, succeeded, exhausted and recovered counts. |
| `RetryCallback` / `RecoveryCallback` | Interfaces with `execute(context)` / `recover(context)`; `RetryCallback` also requires `setApplicationEventBus`. |
| `RetryContext` / `SimpleRetryContext` | Attempt count (starting at 0), last exception, attributes and a name. |
| `RetryExecutor` / `DefaultRetryExecutor` | Executes a callback under a retry policy, backoff policy, listeners and statistics. |
| `RetryPolicy` / `SimpleRetryPolicy` | Decides whether another attempt is allowed and whether an exception is retryable. |
| `BackoffPolicy` / `FixedBackoffPolicy` / `ExponentialBackoffPolicy` | Compute inter-attempt delays. |

Pass listener instances to `@Retryable(listeners: [...])` or use `DefaultRetryExecutor` directly for retry logic outside annotated methods:

```dart title="lib/fetch_directory_user.dart"
final class FetchDirectoryUser implements RetryCallback<DirectoryUser> {
  FetchDirectoryUser(this.client, this.id);

  final RestClient client;
  final String id;

  @override
  Future<DirectoryUser> execute(RetryContext context) async {
    final user = await client
        .get()
        .uri('https://directory.internal/api/users/{id}', variables: {'id': id})
        .execute((response) async {
          final text = await response.getBody().readAsString();
          return DirectoryUser.fromJson(jsonDecode(text));
        });
    return user!;
  }

  @override
  void setApplicationEventBus(ApplicationEventBus eventBus) {}
}

final executor = DefaultRetryExecutor()
  ..withRetryPolicy(
    SimpleRetryPolicy().retryable(
      const Retryable(maxAttempts: 3, retryFor: [TimeoutException]),
    ),
  )
  ..withBackoffPolicy(FixedBackoffPolicy().backoff(const Backoff(delay: 200)))
  ..withStatistics(InMemoryStatistics());

final result = await executor.execute(
  FetchDirectoryUser(client, id),
  null,
  SimpleRetryContext('directory-lookup'),
);
```

Annotated methods remain the recommended default because the annotation supplies the retry policy, backoff parameters, exception filters, and recovery wiring automatically.

## Retry budgets

`(maxAttempts - 1)` times the maximum delay is the worst-case added latency, because only `maxAttempts - 1` retries can happen. Keep that budget below the caller's own timeout, or the request will time out while the retry loop is still sleeping.

With many concurrent clients, random jitter prevents synchronized retries and a retry storm against a struggling dependency.

## How interception works

1. `jl build` generates the proxies and metadata.
2. At startup `AnnotationAwareRetryFactory` scans pod classes for methods with a direct `@Retryable` and registers a `RetryDefinition` (method, annotation, listeners).
3. On a call, the proxy enters `ExecutableRetryFactory.aroundInvocation`, which looks up the definition, creates a `SimpleRetryContext`, configures the policy and backoff from the annotation, resolves listeners and a matching `@Recover`, and runs `DefaultRetryExecutor`.
4. The invocation is adapted to a `RetryCallback` and executed.

Only direct annotations on methods of proxied pods are seen. A meta-annotation, an inherited annotation, or a self-invocation has no effect.

## Concurrency and async

- `execute` is async and awaits `FutureOr`, so synchronous and asynchronous callbacks both work. Backoff waits with `Future.delayed`.
- The executor, policy and backoff obtained from the factory are shared across annotated methods, and each invocation mutates them from its annotation. Concurrent calls with different `@Retryable` settings can race.
- `RetryListener` implementations must be thread-safe. `SimpleRetryContext` and `InMemoryStatistics` are explicitly not.
- `InMemoryStatistics.incrementStarted(count)` ignores the optional count and increments by one.

## Auto-configuration

`RetryAutoConfiguration` registers the factory, executor, policy, statistics and both backoff policies as pods, all conditional on missing pods, so your own definitions win. The property `jetleaf.backoff.policy` selects `exponential` (the default and primary policy) or `fixed` for the default backoff.

## Combining with other features

- **REST client**: retry around a `RestClient` call is the most common use. Keep the request idempotent when retrying non-GET methods.
- **Scheduling**: retry a failing step inside a scheduled job so a transient outage does not skip an entire interval.
- **Transactions**: be careful retrying inside an active transaction. If the whole transactional unit should be retried, place `@Retryable` on the method that starts the transaction, not on a helper that joins it.
- **Timeouts**: always set connection timeouts on `RestConfig` or the underlying client so one attempt cannot block forever.

## When retry disappoints

| Symptom | Cause | Fix |
| --- | --- | --- |
| It never retries | `retryFor` is empty or names the wrong type | List the transient exceptions explicitly |
| It retries a validation error | `retryFor` is too broad | Narrow it or add `noRetryFor` |
| Duplicate side effects | A non-idempotent call was retried | Add an idempotency key |
| The request times out before the retries finish | The retry budget exceeds the caller's timeout | Lower attempts or delays |
| `@Recover` is never called | The label does not match | Use the same label |
| The fallback throws | Recovery is not safe | Handle the failure inside it |
| A retry storm hits the dependency | No jitter | Set `random: true` |
