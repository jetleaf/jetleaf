---
title: Workers and batch jobs
description: "Two non-web shapes: long-lived workers that react on a schedule or a queue, and finite batch jobs that run and exit with a code."
---

# Workers and batch jobs

Both are CLI applications. The difference is whether the work ends by itself.

| Shape | Lifetime | Ends when |
| --- | --- | --- |
| Worker | Long-lived | It is stopped, or it crashes |
| Batch job | Finite | Its input is processed |

Both use `ApplicationType.NONE`, share the container, and are deployed as ordinary executables.

## A worker

A worker reacts to something: a schedule, a queue, a socket. It stays alive because that source is still open.

```dart title="lib/jobs_app.dart"
@EnableScheduling()
@JetleafApplicationStarter()
class JobsApplication {}

@Service()
class ExpiryJob {
  final ExpiryService _expiry;

  ExpiryJob(this._expiry);

  @Scheduled(fixedDelay: Duration(minutes: 5))
  Future<void> purge() => _expiry.purgeExpired();
}
```

Notes that matter in production:

- A single scheduled task never overlaps itself, with either `fixedDelay` or `fixedRate`. `fixedRate` keeps a start-to-start cadence and catches up immediately after an overrun; `fixedDelay` waits after completion. Overlap happens only between different tasks, bounded by the scheduler's concurrency.
- Every replica schedules its own copy unless you coordinate with a lock or run one instance.
- Close the scheduler and any subscription on shutdown, or the process will not exit.
- Retry transient work inside the job with `@Retryable`, not by crashing the worker.

A queue worker has the same shape with a subscription instead of a timer.

## A batch job

A batch job reads a finite input, processes it and exits with a code.

```dart title="bin/import.dart"
@JetleafApplicationStarter()
class ImportApplication implements CommandLineRunner {
  final CustomerImporter _importer;

  ImportApplication(this._importer);

  @override
  Future<void> run(List<String> args) async {
    await _importer.import(args.first);
  }
}
```

Design it for reruns:

- Treat each item idempotently. A crash halfway through means a rerun will see some items twice.
- Commit in bounded chunks inside a transaction, not one transaction for a million rows.
- Return a non-zero exit code on failure, and a distinct code for a partial import.
- Record progress if the input is large enough to resume.

## Deploying them

- A worker is a long-running container with a restart policy.
- A batch job is a container that runs to completion. A platform job or cron controller starts it and reads its exit code.
- Neither needs a web server. Do not bind a port just to keep the process alive.

## Testing

- Test the job or worker method directly with fakes.
- Test the wiring once through a container test.
- Test the compiled binary for argument handling and exit codes.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| A worker exits after startup | No schedule or subscription keeps it alive | Enable scheduling or open the source |
| Different jobs overlap | Many long jobs and a high concurrency | Lower concurrency, serialize, or use a lock |
| The same job runs on every replica | No coordination | Run one instance or take a lock |
| A batch job exits 0 after a failure | The exception was swallowed | Let it propagate or set the code |
| Half the input is imported twice | Non-idempotent writes | Use keys or upserts |
| The process hangs after the job | A pool or client is still open | Close the context |
| One huge transaction | The whole job is transactional | Commit in chunks |

For the scheduler API see [Scheduling](../ecosystem/scheduling.md), and for retries see [Retry](../ecosystem/retry.md).
