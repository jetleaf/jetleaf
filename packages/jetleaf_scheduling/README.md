<div align="center">

# jetleaf_scheduling

**Task scheduling and timed execution for Jetleaf applications.**

[![pub package](https://img.shields.io/pub/v/jetleaf_scheduling.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_scheduling)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_scheduling` runs background work on cron, fixed-rate, fixed-delay, or periodic triggers. It provides declarative annotations (`@Scheduled`, `@Cron`, `@Periodic`), programmatic task registration through `TaskScheduler`, trigger implementations, task holders, and a concurrent scheduler with a bounded queue. Time calculations are timezone-aware through `ZoneId` and `ZonedDateTime`.

## Features

- **Declarative scheduling** — `@EnableScheduling`, `@Scheduled`, `@Cron`, and `@Periodic` on methods, processed by `SchedulingAnnotationPodProcessor`.
- **Programmatic scheduling** — `TaskScheduler` with `schedule`, `scheduleAtFixedRate`, `scheduleWithFixedDelay`, and `shutdown`.
- **Concurrent execution** — `ConcurrentTaskScheduler` with configurable `maxConcurrency` and `queueCapacity`.
- **Triggers** — `CronTrigger`, `FixedRateTrigger`, `FixedDelayTrigger`, `PeriodicTrigger`, and the fluent `TriggerBuilder`.
- **Cron presets** — `CronType` values such as `EVERY_5_SECONDS`, `EVERY_MINUTE`, `EVERY_HOUR`, `EVERY_3_HOURS`, and `EVERY_6_HOURS`.
- **Task lifecycle** — `ScheduledTask` exposes `start`, `cancel`, `getIsCanceled`, `getIsExecuting`, `getExecutionCount`, `getLastExecutionTime`, and `getNextExecutionTime`.
- **Task naming** — `SchedulingTaskNameGenerator` / `DefaultSchedulingTaskNameGenerator`.
- **Hot reload** — `SchedulingAnnotationPodProcessor` implements `ReloadAwarePodProcessor`: on reload it cancels old timers and re-scans modified pods.

## Installation

```yaml
dependencies:
  jetleaf_scheduling: ^2.1.0
```

```sh
dart pub get
```

```dart
import 'package:jetleaf_scheduling/jetleaf_scheduling.dart';
```

## Quick Start

Enable scheduling on a configuration class and annotate methods:

```dart
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_scheduling/jetleaf_scheduling.dart';

@Configuration()
@EnableScheduling()
class AppSchedulingConfig {}

@Service()
class ReportService {
  @Scheduled(fixedRate: Duration(seconds: 10))
  void heartbeat() => print('ping ${DateTime.now()}');

  @Scheduled(fixedDelay: Duration(minutes: 1))
  Future<void> refresh() async => await cache.reload();

  @Scheduled(cron: '0 0 2 * * *', zone: 'UTC')
  Future<void> nightlyCleanup() async => await storage.purgeExpired();

  @Cron(type: CronType.EVERY_HOUR)
  void hourly() => metrics.rollup();

  @Periodic(Duration(minutes: 5))
  void poll() => mailbox.check();
}
```

A method must set at least one of `cron`, `type`, `fixedRate`, or `fixedDelay` on `@Scheduled`.

## Core Concepts

### Triggers

A `Trigger` computes the next execution time from a `TaskExecutionContext` and exposes its `ZoneId`.

| Trigger | Configured by | Semantics |
|:---|:---|:---|
| `CronTrigger` | `CronTrigger(expression, zone)` | Calendar-based, 6-field cron |
| `FixedRateTrigger` | `fixedRate` | Start-to-start interval |
| `FixedDelayTrigger` | `fixedDelay` | End-to-start interval |
| `PeriodicTrigger` | `period` | Simple recurring interval |
| `TriggerBuilder` | `expression`, `fixedRate`, `fixedDelay`, `period`, `delayPeriod`, `zone` | Builds the matching trigger |

### Cron format

Cron expressions have **six fields**, seconds first:

```
┌───────────── second (0-59)
│ ┌───────────── minute (0-59)
│ │ ┌───────────── hour (0-23)
│ │ │ ┌───────────── day of month (1-31)
│ │ │ │ ┌───────────── month (1-12)
│ │ │ │ │ ┌───────────── day of week (0-6, Sunday = 0)
│ │ │ │ │ │
* * * * * *
```

Examples: `0 0 * * * *` every hour, `0 0 2 * * *` daily at 02:00, `*/15 * * * * *` every 15 seconds.

### Scheduler and tasks

`ConcurrentTaskScheduler` implements `TaskScheduler` and runs tasks with concurrency and queue limits. A scheduled task is a `ScheduledTask` (`SimpleScheduledTask` implementation) managed in a `ScheduledTaskHolder`. `RunnableScheduler` is a typedef for `FutureOr<void> Function()`.

### Annotations and processing

`SchedulingConfiguration` is imported by `@EnableScheduling`. `SchedulingAnnotationPodProcessor` scans annotated methods, builds triggers from the annotation attributes, and registers tasks. `SchedulingConfigurer` lets you add tasks and triggers programmatically.

## Examples

### Programmatic fixed-rate task

```dart
import 'package:jetleaf_scheduling/jetleaf_scheduling.dart';

void main() async {
  final scheduler = ConcurrentTaskScheduler(maxConcurrency: 4);

  final task = await scheduler.scheduleAtFixedRate(
    () => print('tick'),
    const Duration(seconds: 10),
    'heartbeat',
    const Duration(seconds: 2), // initial delay
  );

  print(task.getNextExecutionTime());

  await Future<void>.delayed(const Duration(minutes: 1));
  await task.cancel();
  await scheduler.shutdown();
}
```

### Schedule with an explicit trigger

```dart
final task = await scheduler.schedule(
  () async => await sync.synchronize(),
  CronTrigger('0 */5 * * * *', ZoneId.UTC),
  'sync-every-5-minutes',
);
```

### Build a trigger

```dart
final trigger = TriggerBuilder(
  fixedDelay: const Duration(minutes: 5),
  delayPeriod: const Duration(seconds: 30),
  zone: 'Europe/London',
);

final scheduled = await scheduler.schedule(
  () => print('delayed run'),
  trigger,
  'delayed',
);
```

### Use cron presets

```dart
@Scheduled(type: CronType.EVERY_10_MINUTES)
void frequentCheck() => health.probe();
```

## Caveats and Limitations

- **Six cron fields, seconds first.** Five-field expressions are not the documented format; a 5-field string leaves a field unset and does not schedule as expected.
- **Durations, not milliseconds.** `@Scheduled(fixedRate: ...)` and `fixedDelay` take a `Duration`, not an `int`.
- **Long tasks still occupy capacity.** `ConcurrentTaskScheduler` bounds running tasks and queued work; when the queue is full, scheduling throws `SchedulerException`.
- **Async work is not awaited by the trigger.** A `fixedRate` schedule measures from start to start, so overlapping runs are governed by concurrency limits, not by the previous run finishing. Use `fixedDelay` when the next run must wait for completion.
- **Scheduling needs an application context.** The annotations are processed by the pod processor during context initialization; they do nothing in a plain Dart program without Jetleaf.
- **Hot reload re-registers tasks.** Modified pods have their old timers cancelled and their annotations re-scanned; tasks on unchanged pods keep running.

## Testing

```sh
dart test
```

The suite covers annotations, concurrent scheduling, exceptions, simple scheduled tasks, triggers, and task lifecycle.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Scheduling documentation | [jetleaf.hapnium.com/docs/scheduling](https://jetleaf.hapnium.com/docs/scheduling) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
