# `jetleaf_microservices`: Architectural Specification & Implementation Roadmap

> **Messaging, Discovery, Observability, Resiliency and Gateway Infrastructure for Dart**  
> Status: Proposed Production Specification  
> Package Family: `jetleaf_messaging`, `jetleaf_kafka`, `jetleaf_amqp`, `jetleaf_nats`, `jetleaf_redis_streams`, `jetleaf_pubsub`, `jetleaf_discovery`, `jetleaf_loadbalancer`, `jetleaf_service_client`, `jetleaf_tracing`, `jetleaf_resilience`, `jetleaf_config`, `jetleaf_gateway`, `jetleaf_outbox`, `jetleaf_saga`, `jetleaf_grpc`, `jetleaf_contract`, `jetleaf_cloud_starter`  
> Author: Jetleaf Engineering  
> Architectural Benchmark: Spring Cloud, Spring Cloud Stream, Micrometer Tracing / OpenTelemetry, Resilience4j, Consul / Eureka, gRPC

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective

Jetleaf's core already provides IoC, AOT scanning, HTTP, security, data access, validation, retry, rate limiting, scheduling and actuator primitives. What it lacks is the distributed layer that turns a single service into a microservice system. This specification defines that layer:

- **Messaging**: broker-agnostic publish/subscribe contracts with at-least-once delivery, consumer groups, acknowledgements, dead letters and idempotency.
- **Service Discovery**: registration, heartbeats, deregistration and client-side lookup across Consul, Kubernetes and etcd.
- **Client-Side Load Balancing**: instance selection that plugs into the existing `RestClient` interceptor chain.
- **Distributed Tracing**: W3C trace-context propagation over HTTP and messaging, spans, OTLP export and log correlation.
- **Resiliency**: circuit breaker, bulkhead, time limiter and retry composition.
- **Centralized Configuration**: a config server and a refreshing client that reuse `Environment` and property sources.
- **API Gateway**: routing, proxy filters, auth, rate limiting and circuit breaking.
- **Reliable Events**: transactional outbox and saga orchestration.
- **gRPC and Contract Testing**: optional protocols and consumer-driven contract verification.

### 1.2 Separation of Concerns & DRY Principles

```
┌────────────────────────────────────────────────────────────────────────┐
│                         APPLICATION SERVICES                           │
│         Controllers │ Listeners │ Jobs │ Sagas │ Gateways             │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                    DISTRIBUTED PROGRAMMING MODEL                       │
│  Message<T> │ ServiceInstance │ Span │ CircuitBreaker │ ConfigClient   │
│  RouteDefinition │ OutboxEvent │ SagaDefinition │ GrpcStub             │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                       ADAPTER / TRANSPORT LAYER                        │
│  Kafka │ AMQP │ NATS │ Redis Streams │ Pub/Sub │ Consul │ K8s │ etcd    │
│  OTLP │ Gateway proxy │ Config server │ SQL outbox                     │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     JETLEAF CORE & WEB FOUNDATIONS                     │
│  Pods │ Environment │ RestClient │ HttpServer │ Security │ Data        │
│  Retry │ RateLimit │ Scheduling │ Actuator │ Reactor (planned)         │
└────────────────────────────────────────────────────────────────────────┘
```

Rules:

1. **Contracts first.** `jetleaf_messaging`, `jetleaf_discovery` and `jetleaf_tracing` define the interfaces every adapter implements. Adapters never leak vendor types upward.
2. **Everything is a Pod.** Adapters, clients and policies are Jetleaf components with lifecycle hooks and hot-reload awareness.
3. **Explicit propagation.** Trace IDs, correlation IDs, tenant IDs and auth tokens travel in HTTP and message headers. There is no ambient thread-local state across isolates or processes.
4. **External state for shared state.** Isolates share no heap: consumer offsets, registries, caches and idempotency keys live in the broker, database or Redis.
5. **At-least-once by default.** Exactly-once is claimed only where the broker genuinely supports it, and the documentation says which.

### 1.3 What Already Exists

- `packages/jetleaf_web`: `HttpServer`, `RestClient`, `RequestSpec`, `RestInterceptor`, routing and filters.
- `packages/jetleaf_security`: JWT/JWS, OAuth2/OIDC, sessions, CSRF, filter chains.
- `packages/jetleaf_data`: repositories, dialects, `@Transactional`, `ZoneTransactionHolder`.
- `packages/jetleaf_retry`: retry policies and exponential/fixed backoff. Its CHANGELOG mentions circuit-breaker states, but no circuit-breaker implementation exists in `lib/src` today.
- `packages/jetleaf_resource`: rate limiting and caching primitives.
- `packages/jetleaf_scheduling`: triggers and the task scheduler, useful for outbox relay and job launch.
- `packages/jetleaf_actuator`: monitoring, process/memory information and health infrastructure.
- `packages/jetson`: JSON and model mapping, the basis for message codecs.
- `libraries/jetleaf_tools`: AOT annotation scanning and metadata generation.
- `jetleaf_reactor` (planned): demand-aware async runtime and isolate workers.

### 1.4 Non-Goals

- Replacing Kubernetes, Envoy or a service mesh. The gateway is an application-level option, not a mesh.
- Distributed transactions. Cross-service consistency is outbox + saga + idempotency.
- A Dart broker implementation. Adapters wrap vetted Dart client libraries.
- Sharing memory across isolates or processes.
- A full stream-processing engine (windowing, state stores, joins) in v1. That is a later layer on top of messaging.

---

## 2. Package Family & Repository Structure

| Package | Role | Depends on | Priority |
|---|---|---|---|
| `jetleaf_messaging` | Message contracts, listener containers, codecs, in-memory transport | `jetleaf_core`, `jetson` | P0 |
| `jetleaf_kafka` | Kafka producer/consumer adapter | `jetleaf_messaging` | P0 (first broker) |
| `jetleaf_amqp` | RabbitMQ / AMQP adapter | `jetleaf_messaging` | P1 |
| `jetleaf_nats` | NATS JetStream adapter | `jetleaf_messaging` | P2 |
| `jetleaf_redis_streams` | Redis Streams adapter | `jetleaf_messaging`, `jetleaf_resource` | P2 |
| `jetleaf_pubsub` | GCP Pub/Sub and AWS SQS/SNS adapters | `jetleaf_messaging` | P2 |
| `jetleaf_discovery` | Registry contracts + Consul/Kubernetes/etcd | `jetleaf_core`, `jetleaf_web` | P0 |
| `jetleaf_loadbalancer` | Instance selection + `RestClient` integration | `jetleaf_discovery`, `jetleaf_web` | P0 |
| `jetleaf_service_client` | Declarative HTTP clients (`@ServiceClient`) | `jetleaf_web`, `jetleaf_core`, optional `jetleaf_loadbalancer` | P0 |
| `jetleaf_tracing` | Trace context, spans, OTLP export, propagation | `jetleaf_core`, `jetleaf_web`, `jetleaf_actuator` | P0 |
| `jetleaf_resilience` | Circuit breaker, bulkhead, time limiter, retry facade | `jetleaf_retry`, `jetleaf_resource`, `jetleaf_reactor` | P1 |
| `jetleaf_config` | Config server and refreshing client | `jetleaf_core`, `jetleaf_web`, `jetleaf_security` | P1 |
| `jetleaf_gateway` | Route predicates, filters, proxy | `jetleaf_web`, `jetleaf_reactor`, `jetleaf_resilience`, `jetleaf_loadbalancer` | P1 |
| `jetleaf_outbox` | Transactional outbox + relay | `jetleaf_data`, `jetleaf_messaging`, `jetleaf_scheduling` | P1 |
| `jetleaf_saga` | Saga orchestration and compensation | `jetleaf_messaging`, `jetleaf_data` | P2 |
| `jetleaf_grpc` | gRPC server/client integration | `jetleaf_core`, `jetson`, `jetleaf_tracing` | P2 |
| `jetleaf_contract` | Consumer-driven contract testing | `jetleaf_web`, `jetleaf_messaging` | P2 |
| `jetleaf_cloud_starter` | Umbrella package with conditional auto-configuration | The above | P1 |

Representative layout (each package follows the same convention):

```text
packages/jetleaf_messaging/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_messaging.dart
│   └── src/
│       ├── core/            # Message, headers, channel, publisher, handler
│       ├── annotation/      # @MessageListener, @EnableMessaging, @MessageMapping
│       ├── codec/           # MessageConverter, JSON converter
│       ├── container/       # Listener container, ack/nack, concurrency
│       ├── headers/         # HeaderNames, header accessor
│       ├── idempotency/     # IdempotencyStore, in-memory and SQL-backed
│       ├── transport/       # BrokerAdapter SPI
│       └── memory/          # In-memory transport for tests
└── test/
    ├── core/
    ├── container/
    └── memory/

packages/jetleaf_discovery/
├── lib/src/
│   ├── core/                # ServiceInstance, DiscoveryClient, Registry
│   ├── consul/
│   ├── kubernetes/
│   ├── etcd/
│   └── config/              # DiscoveryProperties
└── test/

packages/jetleaf_tracing/
├── lib/src/
│   ├── core/                # Tracer, Span, SpanContext, FinishedSpan
│   ├── propagation/         # W3C traceparent/tracestate, B3 (compat)
│   ├── instrumentation/     # HTTP server/client, messaging, scheduled
│   ├── exporter/            # OTLP/HTTP, console, in-memory
│   └── config/
└── test/
```

Every package is added to the root `pubspec.yaml` workspace, `publishable.md` and `RELEASE_TRACKER.md`, with `resolution: workspace` and the same SDK floor as the root unless a dependency forces higher.

Common propagation headers:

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
}
```

### 2.1 Interoperability and Trust Boundaries

The distributed layer has two separate contracts which must not be conflated:

1. **Portable envelope contract.** Header names are lower-case ASCII and values are limited to UTF-8 strings or bytes after codec conversion. A broker adapter never accepts the in-memory `Map<String, Object?>` as a native-header representation.
2. **Trust contract.** `traceparent` and correlation identifiers may propagate across service boundaries. `authorization`, tenant identity, and arbitrary `jl_*` headers may only propagate through an explicit allow-list policy; a gateway or client must validate audience and expiry and must not blindly forward credentials to another origin.

`jl_message_id` is generated once by the producer and immutable. Each redelivery adds transport-neutral attempt metadata (`jl_delivery_attempt`) without replacing the message ID. Reserved `jl_*` and tracing headers cannot be overwritten by application code after the envelope is sealed.

Every public transport contract is versioned before an adapter ships: destination naming, content type, schema/version header, compatibility policy, maximum header/payload size, deadline/TTL mapping, and the documented outcome for an unsupported broker capability. This is the compatibility line that lets adapters remain thin rather than pretending Kafka, AMQP, SQS and NATS have identical semantics.

---

## 3. Messaging Core (`jetleaf_messaging`)

### 3.1 Domain Model

```dart
final class Message<T> {
  final T payload;
  final MessageHeaders headers;
  const Message(this.payload, {this.headers = const MessageHeaders.empty()});
}

final class MessageHeaders {
  final Map<String, Object?> _values;
  const MessageHeaders(this._values);
  const MessageHeaders.empty() : _values = const {};

  Object? get(String key) => _values[key];
  String? getString(String key) => _values[key] as String?;
  MessageHeaders with(String key, Object? value) =>
      MessageHeaders({..._values, key: value});
  Map<String, Object?> asMap() => Map.unmodifiable(_values);
}

abstract interface class MessageChannel<T> {
  Future<bool> send(Message<T> message);
}

abstract interface class MessagePublisher<T> {
  Future<void> publish(Message<T> message);
}

abstract interface class MessageHandler<T> {
  Future<void> handle(Message<T> message);
}

abstract interface class MessageConverter {
  Object? fromMessage(Message<Object?> message, Type targetType);
  Message<Object?> toMessage(Object payload, MessageHeaders headers);
}

/// Note: `Disposable` should be promoted to `jetleaf_core` (or replaced with
/// `Closeable` / `DisposablePod`) so `jetleaf_messaging` and `jetleaf_tracing`
/// do not depend on `jetleaf_reactor`.
abstract interface class MessageListenerContainer implements Disposable {
  void start();
  void stop();
  bool isRunning();
}
```

### 3.2 Annotations

```dart
@Target({TargetKind.classType})
final class EnableMessaging extends ReflectableAnnotation {
  const EnableMessaging();
  @override
  Type get annotationType => EnableMessaging;
}

@Target({TargetKind.method})
final class MessageListener extends ReflectableAnnotation {
  final String? destination;
  final String? group;
  final AckMode ackMode;
  const MessageListener({
    this.destination,
    this.group,
    this.ackMode = AckMode.auto,
  });
  @override
  Type get annotationType => MessageListener;
}

enum AckMode { auto, manual, batch }
```

`@MessageListener` methods are discovered by `jetleaf_tools`; parameter types are resolved to `Message<T>`, `T`, `MessageHeaders` or `Acknowledgment`.

### 3.3 Delivery Semantics

- Default is **at-least-once**. Consumers MUST be idempotent, keyed by `jl_message_id` or a business key.
- Consumer `AckMode.auto` acknowledges after the handler returns; `manual` exposes `Acknowledgment.ack()/nack()`; `batch` acknowledges the last offset of a poll.
- Redelivery after `max-attempts` routes to a dead-letter destination when configured, otherwise the error is logged and the message is nacked.
- Ordering is guaranteed per partition/key only; the contract says so.
- Prefetch and concurrency are bounded; backpressure is applied when `jetleaf_reactor` is present.
- Poison messages are never retried forever; the attempt count travels in a header.

```dart
abstract interface class Acknowledgment {
  Future<void> ack();
  Future<void> nack({bool requeue = true});
}
```

### 3.4 Idempotency

```dart
final class IdempotencyClaim {
  final String key;
  final bool isCompleted;
  final bool isInProgress;
  const IdempotencyClaim(this.key, {
    this.isCompleted = false,
    this.isInProgress = false,
  });
}

abstract interface class IdempotencyStore {
  /// Atomically acquires [key]. A claim is either newly acquired, already
  /// completed, or currently being processed by another consumer.
  Future<IdempotencyClaim> claim(String key, {Duration? ttl});
  Future<void> complete(IdempotencyClaim claim);
  Future<void> release(IdempotencyClaim claim);
}
```

The earlier `contains` then `remember` shape is intentionally avoided: it has a race between two consumers. The listener container claims before invoking the handler, completes only after the handler and acknowledgement succeed, and releases or expires a failed claim according to the redelivery policy. In-memory storage is test-only and per isolate; a production shared store must make `claim` atomic and retain completed keys for at least the broker's maximum redelivery window.

### 3.5 Broker Adapter SPI

```dart
abstract interface class BrokerAdapter extends Disposable {
  String get id;
  Future<MessageChannel<Object?>> createProducer(BrokerProducerOptions options);
  Future<MessageListenerContainer> createConsumer(BrokerConsumerOptions options);
}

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

---

## 4. Broker Adapters

### 4.1 Shared Adapter Contract

Every adapter provides:

- Configuration under `jetleaf.messaging.<adapter>.*` (brokers, credentials, TLS, retry, serde).
- A `BrokerAdapter` Pod and a health indicator.
- Header mapping to/from native broker headers.
- Producer and consumer lifecycle tied to the application context.
- Integration tests against a real broker in Docker (Testcontainers or an equivalent harness).
- Explicit documentation of delivery guarantees and ordering.

```yaml
jetleaf:
  messaging:
    kafka:
      bootstrap-servers: localhost:9092
      client-id: orders-service
      producer:
        acks: all
        retries: 3
      consumer:
        group-id: orders-service
        auto-offset-reset: earliest
        enable-auto-commit: false
```

### 4.2 Kafka (`jetleaf_kafka`)

- Producer with `acks=all`, idempotent producer when the client supports it, keyed partitioning.
- Consumer groups, manual offset commits after successful handling, rebalance callbacks that pause and drain.
- Dead-letter topic support.
- Exactly-once only when the underlying Dart Kafka client exposes transactions; otherwise at-least-once is documented.

### 4.3 AMQP / RabbitMQ (`jetleaf_amqp`)

- Exchanges, queues, bindings, routing keys.
- Publisher confirms and mandatory returns.
- Manual ack/nack with requeue; dead-letter exchange.
- Prefetch (`basic.qos`) is the backpressure knob.

### 4.4 NATS (`jetleaf_nats`)

- Core NATS at-most-once vs JetStream at-least-once; the adapter exposes both and defaults to JetStream.
- Durable consumers, ack wait, max deliver, deduplication window.
- KV/object store are out of scope for v1.

### 4.5 Redis Streams (`jetleaf_redis_streams`)

- `XADD` / `XREADGROUP` / `XACK`; consumer groups and pending-entry recovery.
- Trim policies and max length.
- Uses the existing Redis connection abstractions from `jetleaf_data`/`jetleaf_resource` where available.

### 4.6 Cloud Pub/Sub (`jetleaf_pubsub`)

- GCP Pub/Sub: ordering keys, exactly-once delivery where supported, dead-letter topics.
- AWS SQS/SNS: visibility timeout, standard vs FIFO queues, message attributes as headers.
- Credentials through the environment, never hard-coded.

---

## 5. Service Discovery (`jetleaf_discovery`)

### 5.1 Contracts

```dart
final class ServiceInstance {
  final String serviceId;
  final String instanceId;
  final String host;
  final int port;
  final bool secure;
  final Map<String, String> metadata;

  const ServiceInstance({
    required this.serviceId,
    required this.instanceId,
    required this.host,
    required this.port,
    this.secure = false,
    this.metadata = const {},
  });

  Uri get uri => Uri(scheme: secure ? 'https' : 'http', host: host, port: port);
}

/// Read-only discovery lookup contract (ISP: registration lives on [ServiceRegistry]).
abstract interface class DiscoveryClient {
  String get id;
  Future<List<ServiceInstance>> getInstances(String serviceId);
  Future<List<String>> getServices();
}

/// Lifecycle registration contract for advertising the current service instance.
abstract interface class ServiceRegistry {
  bool get isRegistered;
  Future<void> register(ServiceInstance instance);
  Future<void> deregister(ServiceInstance instance);
  Future<void> heartbeat(ServiceInstance instance);
}
```

### 5.2 Lifecycle

1. On `ContextStartedEvent` (or `InitializingPod`), register with metadata: version, zone, instance ID, health URL.
2. Heartbeat on a configured interval (default 10s, TTL 30s).
3. On `ContextClosedEvent` / `@PreDestroy`, deregister and stop heartbeats.
4. Only healthy instances are advertised; the actuator health indicator is the source.
5. Lookups are cached with a TTL (default 30s) and invalidated by watches where the backend supports them.

### 5.3 Backends

| Backend | Mechanism | Notes |
|---|---|---|
| Consul | HTTP agent API | TTL checks, tags from metadata |
| Kubernetes | Endpoints/EndpointSlice API or headless DNS | No sidecar needed; namespace-aware |
| etcd | v3 HTTP/gRPC gateway | Lease-based TTL |

Each backend is a separate adapter class in the same package, selected by `jetleaf.discovery.provider`.

---

## 6. Client-Side Load Balancing (`jetleaf_loadbalancer`)

```dart
abstract interface class LoadBalancer {
  Future<ServiceInstance> choose(String serviceId, List<ServiceInstance> instances);
}

final class RoundRobinLoadBalancer implements LoadBalancer { /* per-isolate counter */ }
final class WeightedLoadBalancer implements LoadBalancer { /* metadata weight */ }
final class LeastConnectionsLoadBalancer implements LoadBalancer { /* per-isolate active count */ }
final class RandomLoadBalancer implements LoadBalancer { }
```

Integration with the existing web client (`jetleaf_web`'s `RestClient` uses `.withInterceptors(...)` rather than a separate `.builder()`):

```dart
final client = restClient.withInterceptors([
  LoadBalancerInterceptor(discovery, loadBalancer),
]);
final response = await client.get().url('lb://user-service/api/users').execute();
```

The interceptor:

1. Parses the `lb://` scheme.
2. Resolves instances through `DiscoveryClient` (cached).
3. Chooses one with the configured `LoadBalancer`.
4. Rewrites the URI to the instance's `uri`.
5. On connection failure, marks the instance unavailable for a cooldown and retries the next one (bounded attempts).

Because isolates share no memory, counters and failure marks are per isolate unless an external metrics store is configured. This is documented rather than hidden.

---

## 7. Distributed Tracing (`jetleaf_tracing`)

### 7.1 Model

```dart
final class SpanContext {
  final String traceId;   // 32 hex chars
  final String spanId;    // 16 hex chars
  final String? parentSpanId;
  final bool sampled;

  const SpanContext({
    required this.traceId,
    required this.spanId,
    this.parentSpanId,
    this.sampled = true,
  });

  String toTraceParent() => '00-$traceId-$spanId-${sampled ? '01' : '00'}';
}

abstract interface class Tracer {
  Span startSpan(String name, {SpanContext? parent, Map<String, Object?> attributes = const {}});
}

abstract interface class Span implements Disposable {
  SpanContext get context;
  bool get isRecording;
  void setAttribute(String key, Object? value);
  void addEvent(String name, [Map<String, Object?> attributes = const {}]);
  void recordException(Object error, StackTrace stackTrace);
  void end();
}

final class FinishedSpan {
  final String name;
  final SpanContext context;
  final DateTime startTime;
  final Duration duration;
  final Map<String, Object?> attributes;
  final List<SpanEvent> events;
  final Object? error;
  const FinishedSpan({ /* ... */ });
}

abstract interface class SpanExporter {
  Future<void> export(List<FinishedSpan> spans);
  Future<void> shutdown();
}
```

### 7.2 Instrumentation

- **HTTP server**: a filter creates a span per request, extracts `traceparent`, records method, route, status and latency.
- **HTTP client**: a `RestInterceptor` injects `traceparent` and creates a client span.
- **Messaging**: producers inject `traceparent` into headers; consumer containers extract it and create a consumer span linked to the producer.
- **Scheduled jobs and batch steps**: spans with job/step attributes.
- **Isolate boundary**: context is passed explicitly in the job envelope; there is no ambient inheritance across isolates.

### 7.3 Export

- OTLP/HTTP exporter (protobuf or JSON) with batching and a bounded queue.
- Console exporter for development; in-memory exporter for tests.
- Resource attributes: `service.name`, `service.version`, `service.instance.id`, `deployment.environment`.
- Sampling: parent-based plus probability; the sampling decision travels in `traceparent`.
- Actuator metrics: spans started/ended, dropped, export failures, queue depth.

---

## 8. Resiliency (`jetleaf_resilience`)

```dart
enum CircuitState { closed, open, halfOpen }

final class CircuitBreakerConfig {
  final int slidingWindowSize;
  final int minimumCalls;
  final double failureRateThreshold;   // 0.0 - 1.0
  final double slowCallRateThreshold;
  final Duration slowCallDuration;
  final Duration openDuration;
  final int halfOpenPermits;

  const CircuitBreakerConfig({
    this.slidingWindowSize = 100,
    this.minimumCalls = 20,
    this.failureRateThreshold = 0.5,
    this.slowCallRateThreshold = 0.5,
    this.slowCallDuration = const Duration(seconds: 2),
    this.openDuration = const Duration(seconds: 30),
    this.halfOpenPermits = 5,
  });
}

abstract interface class CircuitBreaker {
  CircuitState get state;
  Future<T> execute<T>(Future<T> Function() action);
  void reset();
}

abstract interface class Bulkhead {
  Future<T> execute<T>(Future<T> Function() action);
}

abstract interface class TimeLimiter {
  Future<T> execute<T>(Future<T> Function() action, Duration timeout);
}
```

Composition order is explicit and configurable:

```
rate limit → retry → circuit breaker → bulkhead → time limiter → action
```

Rationale: retries see the breaker's decision; the breaker counts final outcomes; the bulkhead protects resources; the time limiter bounds each attempt. The README documents the order and why, and each annotation exposes an override.

State is per isolate by default. A distributed breaker requires an external state store (Redis/DB) and is a separate opt-in implementation.

---

## 9. Centralized Configuration (`jetleaf_config`)

### 9.1 Config Server

- REST endpoints: `GET /{application}/{profile}`, `GET /{application}/{profile}/{label}`.
- Aggregates property sources from local files, Git, Vault or a database through pluggable `PropertySourceLocator`s.
- Returns an ordered list of sources with names and priorities, in JSON.
- Protected by `jetleaf_security` (HTTP basic, JWT or mTLS); secrets are encrypted at rest with the existing crypto primitives and never logged.

```json
{
  "name": "orders-service",
  "profiles": ["prod"],
  "label": "main",
  "propertySources": [
    { "name": "vault", "source": { "db.password": "••••" } },
    { "name": "git:orders-prod.yaml", "source": { "server.port": 8080 } }
  ]
}
```

### 9.2 Config Client

```dart
abstract interface class ConfigClient {
  Future<List<RemotePropertySource>> fetch(String application, String profile, {String? label});
  Stream<List<RemotePropertySource>> watch();
}

/// Extends `jetleaf_core`'s `abstract class PropertySource<Map<String, Object?>>`
/// (which is an abstract class with a `(name, source)` constructor, not an interface).
final class RemotePropertySource extends PropertySource<Map<String, Object?>> {
  final int priority;
  RemotePropertySource({
    required String name,
    required this.priority,
    required Map<String, Object?> values,
  }) : super(name, Map.unmodifiable(values));

  @override
  Object? getProperty(String name) => getSource()[name];
}
```

- Fetched during bootstrap, merged into `Environment` with defined precedence: command line > environment > remote > local files > defaults.
- Refresh on a poll interval or a push event, publishing an environment-change event and refreshing `@RefreshScope` Pods.
- Fail-fast by default; a `failFast: false` option lets the app start with local configuration and retry.
- Credentials and decryption come from `jetleaf_security`; secrets are redacted in logs and actuator.

---

## 10. API Gateway (`jetleaf_gateway`)

### 10.1 Route Model

```dart
final class RouteDefinition {
  final String id;
  final Uri uri;                       // http(s):// or lb://service-id
  final List<RoutePredicate> predicates;
  final List<GatewayFilter> filters;
  final Map<String, Object?> metadata;

  const RouteDefinition({
    required this.id,
    required this.uri,
    this.predicates = const [],
    this.filters = const [],
    this.metadata = const {},
  });
}

abstract interface class RoutePredicate {
  bool matches(GatewayRequest request);
}

abstract interface class GatewayFilter {
  Future<void> apply(GatewayRequest request, GatewayResponse response, FilterChain chain);
}
```

### 10.2 Built-In Predicates and Filters

| Predicates | Filters |
|---|---|
| `Path`, `Method`, `Header`, `Query`, `Host`, `Weight`, `After`/`Before` | `StripPrefix`, `RewritePath`, `AddRequestHeader`, `AddResponseHeader`, `RemoveRequestHeader`, `Retry`, `CircuitBreaker`, `RateLimit`, `RequestSize`, `Auth`, `SetStatus` |

### 10.3 Proxy Pipeline

```
client → route locator → predicate match → pre-filters
       → target resolution (direct or lb://)
       → streaming proxy (backpressure-aware)
       → post-filters → client
```

- Uses `jetleaf_web`'s server context and `jetleaf_reactor` for streaming.
- Request and response bodies are streamed; no full buffering except for configured size limits.
- WebSocket upgrade proxying is a later phase.
- Per-route metrics (count, latency, errors) and spans.
- Auth filter delegates to `jetleaf_security`; authorization is per route.

---

## 11. Reliable Events: Outbox and Saga

### 11.1 Transactional Outbox (`jetleaf_outbox`)

```dart
@Entity(tableName: 'jl_outbox')
final class OutboxEvent {
  @Id()
  final String id;
  final String destination;
  final String payload;
  final String headers;
  final String aggregateKey;
  final DateTime createdAt;
  DateTime? publishedAt;
  int attempts;
  // constructors, getters ...
}
```

Flow:

1. Business code writes the entity and the `OutboxEvent` in the **same** database transaction (`@Transactional`).
2. A relay polls unpublished rows with `FOR UPDATE SKIP LOCKED` (where the dialect supports it), publishes to the broker and marks them published.
3. Failures increment `attempts` and retry with backoff; a poison threshold moves the row to a dead state.
4. Consumers are idempotent, so at-least-once publication is safe.
5. Ordering is per `aggregateKey` when the broker partitions by that key.
6. Cleanup deletes published rows older than a retention window.

### 11.2 Saga (`jetleaf_saga`)

```dart
final class SagaStep {
  final String name;
  final Future<Object?> Function(SagaContext context) action;
  final Future<void> Function(SagaContext context) compensation;
  const SagaStep({required this.name, required this.action, required this.compensation});
}

final class SagaDefinition {
  final String name;
  final List<SagaStep> steps;
  const SagaDefinition({required this.name, required this.steps});
}

abstract interface class SagaOrchestrator {
  Future<SagaResult> execute(SagaDefinition definition, SagaContext context);
  Future<SagaResult> resume(String sagaId);
}

abstract interface class SagaRepository {
  Future<void> save(SagaState state);
  Future<SagaState?> find(String sagaId);
}
```

- Orchestration first; choreography via messaging is a later option.
- Every step is idempotent and stores its result in the saga log before the next step.
- Compensation runs in reverse order on failure, and is retried until it succeeds or is marked manual.
- A saga is **not** a distributed transaction; the documentation states the consistency window and the required idempotency keys.

---

## 12. gRPC and Contract Testing

### 12.1 gRPC (`jetleaf_grpc`)

- Server: listens on its own port (or h2c on the web server where supported), with interceptors bridging Pod resolution, auth, tracing and exception mapping.
- Client: channel per isolate; stub factories are Pods; addresses come from discovery and load balancing.
- Streaming: client/server/bidi streaming maps to Dart `Stream`s; `jetleaf_reactor` adapters are optional.
- Code generation stays with `protoc` + the Dart gRPC plugin; Jetleaf adds integration, not a new IDL.
- Deadline propagation and metadata (trace, auth, tenant) travel in gRPC metadata.

### 12.2 Contract Testing (`jetleaf_contract`)

- **HTTP contracts**: provider defines method, path, request, response and state setup; consumer defines expectations. Verification runs against a provider (live or mock) in CI.
- **Messaging contracts**: message payload schema, headers and destination.
- **Broker**: a file-based JSON store in v1; a remote pact-broker-compatible service later.
- Contracts are versioned and published with the package.
- CI fails on incompatible changes (breaking schema, removed field, changed status).

---

## 13. Extensibility: Overriding Built-In Implementations

Every extension point is a Pod:

```dart
@Configuration()
final class CustomCloudConfig {
  @Pod()
  BrokerAdapter customBroker() => MyCompanyBrokerAdapter();

  @Pod()
  DiscoveryClient customDiscovery(Environment environment) =>
      MyCompanyDiscoveryClient(environment);

  @Pod()
  LoadBalancer customLoadBalancer() => ConsistentHashLoadBalancer();

  @Pod()
  SpanExporter customExporter() => MyCompanyOtlpExporter();

  @Pod()
  GatewayFilter tenantHeaderFilter() => TenantHeaderFilter();

  @Pod()
  SagaStep inventoryReservationStep(InventoryClient client) => SagaStep(
        name: 'reserve-inventory',
        action: (context) => client.reserve(context.orderId),
        compensation: (context) => client.release(context.orderId),
      );
}
```

Conditional auto-configuration (`@ConditionalOnMissingPod`, as used by `jetleaf_security`) provides defaults that users can override without editing framework code.

---

## 14. Verification & Testing Strategy

1. **Messaging contract tests**: the in-memory transport and every broker adapter pass the same suite (send/receive, ack/nack, redelivery, dead letter, ordering per key, idempotent consumption).
2. **Broker integration tests**: real Kafka/AMQP/Redis/NATS containers; tests skip with a clear message when Docker is unavailable.
3. **Discovery tests**: a fake registry for contracts; Consul/Kubernetes/etcd integration where available; registration on start, deregistration on stop, heartbeat expiry.
4. **Load-balancer tests**: deterministic algorithms under fixed instance lists; failover marks an instance down and retries the next; counters are per isolate.
5. **Tracing tests**: `traceparent` round-trips across HTTP and messaging; parent/child relationships are correct; OTLP payloads are golden-tested; sampling decisions propagate.
6. **Resilience tests**: circuit-breaker state transitions with virtual time, bulkhead saturation, timeout cancellation, and retry composition order.
7. **Config tests**: merge precedence, refresh event, encrypted values, fail-fast vs fail-open startup.
8. **Gateway tests**: predicate matching, filter order, streaming proxy, auth rejection, rate limiting, circuit breaking per route.
9. **Outbox tests**: crash between DB commit and publish → relay republishes; consumer idempotency prevents duplicates; ordering per aggregate.
10. **Saga tests**: compensation order under failure at each step; resume after process restart; idempotent steps.
11. **gRPC tests**: unary and streaming interop against a real server; metadata propagation.
12. **Contract tests**: an incompatible provider change fails verification.
13. **End-to-end fixture**: three services (`gateway → orders → inventory`) communicating over HTTP and one broker, with tracing and outbox, asserted as a system.
14. **Performance tests**: message throughput, consumer lag, HTTP client latency with discovery, tracing overhead (target < 5% p95), gateway overhead.

---

## Appendix A: Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 0 | Envelope/versioning contract, generated registries, test harness, one-client vetting | Compatibility rules, supported client, and container strategy approved |
| 1 | `jetleaf_messaging` core + in-memory transport | Contract suite green; atomic idempotency semantics proven |
| 2 | One production broker adapter (Kafka **or** AMQP) | Real-broker ack/redelivery/DLQ/headers proven; no second adapter yet |
| 3 | `jetleaf_tracing` for HTTP + the selected broker | Propagation and bounded export proven; overhead measured |
| 4 | `jetleaf_outbox` for the selected broker | Crash/restart and idempotent-consumer scenario passes |
| 5 | `jetleaf_service_client` plus discovery/load balancing only when a real deployment needs it | `lb://` call, stale-instance and retry behaviour proven |
| 6 | Resilience primitives integrated into that client | Breaker/bulkhead/timeout tests; composition order documented |
| 7 | One optional edge capability: config client **or** minimal gateway | Threat model, security tests and operating model approved |
| 8 | Additional adapters and advanced packages, one justified package at a time | Each clears its package contract and operational review |
| 9 | `jetleaf_cloud_starter`, docs, benchmarks, release | Starter contains only proven slices; definition of done met |

## Appendix B: Risk Register

| Risk | Impact | Mitigation |
|---|---|---|
| Dart broker clients are immature or unmaintained | Adapter instability | Vet each client in Phase 0; pin versions; keep the adapter SPI thin |
| Per-isolate connections duplicate pools and consumers | Resource pressure | Size pools per worker; document; use external state |
| No ambient context across isolates/processes | Lost trace/tenant/auth data | Explicit header propagation in every adapter; integration tests |
| AOT and tree-shaking of listeners/codecs | Runtime failures | `jetleaf_tools` scanning, generated registries, reachability tests |
| Blocking handlers starve the event loop | Latency | `jetleaf_reactor` isolate offload; bounded concurrency |
| Distributed consistency is misunderstood | Data loss/duplicates | Outbox + saga + idempotent consumers; docs |
| Scope creep across 18 packages | Never ships | Tiered delivery; starter last; one broker first |
| Security of the config server | Secret exposure | Authn/authz, encryption, redaction, audit tests |
| Test infrastructure requires Docker | CI friction | In-memory transports for unit tests; integration tests gated |
| Gateway duplicates a mesh | Maintenance burden | Position as app-level gateway; document when to use Envoy instead |

## Appendix C: Open Decisions

| Decision | Options | Recommendation |
|---|---|---|
| First broker | Kafka vs AMQP vs NATS | Kafka for enterprise adoption; AMQP if simplicity wins |
| Package granularity | One `jetleaf_cloud` vs many packages | Many contracts, one starter; keep adapters separate |
| Registry default | Consul vs Kubernetes | Kubernetes-aware default; Consul adapter first for non-K8s |
| Tracing exporter | Hand-rolled OTLP vs existing Dart OTel | Reuse an existing OTel package if AOT-compatible; otherwise OTLP/JSON exporter |
| Gateway | Build vs recommend Envoy | Build a minimal app gateway; document Envoy for production edge |
| gRPC timing | Now vs later | Later, after messaging and tracing |
| Outbox relay | `@Scheduled` vs reactor | Scheduling for v1; reactor when available |
| Saga style | Orchestration vs choreography | Orchestration first; choreography via messaging later |
| Contract broker | File-based vs remote | File-based in v1; remote later |
| Resilience state | Per isolate vs external | Per isolate default; external opt-in |
