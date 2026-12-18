# `jetleaf_outbox`

> **Transactional outbox and relay for reliable domain events**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_outbox`  
> Depends on: `jetleaf_data`, `jetleaf_messaging`, `jetleaf_scheduling`, `jetleaf_core`  
> Benchmark: Transactional outbox pattern (microservices.io)

---

## 1. Objective & Scope

Solves the dual-write problem: a service must persist a business change and publish its event atomically. The outbox writes the event in the **same database transaction** as the business data; a relay publishes it afterwards, at least once.

In scope: outbox entity, transactional recording API, relay with locking and retry, ordering per aggregate, cleanup, metrics.

Non-goals: exactly-once end-to-end (consumers stay idempotent), a message broker, and CDC-based relays (Debezium-style) in v1.

## 2. Package Layout

```text
packages/jetleaf_outbox/
├── lib/
│   ├── jetleaf_outbox.dart
│   └── src/
│       ├── core/          # OutboxEvent, OutboxRecorder, OutboxStatus
│       ├── entity/        # @Entity JlOutbox table mapping
│       ├── repository/    # OutboxRepository
│       ├── relay/         # OutboxRelay, polling and locking
│       ├── serialization/ # Payload and header codecs
│       ├── cleanup/       # Retention cleanup task
│       ├── config/        # OutboxProperties
│       └── metrics/       # Published, failed, pending, oldest age
└── test/
```

## 3. Core Contracts

```dart
enum OutboxStatus { pending, published, failed, dead }

@Entity(tableName: 'jl_outbox')
final class OutboxEvent {
  @Id final String id;
  final String destination;
  final String payload;
  final String headers;
  final String aggregateKey;
  final DateTime createdAt;
  DateTime? publishedAt;
  int attempts;
  OutboxStatus status;
  // constructors, getters, copyWith ...
}

abstract interface class OutboxRecorder {
  /// Persists the event in the caller's current transaction.
  Future<void> record(OutboxMessage message);
}

final class OutboxMessage {
  final String destination;
  final Object payload;
  final Map<String, Object?> headers;
  final String aggregateKey;
  const OutboxMessage({
    required this.destination,
    required this.payload,
    required this.aggregateKey,
    this.headers = const {},
  });
}

abstract interface class OutboxRepository {
  Future<List<OutboxEvent>> findPending(int limit);
  Future<void> markPublished(List<String> ids);
  Future<void> markFailed(String id, String error);
  Future<int> deletePublishedBefore(DateTime cutoff);
}

abstract interface class OutboxRelay {
  Future<int> relayOnce();
}
```

## 4. Runtime Behaviour

1. `OutboxRecorder.record` inserts a row using the **active transaction**; if no transaction is active, it throws rather than silently writing outside one.
2. The relay polls `pending` rows ordered by `createdAt`, locks them (`SELECT ... FOR UPDATE SKIP LOCKED` where supported), publishes, and marks them published.
3. Failure increments `attempts` with exponential backoff (`next_attempt_at`); after `max-attempts` the row becomes `dead` and raises an alert metric.
4. Publication is at-least-once; consumers must deduplicate by `jl_message_id` (the outbox row ID).
5. Ordering is preserved per `aggregateKey` when the broker partitions by that key and the relay publishes one aggregate at a time.
6. Relay runs on `@Scheduled` (default every 500 ms) or on demand; overlapping relays are prevented by row locking, not by a global flag.
7. Published rows are deleted after `retention` (default 7 days).
8. Headers (trace, correlation, tenant) are captured at record time and restored at publish time.

## 5. Configuration

```yaml
jetleaf:
  outbox:
    enabled: true
    table-name: jl_outbox
    relay:
      batch-size: 100
      interval: 500ms
      max-attempts: 10
      backoff:
        initial: 1s
        multiplier: 2
        max: 5m
    retention: 7d
    cleanup:
      interval: 1h
    ordering:
      per-aggregate: true
```

## 6. Jetleaf Integration

| Integration | Mechanism |
|---|---|
| Data | Entity + repository on `jetleaf_data`; same `@Transactional` zone |
| Messaging | Publishes through `jetleaf_messaging` |
| Scheduling | Relay and cleanup as `@Scheduled` tasks |
| Tracing | Producer span per relayed event, using captured headers |
| Actuator | Pending count, oldest pending age, published/failed/dead counters |
| Reactor | Optional event-driven relay on commit |

## 7. Extensibility

```dart
@Configuration()
final class OutboxConfig {
  @Pod()
  OutboxSerializer protobufSerializer() => ProtobufOutboxSerializer();

  @Pod()
  OutboxRelayPriority priority() => TenantPriority();

  @Pod()
  OutboxRepository customRepository(OutboxDao dao) => AuditingOutboxRepository(dao);
}
```

## 8. Verification, Delivery & Risks

Tests: event and business row commit together; rollback removes both; crash after commit before publish → relay republishes; consumer dedup prevents duplicates; per-aggregate ordering; poison row reaches `dead`; cleanup retention; concurrent relays do not double-publish.

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Entity, recorder, repository | Same-transaction test green |
| 2 | Relay with locking + retry | Crash/restart test green |
| 3 | Ordering, metrics, cleanup | Ordering and retention proven |

Risks: dual write still possible if code bypasses the recorder → enforce via API review; relay duplication → locking + idempotent consumers; table growth → cleanup and monitoring; ordering with concurrency → per-aggregate serialization.
