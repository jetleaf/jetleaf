# `jetleaf_redis_streams`

> **Redis Streams adapter for `jetleaf_messaging`**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_redis_streams`  
> Depends on: `jetleaf_messaging`, `jetleaf_resource` (Redis client), `jetleaf_core`  
> Benchmark: Spring Data Redis Streams

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_redis_streams` uses Redis Streams as a lightweight broker for teams already running Redis: `XADD` to publish, consumer groups with `XREADGROUP`, `XACK` on success, pending-entry recovery with `XAUTOCLAIM`, and trim policies to bound memory. It implements the `jetleaf_messaging` SPI and keeps Redis command shapes out of application code:
- **Consumer Groups, Not Fan-Out**: each entry goes to exactly one group member and is tracked in the Pending Entries List (PEL).
- **Durable Pending Entries**: an unacknowledged entry survives a consumer crash and is reclaimed later.
- **Explicit Acknowledgement**: `XACK` only after the messaging container reports handler success.
- **Bounded Memory**: `MAXLEN`/`MINID` trimming on write plus backlog monitoring.
- **Header Fidelity**: `jl_message_id`, `jl_correlation_id`, `traceparent` and user headers round-trip as fields.
- **Blocking I/O Isolation**: blocking reads own a dedicated connection and async loop.

### 1.2 Separation of Concerns & DRY Principles
```
┌─ APPLICATION ────────────────────────────────────────────┐
│ @MessageListener │ sagas │ idempotent projections        │
└──────────────────────────────────────────────────────────┘
┌─ jetleaf_messaging CONTAINER ENGINE ─────────────────────┐
│ ack modes │ redelivery │ idempotency │ dead letter        │
└──────────────────────────────────────────────────────────┘
┌─ jetleaf_redis_streams ADAPTER ──────────────────────────┐
│ producer │ consumer-group engine │ pending claimer       │
│ trim policy │ stream entry codec │ metrics │ health      │
└──────────────────────────────────────────────────────────┘
┌─ REDIS CLIENT (jetleaf_resource) + REDIS SERVER ─────────┐
│ RESP │ blocking read connection │ Streams │ PEL │ memory │
└──────────────────────────────────────────────────────────┘
```

The adapter owns Redis command shapes, the container owns delivery policy (ack, retry, dead letter, idempotency), and the codec owns field/byte mapping. No layer reaches around the one below it, and no Redis type leaks into a `@MessageListener` signature.

### 1.3 Non-Goals
- Redis Pub/Sub (fire-and-forget, no persistence, no acknowledgement).
- Redis Cluster rebalancing or slot migration; a stream is consumed from one key.
- Stream processing (windowing, joins, state stores) beyond consumer-group delivery.
- Sharing a connection, a blocking read, or any mutable state between isolates.
- Exactly-once delivery: Redis Streams is at-least-once by contract.

---

## 2. Package File Structure (`packages/jetleaf_redis_streams`)

```text
packages/jetleaf_redis_streams/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_redis_streams.dart          # Unified root export
│   └── src/
│       ├── adapter/redis_stream_broker_adapter.dart
│       ├── producer/
│       │   └── redis_stream_producer.dart
│       ├── consumer/
│       │   ├── redis_stream_listener_container.dart
│       │   ├── stream_read_loop.dart
│       │   └── stream_dispatcher.dart
│       ├── pending/
│       │   └── pending_entry_claimer.dart
│       ├── headers/
│       │   └── stream_entry_codec.dart
│       ├── trim/stream_trim_policy.dart
│       ├── commands/redis_stream_commands.dart
│       ├── config/redis_stream_properties.dart
│       └── health/redis_stream_health_indicator.dart
└── test/
    ├── adapter/redis_stream_broker_adapter_test.dart
    ├── consumer/
    │   ├── consumer_group_test.dart
    │   └── dispatcher_ack_test.dart
    ├── pending/pending_entry_claimer_test.dart
    ├── headers/stream_entry_codec_test.dart
    └── integration/redis_container_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Configuration Properties

```dart
final class RedisStreamProperties {
  final String url;
  final String stream, group, consumerName;
  final int count, concurrency;
  final Duration block, claimIdle, claimInterval;
  final bool groupCreateOnStart;
  final StreamTrimPolicy trim;

  const RedisStreamProperties({
    required this.url, required this.stream, required this.group,
    this.consumerName = 'consumer-1', this.count = 100,
    this.block = const Duration(seconds: 2), this.claimIdle = const Duration(seconds: 60),
    this.claimInterval = const Duration(seconds: 30), this.groupCreateOnStart = true,
    this.concurrency = 1, this.trim = const MaxLenTrimPolicy(100000),
  });
}
```

### 3.2 Trim Policies

```dart
sealed class StreamTrimPolicy {
  const StreamTrimPolicy();
  /// `MAXLEN` trimming; approximate (`~`) keeps `XADD` O(1) amortized.
  static StreamTrimPolicy maxLen(int maxLength, {bool approximate = true}) =>
      MaxLenTrimPolicy(maxLength, approximate: approximate);
  List<String> toAddArguments(DateTime now);
}

final class MaxLenTrimPolicy extends StreamTrimPolicy {
  final int maxLength;
  final bool approximate;
  const MaxLenTrimPolicy(this.maxLength, {this.approximate = true});
  @override
  List<String> toAddArguments(DateTime now) => ['MAXLEN', if (approximate) '~', '$maxLength'];
}
```

A `MINID` policy (`now - retention`) implements the same contract for time-based retention. `StreamTrimPolicy.maxLen(500000)` is the documented override point; `maxlen` in YAML is shorthand for the same policy.

### 3.3 Stream Identifiers

```dart
final class StreamMessageId implements Comparable<StreamMessageId> {
  final int milliseconds, sequence;
  const StreamMessageId(this.milliseconds, this.sequence);
  static const StreamMessageId zero = StreamMessageId(0, 0);
  static StreamMessageId parse(String raw) =>
      StreamMessageId(int.parse(raw.split('-')[0]), int.parse(raw.split('-')[1]));
  @override
  int compareTo(StreamMessageId other) => milliseconds == other.milliseconds
      ? sequence.compareTo(other.sequence) : milliseconds.compareTo(other.milliseconds);
}
```

Redis field values are byte strings; entries expose `Map<String, String> fields` and the codec owns binary-safe encoding.

### 3.4 Enums

```dart
/// Recovery strategy for entries left in the PEL by a dead consumer.
enum PendingClaimStrategy { autoClaim, claim }
```

`autoClaim` uses `XAUTOCLAIM` (Redis 6.2+, batched, cursor plus deleted ids); `claim` uses `XCLAIM` for older servers.

### 3.5 Exceptions

```dart
sealed class RedisStreamException implements Exception {
  final String message;
  const RedisStreamException(this.message);
}

final class StreamDecodeException extends RedisStreamException {
  final String entryId;
  const StreamDecodeException(this.entryId, super.message);
}
```

Redis error codes (`BUSYGROUP`, `NOGROUP`, `WRONGTYPE`) are classified by the command port and rethrown as `RedisStreamException` subtypes.

---

## 4. Abstraction Hierarchy

```dart
/// The narrow Redis port the adapter needs; `jetleaf_resource` implements it.
abstract interface class RedisStreamCommands {
  Future<StreamMessageId> add(String key, Map<String, String> fields, {StreamTrimPolicy? trim});
  Future<void> createGroup(String key, String group, {String start = r'$', bool mkStream = true});
  Future<List<StreamEntry>> readGroup(String key, String group, String consumer, int count, Duration block);
  Future<int> ack(String key, String group, List<StreamMessageId> ids);
  Future<PendingSummary> pendingSummary(String key, String group);
  Future<AutoClaimResult> autoClaim(String key, String group, String consumer, Duration minIdleTime, StreamMessageId start, int count);
  Future<int> trim(String key, StreamTrimPolicy policy);
  Future<StreamInfo> info(String key);
}

/// Encodes a Message to stream fields and back. AOT-safe: no mirrors.
abstract interface class StreamEntryCodec {
  Map<String, String> encode(Message<Object?> message);
  Message<Object?> decode(Map<String, String> fields, StreamMessageId id);
}

/// The running Redis consumer.
abstract interface class RedisStreamListener extends MessageListenerContainer {
  String get consumerName;
  Future<PendingSummary> pending();
}
```

`BrokerAdapter`, `MessageChannel`, `MessageListenerContainer` and `Disposable` come from `jetleaf_messaging`; this package never redefines them. `StreamEntry`, `PendingSummary`, `AutoClaimResult` and `StreamInfo` are value records in `commands/` and `pending/`, and pending recovery is specified in section 5.5.

---

## 5. Consumer-Group Engine Specification

### 5.1 Responsibilities
The engine owns group lifecycle, the blocking read, dispatch, acknowledgement and pending recovery. It never owns payload semantics: decoding is delegated to `StreamEntryCodec`, retry/dead-letter policy to the messaging container, and duplicate suppression to the configured `IdempotencyStore`.

### 5.2 Group Bootstrap Algorithm

```
on start:
  1. if group-create-on-start: XGROUP CREATE <stream> <group> $ MKSTREAM
       ├─ OK          → group created at the tail
       ├─ BUSYGROUP   → group already exists, continue
       └─ other error → fail startup (never consume blindly)
  2. resolve consumer name (configured > HOSTNAME + short suffix)
  3. start the pending-claim loop (when claim-idle > 0)
  4. start N blocking read loops (N = concurrency, one connection each)
```

Starting at `$` means a brand-new service does not replay history. Replaying from `0` is an explicit operator action (`XGROUP SETID`), never a startup default. `_ensureGroup()` retries only on `NOGROUP` and swallows `BUSYGROUP`.

### 5.3 Blocking Read Loop

```dart
Future<void> _readLoop() async {
  while (_running) {
    final entries = await _commands.readGroup(
      key: _stream, group: _group, consumer: _consumerName,
      count: _properties.count, block: _properties.block,
    );
    for (final entry in entries) {
      await _dispatcher.dispatch(entry); // ack on success, leave pending on failure
    }
  }
}
```

`XREADGROUP` with `BLOCK` parks the connection. Each read loop therefore gets its own connection; sharing the multiplexed command connection would stall every other Redis operation in the isolate. A connection error surfaces to the container's supervisor, which restarts the read after exponential backoff.

### 5.4 Dispatch & Acknowledgement

```dart
Future<void> dispatch(StreamEntry entry) async {
  try {
    final message = codec.decode(entry.fields, entry.id);
    await limiter.run(() => handler.handle(message));
    await commands.ack(stream, group, [entry.id]);
  } catch (_) {
    // No XACK: the entry stays pending for XAUTOCLAIM.
  }
}
```

`XACK` is unreachable when the handler throws: the entry stays pending and Redis increments its delivery counter. A decode failure is different: the entry can never succeed, so it is acked, counted as poison, and (when dead-letter is enabled) republished with `jl_exception_class` and the original fields.

### 5.5 Pending Recovery Algorithm

```
every claim-interval:
  cursor = 0-0
  do:
    XAUTOCLAIM <stream> <group> <consumer> <claim-idle> <cursor> COUNT <n>
      → next-cursor, claimed[], deleted[]
    XACK deleted[]; dispatch claimed[] (seeding jl_redis_delivery_count)
    cursor = next-cursor
  while cursor != 0-0 and running
```

`XAUTOCLAIM` increments the delivery counter of every claimed entry. The adapter exposes it as `jl_redis_delivery_count`; `jl_attempt` is seeded from it only when the messaging container has not already set one. `XCLAIM` is the single-id fallback selected by `PendingClaimStrategy.claim`.

### 5.6 Behavioural Rules

1. Messages are stored as fields: `payload`, `jl_message_id`, `jl_correlation_id`, `traceparent`, plus user headers.
2. Consumers join a group via `XGROUP CREATE ... MKSTREAM` at startup when enabled.
3. `XREADGROUP` uses `count` and `block`; processed entries are `XACK`ed.
4. On failure the entry stays pending; `XAUTOCLAIM` reclaims entries idle beyond `claim-idle` and redelivers them.
5. `maxlen` trimming bounds stream size; a warning is logged when entries are trimmed before delivery.
6. Ordering is per stream; consumer groups divide entries among consumers.
7. Delivery is at-least-once; consumers are idempotent by message ID.
8. Blocking reads run on a dedicated async loop and never block the main event loop.
9. `NOACK` is never used: every delivered entry is acknowledged or deliberately left pending.
10. Acknowledgement happens strictly after the handler future completes; batches are acked entry by entry.
11. Ids reported as deleted by `XAUTOCLAIM` are acked so the PEL does not accumulate ghosts.
12. Consumer names are unique per host: `HOSTNAME` plus a short random suffix, never a bare `HOSTNAME` shared by isolates.
13. Trimming on write is approximate by default (`MAXLEN ~`); delivered entries are acked, never `XDEL`ed.
14. Encoding is AOT-safe: no `dart:mirrors`, only explicit maps and `jsonEncode`/`jsonDecode` or a registered codec.
15. On stop the engine stops claiming, cancels the blocking read, drains in-flight handlers up to `shutdown-timeout`, acks successes, then closes connections.
16. Isolates share no memory: each isolate owns its connections, consumer name, limiter and codec instance.

### 5.7 Delivery Guarantees & Idempotency
Duplicates occur on reclaim after a crash, on reconnect after an ambiguous `XACK`, and when an entry is claimed after `claim-idle`. The adapter always propagates `jl_message_id` and integrates with the `IdempotencyStore` from `jetleaf_messaging`; a Redis-backed store can reuse the same client. Handler-side business keys remain the final defence for non-idempotent side effects.

---

## 6. Backend & Transport Architecture

### 6.1 Connection Topology
- One multiplexed RESP connection for `XADD`, `XACK`, `XPENDING`, `XINFO` and `XGROUP`.
- One dedicated connection per blocking read loop (`XREADGROUP BLOCK`).
- One connection for the claim loop when `claim-interval > 0`, so a slow `XAUTOCLAIM` never delays reads.
- Per-isolate clients; a connection is never shared across isolates. A reconnect re-establishes the blocking read, it never replays it.

### 6.2 Entry Encoding
A stream entry is a flat map of field name to byte string. The default `FieldStreamEntryCodec`:
- stores the JSON payload under `payload` and the media type under `content-type`;
- stringifies every header (`jl_message_id`, `jl_correlation_id`, `traceparent`, user headers) because Redis fields are byte strings;
- decodes by removing `payload`, restoring the remaining fields as headers, and defaulting `jl_message_id` to the stream id;
- throws `StreamDecodeException` when `payload` is missing.

Typed accessors (`getInt`, `getBool`) parse the string headers. Binary payloads need a custom codec (base64 envelope or MessagePack), because `jsonEncode` cannot represent `Uint8List`.

### 6.3 Memory, Trimming & Backlog Math
- Stream length is bounded on write; trimming is never the consumer's job.
- Consumer lag comes from `XINFO GROUPS` (`lag` on Redis 7, otherwise `entries-read` vs `entries-added`).
- If the group's `last-delivered-id` is older than the stream's `first-entry`, entries were trimmed before delivery: log a warning and increment `redis_streams_trimmed_before_delivery`.
- Pending backlog is the `XPENDING` length plus the oldest pending idle time; both are metrics and health checks.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Messaging SPI | `RedisStreamBrokerAdapter` Pod registered in `BrokerRegistry` |
| Redis client | Reuses the Redis abstraction from `jetleaf_resource` / `jetleaf_data` |
| Tracing | `traceparent` field injected on publish, extracted on consume |
| Actuator | Stream length, pending count, oldest pending idle time, claimed entries |
| Lifecycle | Create group on start; cancel blocking read and ack in-flight on stop |
| Idempotency | `RedisIdempotencyStore` may share the same Redis client |
| Health | `RedisStreamHealthIndicator`: `PING`, pending backlog, oldest idle time |

```yaml
jetleaf:
  messaging:
    redis-streams:
      url: redis://localhost:6379
      stream: orders
      group: orders-service
      consumer-name: #{HOSTNAME}
      count: 100
      block: 2s
      claim-idle: 60s
      maxlen: 100000
      group-create-on-start: true
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class RedisStreamsConfig {
  @Pod()
  StreamTrimPolicy streamTrimPolicy() => StreamTrimPolicy.maxLen(500000);

  @Pod()
  StreamEntryCodec streamEntryCodec() => MsgPackStreamEntryCodec();
}
```

Every default is guarded by `@ConditionalOnMissingPod`, so an application can replace trimming, encoding or recovery without forking the adapter.

---

## 9. Verification & Testing Strategy

1. **Producer Tests**: `XADD` field layout, trim arguments (`MAXLEN ~` vs exact, `MINID`), returned id, header stringification.
2. **Group Bootstrap Tests**: `MKSTREAM` creates the stream, `BUSYGROUP` is swallowed, `NOGROUP` triggers one recreate, other errors fail startup.
3. **Read Loop Tests**: `count` is respected, a block timeout yields an empty list without spinning, entries dispatch in stream order.
4. **Ack Tests**: `XACK` only after handler success; a thrown handler leaves the entry pending; a decode failure acks and dead-letters.
5. **Pending Recovery Tests**: a killed consumer's entries are reclaimed after `claim-idle`; delivery counts increment; deleted ids are acked; the cursor terminates at `0-0`.
6. **Trim Tests**: approximate `MAXLEN` bounds length; a trimmed-before-delivery condition emits the warning and metric.
7. **Codec Tests**: header round-trip, missing payload error, unknown fields preserved, binary payload via a custom codec, AOT compilation without mirrors.
8. **Shutdown Tests**: stopping during a blocking read returns promptly, in-flight handlers drain, successes are acked, pending entries remain.
9. **Backpressure & Multi-Isolate Tests**: a slow handler with bounded concurrency does not grow an unbounded buffer; two isolates with separate connections consume the same group without dispatching one entry to both simultaneously.
10. **Integration Harness**: a Redis container runs the full `jetleaf_messaging` contract suite (send/receive, ack/nack, redelivery, dead letter, header round-trip, ordering).
11. **Metrics Tests**: stream length, pending count and oldest idle time match injected data.

### 9.1 Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Producer/consumer with group | Basic consume and ack green |
| 2 | Pending recovery | Killed consumer's entries reclaimed |
| 3 | Metrics + trimming | Pending/lag metrics correct |

### 9.2 Risks

- **Stream growth** → trimming on write plus backlog monitoring.
- **Pending-entry buildup** → `claim-idle`, oldest-idle alerts, claim metrics.
- **Blocking reads** → dedicated connection and loop per reader.
- **Duplicates after reclaim** → idempotency store keyed by `jl_message_id`.
