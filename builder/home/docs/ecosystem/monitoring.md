---
title: Monitoring
description: Track method performance with @Monitor, sample memory readings, compute analytics, and build serializable monitoring reports with jetleaf_actuator.
---

# Monitoring

`jetleaf_actuator` provides runtime diagnostics for Jetleaf applications: process and host information, memory readings and analytics, performance tracking for annotated pod methods, and a serializable `MonitoringReport`.

:::note
This package is an in-process diagnostics library. It does not expose HTTP `/actuator` endpoints on its own. If you need an HTTP health or metrics endpoint, build a controller (for example `GET /internal/health`) that returns `getReport().toJson()` and protect it like any other sensitive endpoint.
:::

## How it is wired

`DefaultMonitoringService` is an `ApplicationModule`. When the package is part of the generated runtime metadata, the application context discovers it, calls `configure(context)`, and registers it as the pod `jetleaf.monitor.monitoringService`. It listens for the startup event only to capture the `StartupTracker`.

The service implements `Lifecycle`: `start()`, `stop([Runnable? callback])` and `isRunning()` are explicit. Memory sampling does **not** begin at application startup; you must resolve the service and call `start()`. `@Monitor` interception is registered separately as a method interceptor and does not depend on `isRunning()`. Targets are tracked through generated metadata, so adding an annotation requires `jl build`.

## What you can read

| Type | Content |
| --- | --- |
| `Performance` | Per-method start, end, run period, location, IP address, running flag, memory analytics and error counts. |
| `MemoryReading` | One sample: timestamp, megabytes, uptime. |
| `MemoryAnalytics` | Memory aggregated over a window. |
| `ProcessInformation` | Process and host details. |
| `MonitoringReport` | A view combining start time, uptime, memory history (the service's live list, not a copy), analytics, process information and JSON output. |

They are interfaces. Implement them if you need to produce a snapshot from another source.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_actuator: ^1.1.0
  jetson: ^2.1.2
```

```dart
import 'package:jetleaf_actuator/jetleaf_actuator.dart';
```

## Track method performance

Annotate a pod class or specific methods with `@Monitor`:

```dart
@Service()
class PaymentProcessor {
  @Monitor('PaymentProcessor.processPayment')
  Future<void> processPayment(String transactionId) async {
    // ...
  }
}
```

- `@Monitor([name])` targets classes and methods.
- The optional positional `name` is used as the metric key for lookup, dashboards, and reports. When omitted, a name is derived from the declaring type and method.
- `MethodPerformanceTracker` records execution duration and thrown error counts by error type. It does not record memory analytics: `getMemoryAnalytics()` is `null` for tracked methods unless your code sets it through `ConfigurablePerformance.setMemoryAnalytics`.
- Add `jl build` after adding `@Monitor` annotations so generated metadata includes the annotated class or method.

### Reading performance records

The default service keeps a collection of `ConfigurablePerformance` records and hands out frozen snapshots:

```dart
final service = ...; // DefaultMonitoringService

final performance = service.getPerformance('PaymentProcessor.processPayment');
if (performance != null) {
  print('name: ${performance.getName()}');
  print('run period: ${performance.getRunPeriod()}');
  print('errors: ${performance.getErrorCounts()}');
  print('last memory: ${performance.getMemoryAnalytics()?.getCurrentMemoryInMegaByte()}');
}

for (final record in service.getPerformances()) {
  print('${record.getName()}: ${record.getRunPeriod()}');
}
```

`Performance` exposes:

| Accessor | Meaning |
| --- | --- |
| `getName()` | Metric key. |
| `getStartTime()` / `getEndTime()` | Wall-clock bounds of the invocation. |
| `getRunPeriod()` | Duration of the execution. |
| `getLocation()` | Source location of the monitored target. |
| `getIpAddress()` | Optional IP recorded for the invocation. |
| `isRunning()` | Whether the invocation has not been finalized yet. |
| `getMemoryAnalytics()` | Memory analytics captured during the execution, when available. |
| `getErrorCounts()` / `getErrorTypeCounts()` | Counts keyed by error message and by error runtime type; there is no separate total accessor. |
| `toJson()` | Map representation suitable for serialization. |

`freeze()` returns a read-only **view** over the live record, not a copy: callers cannot mutate it, but later updates to the underlying record are visible through it.

## Memory and process telemetry

### Live readings and history

`AbstractMonitoringService` (the base of `DefaultMonitoringService`) samples memory while running:

```dart
final subscription = service.getMemoryReadingStream().listen((reading) {
  print('${reading.getCreatedAt().toIso8601String()}: '
      '${reading.getMemoryInMegaByteString()} '
      '(uptime ${reading.getUptime()})');
});

// current history snapshot
final history = service.getMemoryHistory();
```

Each `MemoryReading` carries `getCreatedAt()`, `getMemoryInMegaByte()` (a `Double` wrapper), `getUptime()`, and `toJson()`.

### Analytics

```dart
final analytics = service.getMemoryAnalytics(const Duration(minutes: 5));

print(analytics.getMinimumMemoryInMegaByte());
print(analytics.getMaximumMemoryInMegaByte());
print(analytics.getAverageMemoryInMegaByte());
print(analytics.getCurrentMemoryInMegaByte());
print(analytics.getTimeWindow());
```

`MemoryAnalytics` computes minimum, maximum, average, and current memory over an observation window and exposes the underlying `getReadings()`.

### Process information

`DefaultProcessInformation` captures host and runtime details from `dart:io`'s `ProcessInfo`:

```dart
final processInfo = DefaultProcessInformation(
  ProcessInfo.currentRss,
  0,
  ProcessInfo.maxRss,
);

print(processInfo.getOperatingSystem());
print(processInfo.getOperatingSystemVersion());
print(processInfo.getNumberOfProcessors());
print(processInfo.getDartVersion());
print(processInfo.getLocalHostName());
print(processInfo.getCurrentResidentSetSizeMemory());
print(processInfo.getMaxResidentSetSizeMemory());
```

## MonitoringReport

`getReport()` compiles uptime, start time, current process information, memory history, and analytics into a `MonitoringReport`:

```dart
final report = service.getReport();

print(report.getAppStartTime());
print(report.getTotalUptime());
print(report.getMemoryHistory().length);
print(report.getMemoryAnalytics().getAverageMemoryInMegaByte());
print(report.getProcessInformation().getNumberOfProcessors());
```

Serialize it with Jetson:

```dart
final mapper = ObjectMapper();
final json = mapper.writeValueAsString(report.toJson());
```

`DefaultMonitoringService` also exposes the report for HTTP handlers. If you add a health endpoint, guard it:

- Require authentication and a dedicated role or restrict it to an internal port or network.
- Return a minimal payload publicly (for example `{ "status": "ok" }`) instead of process details, file paths, or memory internals.
- Avoid expensive JSON work on every probe; cache or throttle the report.

## Lifecycle and configuration

`DefaultMonitoringService` extends `AbstractMonitoringService` and implements `ApplicationModule`, `EnvironmentAware`, `ApplicationEventListener<StartupEvent>`, and (through its base class) `Lifecycle`. When the package is part of the generated runtime metadata, the application context discovers it as an `ApplicationModule`, calls its `configure(context)`, and registers it as the pod `jetleaf.monitor.monitoringService`. It is also attached as an application listener and as a method/pod tracker, so `@Monitor` targets and memory sampling are recorded once the service is running.

Resolve the service from the context and control sampling with `start()` and `stop()`:

```dart
final service = context.getPod<DefaultMonitoringService>();

if (!service.isRunning()) {
  await service.start();
}

// on shutdown
await service.stop();
```

`MonitoringService` is the read-side interface: `getMemoryReadingStream()`, `getMemoryHistory()`, `getMemoryAnalytics([duration])`, `getReport()`, `getPerformance(name)`, and `getPerformances()`. `start()`, `stop()`, and `isRunning()` come from `Lifecycle` and are declared on `AbstractMonitoringService`/`DefaultMonitoringService`.

Its sampling settings are read from the environment:

| Property | Default | Meaning |
| --- | --- | --- |
| `jetleaf.monitor.interval` | `5000` ms | Memory sampling interval. |
| `jetleaf.monitor.interval.analytics` | `3600000` ms | Analytics computation interval. |
| `jetleaf.monitor.init.window.analysis.start` | `3` minutes | Start of the initial analysis window. |
| `jetleaf.monitor.init.window.analysis.end` | `13` minutes | End of the initial analysis window. |

`AbstractMonitoringService` exposes typed accessors for these values (`getInterval()`, `getAnalyticsInterval()`, `getInitWindowAnalysisStart()`, `getInitWindowAnalysisEnd()`).

## Building reports without the service

The reporting value types can be constructed directly, which is useful in tests and standalone scripts:

```dart
final reading = DefaultMemoryReading(
  timestamp: DateTime.now(),
  memoryMB: ProcessInfo.currentRss / (1024 * 1024),
  uptime: const Duration(minutes: 5),
);

final analytics = DefaultMemoryAnalytics(
  timeWindow: const Duration(minutes: 15),
  minMemoryMB: 32.4,
  maxMemoryMB: 48.6,
  avgMemoryMB: 40.5,
  currentMemoryMB: ProcessInfo.currentRss / (1024 * 1024),
  readings: [reading],
);

final report = DefaultMonitoringReport(
  processInfo,
  DateTime.now().subtract(const Duration(minutes: 5)),
  analytics,
  [reading],
  const Duration(minutes: 5),
);
```

`MemoryReading`, `MemoryAnalytics`, `ProcessInformation`, `MonitoringReport`, and `Performance` are interfaces; implement them if you need to produce snapshots from another source.

## Operational guidance

- Sampling memory has a small overhead. Keep the default 5-second interval unless you need finer resolution.
- Bound memory history by stopping the service during tests and short-lived jobs, and avoid retaining unbounded custom report lists.
- Treat reports as sensitive telemetry; they reveal runtime and environment details.
- Monitor duration and error counts for scheduled and critical business methods, not every helper.

## When monitoring is empty

| Symptom | Cause | Fix |
| --- | --- | --- |
| `@Monitor` has no record | Stale generated metadata | Run `jl build` |
| No memory history | The service never started | Start the application lifecycle |
| Analytics are empty | The window has not elapsed | Wait, or pass a duration |
| Only some methods appear | The annotation is on the class, not the method | Annotate what you intend to track |
| Tests keep memory | The service is never stopped | Call `stop()` in teardown |
| A report endpoint leaks internals | It is unprotected | Put it behind authentication and authorization |
