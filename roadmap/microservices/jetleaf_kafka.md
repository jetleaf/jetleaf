# `jetleaf_kafka`: Architectural Specification & Implementation Roadmap

> **Kafka Producer and Consumer Adapter for Jetleaf Messaging**  
> Status: Canonical Production Specification  
> Package: `packages/jetleaf_kafka`  
> Depends on: `jetleaf_messaging`, `jetleaf_core`  
> Architectural Benchmark: Spring Kafka

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_kafka` is the first production broker adapter for `jetleaf_messaging`. It maps Jetleaf's transport SPI onto Apache Kafka while keeping Kafka types out of application code:
- **Keyed Publishing**: The record key determines the partition, preserving per-key ordering.
- **Consumer Groups**: Partition assignment, rebalance-safe offset commits, and bounded concurrency.
- **Manual Acknowledgement**: Offsets commit only after the handler succeeds.
- **Dead-Letter Topics**: Poison messages are published to `<topic>.DLT` with original headers and failure metadata.
- **Header Mapping**: Jetleaf headers and Kafka record headers round-trip losslessly.
- **Operational Visibility**: Consumer lag, redelivery and producer error metrics through `jetleaf_actuator`.
- **Strict Extensibility**: serializers, interceptors and rebalance listeners are Pods.

### 1.2 Separation of Concerns
```
┌────────────────────────────────────────────────────────────────────────┐
│                    APPLICATION @MessageListener                         │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                jetleaf_messaging CONTAINER ENGINE                      │
│        Ack modes │ redelivery │ idempotency │ dead letter              │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │ BrokerAdapter SPI
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     jetleaf_kafka ADAPTER                              │
│   KafkaBrokerAdapter │ KafkaProducerChannel │ KafkaListenerContainer   │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                    VETTED DART KAFKA CLIENT                            │
│              Producer │ Consumer │ Admin │ Serializers                 │
└────────────────────────────────────────────────────────────────────────┘
```

### 1.3 Non-Goals
- Kafka Streams-style processing (state stores, joins, windowing).
- A Kafka broker or topic manager beyond basic admin helpers.
- Exactly-once semantics when the underlying Dart client cannot expose transactions.
- Sharing consumers across isolates.

---

## 2. Package File Structure (`packages/jetleaf_kafka`)

```text
packages/jetleaf_kafka/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_kafka.dart
│   └── src/
│       ├── adapter/                      # KafkaBrokerAdapter
│       │   └── kafka_broker_adapter.dart
│       ├── producer/                     # Producer channel and options
│       │   ├── kafka_producer_channel.dart
│       │   ├── kafka_producer_factory.dart
│       │   └── kafka_serializer.dart
│       ├── consumer/                     # Listener container
│       │   ├── kafka_listener_container.dart
│       │   ├── kafka_message_source.dart
│       │   ├── offset_manager.dart
│       │   └── rebalance_listener.dart
│       ├── headers/                      # Header mapping
│       │   └── kafka_header_mapper.dart
│       ├── admin/                        # Topic helpers
│       │   └── kafka_admin.dart
│       ├── config/                       # Properties
│       │   └── kafka_properties.dart
│       ├── metrics/                      # Lag and throughput
│       │   └── kafka_metrics.dart
│       └── health/                       # Health indicator
│           └── kafka_health_indicator.dart
└── test/
    ├── adapter/
    │   └── kafka_broker_adapter_test.dart
    ├── producer/
    │   └── kafka_producer_test.dart
    ├── consumer/
    │   ├── rebalance_test.dart
    │   └── offset_commit_test.dart
    └── integration/
        └── kafka_container_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Configuration Properties

```dart
final class KafkaProperties {
  final List<String> bootstrapServers;
  final String clientId;
  final String? securityProtocol;
  final String? saslMechanism;
  final KafkaProducerProperties producer;
  final KafkaConsumerProperties consumer;

  const KafkaProperties({
    required this.bootstrapServers,
    required this.clientId,
    this.securityProtocol,
    this.saslMechanism,
    this.producer = const KafkaProducerProperties(),
    this.consumer = const KafkaConsumerProperties(),
  });
}

final class KafkaProducerProperties {
  final String acks;
  final int retries;
  final int lingerMs;
  final int batchSize;
  final bool enableIdempotence;
  const KafkaProducerProperties({
    this.acks = 'all',
    this.retries = 3,
    this.lingerMs = 5,
    this.batchSize = 16384,
    this.enableIdempotence = true,
  });
}

final class KafkaConsumerProperties {
  final String groupId;
  final String autoOffsetReset;
  final int maxPollRecords;
  final Duration sessionTimeout;
  final Duration heartbeatInterval;
  final String deadLetterTopicSuffix;
  const KafkaConsumerProperties({
    required this.groupId,
    this.autoOffsetReset = 'earliest',
    this.maxPollRecords = 500,
    this.sessionTimeout = const Duration(seconds: 45),
    this.heartbeatInterval = const Duration(seconds: 3),
    this.deadLetterTopicSuffix = '.DLT',
  });
}
```

### 3.2 Topic and Partition Model

```dart
final class TopicPartition {
  final String topic;
  final int partition;
  const TopicPartition(this.topic, this.partition);

  @override
  bool operator ==(Object other) =>
      other is TopicPartition && other.topic == topic && other.partition == partition;

  @override
  int get hashCode => Object.hash(topic, partition);
}

final class ConsumerRecord<T> {
  final String topic;
  final int partition;
  final int offset;
  final T? key;
  final T value;
  final Map<String, List<int>> headers;
  final DateTime timestamp;
  const ConsumerRecord({
    required this.topic,
    required this.partition,
    required this.offset,
    required this.value,
    required this.headers,
    required this.timestamp,
    this.key,
  });
}
```

---

## 4. Abstraction Hierarchy

```dart
/// Kafka adapter implementing the Jetleaf broker SPI.
final class KafkaBrokerAdapter implements BrokerAdapter {
  final KafkaProperties properties;
  final KafkaProducerFactory producerFactory;
  final KafkaAdmin admin;

  KafkaBrokerAdapter(this.properties, this.producerFactory, this.admin);

  @override
  String get id => 'kafka';

  @override
  Future<MessageChannel<Object?>> createProducer(BrokerProducerOptions options) =>
      KafkaProducerChannel(producerFactory.create(options), options);

  @override
  Future<MessageListenerContainer> createConsumer(BrokerConsumerOptions options) =>
      KafkaListenerContainer(properties, options);

  @override
  Future<void> dispose() async => admin.close();
}

/// Rebalance callbacks let the container drain safely.
abstract interface class RebalanceListener {
  Future<void> onPartitionsAssigned(Set<TopicPartition> partitions);
  Future<void> onPartitionsRevoked(Set<TopicPartition> partitions);
  Future<void> onPartitionsLost(Set<TopicPartition> partitions);
}

/// Offset bookkeeping is explicit, never auto-committed.
abstract interface class OffsetManager {
  Future<void> commit(TopicPartition partition, int offset);
  Future<void> commitAll(Map<TopicPartition, int> offsets);
  Future<void> commitSync();
}
```

---

## 5. Consumer Engine Specification

### 5.1 Poll Loop

```
poll(max.poll.records)
   │
   ▼
for each record ──► container.onMessage()
   │                    │
   │                    ├─ success → mark offset processed
   │                    └─ failure → nack / DLT
   ▼
commit processed offsets (sync)
   │
   ▼
pause if in-flight >= concurrency
```

### 5.2 Behavioural Rules

1. `enable.auto.commit` is always `false`; the container commits after processing.
2. On rebalance (`onPartitionsRevoked`), the container pauses fetching, waits for in-flight handlers to finish, commits processed offsets, and releases the partitions.
3. On `onPartitionsLost`, uncommitted work is discarded and redelivered to the new owner.
4. Records are processed with bounded concurrency; answers are committed in offset order to avoid gaps.
5. After `maxAttempts`, the record is produced to the dead-letter topic with `jl_exception_class`, `jl_exception_message`, `jl_original_destination` and `jl_attempt` headers, then the offset is committed.
6. Keyed records preserve order for the same key.
7. `max.poll.records` is the prefetch bound; pause/resume provides backpressure when `jetleaf_reactor` is available.
8. A deserialization failure is routed to the DLT without invoking the handler.

### 5.3 Exactly-Once
The adapter documents at-least-once as the contract. If the chosen Dart client exposes transactions, `transactionalId` enables `read-process-write` exactly-once; otherwise the option is rejected with a clear error instead of pretending.

---

## 6. Producer Architecture

```dart
final class KafkaProducerChannel implements MessageChannel<Object?> {
  final KafkaProducer _producer;
  final BrokerProducerOptions options;
  KafkaProducerChannel(this._producer, this.options);

  @override
  Future<bool> send(Message<Object?> message) async {
    final key = message.headers.getString(HeaderNames.messageId);
    await _producer.send(
      topic: options.destination,
      key: key,
      value: message.payload,
      headers: KafkaHeaderMapper.toKafka(message.headers),
    );
    return true;
  }
}
```

- `acks=all` and idempotence are the defaults.
- Send failures surface as `MessageDeliveryException`; the container decides whether to retry.
- Headers map one-to-one; multi-value headers are preserved as lists.
- Transactional producers commit per chunk when enabled.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Messaging SPI | `KafkaBrokerAdapter` registered in `BrokerRegistry` |
| Tracing | `traceparent` injected into record headers, extracted on consume |
| Actuator | Lag per partition, consumed/failed/redelivered counts, producer errors |
| Lifecycle | Subscribe on start, commit and unsubscribe on stop |
| Reactor | Pause/resume mapped to demand |
| Idempotency | Container-level store shared with `jetleaf_messaging` |

```yaml
jetleaf:
  messaging:
    kafka:
      bootstrap-servers: localhost:9092
      client-id: orders-service
      security-protocol: PLAINTEXT
      producer:
        acks: all
        retries: 3
        linger-ms: 5
        batch-size: 16384
        enable-idempotence: true
      consumer:
        group-id: orders-service
        auto-offset-reset: earliest
        max-poll-records: 500
        session-timeout: 45s
        heartbeat-interval: 3s
        dead-letter-topic-suffix: .DLT
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class KafkaConfig {
  @Pod()
  KafkaSerializer<Object?> auditSerializer() => JsonKafkaSerializer();

  @Pod()
  RebalanceListener auditRebalanceListener(ApplicationEventBus bus) =>
      AuditRebalanceListener(bus);

  @Pod()
  KafkaInterceptor tenantInterceptor() => TenantHeaderInterceptor();

  @Pod()
  OffsetManager offsetManager(KafkaClient client) => TransactionalOffsetManager(client);
}
```

Every default is guarded by `@ConditionalOnMissingPod`, so the adapter can be replaced without forking.

---

## 9. Verification & Testing Strategy

1. **Producer Tests**: Keyed round-trip, header fidelity, error propagation.
2. **Consumer Tests**: Manual commit after success, no commit after failure, redelivery, DLT routing.
3. **Rebalance Tests**: Revoke drains in-flight work and commits; lost partitions are redelivered.
4. **Ordering Tests**: Same key always lands on one partition and is processed in order.
5. **Backpressure Tests**: Bounded `max.poll.records` with a slow handler.
6. **Exactly-Once Gate**: Transactional mode is tested only when the client supports it; otherwise the option fails fast.
7. **Integration Harness**: A Kafka container (or an embedded alternative) runs the full `jetleaf_messaging` contract suite.
8. **Metrics Tests**: Lag and counters match injected records.
