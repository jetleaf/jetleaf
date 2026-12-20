---
title: Performance
description: "Where Jetleaf performance comes from: AOT startup, a small pod graph, paging and indexes, caching, pool sizing and measuring with @Monitor."
---

# Performance

Performance is a budget, not a benchmark number. For a server it is four budgets: startup time, request latency, throughput and memory. Each one has a different cause and a different fix.

Measure before changing anything. Jetleaf gives you two tools: the monitoring service and ordinary logs.

## Startup

Startup is the time from process start to the first accepted request.

- **AOT helps.** The container reads generated tables instead of scanning and reflecting.
- **The pod graph is the next cost.** Every eager singleton is constructed and wired. Mark rarely used infrastructure `@Lazy`.
- **Watch `@PostConstruct`.** Opening a pool, warming a cache or calling a remote service there delays readiness for everyone.
- **Keep migrations out of the server.** Run them as a separate job.

## Request latency

Most slow endpoints are one of these:

| Cause | Symptom | Fix |
| --- | --- | --- |
| Unbounded query | Full table scan | Add `Pageable` and a database index |
| N+1 queries | Many small queries per request | Fetch what the page needs in one query |
| Missing index | Fast locally, slow with data | Index the filter and sort columns |
| Repeated computation | Same expensive result every time | `@Cacheable` with a sensible TTL |
| Slow dependency | Timeout dominates | Set client timeouts, retry only idempotent calls |
| Lock contention | Throughput collapses under load | Shorten transactions |

A bounded page size is not optional:

```dart title="lib/article_controller.dart"
@GetMapping(path: '/')
Future<List<Article>> list(
  @RequestParam(value: 'size', required: false, defaultValue: '20') int size,
) {
  final safeSize = size.clamp(1, 100);
  return _articles.latest(PageRequest(0, safeSize));
}
```

Never pass a client-supplied size straight to the database.

## Throughput and concurrency

- Database connections: each process has its own pool. `maxConnections` times the replicas must stay under the database limit.
- Scheduler: `jetleaf.scheduler.maxConcurrency` bounds concurrent tasks. A long job occupies a slot.
- Password hashing: use the async encoder methods so derivation does not block the request isolate.
- Uploads: bound multipart size in configuration rather than in the handler.

## Memory

- Bound caches with `maxEntries` and an eviction policy.
- Stream large responses instead of buffering them.
- Read large files in chunks.
- Check for retained state after many hot reloads in development.

## Measuring

Annotate the methods that matter:

```dart title="lib/import_service.dart"
@Monitor('import')
Future<void> importFile(File file) async {
  // ...
}
```

Then read the records:

```dart title="lib/admin_controller.dart"
final performance = monitoringService.getPerformance('import');

print(performance?.getRunPeriod());
print(performance?.getErrorCounts());
```

`getReport()` combines uptime, memory history, analytics and process information. There are no actuator HTTP endpoints, so expose it through your own protected endpoint if you need one.

## Logging cost

Debug logging at scale is both a CPU and a storage cost. Raise the level in production and scope any override to the tag you are investigating.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Slow startup | A large eager graph or I/O in `@PostConstruct` | Lazy pods, move work to ready |
| One endpoint is slow | Unbounded query | Page and index |
| Latency grows with data | Missing index | Index the predicate |
| P99 spikes under load | Pool exhaustion | Size the pool, shorten transactions |
| Memory grows | Unbounded cache | Bound it |
| CPU saturates | Password hashing on the request isolate | Use async encoders |
| Timings disagree with reality | Not measuring the real path | Use `@Monitor` on the entry method |

For the monitoring API see [Monitoring](../ecosystem/monitoring.md), and for pool limits see [Dialects](../data/dialects.md).
