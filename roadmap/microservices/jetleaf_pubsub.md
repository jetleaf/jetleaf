# `jetleaf_pubsub`

> **Cloud messaging adapters: GCP Pub/Sub and AWS SQS/SNS**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_pubsub`  
> Depends on: `jetleaf_messaging`, `jetleaf_core`  
> Benchmark: Spring Cloud GCP Pub/Sub, Spring Cloud AWS Messaging

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_pubsub` puts two cloud adapter families behind the same `jetleaf_messaging` contracts, so application code switches clouds by configuration, not by import:
- **GCP Pub/Sub**: topics, subscriptions, ordering keys, exactly-once delivery where supported, dead-letter topics, flow control.
- **AWS SQS/SNS**: standard and FIFO queues, visibility timeout, message attributes, dead-letter queues, fan-out.

Both engines share one attribute mapper, one header vocabulary and one listener contract. They differ only in how the cloud delivers, acknowledges and retries a message.

### 1.2 Separation of Concerns & DRY Principles
```
┌─ APPLICATION @MessageListener ───────────────────────────┐
│ handlers, sagas, idempotent projections                    │
└──────────────────────────────────────────────────────────┘
┌─ jetleaf_messaging CONTAINER ENGINE ─────────────────────┐
│ ack modes │ redelivery │ idempotency │ dead letter        │
└──────────────────────────────────────────────────────────┘
┌─ jetleaf_pubsub ADAPTERS ────────────────────────────────┐
│ GCP delivery engine │ AWS delivery engine │ attribute map│
└──────────────────────────────────────────────────────────┘
┌─ CLOUD SERVICES ─────────────────────────────────────────┐
│ Pub/Sub │ SQS │ SNS                                       │
└──────────────────────────────────────────────────────────┘
```

The `jetleaf_messaging` container owns retry policy, idempotency and dead-letter decisions. The adapters translate those decisions into cloud primitives (`ack`/`nack`, `changeVisibility`, `deleteMessage`) and never expose a vendor SDK type to a listener.

### 1.3 Non-Goals
- Provisioning cloud resources (Terraform/IaC does that).
- Emulating cloud semantics locally; emulators are test tools, not a runtime.
- Credentials management beyond reading the environment.
- Exactly-once as a default promise: both adapters are at-least-once.
- Sharing an SDK client or its mutable state between isolates.

---

## 2. Package File Structure (`packages/jetleaf_pubsub`)

```text
packages/jetleaf_pubsub/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_pubsub.dart
│   └── src/
│       ├── gcp/
│       │   ├── adapter/gcp_pubsub_broker_adapter.dart
│       │   ├── producer/gcp_pubsub_producer.dart
│       │   ├── consumer/
│       │   │   ├── gcp_pubsub_listener_container.dart
│       │   │   └── ack_deadline_extender.dart
│       │   └── config/gcp_pubsub_properties.dart
│       ├── aws/
│       │   ├── adapter/
│       │   │   ├── sqs_broker_adapter.dart
│       │   │   └── sns_publisher.dart
│       │   ├── producer/sqs_producer.dart
│       │   ├── consumer/
│       │   │   ├── sqs_listener_container.dart
│       │   │   └── visibility_extender.dart
│       │   └── config/
│       │       ├── sqs_properties.dart
│       │       └── sns_properties.dart
│       ├── headers/cloud_attribute_mapper.dart
│       ├── transport/
│       │   ├── pubsub_transport.dart
│       │   └── sqs_transport.dart
│       ├── config/cloud_messaging_properties.dart
│       ├── metrics/cloud_messaging_metrics.dart
│       └── health/cloud_messaging_health_indicator.dart
└── test/
    ├── gcp/
    │   ├── ack_deadline_test.dart
    │   └── ordering_key_test.dart
    ├── aws/
    │   ├── visibility_timeout_test.dart
    │   └── partial_batch_test.dart
    ├── headers/cloud_attribute_mapper_test.dart
    └── integration/
        ├── pubsub_emulator_test.dart
        └── localstack_sqs_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 GCP Configuration

```dart
final class GcpPubSubProperties {
  final String? projectId;
  final String? credentialsPath;
  final String endpoint;              // emulator override
  final String subscription;
  final int maxOutstandingMessages;
  final int maxOutstandingBytes;
  final bool orderingEnabled;
  final bool exactlyOnceDelivery;
  final String? deadLetterTopic;
  final int maxDeliveryAttempts;
  final Duration ackDeadline;

  const GcpPubSubProperties({
    this.projectId,
    this.credentialsPath,
    this.endpoint = 'https://pubsub.googleapis.com',
    required this.subscription,
    this.maxOutstandingMessages = 100,
    this.maxOutstandingBytes = 10485760,
    this.orderingEnabled = false,
    this.exactlyOnceDelivery = false,
    this.deadLetterTopic,
    this.maxDeliveryAttempts = 5,
    this.ackDeadline = const Duration(seconds: 10),
  });
}
```

### 3.2 AWS Configuration

```dart
final class SqsProperties {
  final String region;
  final String queueUrl;
  final int waitTimeSeconds;
  final Duration visibilityTimeout;
  final int maxNumberOfMessages;
  final String? deadLetterQueueUrl;
  final bool fifo;
  final String? endpointUrl;          // LocalStack / ElasticMQ

  const SqsProperties({
    required this.region,
    required this.queueUrl,
    this.waitTimeSeconds = 20,
    this.visibilityTimeout = const Duration(seconds: 30),
    this.maxNumberOfMessages = 10,
    this.deadLetterQueueUrl,
    this.fifo = false,
    this.endpointUrl,
  });
}

final class SnsProperties {
  final String region;
  final String topicArn;
  const SnsProperties({required this.region, required this.topicArn});
}
```

### 3.3 Enums

```dart
enum SqsQueueKind { standard, fifo }
enum VisibilityOutcome { extended, released, expired }
```

### 3.4 Exceptions

```dart
sealed class CloudMessagingException implements Exception {
  final String message;
  const CloudMessagingException(this.message);
}

final class AckDeadlineExceededException extends CloudMessagingException {
  final String ackId;
  const AckDeadlineExceededException(this.ackId) : super('Ack deadline exceeded for $ackId.');
}

final class PartialBatchFailureException extends CloudMessagingException {
  final List<String> failedReceiptHandles;
  const PartialBatchFailureException(this.failedReceiptHandles)
      : super('Some SQS messages were not deleted.');
}
```

---

## 4. Abstraction Hierarchy

```dart
/// Vendor-neutral GCP transport port (gRPC or REST underneath).
abstract interface class PubSubTransport extends Disposable {
  Future<String> publish(Message<Object?> message, {String? orderingKey});
  Stream<PulledMessage> pull();
  Future<void> ack(String ackId);
  Future<void> nack(String ackId);
  Future<void> modifyAckDeadline(String ackId, Duration deadline);
}

/// Vendor-neutral SQS transport port.
abstract interface class SqsTransport extends Disposable {
  Future<String> send(Message<Object?> message);
  Future<List<ReceivedMessage>> receive({required int maxMessages, required Duration wait});
  Future<void> deleteAll(List<String> receiptHandles);
  Future<void> changeVisibility(String receiptHandle, Duration timeout);
}

/// Maps Jetleaf headers to cloud attributes and back.
abstract interface class CloudAttributeMapper {
  Map<String, String> toAttributes(MessageHeaders headers);
  MessageHeaders fromAttributes(Map<String, String> attributes);
}

/// Decoration hook applied before publication.
typedef PubSubMessageInterceptor = OutgoingMessage Function(OutgoingMessage message);

final class OutgoingMessage {
  final Map<String, String> attributes;
  OutgoingMessage([Map<String, String>? attributes]) : attributes = attributes ?? {};
  void setAttribute(String key, String value) => attributes[key] = value;
}

final class PulledMessage { final String ackId; final Message<Object?> message; const PulledMessage(this.ackId, this.message); }
final class ReceivedMessage { final String receiptHandle; final Message<Object?> message; const ReceivedMessage(this.receiptHandle, this.message); }
```

Both adapters implement `BrokerAdapter` from `jetleaf_messaging`; `SnsPublisher` implements `MessageChannel<Object?>` for fan-out. The transport ports exist so the engines can be tested against fakes and against emulators without a vendor SDK in the unit-test path.

---

## 5. Cloud Delivery Engine Specification

### 5.1 GCP Pub/Sub Delivery Engine

```
start:
  subscription = transport.pull()        # streaming pull, one per isolate
loop:
  message = await subscription.next()
  when outstanding >= max-outstanding-messages: pause the stream
  handle(message):
    every ack-deadline / 2: modifyAckDeadline(ackId, ack-deadline)
    on success: ack(ackId)
    on failure: nack(ackId)               # immediate redelivery
```

```dart
Future<void> _handle(PulledMessage message) async {
  final extension = _deadlineExtender.start(message.ackId, _properties.ackDeadline);
  try {
    await _handler.handle(message.message);
    await _transport.ack(message.ackId);
  } catch (_) {
    await _transport.nack(message.ackId);
  } finally {
    await extension.cancel();
  }
}
```

The extender renews the ack deadline while the handler runs; a handler that outlives the deadline is redelivered and must be idempotent. Flow control pauses the pull stream instead of buffering without bound.

### 5.2 AWS SQS/SNS Delivery Engine

```
loop:
  batch = receive(max-number-of-messages, wait-time-seconds)   # long poll
  for message in batch (bounded concurrency):
    every visibility-timeout / 2: changeVisibility(receiptHandle)
    on success → collect receiptHandle for batch delete
    on failure → changeVisibility(retry-delay) or let it expire
  deleteBatch(successes)
  retry each failed delete individually
```

```dart
Future<void> _drain(List<ReceivedMessage> batch) async {
  final succeeded = <String>[];
  await Future.wait(batch.map((message) async {
    final heartbeat = _visibilityExtender.start(message.receiptHandle);
    try {
      await _handler.handle(message.message);
      succeeded.add(message.receiptHandle);
    } finally {
      await heartbeat.stop();
    }
  }));
  await _transport.deleteAll(succeeded);
}
```

A failed handler never adds its receipt handle to the delete batch: the message becomes visible again after the timeout (or immediately after `changeVisibility`). Long polling replaces busy loops, and the visibility heartbeat keeps a slow handler from being redelivered mid-flight.

### 5.3 Behavioural Rules

**GCP Pub/Sub**
1. Streaming pull with flow control (max outstanding messages and bytes).
2. Ordering keys preserve per-key order when the subscription enables ordering.
3. Ack deadline is extended while the handler runs; `nack` redelivers immediately.
4. Dead-letter topics honour `maxDeliveryAttempts`; exactly-once is opt-in and documented per subscription.
5. Attributes map to message headers.

**AWS SQS/SNS**
1. Long polling (`wait-time-seconds`) instead of busy loops.
2. Visibility timeout brackets handler execution; on failure the message returns after the timeout (or is deleted and republished with a delay).
3. FIFO queues preserve order per `MessageGroupId`; the deduplication ID maps to `jl_message_id`.
4. Batch delete only after every message in the batch succeeds; partial failures are retried individually.
5. Dead-letter queues apply after `maxReceiveCount`.
6. SNS publishers fan out to SQS subscriptions; message attributes preserve headers.

Both adapters are at-least-once; consumers must be idempotent.

### 5.4 Exactly-Once & Idempotency
GCP exactly-once is opt-in, region-dependent and only for pull subscriptions; the adapter enables it only when the subscription supports it and falls back with a warning otherwise. SQS has no exactly-once delivery: FIFO only deduplicates within a five-minute window. The portable answer is the `IdempotencyStore` keyed by `jl_message_id`, shared with `jetleaf_messaging`.

### 5.5 Isolate & AOT Notes
- Each isolate owns its transport client, pull stream, extenders and idempotency cache; nothing is shared.
- Credentials are resolved from the environment once per isolate and never logged.
- Attribute mapping is AOT-safe: explicit field maps, no `dart:mirrors`, and JSON envelopes for structured payloads.

---

## 6. Backend & Transport Architecture

### 6.1 GCP Transport
- HTTPS/gRPC to `pubsub.googleapis.com` with Application Default Credentials; `endpoint` overrides point at the emulator.
- Publisher batching by delay and byte size; ordering-enabled batches are keyed by ordering key.
- Streaming pull holds one long-lived stream per isolate; acks and deadline modifications share the stream.
- Retry on `UNAVAILABLE`, `RESOURCE_EXHAUSTED` and `DEADLINE_EXCEEDED` with jittered backoff.

### 6.2 AWS Transport
- SQS and SNS over HTTPS with SigV4 request signing; `endpointUrl` redirects to LocalStack or ElasticMQ.
- Credentials from the standard chain (environment, shared config, instance role), resolved per isolate.
- One bounded HTTP connection pool per isolate; long polls hold a connection for up to 20 seconds.
- Retry throttling and 5xx responses with exponential backoff; `ReceiptHandle` is opaque and never parsed.

### 6.3 Attribute Limits
- SQS allows at most 10 message attributes, 256 KB per message; oversized headers are folded into the JSON body envelope.
- Pub/Sub attributes are string key/value pairs carried with the message; binary header values are base64-encoded.
- Attribute keys are sanitized deterministically, and the original key is restored by the companion index attribute.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Messaging SPI | `GcpPubSubBrokerAdapter`, `SqsBrokerAdapter`, `SnsPublisher` Pods |
| Tracing | `traceparent` attribute/header injected on publish, extracted on consume |
| Actuator | Outstanding messages, ack latency, redeliveries, DLQ count |
| Lifecycle | Subscribers/pollers start and stop with the context |
| Reactor | Flow control mapped to demand |
| Idempotency | Shared `IdempotencyStore` keyed by `jl_message_id` |
| Health | Client connectivity plus outstanding-message and DLQ thresholds |

```yaml
jetleaf:
  messaging:
    gcp-pubsub:
      project-id: ${GCP_PROJECT}
      credentials: ${GOOGLE_APPLICATION_CREDENTIALS}
      subscription: orders-service
      flow-control:
        max-outstanding-messages: 100
        max-outstanding-bytes: 10485760
      ordering-enabled: true
      exactly-once-delivery: false
      dead-letter-topic: orders-dead-letter
      max-delivery-attempts: 5
    aws-sqs:
      region: us-east-1
      queue-url: ${SQS_QUEUE_URL}
      wait-time-seconds: 20
      visibility-timeout: 30s
      max-number-of-messages: 10
      dead-letter-queue-url: ${SQS_DLQ_URL}
      fifo: false
    aws-sns:
      region: us-east-1
      topic-arn: ${SNS_TOPIC_ARN}
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class CloudMessagingConfig {
  @Pod()
  AwsCredentialsProvider credentialsProvider() =>
      EnvironmentCredentialsProvider();

  @Pod()
  PubSubMessageInterceptor tenantInterceptor() =>
      (message) => message..setAttribute('jl_tenant_id', TenantContext.currentId());

  @Pod()
  CloudAttributeMapper attributeMapper() => SanitizingAttributeMapper();

  @Pod()
  SqsTransport sqsTransport(SqsProperties properties) =>
      HttpSqsTransport(properties);
}
```

Every default is guarded by `@ConditionalOnMissingPod`, so credentials, attribute mapping, transports and interceptors are replaceable without forking the adapters.

---

## 9. Verification & Testing Strategy

1. **Attribute Round-Trip**: headers survive both clouds, including sanitized keys, binary values (base64) and oversized-header folding.
2. **GCP Ack Tests**: success acks, failure nacks, deadline extension renews before expiry, a handler outliving the deadline is redelivered.
3. **GCP Ordering Tests**: ordering keys preserve per-key order; parallel keys do not block each other.
4. **GCP Flow-Control Tests**: outstanding messages/bytes bound the pull stream; a slow handler pauses instead of buffering.
5. **SQS Visibility Tests**: a slow handler is kept invisible by the heartbeat; a crashed handler reappears after the timeout; success deletes the message.
6. **FIFO Tests**: order per `MessageGroupId`, dedup by `jl_message_id`, a failed message blocks its group until deleted or returned.
7. **Partial Batch Tests**: only successful receipt handles are deleted; failed deletes are retried individually.
8. **Dead-Letter Tests**: GCP dead-letter topic after `maxDeliveryAttempts`; SQS DLQ after `maxReceiveCount`; original headers preserved.
9. **SNS Fan-Out Tests**: one publish reaches two SQS subscriptions with attributes intact.
10. **Isolate Test**: two isolates with separate clients poll the same queue; each message is handled by one isolate.
11. **Emulator Harness**: the GCP Pub/Sub emulator and LocalStack (or ElasticMQ) for SQS cover publish/consume, ack/nack, visibility timeout, FIFO ordering, dedup, dead-letter routing and attribute round-trip. Cloud integration tests are gated by credentials.

### 9.1 Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | GCP Pub/Sub adapter | Emulator round-trip and ordering green |
| 2 | SQS/SNS adapter | Visibility timeout and FIFO tests green |
| 3 | Dead letters, metrics, health | DLQ routing proven in both clouds |

### 9.2 Risks

- **Cloud emulator fidelity** → cover with a small gated live test.
- **Credential leakage** → environment only and redacted logs.
- **At-least-once duplicates** → idempotent consumers.
- **Per-isolate clients** → bounded pools.
- **Header/attribute limits** → deterministic folding and a documented envelope.
