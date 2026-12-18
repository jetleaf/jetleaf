# Jetleaf Microservices Package Family

Canonical per-package specifications for Jetleaf's distributed-systems layer. The family overview and cross-cutting architecture live in [`../jetleaf_microservices.md`](../jetleaf_microservices.md); this folder contains one document per package.

## Portfolio rule

These are a portfolio, not a promise to build a platform all at once. The
release wedge is `jetleaf_messaging` + one production adapter + tracing +
outbox. Discovery, gateway, config server, additional brokers, saga, gRPC and
contract testing are admitted only after a concrete Jetleaf deployment needs
them and the preceding package has met its operational contract. A starter
must depend only on slices that have shipped and passed that gate.

## Packages

| Tier | Package | Document | Role |
|---|---|---|---|
| P0 | `jetleaf_messaging` | [jetleaf_messaging.md](jetleaf_messaging.md) | Broker-agnostic contracts, listener containers, codecs, idempotency |
| P0 | `jetleaf_kafka` | [jetleaf_kafka.md](jetleaf_kafka.md) | Kafka producer/consumer adapter |
| P1 | `jetleaf_amqp` | [jetleaf_amqp.md](jetleaf_amqp.md) | RabbitMQ / AMQP adapter |
| P2 | `jetleaf_nats` | [jetleaf_nats.md](jetleaf_nats.md) | NATS / JetStream adapter |
| P2 | `jetleaf_redis_streams` | [jetleaf_redis_streams.md](jetleaf_redis_streams.md) | Redis Streams adapter |
| P2 | `jetleaf_pubsub` | [jetleaf_pubsub.md](jetleaf_pubsub.md) | GCP Pub/Sub and AWS SQS/SNS adapters |
| P0 | `jetleaf_discovery` | [jetleaf_discovery.md](jetleaf_discovery.md) | Service registry contracts and Consul/Kubernetes/etcd backends |
| P0 | `jetleaf_loadbalancer` | [jetleaf_loadbalancer.md](jetleaf_loadbalancer.md) | Client-side instance selection for `RestClient` |
| P0 | `jetleaf_service_client` | [jetleaf_service_client.md](jetleaf_service_client.md) | Declarative HTTP clients for service-to-service calls |
| P0 | `jetleaf_tracing` | [jetleaf_tracing.md](jetleaf_tracing.md) | Trace context, spans, OTLP export, HTTP/messaging instrumentation |
| P1 | `jetleaf_resilience` | [jetleaf_resilience.md](jetleaf_resilience.md) | Circuit breaker, bulkhead, time limiter, retry composition |
| P1 | `jetleaf_config` | [jetleaf_config.md](jetleaf_config.md) | Config server and refreshing client |
| P1 | `jetleaf_gateway` | [jetleaf_gateway.md](jetleaf_gateway.md) | Route predicates, filters, streaming proxy |
| P1 | `jetleaf_outbox` | [jetleaf_outbox.md](jetleaf_outbox.md) | Transactional outbox and relay |
| P2 | `jetleaf_saga` | [jetleaf_saga.md](jetleaf_saga.md) | Saga orchestration and compensation |
| P2 | `jetleaf_grpc` | [jetleaf_grpc.md](jetleaf_grpc.md) | gRPC server/client integration |
| P2 | `jetleaf_contract` | [jetleaf_contract.md](jetleaf_contract.md) | Consumer-driven contract testing |
| P1 | `jetleaf_cloud_starter` | [jetleaf_cloud_starter.md](jetleaf_cloud_starter.md) | Umbrella starter and conditional auto-configuration |

## Dependency graph

```text
jetleaf_core
├── jetleaf_messaging ──► jetleaf_kafka / jetleaf_amqp / jetleaf_nats
│                     └─► jetleaf_redis_streams / jetleaf_pubsub
├── jetleaf_discovery ──► jetleaf_loadbalancer ──► jetleaf_service_client
├── jetleaf_tracing
├── jetleaf_resilience
├── jetleaf_config
├── jetleaf_gateway ──► jetleaf_web, jetleaf_reactor, jetleaf_resilience, jetleaf_loadbalancer
├── jetleaf_outbox ──► jetleaf_data, jetleaf_messaging, jetleaf_scheduling
├── jetleaf_saga ──► jetleaf_messaging, jetleaf_data
├── jetleaf_grpc
├── jetleaf_contract
└── jetleaf_cloud_starter ──► all of the above (conditional)
```

## Shared conventions

- Every package is a workspace member (`resolution: workspace`) in the root `pubspec.yaml`, with entries in `publishable.md` and `RELEASE_TRACKER.md`.
- Every component is a Jetleaf Pod with lifecycle hooks and hot-reload awareness; defaults use `@ConditionalOnMissingPod` so applications can override them.
- `traceparent` and `jl_correlation_id` propagate by default. Tenant and authorization metadata use an explicit allow-list/trusted-destination policy; credentials are never blindly forwarded across service boundaries.
- The portable header format is lower-case ASCII names with UTF-8 string/byte values. Reserved `jl_*` headers are sealed after envelope creation; adapters document size limits and unsupported capabilities.
- Isolates share no memory: shared state lives in the broker, database or Redis, and per-isolate state is documented.
- Delivery defaults to at-least-once; consumers are idempotent. Exactly-once is claimed only where the broker supports it.
- Broker and registry adapters are integration-tested against real services in containers; tests skip with a clear message when Docker is unavailable.
- No runtime reflection: annotations are discovered by `jetleaf_tools`, and codecs are explicit or generated.
