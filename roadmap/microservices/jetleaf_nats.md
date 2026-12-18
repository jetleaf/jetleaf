# `jetleaf_nats`: Architectural Specification & Implementation Roadmap

> **NATS Core and JetStream Adapter for Jetleaf Messaging**  
> Status: Canonical Production Specification  
> Package: `packages/jetleaf_nats`  
> Depends on: `jetleaf_messaging`, `jetleaf_core`  
> Architectural Benchmark: NATS JetStream client conventions

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_nats` adds a lightweight, high-throughput transport for teams that already run NATS:
- **Two Delivery Modes**: Core NATS (at-most-once) and JetStream (persistent, at-least-once), with JetStream as the default.
- **Durable Consumers**: explicit ack, `nak` with delay, max deliver, ack wait.
- **Deduplication**: the JetStream dedup window keyed by `jl_message_id`.
- **Subject Routing**: wildcard subjects (`*`, `>`) for consumers.
- **Bounded Buffering**: pending limits and `MaxAckPending` instead of unbounded queues.
- **Clean Shutdown**: connection drain before close.
- **Extensibility**: connection customizers and stream policies are Pods.

### 1.2 Separation of Concerns
```
┌────────────────────────────────────────────────────────────────────────┐
│                    APPLICATION @MessageListener                         │
└───────────────────────────────────┬────────────────────────────────────┘
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                jetleaf_messaging CONTAINER ENGINE                      │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │ BrokerAdapter SPI
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     jetleaf_nats ADAPTER                               │
│       NatsBrokerAdapter │ JetStream container │ Core container         │
└───────────────────────────────────┬────────────────────────────────────┘
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                        DART NATS CLIENT                                │
│      Connection │ JetStream context │ Subscription │ Publish           │
└────────────────────────────────────────────────────────────────────────┘
```

### 1.3 Non-Goals
- NATS KV and Object Store APIs in v1.
- Cluster management or account/JWT administration.
- Stream processing.
- Sharing connections across isolates.

---

## 2. Package File Structure (`packages/jetleaf_nats`)

```text
packages/jetleaf_nats/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_nats.dart
│   └── src/
│       ├── adapter/                     # NatsBrokerAdapter
│       │   └── nats_broker_adapter.dart
│       ├── core/                        # Core NATS transport
│       │   ├── core_producer.dart
│       │   └── core_container.dart
│       ├── jetstream/                   # JetStream transport
│       │   ├── jetstream_producer.dart
│       │   ├── jetstream_container.dart
│       │   ├── stream_manager.dart
│       │   └── consumer_manager.dart
│       ├── headers/                     # Header mapping
│       │   └── nats_header_mapper.dart
│       ├── config/                      # Properties
│       │   └── nats_properties.dart
│       ├── metrics/                     # Metrics
│       │   └── nats_metrics.dart
│       └── health/                      # Health indicator
│           └── nats_health_indicator.dart
└── test/
    ├── core/
    │   └── core_transport_test.dart
    ├── jetstream/
    │   ├── ack_test.dart
    │   ├── dedup_test.dart
    │   └── max_deliver_test.dart
    └── integration/
        └── nats_container_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Properties

```dart
enum NatsDeliveryMode { core, jetStream }

final class NatsProperties {
  final String url;
  final String? token;
  final NatsDeliveryMode deliveryMode;
  final JetStreamProperties jetStream;
  final int pendingMessagesLimit;
  const NatsProperties({
    required this.url,
    this.token,
    this.deliveryMode = NatsDeliveryMode.jetStream,
    this.jetStream = const JetStreamProperties(),
    this.pendingMessagesLimit = 65536,
  });
}

final class JetStreamProperties {
  final String stream;
  final List<String> subjects;
  final String durableName;
  final Duration ackWait;
  final int maxDeliver;
  final int maxAckPending;
  final Duration dedupWindow;
  const JetStreamProperties({
    this.stream = 'JETLEAF',
    this.subjects = const ['>'],
    this.durableName = 'jetleaf',
    this.ackWait = const Duration(seconds: 30),
    this.maxDeliver = 5,
    this.maxAckPending = 100,
    this.dedupWindow = const Duration(minutes: 2),
  });
}
```

### 3.2 Stream and Consumer Descriptors

```dart
final class StreamConfiguration {
  final String name;
  final List<String> subjects;
  final RetentionPolicy retention;
  final int? maxMessages;
  final Duration? maxAge;
  const StreamConfiguration({
    required this.name,
    required this.subjects,
    this.retention = RetentionPolicy.limits,
    this.maxMessages,
    this.maxAge,
  });
}

enum RetentionPolicy { limits, interest, workQueue }

final class ConsumerConfiguration {
  final String durableName;
  final String? filterSubject;
  final Duration ackWait;
  final int maxDeliver;
  final int maxAckPending;
  const ConsumerConfiguration({
    required this.durableName,
    this.filterSubject,
    this.ackWait = const Duration(seconds: 30),
    this.maxDeliver = 5,
    this.maxAckPending = 100,
  });
}
```

---

## 4. Abstraction Hierarchy

```dart
/// NATS adapter implementing the Jetleaf broker SPI.
final class NatsBrokerAdapter implements BrokerAdapter {
  final NatsProperties properties;
  NatsBrokerAdapter(this.properties);

  @override
  String get id => 'nats';

  @override
  Future<MessageChannel<Object?>> createProducer(BrokerProducerOptions options) =>
      properties.deliveryMode == NatsDeliveryMode.jetStream
          ? JetStreamProducer(properties, options)
          : CoreNatsProducer(properties, options);

  @override
  Future<MessageListenerContainer> createConsumer(BrokerConsumerOptions options) =>
      properties.deliveryMode == NatsDeliveryMode.jetStream
          ? JetStreamListenerContainer(properties, options)
          : CoreNatsListenerContainer(properties, options);

  @override
  Future<void> dispose() async { /* drain connection */ }
}

/// Customises connection options before connect.
abstract interface class NatsConnectionCustomizer {
  void customize(NatsConnectionOptions options);
}

/// Owns stream and consumer provisioning.
abstract interface class StreamManager {
  Future<void> ensureStream(StreamConfiguration configuration);
  Future<void> ensureConsumer(String stream, ConsumerConfiguration configuration);
  Future<void> deleteConsumer(String stream, String consumer);
}
```

---

## 5. Delivery Engine Specification

### 5.1 Core vs JetStream

| Concern | Core NATS | JetStream |
|---|---|---|
| Delivery | At-most-once | At-least-once |
| Persistence | No | Yes |
| Ack | None | Explicit |
| Redelivery | No | `nak`, ack wait, max deliver |
| Dedup | No | Dedup window |
| Backpressure | Slow-consumer errors | Pending limits + `MaxAckPending` |

### 5.2 JetStream Consumer Algorithm

```dart
Future<void> onMessage(JetStreamMessage message) async {
  final attempt = (message.metadata.numDelivered ?? 1);
  try {
    if (idempotencyEnabled && await store.contains(message.headers.getString(HeaderNames.messageId))) {
      await message.ack();
      return;
    }
    await limiter.run(() => invoker.invoke(message.toMessage()));
    await message.ack();
  } catch (error, stackTrace) {
    if (attempt >= maxDeliver) {
      await deadLetter(message, error, stackTrace, attempt);
      await message.ack();
    } else {
      await message.nakWithDelay(backoff(attempt));
    }
  }
}
```

### 5.3 Behavioural Rules

1. Core mode is at-most-once; the adapter logs a warning when it is selected outside development.
2. JetStream consumers are durable and ack explicitly; `ackWait` bounds handler time.
3. `nakWithDelay` implements retry backoff; `maxDeliver` bounds attempts.
4. `msg-id` deduplication maps to `jl_message_id` within the dedup window.
5. Subject wildcards (`*`, `>`) are supported for consumer filters.
6. Headers map to NATS headers; payloads stay bytes.
7. `MaxAckPending` and pending-message limits bound memory; a slow consumer is rejected, not buffered forever.
8. On shutdown the connection is drained, flushing pending publishes and stopping subscriptions.

---

## 6. Stream Architecture

- One stream per bounded context is recommended (`ORDERS`, `INVENTORY`), with subjects `orders.>`, etc.
- The adapter ensures the stream exists when `stream-create-on-start` is true; existing configuration is not overwritten.
- Durable consumers are named from `durable-name` plus the listener group.
- Work-queue retention is supported for point-to-point processing; limits retention for event fan-out.
- Stream limits (`max-messages`, `max-age`) prevent unbounded disk growth.
- Consumer deletion happens on deregistration only when `cleanup-on-shutdown` is enabled.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Messaging SPI | `NatsBrokerAdapter` in the registry |
| Tracing | `traceparent` in NATS headers |
| Actuator | Pending messages, ack/nak, redeliveries, connection state |
| Lifecycle | Ensure stream/consumer on start; drain on stop |
| Reactor | Pending limits map to demand |
| Idempotency | Shared store from `jetleaf_messaging` |

```yaml
jetleaf:
  messaging:
    nats:
      url: nats://localhost:4222
      token: ${NATS_TOKEN}
      delivery-mode: jetstream
      pending-messages-limit: 65536
      jetstream:
        stream: JETLEAF
        subjects: ["orders.>", "inventory.>"]
        durable-name: orders-service
        ack-wait: 30s
        max-deliver: 5
        max-ack-pending: 100
        dedup-window: 2m
        stream-create-on-start: true
        cleanup-on-shutdown: false
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class NatsConfig {
  @Pod()
  NatsConnectionCustomizer tlsCustomizer(Environment environment) =>
      (options) => options.tlsContext = createTlsContext(environment);

  @Pod()
  StreamManager streamManager(NatsClient client) => DefaultStreamManager(client);

  @Pod()
  NatsJetStreamRetentionPolicy retentionPolicy() =>
      NatsJetStreamRetentionPolicy.workQueue;
}
```

---

## 9. Verification & Testing Strategy

1. **Core Tests**: publish/subscribe over a subject; wildcard matching.
2. **JetStream Tests**: durable delivery, explicit ack, `nak` redelivery, max deliver, dedup window, `MaxAckPending` backpressure.
3. **Stream Tests**: idempotent stream/consumer creation; existing configuration preserved; retention policies.
4. **Shutdown Tests**: drain flushes publishes; no messages after close.
5. **Header Tests**: round-trip of user and Jetleaf headers.
6. **Integration Harness**: a NATS container with JetStream enabled runs the shared `jetleaf_messaging` contract suite.
7. **Metrics Tests**: pending and redelivery counts match injected traffic.
