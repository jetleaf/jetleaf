# `jetleaf_cloud_starter`

> **Umbrella starter and conditional auto-configuration for the microservices family**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_cloud_starter`  
> Depends on: The microservices family (optional dependencies)  
> Benchmark: Spring Cloud Starter / Spring Boot auto-configuration

---

## 1. Objective & Scope

A one-line dependency that wires the common microservices stack with sensible defaults and conditional auto-configuration, so an application does not import twelve packages and configure each one manually.

In scope: conditional auto-configuration for messaging, discovery, load balancing, tracing, resilience, config client, outbox and gateway; a curated set of profiles; a dependency matrix documenting what is enabled by which switch.

Non-goals: bringing every broker or registry implementation (users add the adapter they need), and hiding configuration entirely. Defaults must be visible and overridable.

## 2. Package Layout

```text
packages/jetleaf_cloud_starter/
├── lib/
│   ├── jetleaf_cloud_starter.dart
│   └── src/
│       ├── autoconfigure/
│       │   ├── messaging_auto_configuration.dart
│       │   ├── discovery_auto_configuration.dart
│       │   ├── loadbalancer_auto_configuration.dart
│       │   ├── tracing_auto_configuration.dart
│       │   ├── resilience_auto_configuration.dart
│       │   ├── config_client_auto_configuration.dart
│       │   ├── outbox_auto_configuration.dart
│       │   └── gateway_auto_configuration.dart
│       ├── properties/   # CloudProperties
│       └── health/       # Composite cloud health indicator
└── test/
```

## 3. Core Contracts

The starter defines no new messaging or registry abstractions. Its contract is the auto-configuration surface:

```dart
@Configuration()
@ConditionalOnProperty('jetleaf.cloud.enabled', havingValue: 'true', matchIfMissing: true)
final class CloudAutoConfiguration {
  @Pod()
  @ConditionalOnMissingPod()
  @ConditionalOnProperty('jetleaf.cloud.messaging.enabled', havingValue: 'true')
  MessagingAutoConfiguration messaging() => MessagingAutoConfiguration();

  @Pod()
  @ConditionalOnMissingPod()
  @ConditionalOnProperty('jetleaf.cloud.discovery.enabled', havingValue: 'true')
  DiscoveryAutoConfiguration discovery() => DiscoveryAutoConfiguration();

  @Pod()
  @ConditionalOnMissingPod()
  @ConditionalOnProperty('jetleaf.cloud.tracing.enabled', havingValue: 'true', matchIfMissing: true)
  TracingAutoConfiguration tracing() => TracingAutoConfiguration();

  // resilience, config, outbox, gateway ...
}
```

Users override any piece by declaring their own Pod of the same type; `@ConditionalOnMissingPod` backs off.

## 4. Runtime Behaviour

1. Auto-configuration is ordered: core (tracing, resilience) → infrastructure (messaging, discovery) → consumers (load balancer, outbox, gateway).
2. Missing adapter dependencies disable only that slice and log an informational message, never a crash.
3. Configuration is merged from `jetleaf.cloud.*` defaults, then package-specific `jetleaf.<package>.*`, then user overrides.
4. Profiles (`dev`, `test`, `prod`) set different defaults: `prod` enables tracing, fail-fast config and TLS checks; `dev` enables console exporters and in-memory transports.
5. Health aggregates the enabled slices; a disabled slice reports `UNKNOWN`, not `DOWN`.
6. Actuator exposes `/actuator/cloud` with the enabled slices and their key settings (secrets redacted).

## 5. Configuration

```yaml
jetleaf:
  cloud:
    enabled: true
    messaging:
      enabled: true
      transport: kafka
    discovery:
      enabled: true
      provider: kubernetes
    loadbalancer:
      enabled: true
    tracing:
      enabled: true
    resilience:
      enabled: true
    config:
      enabled: false
    outbox:
      enabled: false
    gateway:
      enabled: false
```

## 6. Jetleaf Integration

| Integration | Mechanism |
|---|---|
| All family packages | Optional dependencies; conditionals decide what to wire |
| Pods | `@ConditionalOnMissingPod` and `@ConditionalOnProperty` |
| Environment | `jetleaf.cloud.*` plus per-package keys |
| Actuator | Composite cloud health and configuration summary |
| Profiles | `dev`, `test`, `prod` defaults |
| Tools | `jetleaf_tools` scans the starter's configuration classes |

## 7. Extensibility

```dart
@Configuration()
final class MyCloudOverrides {
  @Pod()
  LoadBalancer customLoadBalancer() => ConsistentHashLoadBalancer(); // replaces the default

  @Pod()
  SpanExporter companyExporter() => DatadogSpanExporter();

  @Pod()
  CloudAutoConfigurationCustomizer customizer() =>
      (config) => config.disableSlice(CloudSlice.gateway);
}
```

## 8. Verification, Delivery & Risks

Tests: each slice enables only when its condition holds; overriding a Pod disables the default; missing adapter dependency disables gracefully; profile defaults; composite health semantics; configuration precedence. A fixture app with the starter and no extra dependencies must still start.

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Core auto-config (tracing, resilience) | Conditional matrix test green |
| 2 | Messaging, discovery, load balancer | Fixture app wires a broker and registry |
| 3 | Config, outbox, gateway slices | Each slice enabled by property only |
| 4 | Profiles, health, docs, BOM | Full matrix documented and tested |

Risks: hidden defaults → documented matrix and actuator summary; version skew across the family → a single workspace version; over-automation → every slice can be disabled; optional dependency resolution → compile-time stubs guarded by conditionals.
