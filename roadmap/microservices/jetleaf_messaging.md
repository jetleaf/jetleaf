# `jetleaf_messaging`: Architectural Specification & Implementation Roadmap

> **Broker-Agnostic Messaging, Listener Containers and Codecs for Dart**  
> Status: Canonical Production Specification  
> Package: `packages/jetleaf_messaging`  
> Depends on: `jetleaf_core`, `jetson`  
> Architectural Benchmark: Spring Messaging / Spring Cloud Stream

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_messaging` is the contract layer of Jetleaf's distributed-systems family. Every broker adapter (`jetleaf_kafka`, `jetleaf_amqp`, `jetleaf_nats`, `jetleaf_redis_streams`, `jetleaf_pubsub`) implements the interfaces defined here, and application code depends only on this package:
- **Broker-Agnostic Contracts**: `Message<T>`, `MessageChannel<T>`, `MessagePublisher<T>`, `MessageHandler<T>` and `MessageConverter`.
- **Declarative Listeners**: `@MessageListener` methods are discovered at build time by `jetleaf_tools` and bound to broker containers.
- **Explicit Delivery Semantics**: at-least-once by default, with acknowledgement modes, dead letters and redelivery accounting.
- **Idempotent Consumption**: an atomic idempotency claim protocol that suppresses duplicate delivery; handlers still own their business-side idempotency boundary.
- **Header Propagation**: trace and correlation context travel by default; tenant and authorization metadata require an explicit trusted-destination policy.
- **A Test Transport**: an in-memory broker lets applications and framework tests exercise the full contract without Docker.
- **Enterprise Extensibility**: transports, converters, idempotency stores and listener containers are all replaceable through Jetleaf Pods.

### 1.2 Separation of Concerns & DRY Principles
```
┌────────────────────────────────────────────────────────────────────────┐
│                        APPLICATION HANDLERS                            │
│        @MessageListener methods, domain services, sagas               │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     MESSAGING CONTRACT LAYER                           │
│   Message<T> │ MessageHeaders │ MessagePublisher │ MessageHandler      │
│   MessageConverter │ Acknowledgment │ IdempotencyStore                  │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                    LISTENER CONTAINER ENGINE                           │
│   Method binding │ Ack modes │ Concurrency │ Redelivery │ Dead letter   │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                        BROKER ADAPTER SPI                              │
│   BrokerAdapter │ BrokerProducerOptions │ BrokerConsumerOptions         │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                      TRANSPORT IMPLEMENTATIONS                         │
│   InMemoryBroker │ Kafka │ AMQP │ NATS │ Redis Streams │ Pub/Sub         │
└────────────────────────────────────────────────────────────────────────┘
```

The contract layer never imports a broker client. Adapters never leak vendor types into application code. The container engine is transport-agnostic and is tested against the in-memory transport.

### 1.3 Non-Goals
- Implementing a broker or a stream-processing engine (windowing, joins, state stores).
- Vendor-specific configuration and headers (adapters own those).
- Cross-process exactly-once delivery as a default promise.
- Sharing memory between isolates.

---

## 2. Package File Structure (`packages/jetleaf_messaging`)

```text
packages/jetleaf_messaging/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_messaging.dart              # Unified root export
│   └── src/
│       ├── core/                          # Message model and protocols
│       │   ├── message.dart
│       │   ├── message_headers.dart
│       │   ├── message_channel.dart
│       │   ├── message_publisher.dart
│       │   ├── message_handler.dart
│       │   ├── message_converter.dart
│       │   ├── acknowledgment.dart
│       │   └── exceptions.dart
│       ├── annotation/                    # Declarative listeners
│       │   ├── enable_messaging.dart
│       │   ├── message_listener.dart
│       │   └── message_endpoint.dart
│       ├── codec/                         # Payload conversion
│       │   ├── json_message_converter.dart
│       │   ├── string_message_converter.dart
│       │   └── composite_message_converter.dart
│       ├── container/                     # Listener lifecycle
│       │   ├── message_listener_container.dart
│       │   ├── default_listener_container.dart
│       │   ├── listener_endpoint.dart
│       │   ├── listener_invoker.dart
│       │   ├── ack_mode.dart
│       │   └── concurrency_limiter.dart
│       ├── headers/                       # Header names and accessors
│       │   ├── header_names.dart
│       │   └── message_header_accessor.dart
│       ├── idempotency/                   # Duplicate suppression
│       │   ├── idempotency_store.dart
│       │   ├── in_memory_idempotency_store.dart
│       │   └── sql_idempotency_store.dart
│       ├── transport/                     # Broker SPI
│       │   ├── broker_adapter.dart
│       │   ├── broker_producer_options.dart
│       │   ├── broker_consumer_options.dart
│       │   └── broker_registry.dart
│       ├── memory/                        # In-memory transport for tests
│       │   ├── in_memory_broker_adapter.dart
│       │   ├── in_memory_channel.dart
│       │   └── in_memory_destination.dart
│       ├── config/                        # Messaging configuration
│       │   └── messaging_properties.dart
│       ├── metrics/                       # Actuator metrics
│       │   └── messaging_metrics.dart
│       └── health/                        # Health indicator
│           └── messaging_health_indicator.dart
└── test/
    ├── core/
    │   ├── message_test.dart
    │   └── headers_test.dart
    ├── codec/
    │   └── json_message_converter_test.dart
    ├── container/
    │   ├── listener_container_test.dart
    │   ├── ack_mode_test.dart
    │   └── dead_letter_test.dart
    ├── idempotency/
    │   └── idempotency_store_test.dart
    └── memory/
        └── in_memory_transport_contract_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Message Model

```dart
/// An immutable payload plus metadata travelling through the system.
final class Message<T> {
  final T payload;
  final MessageHeaders headers;
  const Message(this.payload, {this.headers = const MessageHeaders.empty()});

  Message<R> withPayload<R>(R payload) => Message<R>(payload, headers: headers);
}

/// Immutable logical headers. The wire representation is restricted to UTF-8
/// strings and bytes by the adapter's HeaderCodec; arbitrary Dart objects
/// must never cross a broker boundary as native headers.
final class MessageHeaders {
  final Map<String, Object?> _values;
  const MessageHeaders(this._values);
  const MessageHeaders.empty() : _values = const {};

  Object? get(String key) => _values[key];
  String? getString(String key) => _values[key] as String?;
  int? getInt(String key) => _values[key] as int?;

  MessageHeaders with(String key, Object? value) =>
      MessageHeaders({..._values, key: value});

  MessageHeaders remove(String key) =>
      MessageHeaders({..._values}..remove(key));

  Map<String, Object?> asMap() => Map.unmodifiable(_values);
}
```

Header names are normalized to lower-case ASCII. `jl_message_id`, tracing
headers and delivery metadata are reserved: producer code creates the message
ID once and application code cannot overwrite reserved values after sealing.
Adapters enforce their documented header-size and value-type limits rather than
silently dropping metadata.

### 3.2 Well-Known Headers

```dart
abstract final class HeaderNames {
  static const String messageId = 'jl_message_id';
  static const String correlationId = 'jl_correlation_id';
  static const String tenantId = 'jl_tenant_id';
  static const String traceParent = 'traceparent';
  static const String traceState = 'tracestate';
  static const String contentType = 'content-type';
  static const String replyTo = 'jl_reply_to';
  static const String authorization = 'authorization';
  static const String attempt = 'jl_attempt';
  static const String exceptionClass = 'jl_exception_class';
  static const String exceptionMessage = 'jl_exception_message';
  static const String originalDestination = 'jl_original_destination';
}
```

### 3.3 Declarative Annotations

```dart
@Target({TargetKind.classType})
final class EnableMessaging extends ReflectableAnnotation {
  const EnableMessaging();
  @override
  Type get annotationType => EnableMessaging;
}

@Target({TargetKind.method})
final class MessageListener extends ReflectableAnnotation {
  /// Destination (topic, exchange/routing key, subject, stream).
  final String? destination;

  /// Consumer group / queue name.
  final String? group;

  /// Acknowledgement behaviour.
  final AckMode ackMode;

  /// Maximum delivery attempts before dead-lettering.
  final int maxAttempts;

  const MessageListener({
    this.destination,
    this.group,
    this.ackMode = AckMode.auto,
    this.maxAttempts = 3,
  });

  @override
  Type get annotationType => MessageListener;
}

enum AckMode { auto, manual, batch }
```

### 3.4 Exceptions

```dart
sealed class MessagingException implements Exception {
  final String message;
  const MessagingException(this.message);
  @override
  String toString() => '$runtimeType: $message';
}

final class MessageConversionException extends MessagingException {
  const MessageConversionException(super.message);
}

final class MessageDeliveryException extends MessagingException {
  final Object? cause;
  const MessageDeliveryException(super.message, {this.cause});
}

final class PoisonMessageException extends MessagingException {
  final int attempts;
  const PoisonMessageException(this.attempts)
      : super('Message exceeded the maximum delivery attempts.');
}

final class NoBrokerAvailableException extends MessagingException {
  const NoBrokerAvailableException() : super('No broker adapter is registered for the request.');
}
```

---

## 4. Abstraction Hierarchy

```dart
/// A destination to which messages can be sent.
abstract interface class MessageChannel<T> {
  Future<bool> send(Message<T> message);
}

/// A high-level publisher that resolves destinations and converts payloads.
abstract interface class MessagePublisher<T> {
  Future<void> publish(Message<T> message);
}

/// A consumer callback.
abstract interface class MessageHandler<T> {
  Future<void> handle(Message<T> message);
}

/// Converts between domain payloads and wire representations.
abstract interface class MessageConverter {
  Object? fromMessage(Message<Object?> message, Type targetType);
  Message<Object?> toMessage(Object payload, MessageHeaders headers);
}

/// Explicit acknowledgement for manual/batch modes.
abstract interface class Acknowledgment {
  Future<void> ack();
  Future<void> nack({bool requeue = true});
}

final class IdempotencyClaim {
  final String key;
  final bool isCompleted;
  final bool isInProgress;
  const IdempotencyClaim(this.key, {this.isCompleted = false, this.isInProgress = false});
}

/// Implementations must acquire a key atomically. `contains` followed by
/// `remember` is racy under concurrent consumers and is not an allowed SPI.
abstract interface class IdempotencyStore {
  Future<IdempotencyClaim> claim(String key, {Duration? ttl});
  Future<void> complete(IdempotencyClaim claim);
  Future<void> release(IdempotencyClaim claim);
}

/// A running consumer.
abstract interface class MessageListenerContainer implements Disposable {
  void start();
  void stop();
  bool isRunning();
}

/// The SPI every broker implements.
abstract interface class BrokerAdapter extends Disposable {
  String get id;
  Future<MessageChannel<Object?>> createProducer(BrokerProducerOptions options);
  Future<MessageListenerContainer> createConsumer(BrokerConsumerOptions options);
}

/// Registry of available adapters, selected by transport name.
abstract interface class BrokerRegistry {
  void register(BrokerAdapter adapter);
  BrokerAdapter? get(String id);
  List<BrokerAdapter> getAll();
}
```

---

## 5. Listener Container Engine

### 5.1 Method Binding

`ListenerEndpoint` describes one annotated method:

```dart
final class ListenerEndpoint {
  final String id;
  final String destination;
  final String? group;
  final AckMode ackMode;
  final int maxAttempts;
  final List<ParameterBinding> parameters;
  final InvocableMethod method;
  const ListenerEndpoint({
    required this.id,
    required this.destination,
    required this.ackMode,
    required this.maxAttempts,
    required this.parameters,
    required this.method,
    this.group,
  });
}

enum ParameterBinding {
  payload,        // T
  message,        // Message<T>
  headers,        // MessageHeaders
  acknowledgment, // Acknowledgment
}
```

The invoker resolves arguments in that order and rejects unsupported parameter types at startup, not at delivery time.

### 5.2 Delivery Algorithm

```dart
Future<void> onMessage(Message<Object?> message) async {
  final attempt = (message.headers.getInt(HeaderNames.attempt) ?? 0) + 1;

  final claim = idempotencyEnabled
      ? await idempotencyStore.claim(messageId(message), ttl: idempotencyTtl)
      : null;
  if (claim?.isCompleted == true) {
    await acknowledgment.ack();
    return;
  }
  if (claim?.isInProgress == true) {
    await acknowledgment.nack(requeue: true);
    return;
  }

  try {
    await concurrencyLimiter.run(() => invoker.invoke(message));
    if (claim != null) await idempotencyStore.complete(claim);
    await acknowledgment.ack();
  } catch (error, stackTrace) {
    if (claim != null) await idempotencyStore.release(claim);
    if (attempt >= maxAttempts) {
      await deadLetter(message, error, stackTrace, attempt);
      await acknowledgment.ack(); // do not requeue forever
      return;
    }

    await acknowledgment.nack(requeue: true);
    metrics.redelivered.increment();
  }
}
```

### 5.3 Behavioural Rules

1. `AckMode.auto` acknowledges after the handler returns; `manual` hands the `Acknowledgment` to the handler; `batch` acknowledges the last offset of a poll.
2. A handler failure nacks with requeue until `maxAttempts`, then dead-letters.
3. Poison messages are never retried forever; the attempt count is carried in `jl_attempt`.
4. Idempotency is keyed by `jl_message_id` (or a business key) through an atomic claim/complete/release lifecycle. A claim must share the transaction with the business write when exactly-once effect is required; otherwise the documented guarantee remains at-least-once.
5. Ordering is guaranteed per partition/key only.
6. Prefetch/concurrency are bounded; a saturated limiter applies backpressure to the broker where supported.
7. A handler that throws inside a `Flux` is treated like any async failure; the container awaits the future.
8. Listener shutdown cancels the broker subscription, drains in-flight handlers up to `shutdown-timeout`, then disposes.

---

## 6. Transport SPI & In-Memory Broker

### 6.1 Options

```dart
final class BrokerProducerOptions {
  final String destination;
  final bool transactional;
  final Map<String, Object?> properties;
  const BrokerProducerOptions({
    required this.destination,
    this.transactional = false,
    this.properties = const {},
  });
}

final class BrokerConsumerOptions {
  final String destination;
  final String? group;
  final int concurrency;
  final int prefetch;
  final AckMode ackMode;
  final String? deadLetterDestination;
  const BrokerConsumerOptions({
    required this.destination,
    required this.concurrency,
    required this.prefetch,
    required this.ackMode,
    this.group,
    this.deadLetterDestination,
  });
}
```

### 6.2 In-Memory Adapter

`InMemoryBrokerAdapter` provides:
- Named destinations backed by broadcast streams.
- Consumer groups that deliver each message to one member.
- Configurable redelivery and dead-letter behaviour.
- A `failNextDelivery()` test hook.

It is the reference implementation of the contract suite and is shipped (not test-only) so applications can exercise messaging without a broker.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Pods | `@EnableMessaging`; adapters, registry, containers and stores are Pods |
| Serialization | `jetson` through `JsonMessageConverter` |
| Lifecycle | Containers start on `ContextStartedEvent` and stop on `ContextClosedEvent` / `@PreDestroy` |
| Events | `MessageReceivedEvent`, `MessageFailedEvent`, `MessageDeadLetteredEvent` |
| Tracing | Header injection/extraction delegated to `jetleaf_tracing` |
| Actuator | Processed, failed, redelivered, dead-lettered, consumer lag |
| Reactor | Optional demand bridge when `jetleaf_reactor` is available |
| Scheduling | Retry/republish tasks for dead-letter handling |

```yaml
jetleaf:
  messaging:
    default-transport: kafka
    listener:
      concurrency: 4
      prefetch: 32
      max-attempts: 3
      ack-mode: auto
      shutdown-timeout: 15s
      dead-letter-enabled: true
    converter:
      content-type: application/json
      trusted-packages: [com.example]
    idempotency:
      enabled: true
      store: memory            # memory | sql
      ttl: 24h
      key-header: jl_message_id
```

---

## 8. Extensibility: Overriding Built-In Implementations

### 8.1 Custom Broker Adapter

```dart
@Configuration()
final class CompanyMessagingConfig {
  @Pod()
  BrokerAdapter companyBroker() => CompanyBrokerAdapter();

  @Pod()
  MessageConverter protobufConverter() => ProtobufMessageConverter();

  @Pod()
  IdempotencyStore redisIdempotency(RedisClient redis) =>
      RedisIdempotencyStore(redis);
}
```

### 8.2 Custom Converter

```dart
final class TenantEnvelopeConverter implements MessageConverter {
  final JsonMessageConverter _delegate = JsonMessageConverter();

  @override
  Object? fromMessage(Message<Object?> message, Type targetType) {
    final tenant = message.headers.getString(HeaderNames.tenantId);
    TenantContext.run(tenant, () => _delegate.fromMessage(message, targetType));
    return _delegate.fromMessage(message, targetType);
  }

  @override
  Message<Object?> toMessage(Object payload, MessageHeaders headers) =>
      _delegate.toMessage(payload, headers.with(HeaderNames.tenantId, TenantContext.currentId()));
}
```

---

## 9. Verification & Testing Strategy

1. **Message Model Tests**: Header immutability, typed accessors, case handling and payload mapping.
2. **Converter Tests**: JSON round-trips, unknown fields, polymorphic envelopes, rejection of untrusted types.
3. **Container Contract Tests**: The same suite runs against the in-memory adapter and every broker adapter (send/receive, ack/nack, redelivery, dead letter, ordering per key, idempotent consumption, header round-trip).
4. **Ack Mode Tests**: Auto, manual and batch semantics, including nack/requeue and poison-message routing.
5. **Idempotency Tests**: Duplicate suppression within TTL, across restarts for the SQL store, and failure does not remember the key.
6. **Backpressure Tests**: A slow handler with bounded prefetch does not buffer unboundedly.
7. **Lifecycle Tests**: Start/stop/drain, no in-flight handler after shutdown, no leaked subscriptions.
8. **Broker Integration Harness**: Real Kafka/AMQP/NATS/Redis containers (gated on Docker) exercise the same contract suite.
