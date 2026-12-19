---
title: Retry
description: Wrap flaky operations with @Retryable, exponential and fixed backoff, exception filters, listeners, and @Recover fallbacks.
---

# Retry

`jetleaf_retry` adds declarative resilience to pod methods. Annotate a method with `@Retryable` to retry failed calls according to a backoff policy; annotate a companion method with `@Recover` to supply fallback behavior when attempts are exhausted.

## How an attempt is retried

1. The proxied method is called.
2. On success, the value is returned.
3. On a throwable, the exception is classified. `noRetryFor` wins over `retryFor`, and a type in neither list is not retried.
4. The retry policy decides whether an attempt remains.
5. The backoff policy computes the delay, with jitter when `random` is true.
6. Listeners and statistics observe the attempt.
7. On exhaustion, `@Recover` runs if a matching label exists. Otherwise the last exception is rethrown.

## Idempotency

Retrying is only safe when repeating the operation is safe. `GET`, `PUT` and `DELETE` are idempotent by contract. `POST` usually is not.

If you retry a `POST`, give the request an idempotency key the server honors, or move the retry inside the operation so the side effect happens once.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_retry: ^2.1.2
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
        .execute((response) async => DirectoryUser.fromJson(await response.json()));
    return user!;
  }

  @Recover(label: 'directory-lookup')
  Future<DirectoryUser> lookupFallback(Exception error, String id) async {
    return _cache.get(id) ?? DirectoryUser.unknown(id);
  }
}
```

| Attribute | Default | Meaning |
| --- | --- | --- |
| `maxAttempts` | `3` | Total number of attempts including the first call. |
| `backoff` | `const Backoff()` | Backoff configuration between attempts. |
| `retryFor` | `const []` | Types to retry. List the transient exception types explicitly; exceptions not covered are not retried. |
| `noRetryFor` | `const []` | Types that must never be retried. |
| `label` | `null` | Identifier linking the method to its `@Recover` fallback and event metadata. |
| `listeners` | `const []` | Retry listener objects that observe attempts and exhaustion. |

### Backoff

`Backoff` configures the delay between attempts:

| Field | Default | Description |
| --- | --- | --- |
| `delay` | `1000` | Initial delay in milliseconds. |
| `multiplier` | `2.0` | Factor applied to the delay after each attempt. |
| `maxDelay` | `30000` | Upper bound for any delay, in milliseconds. |
| `random` | `false` | Adds jitter to spread out retries from concurrent clients. |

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

A recovery method runs after the final attempt fails. Link it to the retryable method with the same `label`:

```dart title="lib/directory_client.dart"
@Recover(label: 'directory-lookup')
Future<DirectoryUser> lookupFallback(Exception error, String id) async {
  return _cache.get(id) ?? DirectoryUser.unknown(id);
}
```

- The first parameter receives the last failure (usually declared as `Exception` or the specific exception type).
- Remaining parameters, if any, correspond to the original method's arguments, allowing the fallback to compute a different result.
- A recovery method should return a value compatible with the retryable method's return type.
- Without `@Recover`, the final exception propagates to the caller.

Recovery is for graceful degradation: returning cached or partial data, logging, or converting the failure to a domain error. If callers must know the operation failed, let the exception propagate instead.

## Listeners and events

The package defines a retry event and listener contracts so observability can be attached without changing business code:

| Type | Role |
| --- | --- |
| `RetryListener` | Receives callbacks around retry attempts and on exhaustion. |
| `RetryEvent` | Event emitted as retry state changes. |
| `RetryStatistics` / `InMemoryStatistics` | Track attempt and outcome counts for diagnostics. |
| `RetryCallback` / `RecoveryCallback` | Functional callbacks for custom retry loops. |
| `RetryExecutor` / `DefaultRetryExecutor` | Executes a callback under a retry policy. |
| `RetryPolicy` / `SimpleRetryPolicy` | Decides whether another attempt is allowed. |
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
        .execute((response) async => DirectoryUser.fromJson(await response.json()));
    return user!;
  }
}

final executor = DefaultRetryExecutor()
  ..withRetryPolicy(SimpleRetryPolicy())
  ..withBackoffPolicy(FixedBackoffPolicy())
  ..withStatistics(InMemoryStatistics());

final result = await executor.execute(
  FetchDirectoryUser(client, id),
  null,
  SimpleRetryContext('directory-lookup'),
);
```

Annotated methods remain the recommended default because the annotation supplies the retry policy, backoff parameters, exception filters, and recovery wiring automatically.

## Retry budgets

`maxAttempts` times the maximum delay is the worst-case added latency. Keep that budget below the caller's own timeout, or the request will time out while the retry loop is still sleeping.

With many concurrent clients, random jitter prevents synchronized retries and a retry storm against a struggling dependency.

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
