# `jetleaf_tracing`

> **Distributed tracing with W3C context propagation, spans and OTLP export**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_tracing`  
> Depends on: `jetleaf_core`, `jetleaf_web`, `jetleaf_actuator`  
> Benchmark: Micrometer Tracing / OpenTelemetry

---

## 1. Objective & Scope

Gives every request, message, scheduled job and batch step a trace identity that crosses processes and isolates. It defines the context model, instrumentation for HTTP and messaging, sampling and OTLP export. It does not define a new wire format: W3C Trace Context is the contract.

Non-goals: metrics and logging backends, a tracing UI, and baggage beyond a bounded key/value set.

## 2. Package Layout

```text
packages/jetleaf_tracing/
├── lib/
│   ├── jetleaf_tracing.dart
│   └── src/
│       ├── core/           # SpanContext, Tracer, Span, FinishedSpan, SpanKind
│       ├── propagation/    # W3C traceparent/tracestate, B3 compatibility
│       ├── instrumentation/# HTTP server/client, messaging, scheduled, batch
│       ├── exporter/       # OTLP/HTTP, console, in-memory
│       ├── sampler/        # ParentBased, Probability, AlwaysOn/Off
│       ├── config/         # TracingProperties
│       └── health/         # Exporter health
└── test/
```

## 3. Core Contracts

```dart
final class SpanContext {
  final String traceId;   // 32 hex chars
  final String spanId;    // 16 hex chars
  final String? parentSpanId;
  final bool sampled;
  final Map<String, String> traceState;

  const SpanContext({
    required this.traceId,
    required this.spanId,
    this.parentSpanId,
    this.sampled = true,
    this.traceState = const {},
  });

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
  const FinishedSpan({ /* ... */ });
}

abstract interface class SpanExporter {
  Future<void> export(List<FinishedSpan> spans);
  Future<void> shutdown();
}

abstract interface class SpanSampler {
  bool shouldSample(SpanContext context, String name);
}
```

## 4. Runtime Behaviour

1. HTTP server instrumentation extracts `traceparent`/`tracestate`, creates a `server` span, and records method, route, status and latency.
2. HTTP client instrumentation creates a `client` span and injects `traceparent` into outgoing headers.
3. Messaging producers inject into message headers; consumers extract and create a `consumer` span linked to the producer.
4. Scheduled jobs and batch steps create `internal` spans with job/step attributes.
5. Across isolate boundaries the context is passed explicitly in the job envelope; Dart isolates do not inherit ambient context.
6. Sampling is parent-based plus probability; the decision is encoded in `traceparent` so downstream services honour it.
7. IDs are generated with a cryptographically secure random source; the all-zero ID is invalid.
8. Baggage is bounded (max keys, max bytes) and never carries secrets.

## 5. Configuration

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

## 6. Jetleaf Integration

| Integration | Mechanism |
|---|---|
| Web server | Filter around dispatch creates the server span |
| Web client | `RestInterceptor` injects and spans |
| Messaging | Header injection/extraction in producer and consumer containers |
| Actuator | Spans started/ended/dropped, export failures, queue depth |
| Logging | Trace/span IDs added to the MDC-like log context |
| Batch/scheduling | Spans around job and step execution |
| Reactor | Context propagation across async operators (explicit, not Zone-dependent) |

## 7. Extensibility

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

## 8. Verification, Delivery & Risks

Tests: `traceparent` parse/format vectors; parent-child relationships; HTTP and messaging propagation round-trips; sampling decisions; OTLP payload golden tests; exporter batching and failure handling; overhead benchmark (< 5% p95 target).

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Context model + W3C propagation | Vector tests green |
| 2 | HTTP server/client instrumentation | End-to-end trace across two services |
| 3 | Messaging instrumentation | Producer→consumer trace continuity |
| 4 | OTLP exporter + sampling + metrics | Collector receives spans; overhead measured |

Risks: overhead → async export + sampling + benchmark; context leaks → explicit span scoping; exporter backpressure → bounded queue with drop counters; PII in attributes → redaction policy.
