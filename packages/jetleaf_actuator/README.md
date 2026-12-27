<div align="center">

# jetleaf_actuator

**Runtime monitoring, process telemetry, and performance tracking for Jetleaf applications.**

[![pub package](https://img.shields.io/pub/v/jetleaf_actuator.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_actuator)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_actuator` collects runtime diagnostics for a Jetleaf application: host and process information, a history of memory readings, statistical memory analytics, per-method and per-instance performance timings, and an assembled `MonitoringReport` that serializes to JSON with `jetson`.

## Features

- **Process and host information** — operating system, version, hostname, processor count, Dart version, and RSS memory through `ProcessInformation` / `DefaultProcessInformation`.
- **Memory readings** — timestamped snapshots with uptime through `MemoryReading` / `DefaultMemoryReading`.
- **Memory analytics** — min, max, average, and current memory over a time window through `MemoryAnalytics` / `DefaultMemoryAnalytics`.
- **Monitoring reports** — an immutable snapshot combining process information, start time, analytics, memory history, and uptime (`MonitoringReport`, `DefaultMonitoringReport`), with `toJson()` for serialization.
- **Performance tracking** — `MethodPerformanceTracker` and `InstancePerformanceTracker` record execution time and outcomes.
- **Declarative monitoring** — `@Monitor` on a class or method, with an optional metric name.
- **Monitoring service** — `DefaultMonitoringService` samples memory on an interval, exposes a stream and history, resolves named performances, and builds reports.
- **JSON output** — the report and metrics serialize through `jetson`.

## Installation

```yaml
dependencies:
  jetleaf_core: ^2.1.0
  jetleaf_actuator: ^1.1.1
```

```sh
dart pub get
```

```dart
import 'package:jetleaf_actuator/jetleaf_actuator.dart';
```

## Quick Start

```dart
import 'dart:io';

import 'package:jetleaf_actuator/jetleaf_actuator.dart';
import 'package:jetson/jetson.dart';

void main() {
  final startTime = DateTime.now().subtract(const Duration(minutes: 15));
  final uptime = DateTime.now().difference(startTime);

  final processInfo = DefaultProcessInformation(
    ProcessInfo.currentRss,
    0,
    ProcessInfo.maxRss,
  );

  final readings = <MemoryReading>[
    DefaultMemoryReading(
      timestamp: startTime.add(const Duration(minutes: 5)),
      memoryMB: 32.4,
      uptime: const Duration(minutes: 5),
    ),
    DefaultMemoryReading(
      timestamp: DateTime.now(),
      memoryMB: ProcessInfo.currentRss / (1024 * 1024),
      uptime: uptime,
    ),
  ];

  final analytics = DefaultMemoryAnalytics(
    timeWindow: const Duration(minutes: 15),
    minMemoryMB: 32.4,
    maxMemoryMB: 48.6,
    avgMemoryMB: 40.5,
    currentMemoryMB: ProcessInfo.currentRss / (1024 * 1024),
    readings: readings,
  );

  final report = DefaultMonitoringReport(
    processInfo,
    startTime,
    analytics,
    readings,
    uptime,
  );

  final json = ObjectMapper().writeValueAsString(report.toJson());
  print(json);
}
```

## Core Concepts

| Concept | Interface / implementation | What it represents |
|:---|:---|:---|
| Process information | `ProcessInformation`, `DefaultProcessInformation` | Host name, OS and version, CPU count, Dart version, current and max RSS |
| Memory reading | `MemoryReading`, `DefaultMemoryReading` | One memory value in MB with timestamp and uptime |
| Memory analytics | `MemoryAnalytics`, `DefaultMemoryAnalytics` | Aggregate statistics over a window plus the readings used |
| Monitoring report | `MonitoringReport`, `DefaultMonitoringReport` | Full snapshot: process info, start time, analytics, history, uptime |
| Performance | `Performance`, `ConfigurablePerformance` | A named metric with run period and outcome |
| Trackers | `MethodPerformanceTracker`, `InstancePerformanceTracker` | Record timings for a method or a whole instance |
| Monitoring service | `MonitoringService`, `DefaultMonitoringService` | Samples memory, stores history, and builds reports |

`DefaultMonitoringService` is a Jetleaf `ApplicationModule` registered as the pod `jetleaf.monitor.monitoringService`. It responds to `StartupEvent`, reads environment configuration, and stores performance entries in a `PerformanceResource`.

## Examples

### Monitor a method

```dart
class PaymentProcessor {
  @Monitor('processPayment')
  Future<void> processPayment(String transactionId) async {
    // Timed by the monitoring infrastructure.
  }
}
```

`@Monitor` takes an optional positional name (`const Monitor([this.name])`). Without it, the framework derives `<ClassName>.<methodName>`.

### Use the monitoring service

```dart
final service = DefaultMonitoringService();

final stream = service.getMemoryReadingStream();
final subscription = stream.listen((reading) {
  print('${reading.getMemoryInMegaByte()} MB at ${reading.getCreatedAt()}');
});

final analytics = service.getMemoryAnalytics(const Duration(minutes: 15));
final history = service.getMemoryHistory();
final report = service.getReport();

await subscription.cancel();
```

### Inspect recorded performances

```dart
final performance = service.getPerformance('PaymentProcessor.processPayment');
if (performance != null) {
  print('${performance.getName()}: ${performance.getRunPeriod()}');
}

for (final p in service.getPerformances()) {
  print('${p.getName()} → ${p.getRunPeriod()}');
}
```

## Configuration

`DefaultMonitoringService` reads these environment properties:

| Property | Purpose |
|:---|:---|
| `jetleaf.monitor.interval` | Memory-sampling interval in milliseconds |
| `jetleaf.monitor.interval.analytics` | Analytics window in milliseconds |
| `jetleaf.monitor.init.window.analysis.start` | Start (minutes) of the initial-window baseline analysis |
| `jetleaf.monitor.init.window.analysis.end` | End (minutes) of the initial-window baseline analysis |

Pod lookup: `context.getPod('jetleaf.monitor.monitoringService')`.

## Caveats and Limitations

- **No HTTP endpoints are included.** This package depends on `jetleaf_core` and `jetson`, not `jetleaf_web`. It produces `MonitoringReport` data; exposing it as an actuator endpoint is the web layer's job.
- **Memory values are process-wide RSS.** They come from `dart:io` `ProcessInfo` and do not separate isolates or object generations.
- **Analytics reflect supplied readings.** `DefaultMemoryAnalytics` aggregates the readings you pass to it; it does not sample by itself.
- **The service needs a running application context.** `DefaultMonitoringService` receives its environment and startup time from the context lifecycle; constructing it standalone does not populate configuration.
- **`@Monitor` needs the monitoring infrastructure.** It is declarative metadata; timings appear only when the performance trackers process the annotated target.

## Testing

```sh
dart test
```

The suite covers annotations, the default monitoring service, memory analytics and readings, monitoring reports, performance resources and trackers, and process information.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Actuator documentation | [jetleaf.hapnium.com/docs/actuator](https://jetleaf.hapnium.com/docs/actuator) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
