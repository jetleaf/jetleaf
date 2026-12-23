<div align="center">

# jetleaf_retry

**Declarative retry and recovery for Jetleaf applications.**

[![pub package](https://img.shields.io/pub/v/jetleaf_retry.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_retry)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_retry` retries failed operations with configurable attempt limits and backoff, then optionally calls a recovery method. It offers the `@Retryable` and `@Recover` annotations for pod methods, plus a programmatic executor with pluggable retry policies, backoff policies, listeners, and statistics.

## Features

- **Declarative retries** — `@Retryable(maxAttempts:, backoff:, retryFor:, noRetryFor:, label:, listeners:)` and `@Recover(label:)` on methods.
- **Retry policies** — `RetryPolicy`, `SimpleRetryPolicy`, with per-exception include and exclude sets.
- **Backoff policies** — `FixedBackoffPolicy` and `ExponentialBackoffPolicy` (initial delay, multiplier, max delay, jitter).
- **Programmatic execution** — `RetryExecutor` / `DefaultRetryExecutor` with a fluent `withRetryPolicy` / `withBackoffPolicy` / `withStatistics` / `withListeners` configuration.
- **Recovery callbacks** — `RecoveryCallback<T>` runs when attempts are exhausted.
- **Listeners** — `RetryListener` hooks: `onOpen`, `onRetry`, `onError`, `onClose`.
- **Statistics** — `RetryStatistics` / `InMemoryStatistics` track started, successful, exhausted, and recovered operations.
- **Events** — `RetryEvent` for observability.
- **Auto-configuration** — `RetryAutoConfiguration` registers default policies and the annotation-aware factory.

## Installation

```yaml
dependencies:
  jetleaf_retry: ^2.1.0
```

```sh
dart pub get
```

```dart
import 'package:jetleaf_retry/jetleaf_retry.dart';
```

## Quick Start

```dart
import 'package:jetleaf_retry/jetleaf_retry.dart';

class ApiService {
  @Retryable(
    maxAttempts: 5,
    label: 'fetchUser',
    backoff: Backoff(delay: 200, multiplier: 2.0, maxDelay: 5000, random: true),
  )
  Future<User> fetchUser(String id) => apiClient.getUser(id);

  @Recover(label: 'fetchUser')
  Future<User> fetchUserFallback(Exception error, String id) async =>
      await cache.getUser(id) ?? User.empty();
}
```

`@Retryable` methods must live on a Jetleaf pod and pass through method interception; the annotation is metadata for the retry interceptor, not a wrapper around a direct call.

## Core Concepts

### Retry policy

A `RetryPolicy` decides whether another attempt is allowed. `SimpleRetryPolicy` starts at `maxAttempts = 3`, retries all exception types unless configured, and honours non-retryable exceptions first:

```dart
final policy = SimpleRetryPolicy()
  ..retryable(const Retryable(
    maxAttempts: 4,
    retryFor: [TimeoutException],
    noRetryFor: [AuthenticationException],
  ));
```

`canRetry(context)` returns `context.getAttemptCount() < maxAttempts`.

### Backoff policy

A `BackoffPolicy` computes the wait before the next attempt.

```dart
final backoff = ExponentialBackoffPolicy()
  ..backoff(const Backoff(delay: 50, multiplier: 2.0, maxDelay: 500, random: true));
```

`Backoff` fields: `delay` (milliseconds, default `1000`), `multiplier` (default `2.0`), `maxDelay` (milliseconds, default `30000`), and `random` (default `false`).

### Executor

`RetryExecutor.execute<T>(RetryCallback<T> callback, RecoveryCallback<T>? recovery, RetryContext context)` runs the loop. `RetryCallback` is an interface with `execute(RetryContext)` (and `setApplicationEventBus`); `RecoveryCallback` has `recover(RetryContext)`.

### Context

`RetryContext` (implementation `SimpleRetryContext([name])`) tracks `getAttemptCount()`, `getLastException()`, `registerException(exception)`, and string-keyed attributes via `getAttribute` / `setAttribute`.

## Examples

### Programmatic retry with recovery

```dart
import 'dart:async';
import 'package:jetleaf_retry/jetleaf_retry.dart';

class UnstablePaymentService implements RetryCallback<String> {
  int attempts = 0;

  @override
  FutureOr<String> execute(RetryContext context) {
    attempts++;
    if (attempts < 2) {
      throw TimeoutException('Gateway timeout on attempt $attempts');
    }
    return 'SUCCESS_TX_98765';
  }

  @override
  void setApplicationEventBus(ApplicationEventBus eventBus) {}
}

class PaymentFallbackRecovery implements RecoveryCallback<String> {
  @override
  FutureOr<String> recover(RetryContext context) => 'QUEUED_FOR_OFFLINE_PROCESSING';
}

void main() async {
  final stats = InMemoryStatistics();
  final executor = DefaultRetryExecutor()
    ..withRetryPolicy(SimpleRetryPolicy())
    ..withBackoffPolicy(FixedBackoffPolicy()..backoff(const Backoff(delay: 20)))
    ..withStatistics(stats);

  final result = await executor.execute<String>(
    UnstablePaymentService(),
    PaymentFallbackRecovery(),
    SimpleRetryContext(),
  );

  print(result); // SUCCESS_TX_98765
  print('started=${stats.getStartedCount()} success=${stats.getSuccessCount()}');
}
```

### Retry specific exceptions

```dart
@Retryable(
  maxAttempts: 3,
  retryFor: [IOException, TimeoutException],
  noRetryFor: [AuthenticationException],
)
Future<Data> fetchSecureData() => secureApi.getData();
```

`retryFor` and `noRetryFor` accept a Dart `Type`, a `ClassType<T>()`, or a fully qualified class-name string. `noRetryFor` takes precedence.

### Observe retries with a listener

```dart
class MetricsRetryListener implements RetryListener {
  @override
  void onOpen(RetryContext context) => print('start ${context.getName()}');

  @override
  void onRetry(RetryContext context) => print('attempt ${context.getAttemptCount()}');

  @override
  void onError(RetryContext context, Exception exception) => print('error $exception');

  @override
  void onClose(RetryContext context, Exception? lastException) =>
      print('closed after ${context.getAttemptCount()} attempts');
}

final executor = DefaultRetryExecutor()
  ..withListeners([MetricsRetryListener()]);
```

Pass listener classes to the annotation with `listeners: [MetricsRetryListener]` (a type, a `ClassType<T>()`, an instance, or a qualified string).

### Inspect statistics

```dart
print(stats.getStartedCount());
print(stats.getSuccessCount());
print(stats.getExhaustedCount());
print(stats.getRecoveryCount());
stats.reset();
```

## Caveats and Limitations

- **Annotations are intercepted, not inlined.** Only calls that pass through the retry interceptor are retried; a self-call inside the same object bypasses it.
- **`@Recover` matches by label.** Give the retryable method and its recovery method the same `label`, and keep the recovery signature compatible with the exhausted call.
- **Policies are mutable.** `SimpleRetryPolicy`, `FixedBackoffPolicy`, and `ExponentialBackoffPolicy` are configured in place (`retryable(...)`, `backoff(...)`) and hold that configuration; share instances deliberately.
- **`maxAttempts` counts the first call.** `maxAttempts: 3` means one initial attempt plus two retries.
- **Jitter is optional.** Exponential backoff is deterministic unless `Backoff(random: true)` is set.
- **Circuit-breaker types are not in the public surface.** The exported API covers retry policies and backoff; do not assume breaker classes from other releases are exported here.

## Testing

```sh
dart test
```

The suite covers annotations, exceptions, and executor/policy implementations.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Retry documentation | [jetleaf.hapnium.com/docs/retry](https://jetleaf.hapnium.com/docs/retry) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
