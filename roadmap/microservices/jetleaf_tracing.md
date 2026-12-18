# `jetleaf_tracing`

> **Distributed tracing with W3C context propagation, spans and OTLP export**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_tracing`  
> Depends on: `jetleaf_core`, `jetleaf_web`, `jetleaf_actuator`  
> Benchmark: Micrometer Tracing / OpenTelemetry

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_tracing` gives every request, message, scheduled job and batch step a trace identity that crosses processes and isolates. It defines the context model, instrumentation for HTTP and messaging, sampling and OTLP export. It does not define a new wire format: W3C Trace Context is the contract.
- **Instrumentation**: HTTP server/client, messaging producer/consumer, scheduled jobs and batch steps.
- **Sampling**: parent-based plus probability, with the decision encoded in `traceparent`.
- **AOT & Isolate Safety**: no mirrors, and no reliance on ambient context crossing an isolate boundary.

### 1.2 Separation of Concerns & DRY Principles
```
┌─ APPLICATION / FRAMEWORK ────────────────────────────────┐
│ controllers │ listeners │ scheduled jobs │ batch steps    │
└──────────────────────────────────────────────────────────┘
┌─ INSTRUMENTATION ────────────────────────────────────────┐
│ HTTP filter/interceptor │ messaging │ job/step wrappers   │
└──────────────────────────────────────────────────────────┘
┌─ TRACING ENGINE ─────────────────────────────────────────┐
│ Tracer │ Span │ Sampler │ SpanProcessor │ Baggage         │
└──────────────────────────────────────────────────────────┘
┌─ PROPAGATION & EXPORT ───────────────────────────────────┐
│ W3C/B3 carriers │ OTLP │ console │ in-memory             │
└──────────────────────────────────────────────────────────┘
```

Instrumentation creates and closes spans; the engine owns ids, sampling and span lifecycle; propagators only read and write carriers. A framework integration never generates a trace id itself, and an exporter never sees an open span.

### 1.3 Non-Goals
- Metrics and logging backends, a tracing UI or an OTLP collector implementation; tracing emits spans, not dashboards.
- Baggage beyond a bounded key/value set; ambient context across isolates (Dart shares no memory and inherits no Zone).
- Exactly-once span delivery; export is best-effort with retries.

---

## 2. Package File Structure (`packages/jetleaf_tracing`)

```text
packages/jetleaf_tracing/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_tracing.dart               # Unified root export
│   └── src/
│       ├── core/
│       │   ├── span_context.dart
│       │   ├── span.dart                  # Span, FinishedSpan, SpanEvent, SpanKind
│       │   ├── tracer.dart
│       │   └── trace_context.dart         # Explicit isolate envelope
│       ├── propagation/
│       │   ├── text_map_carrier.dart
│       │   └── w3c_trace_context_propagator.dart
│       ├── instrumentation/
│       │   ├── http_instrumentation.dart
│       │   └── messaging_instrumentation.dart
│       ├── exporter/
│       │   ├── otlp_http_span_exporter.dart
│       │   └── in_memory_span_exporter.dart
│       ├── sampler/samplers.dart
│       └── config/tracing_properties.dart
└── test/
    ├── propagation/w3c_propagation_test.dart
    ├── core/span_lifecycle_test.dart
    ├── sampler/sampler_test.dart
    └── exporter/otlp_exporter_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Configuration Properties

```dart
final class TracingProperties {
  final bool enabled;
  final String serviceName;
  final String? serviceVersion;
  final double samplingProbability;   // 0.0 - 1.0
  final bool parentBased;
  final List<PropagationFormat> propagationFormats;
  final ExporterType exporterType;
  final String otlpEndpoint;
  final Duration otlpTimeout;
  final int batchSize;
  final int baggageMaxKeys, baggageMaxBytes;

  const TracingProperties({
    this.enabled = true, required this.serviceName, this.serviceVersion,
    this.samplingProbability = 1.0, this.parentBased = true,
    this.propagationFormats = const [PropagationFormat.w3c],
    this.exporterType = ExporterType.otlp,
    this.otlpEndpoint = 'http://localhost:4318/v1/traces',
    this.otlpTimeout = const Duration(seconds: 10),
    this.batchSize = 512, this.baggageMaxKeys = 32, this.baggageMaxBytes = 8192,
  });
}
```

### 3.2 Span Model & Enums

```dart
enum ExporterType { otlp, console, memory, none }
enum PropagationFormat { w3c, b3Single, b3Multi }

final class SpanEvent {
  final String name;
  final DateTime timestamp;
  final Map<String, Object?> attributes;
  const SpanEvent(this.name, this.timestamp, [this.attributes = const {}]);
}
```

### 3.3 Exceptions

```dart
sealed class TracingException implements Exception {
  final String message;
  const TracingException(this.message);
}

final class PropagationException extends TracingException {
  final String raw;
  const PropagationException(this.raw, super.message);
}

final class ExporterException extends TracingException {
  final Object? cause;
  const ExporterException(super.message, {this.cause});
}
```

---

## 4. Abstraction Hierarchy

```dart
final class SpanContext {
  final String traceId;   // 32 hex chars
  final String spanId;    // 16 hex chars
  final String? parentSpanId;
  final bool sampled;
  final Map<String, String> traceState;
  const SpanContext({required this.traceId, required this.spanId, this.parentSpanId,
    this.sampled = true, this.traceState = const {}});
  String toTraceParent() => '00-$traceId-$spanId-${sampled ? '01' : '00'}';
}

abstract interface class Tracer {
  Span startSpan(String name, {SpanContext? parent, SpanKind kind = SpanKind.internal, Map<String, Object?> attributes = const {}});
}

enum SpanKind { server, client, producer, consumer, internal }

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
  final SpanKind kind;
  final DateTime startTime;
  final Duration duration;
  final Map<String, Object?> attributes;
  final List<SpanEvent> events;
  final Object? error;
  const FinishedSpan({required this.name, required this.context, required this.kind,
    required this.startTime, required this.duration, this.attributes = const {},
    this.events = const [], this.error});
}

abstract interface class SpanExporter { Future<void> export(List<FinishedSpan> spans); Future<void> shutdown(); }

abstract interface class SpanSampler { bool shouldSample(SpanContext context, String name); }

abstract interface class TextMapCarrier { String? get(String key); void set(String key, String value); }

abstract interface class TextMapPropagator {
  String get format;
  void inject(SpanContext context, TextMapCarrier carrier);
  SpanContext? extract(TextMapCarrier carrier);
}

typedef TracingCustomizer = void Function(TracerConfigurer tracer);

abstract interface class TracerConfigurer { void addAttributeExtractor(AttributeExtractor extractor); }

abstract interface class AttributeExtractor { Map<String, Object?> extract(Object source); }
```

---

## 5. Instrumentation & Propagation Engine Specification

### 5.1 Span Lifecycle

```
startSpan(name, parent, kind):
  parentContext = parent ?? Zone.current[currentSpan]
  candidate = SpanContext(parentContext?.traceId ?? idGenerator.traceId(),
    idGenerator.spanId(), parentSpanId: parentContext?.spanId,
    sampled: parentContext?.sampled ?? true)
  sampled = sampler.shouldSample(candidate, name)
  span = sampled ? RecordingSpan(candidate) : NonRecordingSpan(candidate)
  push span on the Zone scope; processor.onStart(span)
end(): compute duration and status; processor.onEnd(FinishedSpan); pop scope
```

`Zone` scopes a span within one isolate only. It is never used to carry context into `Isolate.run`, `Isolate.spawn` or `compute`.

### 5.2 W3C Propagation

```
extract(traceparent):
  split '-': version, traceId, spanId, flags [, future fields]
  reject unless version == '00' and exactly 55 chars (a future version may append fields)
  reject traceId/spanId that are not lowercase hex or are all zero
  sampled = flags & 0x01
  tracestate: parse key=value members, cap at 32, preserve unknown vendors
inject: traceparent = '00-<traceId>-<spanId>-<sampled ? 01 : 00>'
  tracestate only when non-empty
  extract never throws in a request path: invalid input starts a new trace
```

`traceparent` is the only required header; `tracestate` is bounded and forwarded verbatim. The all-zero trace id and span id are invalid by definition.

### 5.3 HTTP Instrumentation
- Server: a filter around dispatch extracts the parent, starts a `server` span named after the route template, and records method, route, status and latency.
- Client: a `RestInterceptor` starts a `client` span and injects `traceparent` into outgoing headers; 5xx (or a thrown exception) marks the span `error`, while 4xx is only an attribute.

### 5.4 Messaging Instrumentation
- Producers inject context into `MessageHeaders` before publication with kind `producer`.
- Consumers extract the context and start a `consumer` span as its child, preserving trace continuity across the broker; a dead-lettered message keeps the original context under `jl_original_traceparent` and the redelivery span links to it.

### 5.5 Isolate Propagation
Dart isolates share no memory and do not inherit the parent's `Zone`. Context therefore travels explicitly in the job envelope, and the receiving isolate starts a span with the carried parent:

```dart
final class TraceContext {
  final SpanContext spanContext;
  final Map<String, String> baggage;
  const TraceContext(this.spanContext, {this.baggage = const {}});

  Map<String, Object?> toEnvelope() => {
        'traceparent': spanContext.toTraceParent(),
        'tracestate': spanContext.traceState,
        'baggage': baggage,
      };
}
```

`fromEnvelope` validates the four dash-separated parts, rebuilds the `SpanContext` and restores `tracestate`/`baggage`; anything malformed returns `null` so the child starts a fresh trace. The envelope contains only strings and string maps, so it is sendable across isolates without copying live objects.

### 5.6 Sampling
- The root decides with the configured probability; the decision is written into `traceparent` flags.
- Parent-based sampling honours an upstream decision, including a `00` (not sampled) parent.
- A not-sampled span still carries a valid context so propagation continues; it records nothing, and probability uses a stable bucket derived from the trace id so the same trace is never sampled differently in two places.

### 5.7 Behavioural Rules

1. HTTP server instrumentation extracts `traceparent`/`tracestate`, creates a `server` span, and records method, route, status and latency.
2. HTTP client instrumentation creates a `client` span and injects `traceparent` into outgoing headers.
3. Messaging producers inject into message headers; consumers extract and create a `consumer` span linked to the producer.
4. Scheduled jobs and batch steps create `internal` spans with job/step attributes.
5. Across isolate boundaries the context is passed explicitly in the job envelope; Dart isolates do not inherit ambient context.
6. Sampling is parent-based plus probability; the decision is encoded in `traceparent` so downstream services honour it.
7. IDs are generated with a cryptographically secure random source; the all-zero ID is invalid.
8. Baggage is bounded (max keys, max bytes) and never carries secrets.

---

## 6. Backend & Transport Architecture

### 6.1 OTLP Export
- OTLP/HTTP is the default: `POST /v1/traces` with `application/x-protobuf`, optional gzip and configured headers; retries use jittered exponential backoff on 429, 502, 503 and 504, while other 4xx responses drop the batch and increment a counter.
- Resource attributes identify the emitter: `service.name`, `service.version`, `telemetry.sdk.*`, `host.name`.
- Each isolate owns its exporter and HTTP client; no export queue is shared.

### 6.2 Batching & Backpressure
- A bounded in-memory queue absorbs finished spans; when full, new spans are dropped and counted, never blocking the application.
- A batch flushes when `batch-size` is reached or after the scheduled delay, whichever comes first; shutdown flushes the rest within a timeout.
- Drop, export-failure and queue-depth counters are exposed through `jetleaf_actuator`.

### 6.3 Exporters
- `ConsoleSpanExporter` prints one line per span for development; `InMemorySpanExporter` retains spans for tests and the actuator's recent-traces view.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Web server | Filter around dispatch creates the server span |
| Web client | `RestInterceptor` injects and spans |
| Messaging | Header injection/extraction in producer and consumer containers |
| Actuator | Spans started/ended/dropped, export failures, queue depth |
| Logging | Trace/span IDs added to the MDC-like log context |
| Batch/scheduling | Spans around job and step execution |
| Reactor | Context propagation across async operators (explicit, not Zone-dependent) |

```yaml
jetleaf:
  tracing:
    enabled: true
    service-name: ${jetleaf.application.name}
    service-version: ${APP_VERSION}
    sampling:
      probability: 1.0        # 0.0 - 1.0
      parent-based: true
    propagation:
      formats: [w3c]         # w3c | b3
    exporter:
      type: otlp             # otlp | console | memory | none
      otlp:
        endpoint: http://localhost:4318/v1/traces
        protocol: http/protobuf
        headers: {}
        timeout: 10s
        batch-size: 512
        queue-size: 2048
    instrumentation:
      http-server: true
      http-client: true
      messaging: true
      scheduled: true
      batch: true
    baggage:
      max-keys: 32
      max-bytes: 8192
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class TracingConfig {
  @Pod()
  SpanExporter companyExporter() => MyCompanyOtlpExporter();

  @Pod()
  SpanSampler tenantSampler() => TenantAwareSampler();

  @Pod()
  TracingCustomizer customizer() => (tracer) {
    tracer.addAttributeExtractor(RequestAttributeExtractor());
  };
}
```

Every default is guarded by `@ConditionalOnMissingPod`, so exporters, samplers, propagators and attribute extraction are replaceable without forking the engine.

---

## 9. Verification & Testing Strategy

1. **Propagation Vectors**: valid W3C `traceparent`, wrong version, wrong length, uppercase hex, all-zero trace/span id, future-version extra fields, and `tracestate` member limits.
2. **Parent–Child & Lifecycle Tests**: explicit, Zone-scoped and remote parents yield the correct `traceId`/`parentSpanId`; attributes and events are recorded; `recordException` sets error status; double `end()` is a no-op.
3. **ID Generation Tests**: 32/16 lowercase hex chars, never all zero, and no collision across a large sample.
4. **Sampling Tests**: parent-based honours both `01` and `00` parents; probability converges within tolerance over 100k traces; the decision is encoded in flags.
5. **HTTP Round-Trip Tests**: server extraction and client injection against a fake carrier; 5xx marks error, 4xx does not.
6. **Messaging Round-Trip Tests**: producer→consumer continuity, dead-letter original-context preservation.
7. **Isolate Tests**: `TraceContext` survives an `Isolate.run` envelope; without the envelope the child starts a new trace (no Zone leakage).
8. **Baggage Tests**: key/byte limits, truncation order, secret keys rejected.
9. **Exporter Tests**: OTLP payload golden files, batching by size and delay, queue overflow drops with counters, retry on 503, shutdown flush.
10. **Overhead Benchmark**: p95 overhead under 5% with a no-op exporter at 10% sampling.

### 9.1 Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Context model + W3C propagation | Vector tests green |
| 2 | HTTP server/client instrumentation | End-to-end trace across two services |
| 3 | Messaging instrumentation | Producer→consumer trace continuity |
| 4 | OTLP exporter + sampling + metrics | Collector receives spans; overhead measured |

### 9.2 Risks

- **Overhead** → async export + sampling + benchmark.
- **Context leaks** → explicit span scoping, no cross-isolate Zone reliance.
- **Exporter backpressure** → bounded queue with drop counters.
- **PII in attributes** → redaction policy and header sanitization.
