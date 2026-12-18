# `jetleaf_outbox`

> **Transactional outbox and relay for reliable domain events**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_outbox`  
> Depends on: `jetleaf_data`, `jetleaf_messaging`, `jetleaf_scheduling`, `jetleaf_core`  
> Benchmark: Transactional outbox pattern (microservices.io)

---

## 1. Executive Summary & Core Philosophy

### 1.1 Objective

Solves the dual-write problem: a service must persist a business change and publish its event atomically. The outbox writes the event in the **same database transaction** as the business data; a relay publishes it afterwards, at least once.

In scope: outbox entity, transactional recording API, relay with locking and retry, ordering per aggregate, cleanup, metrics.

The database is the source of truth for both the business row and the event row. If the transaction commits, the event exists somewhere durable; if it rolls back, the event never existed. The broker is downstream and may be down for as long as the outbox retains events.

### 1.2 Separation of Concerns & DRY Principles

```
┌──────────────────────────────────────────────────────────────────────┐
│                        BUSINESS SERVICE                              │
│           @Transactional method: save order, record event            │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                  SHARED DATABASE TRANSACTION                         │
│   OrderRepository.save()  │  OutboxRecorder.record()                 │
│   (one connection, one commit, one rollback)                          │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                      jl_outbox TABLE                                 │
│  pending → published │ attempts, next_attempt_at, aggregate_key      │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                        OUTBOX RELAY                                  │
│  claim with SKIP LOCKED │ per-aggregate order │ publish │ mark        │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                jetleaf_messaging → BROKER → CONSUMERS                │
│              at-least-once delivery; consumers are idempotent        │
└──────────────────────────────────────────────────────────────────────┘
```

The recorder knows nothing about publishing, the relay knows nothing about business tables, and the serializer is the only component that touches the payload format. Business code never calls a broker directly; that is what makes the dual write impossible to reintroduce by accident.

### 1.3 Non-Goals

- Exactly-once end-to-end delivery. Consumers stay idempotent.
- Being a message broker.
- CDC-based relays (Debezium-style) in v1.

---

## 2. Package File Structure (`packages/jetleaf_outbox`)

```text
packages/jetleaf_outbox/
├── pubspec.yaml
├── lib/
│   ├── jetleaf_outbox.dart
│   └── src/
│       ├── core/          # OutboxEvent, OutboxRecorder, OutboxStatus
│       │   ├── outbox_event.dart
│       │   ├── outbox_recorder.dart
│       │   └── outbox_exception.dart
│       ├── entity/        # @Entity JlOutbox table mapping
│       │   └── jl_outbox_entity.dart
│       ├── repository/    # OutboxRepository
│       │   └── outbox_repository.dart
│       ├── relay/         # OutboxRelay, polling and locking
│       │   ├── outbox_relay.dart
│       │   └── polling_outbox_relay.dart
│       ├── serialization/ # Payload and header codecs
│       │   └── outbox_serializer.dart
│       ├── cleanup/       # Retention cleanup task
│       ├── config/        # OutboxProperties
│       └── metrics/       # Published, failed, pending, oldest age
└── test/
    ├── core/
    │   └── outbox_recorder_test.dart
    ├── relay/
    │   ├── relay_once_test.dart
    │   └── ordering_test.dart
    └── integration/
        └── commit_rollback_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Outbox Event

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
  DateTime? nextAttemptAt;   // exponential backoff deadline
  String? lastError;         // diagnostic, never a secret
  // constructors, getters, copyWith ...
}
```

`id` is the outbox row ID and becomes `jl_message_id` on the wire. `payload` and `headers` are stored as text, so the table works identically on PostgreSQL, MySQL and SQLite. Indexes: `(status, next_attempt_at, created_at)` for claiming and `(aggregate_key, created_at)` for ordering.

### 3.2 Message Model

```dart
final class OutboxMessage {
  final String destination;
  final Object payload;
  final Map<String, Object?> headers;
  final String aggregateKey;

  const OutboxMessage({required this.destination, required this.payload, required this.aggregateKey, this.headers = const {}});
}
```

Headers are captured at record time (trace, correlation, tenant) and restored at publish time, so the event carries the context of the transaction that produced it, not of the relay that happens to send it.

### 3.3 Configuration

```dart
// OutboxProperties(enabled, tableName, batchSize, interval, lease, maxAttempts,
// backoff, retention, perAggregateOrdering) mirrors the YAML in section 7.
```

### 3.4 Exceptions

```dart
sealed class OutboxException implements Exception {
  final String message;
  const OutboxException(this.message);
  @override
  String toString() => '$runtimeType: $message';
}

final class NoActiveTransactionException extends OutboxException {
  const NoActiveTransactionException()
      : super('record() requires an active @Transactional scope.');
}

final class OutboxSerializationException extends OutboxException {
  final Object? cause;
  const OutboxSerializationException(this.cause)
      : super('The outbox payload could not be serialized.');
}
```

---

## 4. Abstraction Hierarchy

```dart
abstract interface class OutboxRecorder {
  /// Persists the event in the caller's current transaction.
  Future<void> record(OutboxMessage message);
}

abstract interface class OutboxRepository {
  Future<void> insert(OutboxEvent event);
  Future<List<OutboxEvent>> findPending(int limit);
  Future<List<OutboxEvent>> claimPending({required int limit, required Duration lease});
  Future<void> markPublished(List<String> ids);
  Future<void> markFailed(String id, String error, {DateTime? nextAttemptAt});
  Future<int> deletePublishedBefore(DateTime cutoff);
}

abstract interface class OutboxRelay {
  Future<int> relayOnce();
}

/// Converts a domain payload to the stored text representation.
abstract interface class OutboxSerializer {
  String serialize(Object payload);
  String serializeHeaders(Map<String, Object?> headers);
  Object deserialize(String payload);
  Map<String, Object?> deserializeHeaders(String headers);
}
```

`OutboxRepository` is the only abstraction the relay depends on; swapping SQL for another store does not change the relay. `OutboxSerializer` is the only place where payload format is decided. `OutboxRelayPriority` orders aggregates that are ready at the same time.

---

## 5. Transactional Relay Engine

### 5.1 Recording in the Active Transaction

```dart
Future<void> record(OutboxMessage message) async {
  final connection =
      Zone.current[#_currentJetleafTransaction] as PooledConnection?;
  if (connection == null) {
    throw const NoActiveTransactionException();
  }

  final event = OutboxEvent(
    id: _ids.next(),
    destination: message.destination,
    payload: _serializer.serialize(message.payload),
    headers: _serializer.serializeHeaders(message.headers),
    aggregateKey: message.aggregateKey,
    createdAt: _clock.now(),
    status: OutboxStatus.pending,
  );

  await _repository.insert(event, connection);
}
```

The connection is the one bound to the current Dart `Zone` by `jetleaf_data`'s transaction interceptor. There is no second connection and no second transaction. If the business transaction rolls back, the insert rolls back with it.

### 5.2 Relay Loop

```dart
Future<int> relayOnce() async {
  final batch = await _repository.claimPending(
    limit: _properties.batchSize,
    lease: _properties.lease,
  );

  var published = 0;
  for (final event in _orderByAggregate(batch)) {
    try {
      await _publisher.publish(_toMessage(event));
      await _repository.markPublished([event.id]);
      published++;
    } catch (error) {
      final attempts = event.attempts + 1;
      await _repository.markFailed(event.id, '$error',
          nextAttemptAt: attempts >= _properties.maxAttempts
              ? null
              : _clock.now().add(_backoff(attempts)));
    }
  }
  return published;
}

Duration _backoff(int attempts) => Duration(milliseconds: min(
      (_properties.initialBackoff.inMilliseconds *
              pow(_properties.backoffMultiplier, attempts - 1)).round(),
      _properties.maxBackoff.inMilliseconds));
```

### 5.3 Claiming with SKIP LOCKED

PostgreSQL and MySQL 8:

```sql
UPDATE jl_outbox SET locked_until = now() + :lease
WHERE id IN (
  SELECT id FROM jl_outbox
  WHERE status = 'pending' AND next_attempt_at <= now()
    AND (locked_until IS NULL OR locked_until < now())
  ORDER BY created_at FOR UPDATE SKIP LOCKED LIMIT :batch
)
RETURNING id, destination, payload, headers, aggregate_key, attempts;
```

SQLite has no `SKIP LOCKED`; it uses a single-writer transaction around the same `SELECT` + `UPDATE`, and concurrent relays wait on the database lock instead of double-claiming. MySQL without `RETURNING` re-selects the claimed IDs in the same transaction.

### 5.4 Ordering per Aggregate

`_orderByAggregate` groups the claimed batch by `aggregateKey`, keeps each group sorted by `createdAt`, and allows at most one in-flight event per aggregate. If the head event fails, later events of that aggregate are released back to `pending` (or simply not claimed) until the backoff expires. Ordering therefore holds per aggregate, and head-of-line blocking is bounded by `maxBackoff`.

### 5.5 Failure State Machine

```
pending ──OK──▶ published ──retention──▶ deleted
   └──fails──▶ pending (attempts+1, backoff) ──max──▶ dead
```

`dead` rows are never retried automatically. An operator republishes them by resetting `status` and `attempts` through an admin endpoint or a migration, and that action is audited.

### 5.6 Behavioural Rules

1. `OutboxRecorder.record` inserts a row using the **active transaction**; if no transaction is active, it throws rather than silently writing outside one.
2. The relay polls `pending` rows ordered by `createdAt`, locks them (`SELECT ... FOR UPDATE SKIP LOCKED` where supported), publishes, and marks them published.
3. Failure increments `attempts` with exponential backoff (`next_attempt_at`); after `max-attempts` the row becomes `dead` and raises an alert metric.
4. Publication is at-least-once; consumers must deduplicate by `jl_message_id` (the outbox row ID).
5. Ordering is preserved per `aggregateKey` when the broker partitions by that key and the relay publishes one aggregate at a time.
6. Relay runs on `@Scheduled` (default every 500 ms) or on demand; overlapping relays are prevented by row locking, not by a global flag.
7. Published rows are deleted after `retention` (default 7 days).
8. Headers (trace, correlation, tenant) are captured at record time and restored at publish time.
9. A relay crash after publish but before `markPublished` causes a duplicate, never a loss; the lease expires and the row is claimed again.

---

## 6. Backend & Transport Architecture

**Database.** Any dialect supported by `jetleaf_data` works because the outbox uses only text columns, indexes and standard SQL. PostgreSQL is the reference for `SKIP LOCKED`; MySQL 8 uses the same clause; SQLite runs a serialized writer. The table is created and migrated by the normal schema generator, not by ad-hoc DDL.

**Broker.** Publishing goes through `jetleaf_messaging`'s `MessagePublisher`, so any adapter (Kafka, AMQP, NATS, Redis Streams, Pub/Sub) works. The outbox row ID becomes `jl_message_id`; the aggregate key becomes the partition/routing key when the adapter supports one.

**Topology.** The relay may run in the application isolate (`@Scheduled`) or as a dedicated relay process reading the same database. Both are safe because claiming is row-locked and lease-based. Multiple relay instances increase throughput but do not change ordering guarantees.

**Time.** `next_attempt_at` and `openedAt`-style decisions use the database clock where possible; when the application clock is used, skew is bounded by the lease and documented. A lease shorter than the longest publish can cause a duplicate, which is acceptable under at-least-once.

**Isolates and AOT.** The relay holds no shared in-memory state; each isolate's scheduled task claims its own rows. Serialization is generated and AOT-safe, with no reflection on payload types.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Data | Entity + repository on `jetleaf_data`; same `@Transactional` zone |
| Messaging | Publishes through `jetleaf_messaging` |
| Scheduling | Relay and cleanup as `@Scheduled` tasks |
| Tracing | Producer span per relayed event, using captured headers |
| Actuator | Pending count, oldest pending age, published/failed/dead counters |
| Reactor | Optional event-driven relay on commit |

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

---

## 8. Extensibility: Overriding Built-In Implementations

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

Replacing the serializer changes the stored format, so it must keep reading old rows during a migration. Replacing the repository is how an organization adds auditing or a different claim strategy without touching the relay.

---

## 9. Verification & Testing Strategy

1. **Same transaction**: the business row and the outbox row commit together, and a rollback removes both.
2. **No transaction**: `record()` throws `NoActiveTransactionException` outside a `@Transactional` scope.
3. **Crash after commit, before publish**: a restarted relay claims the row and publishes it exactly once from the database's point of view.
4. **Duplicate suppression**: a consumer deduplicating by `jl_message_id` handles the duplicate produced by a publish-then-crash.
5. **Per-aggregate ordering**: events for one aggregate arrive in `createdAt` order; different aggregates may interleave.
6. **Retry and dead letter**: failures increase `attempts` with backoff, and a poison row reaches `dead` after `max-attempts` with an alert metric.
7. **Concurrent relays**: two relay instances never publish the same row (row locking and leases).
8. **Cleanup**: published rows older than `retention` are deleted; pending rows are never deleted.
9. **Serializer round-trip**: payload and headers survive JSON encoding, including tenant and trace headers.

### 9.1 Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Entity, recorder, repository | Same-transaction test green |
| 2 | Relay with locking + retry | Crash/restart test green |
| 3 | Ordering, metrics, cleanup | Ordering and retention proven |

### 9.2 Risks

- **Dual write still possible if code bypasses the recorder** → enforce through API review and a lint that forbids direct broker use in transactional services.
- **Relay duplication** → row locking plus idempotent consumers.
- **Table growth** → retention cleanup and pending-age monitoring.
- **Ordering with concurrency** → per-aggregate serialization, with bounded head-of-line blocking.
