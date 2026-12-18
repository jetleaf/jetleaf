# `jetleaf_amqp`: Architectural Specification & Implementation Roadmap

> **RabbitMQ / AMQP 0-9-1 Adapter for Jetleaf Messaging**  
> Status: Canonical Production Specification  
> Package: `packages/jetleaf_amqp`  
> Depends on: `jetleaf_messaging`, `jetleaf_core`  
> Architectural Benchmark: Spring AMQP / Spring Rabbit

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_amqp` brings RabbitMQ to Jetleaf for teams that prefer exchange-based routing over log-based brokers:
- **Declarative Topology**: exchanges, queues, bindings and dead-letter exchanges declared idempotently at startup.
- **Publisher Confirms**: the producer knows when RabbitMQ accepted a message.
- **Mandatory Returns**: unroutable messages are surfaced instead of silently dropped.
- **Manual Acknowledgement**: `ack`, `nack(requeue)` and dead-letter routing with `x-death` awareness.
- **Prefetch-Based Backpressure**: `basic.qos` bounds unacknowledged deliveries.
- **Automatic Recovery**: bounded-backoff reconnect of connections and channels.
- **Extensibility**: admin, post-processors, connection customizers and converters are Pods.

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
│                     jetleaf_amqp ADAPTER                               │
│   AmqpBrokerAdapter │ AmqpAdmin │ AmqpProducerChannel │ AmqpContainer  │
└───────────────────────────────────┬────────────────────────────────────┘
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                       DART AMQP CLIENT                                 │
│            Connection │ Channel │ Confirm │ QoS │ Exchange              │
└────────────────────────────────────────────────────────────────────────┘
```

### 1.3 Non-Goals
- Managing a RabbitMQ cluster or its policies.
- AMQP 1.0 (this specification targets 0-9-1, the RabbitMQ dialect).
- Stream processing.
- Sharing channels across isolates.

---

## 2. Package File Structure (`packages/jetleaf_amqp`)

```text
packages/jetleaf_amqp/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_amqp.dart
│   └── src/
│       ├── adapter/                      # AmqpBrokerAdapter
│       │   └── amqp_broker_adapter.dart
│       ├── admin/                        # Topology declaration
│       │   ├── amqp_admin.dart
│       │   └── amqp_topology.dart
│       ├── producer/                     # Confirm-mode producer
│       │   ├── amqp_producer_channel.dart
│       │   └── message_post_processor.dart
│       ├── consumer/                     # Listener container
│       │   ├── amqp_listener_container.dart
│       │   ├── amqp_message_source.dart
│       │   └── requeue_policy.dart
│       ├── headers/                      # Header mapping
│       │   └── amqp_header_mapper.dart
│       ├── config/                       # Properties
│       │   └── amqp_properties.dart
│       ├── metrics/                      # Metrics
│       │   └── amqp_metrics.dart
│       └── health/                       # Health indicator
│           └── amqp_health_indicator.dart
└── test/
    ├── admin/
    │   └── topology_declaration_test.dart
    ├── producer/
    │   └── publisher_confirm_test.dart
    ├── consumer/
    │   ├── manual_ack_test.dart
    │   └── dead_letter_test.dart
    └── integration/
        └── rabbitmq_container_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Topology Types

```dart
enum ExchangeType { direct, topic, fanout, headers }

final class ExchangeDefinition {
  final String name;
  final ExchangeType type;
  final bool durable;
  final bool autoDelete;
  final Map<String, Object?> arguments;
  const ExchangeDefinition({
    required this.name,
    this.type = ExchangeType.topic,
    this.durable = true,
    this.autoDelete = false,
    this.arguments = const {},
  });
}

final class QueueDefinition {
  final String name;
  final bool durable;
  final bool exclusive;
  final bool autoDelete;
  final Map<String, Object?> arguments;
  const QueueDefinition({
    required this.name,
    this.durable = true,
    this.exclusive = false,
    this.autoDelete = false,
    this.arguments = const {},
  });
}

final class BindingDefinition {
  final String queue;
  final String exchange;
  final String routingKey;
  const BindingDefinition({
    required this.queue,
    required this.exchange,
    this.routingKey = '#',
  });
}
```

### 3.2 Properties

```dart
final class AmqpProperties {
  final String host;
  final int port;
  final String username;
  final String password;
  final String virtualHost;
  final Duration connectionTimeout;
  final Duration requestedHeartbeat;
  final bool publisherConfirms;
  final bool publisherReturns;
  final AmqpListenerProperties listener;
  const AmqpProperties({
    this.host = 'localhost',
    this.port = 5672,
    this.username = 'guest',
    this.password = 'guest',
    this.virtualHost = '/',
    this.connectionTimeout = const Duration(seconds: 5),
    this.requestedHeartbeat = const Duration(seconds: 30),
    this.publisherConfirms = true,
    this.publisherReturns = true,
    this.listener = const AmqpListenerProperties(),
  });
}

final class AmqpListenerProperties {
  final int prefetch;
  final int concurrency;
  final bool defaultRequeueRejected;
  final String? deadLetterExchange;
  final bool autoDeclare;
  const AmqpListenerProperties({
    this.prefetch = 20,
    this.concurrency = 4,
    this.defaultRequeueRejected = false,
    this.deadLetterExchange,
    this.autoDeclare = true,
  });
}
```

---

## 4. Abstraction Hierarchy

```dart
/// RabbitMQ adapter.
final class AmqpBrokerAdapter implements BrokerAdapter {
  final AmqpProperties properties;
  final AmqpAdmin admin;
  AmqpBrokerAdapter(this.properties, this.admin);

  @override
  String get id => 'amqp';

  @override
  Future<MessageChannel<Object?>> createProducer(BrokerProducerOptions options) =>
      AmqpProducerChannel(properties, options);

  @override
  Future<MessageListenerContainer> createConsumer(BrokerConsumerOptions options) =>
      AmqpListenerContainer(properties, options);

  @override
  Future<void> dispose() async { /* cancel consumers, close channels, close connection */ }
}

/// Declares and inspects topology.
abstract interface class AmqpAdmin {
  Future<void> declareExchange(ExchangeDefinition exchange);
  Future<void> declareQueue(QueueDefinition queue);
  Future<void> bind(BindingDefinition binding);
  Future<void> purgeQueue(String queue);
  Future<int> queueDepth(String queue);
  Future<void> close();
}

/// Mutates a message before it is published.
typedef MessagePostProcessor = Future<Message<Object?>> Function(
  Message<Object?> message,
  MessagePostProcessorContext context,
);
```

---

## 5. Consumer Engine Specification

### 5.1 Delivery Flow

```
basic.consume(queue, prefetch)
        │
        ▼
delivery tag ──► container.onMessage()
                    │
                    ├─ success      → basic.ack(deliveryTag)
                    ├─ retryable    → basic.nack(requeue: true)
                    └─ exhausted    → basic.nack(requeue: false) → DLX
```

### 5.2 Behavioural Rules

1. Topology is declared at startup and is idempotent; mismatched declarations fail with the broker's error rather than being silently ignored.
2. The producer waits for a publisher confirm; a nack or timeout raises `MessageDeliveryException`.
3. With `mandatory: true`, returned messages are delivered to a return callback and logged with their reply code.
4. Consumers use manual acknowledgement. `defaultRequeueRejected` controls whether an unclassified failure requeues or dead-letters.
5. Redelivery attempts come from the Jetleaf `jl_attempt` header, falling back to RabbitMQ's `x-death` count.
6. Prefetch bounds unacknowledged deliveries per channel and is the backpressure mechanism.
7. Per-queue ordering holds only with a single consumer; concurrency relaxes it and is documented.
8. Channel and connection recovery is automatic with exponential backoff and a health indicator.
9. On shutdown, consumers are cancelled first, then in-flight deliveries are drained and acknowledged within the timeout.

---

## 6. Producer Architecture

- Confirm mode is enabled by default; each `send` awaits the confirm.
- Routing key defaults to the destination name; a `RoutingKeyExtractor` can derive it from headers.
- Message properties (`content-type`, `content-encoding`, `correlation-id`, `reply-to`) map from Jetleaf headers.
- Headers are application headers; reserved JMS-style keys are rejected.
- A transaction-like batch is emulated with confirms, not `tx.select`, because confirms give per-message outcomes.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Messaging SPI | `AmqpBrokerAdapter` in the `BrokerRegistry` |
| Tracing | `traceparent` in AMQP headers |
| Actuator | Consumers, unacked count, confirms, returns, connection state |
| Lifecycle | Declare on start; cancel consumers then close channels on stop |
| Security | Credentials from `Environment`; TLS context via connection customizer |
| Idempotency | Shared store from `jetleaf_messaging` |

```yaml
jetleaf:
  messaging:
    amqp:
      host: localhost
      port: 5672
      username: guest
      password: guest
      virtual-host: /
      connection-timeout: 5s
      requested-heartbeat: 30s
      publisher-confirms: true
      publisher-returns: true
      listener:
        prefetch: 20
        concurrency: 4
        default-requeue-rejected: false
        dead-letter-exchange: jl.dlx
        auto-declare: true
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class AmqpConfig {
  @Pod()
  AmqpAdmin amqpAdmin(ConnectionFactory factory) => SimpleAmqpAdmin(factory);

  @Pod()
  MessagePostProcessor tenantHeader() => (message, context) =>
      message.with(HeaderNames.tenantId, TenantContext.currentId());

  @Pod()
  RequeuePolicy businessRequeuePolicy() => ExceptionBasedRequeuePolicy();

  @Pod()
  ConnectionCustomizer tlsCustomizer(Environment environment) =>
      (connection) => connection.enableTls(environment);
}
```

---

## 9. Verification & Testing Strategy

1. **Topology Tests**: Exchange/queue/binding declaration is idempotent; conflicting declarations fail loudly.
2. **Producer Tests**: Confirm success, confirm nack, mandatory return, header/property fidelity.
3. **Consumer Tests**: Manual ack, nack/requeue, dead-letter routing after exhaustion, `x-death` handling.
4. **Prefetch Tests**: No more than `prefetch` unacked deliveries.
5. **Recovery Tests**: Connection loss during consumption reconnects and resumes with bounded backoff.
6. **Ordering Tests**: Single-consumer ordering; documented relaxation with concurrency.
7. **Integration Harness**: RabbitMQ container runs the shared `jetleaf_messaging` contract suite.
8. **Metrics Tests**: Queue depth, unacked, confirms and returns are reported correctly.
