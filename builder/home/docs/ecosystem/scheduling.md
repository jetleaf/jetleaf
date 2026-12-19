---
title: Scheduling
description: Run recurring and one-off background work with @EnableScheduling, @Scheduled, CronType expressions, and backend task schedulers.
---

# Scheduling

`jetleaf_scheduling` runs pod methods on a schedule: fixed rate, fixed delay, or cron. Scheduled methods can be synchronous or asynchronous and are managed by the same application context as the rest of your pods.

## Enable scheduling

Add the package, import it, and annotate a configuration class or application class with `@EnableScheduling()`:

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_scheduling: ^2.1.0
```

```dart title="lib/app.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_scheduling/jetleaf_scheduling.dart';

@EnableScheduling()
@JetleafApplicationStarter()
class Application {}
```

## The `@Scheduled` annotation

```dart title="lib/sync_service.dart"
@Service()
@RequiredAll()
class SyncService {
  final SyncClient _client;

  SyncService(this._client);

  @Scheduled(fixedRate: Duration(minutes: 5), zone: 'UTC')
  Future<void> pullUpdates() async {
    await _client.pull();
  }

  @Scheduled(fixedDelay: Duration(seconds: 30))
  Future<void> pollQueue() async {
    await _client.poll();
  }

  @Scheduled(cron: '0 0 2 * * *', zone: 'Europe/Paris')
  Future<void> nightlyReport() async {
    await _client.rebuildReport();
  }

  @Scheduled(type: CronType.EVERY_HOUR)
  Future<void> cleanupExpired() async {
    await _client.purgeExpired();
  }
}
```

| Attribute | Type | Meaning |
| --- | --- | --- |
| `fixedRate` | `Duration` | Repeatedly runs at a fixed interval measured from the start of one execution to the start of the next. |
| `fixedDelay` | `Duration` | Runs again a fixed interval after the previous execution completes. |
| `cron` | `String` | A 6-field cron expression (second, minute, hour, day-of-month, month, day-of-week). |
| `type` | `CronType` | A predefined cron expression constant. |
| `zone` | `String?` | IANA timezone identifier used to evaluate the schedule; defaults to the system timezone. |

Set exactly one of `cron`, `type`, `fixedRate`, or `fixedDelay`. Setting more than one throws `SchedulerException` at startup; setting none logs a warning and the method is silently not scheduled. Choose:

- **`fixedRate`** for heartbeats and polling where cadence matters more than completion time. The cadence is start-to-start: if a run overruns the interval, the next starts immediately afterwards (a catch-up), but a single task never runs concurrently with itself.
- **`fixedDelay`** for sequential jobs where the next run must wait a delay after the previous one finishes.
- **`cron`/`type`** for calendar-based jobs such as nightly reports or weekday notifications.

## Cron expressions

Cron expressions have six fields: second, minute, hour, day-of-month, month, and day-of-week (Sunday = 0).

```text
┌──────────── second (0–59)
│ ┌────────── minute (0–59)
│ │ ┌──────── hour (0–23)
│ │ │ ┌────── day of month (1–31)
│ │ │ │ ┌──── month (1–12)
│ │ │ │ │ ┌── day of week (0–7; 0 and 7 = Sunday)
│ │ │ │ │ │
* * * * * *
```

The `CronType` enum supplies common schedules:

| Constant | Schedule |
| --- | --- |
| `EVERY_SECOND` | `* * * * * *` |
| `EVERY_5_SECONDS`, `EVERY_10_SECONDS`, `EVERY_30_SECONDS` | Every 5, 10, or 30 seconds. |
| `EVERY_MINUTE` | `0 * * * * *` |
| `EVERY_5_MINUTES`, `EVERY_10_MINUTES`, `EVERY_30_MINUTES` | Every 5, 10, or 30 minutes. |
| `EVERY_HOUR` | Hourly on the hour. |
| `EVERY_3_HOURS`, `EVERY_6_HOURS`, `EVERY_12_HOURS` | Every 3, 6, or 12 hours. |
| `DAILY_AT_MIDNIGHT`, `DAILY_AT_NOON`, `DAILY_AT_6AM`, `DAILY_AT_6PM` | Once daily at the named time. |
| `WEEKDAYS_AT_9AM` | Monday–Friday at 09:00. |
| `WEEKLY_ON_MONDAY_9AM`, `WEEKLY_ON_SATURDAY_MIDNIGHT`, `WEEKLY_ON_SUNDAY_MIDNIGHT` | Weekly on the named day. |
| `MONTHLY_ON_FIRST_MIDNIGHT`, `MONTHLY_ON_FIRST_9AM` | Monthly schedules. |
| `YEARLY_ON_JAN1_MIDNIGHT`, `YEARLY_ON_JULY1_MIDNIGHT` | Yearly schedules. |

`MONTHLY_ON_LAST_MIDNIGHT` exists in the enum but is currently unusable: its expression uses `L`, which the cron parser rejects. The same applies to writing `L` yourself.

Cron fields also accept lists (`1,15`), ranges (`1-5`) and steps (`*/10`); `?` is treated as a wildcard.

There is also a `@Cron` annotation accepting `expression:`, `type:`, and `zone:` for explicitly cron-marked methods. Set exactly one of `expression` or `type`: both throws `SchedulerException`, neither logs a warning and schedules nothing.

`@Periodic(Duration period, {zone})` runs a method every period. The period is measured from the actual start of each run, so it drifts when a run is slow. If a method carries more than one scheduling annotation, `@Scheduled` wins over `@Cron`, which wins over `@Periodic`.

Scheduled methods must take no parameters; a parameterized method throws `SchedulerException` when it runs.

```dart title="lib/digest_service.dart"
@Cron(type: CronType.WEEKDAYS_AT_9AM)
Future<void> sendDigest() async {
  await _mailer.sendDailyDigest();
}
```

## Cron gotchas

Cron has six fields and Sunday is 0. Two things surprise people:

- This implementation ANDs every field, including day-of-month and day-of-week. That differs from classic cron, which ORs those two. `?` is treated as a wildcard, not as "ignore this field".
- A calendar job without `zone` follows the server timezone, and a daylight-saving change can move or skip a run. Set `zone` for daily and weekly jobs.

Validate a new expression against a real trigger before shipping it. A cron that never fires looks exactly like a job with no work to do.

## Scheduler configuration

```yaml title="resources/application.yaml"
jetleaf:
  scheduler:
    maxConcurrency: 10
    queueCapacity: 1000
    timezone: UTC
```

| Property | Default | Meaning |
| --- | --- | --- |
| `jetleaf.scheduler.maxConcurrency` | `10` | Maximum tasks running at once. |
| `jetleaf.scheduler.queueCapacity` | `1000` | Pending tasks the scheduler queues. |
| `jetleaf.scheduler.timezone` | System zone | Default zone for triggers. |
| `jetleaf.scheduler.name-prefix` | none | When set, the task name becomes `{prefix}-{methodName}`, replacing the default hierarchical name. |

## Threading and overlap

Scheduled methods run on the application's single Dart event loop, interleaved with request handling. There is no thread pool: `maxConcurrency` counts in-flight asynchronous executions between different tasks, not parallel threads.

- `fixedRate` measures from start to start. If a run outlasts the interval, the next run starts as soon as the current one finishes, but a single task never overlaps itself.
- `fixedDelay` measures from completion to start.
- A long job occupies a concurrency slot. With a low `maxConcurrency`, slow jobs starve the others.
- `maxConcurrency` and `queueCapacity` only apply to the auto-created `ConcurrentTaskScheduler`; register your own `TaskScheduler` pod to replace it.

Use `fixedDelay` or an in-process guard when overlap is unsafe.

## How execution is managed

- Scheduling metadata for `@Scheduled` and `@Cron` methods is collected when the application context starts, and tasks are registered with the configured task scheduler.
- Methods execute on managed pod instances, so injected dependencies such as repositories, `RestClient`, and event publishers are available.
- Each scheduled method has a generated task name unless named by the scheduler's naming strategy.
- `@Scheduled`, `@Cron` and `@Periodic` are member annotations. Add or change them only through your source, then run `jl build` so generated AOT metadata includes the method.
- An exception from a task is caught, stored in its execution context, logged, and the next run is still scheduled.
- `SchedulingConfigurer` pods are sorted and invoked once. Tasks discovered before the scheduler exists are deferred until context setup.
- On shutdown, tasks are cancelled and the scheduler is shut down without forcing running work to abort.

### Scheduling internals

The package exposes the task scheduling contracts for advanced use and custom integrations:

| Type | Purpose |
| --- | --- |
| `TaskScheduler` / `ConcurrentTaskScheduler` | Schedules tasks and tracks scheduled task holders. |
| `ScheduledTask`, `SimpleScheduledTask`, `ScheduledTaskHolder` | Handle a scheduled execution and expose the tasks a component owns. |
| `Trigger`, `CronTrigger`, `FixedRateTrigger`, `FixedDelayTrigger`, `PeriodicTrigger` | Trigger implementations that compute the next execution time. |
| `TriggerBuilder` | Fluent builder for composing triggers. |
| `SchedulingTaskNameGenerator` / `DefaultSchedulingTaskNameGenerator` | Generates names for registered scheduled tasks. |
| `SchedulingConfigurer` | Hook for customizing scheduling task registration and executors. |

Use these when you need programmatic scheduling or want to inspect active tasks at runtime.

## Operational guidance

- **Keep jobs idempotent.** Retries, overlapping `fixedRate` runs, or process restarts can execute a job twice. Prefer unique keys or conditional updates over "exactly once" assumptions.
- **Guard long jobs.** A `fixedRate` task that sometimes exceeds its interval can overlap. Choose `fixedDelay` or add an in-process guard when concurrency is unsafe.
- **Handle failures inside the job.** An uncaught exception from a scheduled method does not stop future executions in general, but it should still be logged and handled. Combine with [retry](./retry.md) for transient failures.
- **Use a timezone for calendar jobs.** Set `zone` on daily and weekly jobs so DST and server locale changes do not move the schedule unexpectedly.
- **Scale cautiously.** Every application instance runs its own scheduler. For jobs that must run once per cluster, run them on a dedicated worker instance or coordinate with a distributed lock.
- **Watch timing in production.** Use [monitoring](./monitoring.md) or your APM to verify job duration and failure rates.

## When a job misbehaves

| Symptom | Cause | Fix |
| --- | --- | --- |
| The job never runs | No `@EnableScheduling`, or a stale build | Enable it and run `jl build` |
| The job runs twice | More than one instance schedules it | Run one worker or take a lock |
| Runs overlap | `fixedRate` with a slow job | Use `fixedDelay` or a guard |
| Wrong local time | No `zone`, or a DST change | Set the IANA zone |
| Pending jobs pile up | Slow jobs or a small queue | Fix the job speed or raise the capacity |
| A failure is invisible | The exception is only logged by the scheduler | Catch, log with context and record metrics inside the job |
| Duplicate task names | Name generator collision | Configure a prefix |

For failures that need another attempt, use [Retry](./retry.md). For observing job duration, see [Monitoring](./monitoring.md).
