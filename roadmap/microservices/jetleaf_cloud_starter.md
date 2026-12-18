# `jetleaf_cloud_starter`: Architectural Specification & Implementation Roadmap

> **Umbrella Starter and Conditional Auto-Configuration for the Microservices Family**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_cloud_starter`  
> Depends on: Curated shipped microservices slices (note: Dart `pubspec.yaml` has no optional dependencies — split into targeted starters if avoiding transitive pulls matters)  
> Architectural Benchmark: Spring Cloud Starter / Spring Boot auto-configuration

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_cloud_starter` is the one-line dependency that wires the common microservices stack with sensible defaults and conditional auto-configuration, so an application does not import twelve packages and configure each one manually.
- **Conditional Slices**: each capability (messaging, discovery, load balancing, tracing, resilience, config client, outbox, gateway) is registered only when its property and Pod conditions hold.
- **Back-Off, Never Fight**: a user Pod of the same type disables the default through `@ConditionalOnMissingPod`.
- **Graceful Degradation**: a missing adapter or registry disables only that slice and logs an informational message; startup never crashes.
- **Visible Defaults**: every default is documented in the dependency matrix and exposed by `/actuator/cloud`, and every one is overridable.
- **Per-Isolate Contexts**: each isolate configures its own Pod context; no mutable configuration is shared between isolates.

### 1.2 Separation of Concerns & DRY Principles
```
┌────────────────────────────────────────────────────────────────────────┐
│                          APPLICATION CODE                              │
│           @Configuration overrides, own Pods, main()                  │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                    STARTER AUTO-CONFIGURATION                          │
│   @ConditionalOnProperty │ @ConditionalOnMissingPod │ @ConditionalOnClass │
│   (all reused directly from `jetleaf_core`, not redefined here)           │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
             ┌──────────────────────┼────────────────────────┐
             ▼                      ▼                        ▼
┌─────────────────────┐   ┌────────────────────┐   ┌──────────────────────┐
│    CORE SLICES      │   │  INFRASTRUCTURE    │   │   CONSUMER SLICES    │
│  tracing            │   │  messaging         │   │  loadbalancer        │
│  resilience         │   │  discovery         │   │  outbox              │
│  config client      │   │                    │   │  gateway             │
└─────────────────────┘   └────────────────────┘   └──────────────────────┘
```

The starter owns no protocol logic. It reads properties, evaluates conditions in a deterministic order, and delegates every capability to the package that implements it. That is why it can be replaced piece by piece without touching application code.

### 1.3 Non-Goals
- Bringing every broker or registry implementation: users add the adapter they need.
- Hiding configuration entirely: defaults must be visible and overridable.

---

## 2. Package File Structure (`packages/jetleaf_cloud_starter`)

```text
packages/jetleaf_cloud_starter/
├── pubspec.yaml
├── lib/
│   ├── jetleaf_cloud_starter.dart
│   └── src/
│       ├── annotation/                 # @EnableCloud (reuse @ConditionalOn* from jetleaf_core)
│       │   └── cloud_annotations.dart
│       ├── autoconfigure/              # One configuration per slice
│       │   ├── cloud_auto_configuration.dart
│       │   ├── messaging_auto_configuration.dart
│       │   ├── discovery_auto_configuration.dart
│       │   ├── loadbalancer_auto_configuration.dart
│       │   ├── tracing_auto_configuration.dart
│       │   ├── resilience_auto_configuration.dart
│       │   ├── config_client_auto_configuration.dart
│       │   ├── outbox_auto_configuration.dart
│       │   └── gateway_auto_configuration.dart
│       ├── condition/                 # AOT-safe conditions
│       │   ├── cloud_slice_condition.dart
│       │   ├── on_property_condition.dart
│       │   └── on_pod_condition.dart
│       ├── properties/                # CloudProperties and slices
│       │   ├── cloud_properties.dart
│       │   └── slice_settings.dart
│       ├── profile/                   # Profile defaults
│       │   └── cloud_profile.dart
│       └── health/
│           └── composite_cloud_health_indicator.dart
└── test/
    ├── condition/
    │   └── conditional_matrix_test.dart
    ├── autoconfigure/
    │   └── slice_auto_configuration_test.dart
    ├── profile/
    │   └── profile_defaults_test.dart
    ├── health/    │   └── composite_health_test.dart
    └── fixture/
        └── minimal_app_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Annotations and Conditions

```dart
@Target({TargetKind.classType})
final class EnableCloud extends ReflectableAnnotation {
  const EnableCloud();
  @override
  Type get annotationType => EnableCloud;
}
```

`@ConditionalOnClass`, `@ConditionalOnProperty`, `@ConditionalOnPod`, and `@ConditionalOnMissingPod` are already provided by `jetleaf_core` (`libraries/jetleaf_core/lib/src/core/annotations/conditional.dart`) and reused unchanged; do not redefine them here.

### 3.2 Slice Enum and Configuration

```dart
enum CloudSlice {
  tracing,
  resilience,
  configClient,
  messaging,
  discovery,
  loadbalancer,
  outbox,
  gateway;

  String get propertyKey => switch (this) {
        CloudSlice.tracing => 'jetleaf.cloud.tracing.enabled',
        CloudSlice.resilience => 'jetleaf.cloud.resilience.enabled',
        CloudSlice.configClient => 'jetleaf.cloud.config.enabled',
        CloudSlice.messaging => 'jetleaf.cloud.messaging.enabled',
        CloudSlice.discovery => 'jetleaf.cloud.discovery.enabled',
        CloudSlice.loadbalancer => 'jetleaf.cloud.loadbalancer.enabled',
        CloudSlice.outbox => 'jetleaf.cloud.outbox.enabled',
        CloudSlice.gateway => 'jetleaf.cloud.gateway.enabled',
      };
}

enum Profile { dev, test, prod }

final class SliceSettings {
  final bool enabled;
  final String? transport; // broker or registry adapter name
  const SliceSettings({this.enabled = true, this.transport});
}

final class CloudProperties {
  final bool enabled;
  final Profile profile;
  final Map<CloudSlice, SliceSettings> slices;
  const CloudProperties({required this.slices, this.enabled = true, this.profile = Profile.dev});

  bool isEnabled(CloudSlice slice) => enabled && (slices[slice]?.enabled ?? false);
}
```

### 3.3 Exceptions

```dart
sealed class CloudStarterException implements Exception {
  final String message;
  const CloudStarterException(this.message);
}

final class CloudSliceConfigurationException extends CloudStarterException {
  const CloudSliceConfigurationException(super.message);
}

final class CloudDependencyMissingException extends CloudStarterException {
  final CloudSlice slice;
  CloudDependencyMissingException(this.slice)
      : super('Slice ${slice.name} requires a package that is not available.');
}
```

`CloudDependencyMissingException` is logged at `INFO` and disables a slice; it is only thrown when `fail-fast` is enabled.

---

## 4. Abstraction Hierarchy

```dart
/// One slice's configuration entry point.
abstract interface class CloudSliceAutoConfiguration {
  CloudSlice get slice;
  List<Type> get requires; // Pod types this slice needs
  void configure(CloudContext context);
}

/// The minimal context a slice may use; hides the Pod container internals.
abstract interface class CloudContext {
  Environment get environment;
  CloudProperties get properties;
  bool containsPod(Type type);
  void register(Type type, Object instance);
}

abstract interface class CloudSliceCondition {
  bool matches(CloudContext context);
}

abstract interface class CloudAutoConfigurationCustomizer {
  void customize(CloudAutoConfigurationRegistry registry);
}


```

---

## 5. Conditional Auto-Configuration Resolution

### 5.1 Condition Evaluation

```dart
final class ConditionEvaluator {
  bool shouldRegister(Type configuration, CloudContext context) {
    for (final condition in context.conditionsFor(configuration)) {
      if (!condition.matches(context)) return false;
    }
    return true;
  }
}

final class OnPropertyCondition implements CloudSliceCondition {
```

Under AOT there is no dynamic class loading, so when checking whether a capability is active, prefer `@ConditionalOnPod` (or `jetleaf_core`'s AOT-backed `@ConditionalOnClass`, which inspects the generated registry without mirrors).

### 5.2 Deterministic Ordering

```dart
const Map<CloudSlice, List<CloudSlice>> sliceDependencies = {
  CloudSlice.tracing: [],
  CloudSlice.resilience: [],
  CloudSlice.configClient: [],
  CloudSlice.messaging: [CloudSlice.resilience, CloudSlice.tracing],
  CloudSlice.discovery: [CloudSlice.tracing],
  CloudSlice.loadbalancer: [CloudSlice.discovery],
  CloudSlice.outbox: [CloudSlice.messaging],
  CloudSlice.gateway: [CloudSlice.loadbalancer],
};

List<CloudSlice> resolveOrder() {
  final ordered = <CloudSlice>[];
  final visiting = <CloudSlice>{};
  final visited = <CloudSlice>{};
  void visit(CloudSlice slice) {
    if (visited.contains(slice)) return;
    if (!visiting.add(slice)) {
      throw CloudSliceConfigurationException('Cyclic slice dependency at ${slice.name}');
    }
    for (final dependency in sliceDependencies[slice] ?? const <CloudSlice>[]) {
      visit(dependency);
    }
    visiting.remove(slice);
    visited.add(slice);
    ordered.add(slice);
  }

  for (final slice in CloudSlice.values) {
    visit(slice);
  }
  return ordered;
}
```

### 5.3 Configuration Merge

Precedence, highest first: user override → package-specific (`jetleaf.<package>.*`) → profile default → starter default. `resolve(key)` is a pure function over `Environment` and the profile defaults that returns the first non-null source.

### 5.4 Applying the Slices

```dart
void apply(CloudContext context) {
  for (final slice in resolveOrder()) {
    if (!context.properties.isEnabled(slice)) {
      _log.info('Slice ${slice.name} disabled by property.');
      continue;
    }
    final configuration = _configurations[slice];
    if (configuration == null) {
      _log.info('Slice ${slice.name} skipped: no implementation on the classpath.');
      continue;
    }
    if (!_evaluator.shouldRegister(configuration.runtimeType, context)) {
      _log.info('Slice ${slice.name} backed off: condition not met.');
      continue;
    }
    configuration.configure(context);
  }
}
```

### 5.5 Behavioural Rules

1. Auto-configuration is ordered: core (tracing, resilience) → infrastructure (messaging, discovery) → consumers (load balancer, outbox, gateway).
2. A missing adapter dependency disables only that slice and logs an informational message, never a crash.
3. Configuration merges `jetleaf.cloud.*` defaults, then package-specific `jetleaf.<package>.*`, then user overrides.
4. Profiles (`dev`, `test`, `prod`) set different defaults: `prod` enables tracing, fail-fast config and TLS checks; `dev` enables console exporters and in-memory transports.
5. Health aggregates the enabled slices; a disabled slice reports `UNKNOWN`, not `DOWN`.
6. Actuator exposes `/actuator/cloud` with the enabled slices and their key settings (secrets redacted).
7. Conditions are evaluated once at startup, not per request.
8. Application is idempotent: applying the starter twice registers each Pod once.
9. Every slice can be disabled by property, and every default Pod can be replaced by a user Pod.
10. Each isolate runs its own context; configuration objects are immutable after startup.

---

## 6. Slice Architecture & Dependency Matrix

| Slice | Family package(s) | Requires | Provides |
|---|---|---|---|
| tracing | `jetleaf_tracing` | — | `Tracer`, `SpanExporter`, propagators |
| resilience | `jetleaf_resilience` | — | circuit breaker, retry, bulkhead operators |
| config client | `jetleaf_config` | config server | `ConfigClient`, refresh scope |
| messaging | `jetleaf_messaging` + adapter | `BrokerAdapter` Pod | publisher, listener registry, converters |
| discovery | `jetleaf_discovery` | registry backend | `DiscoveryClient`, `ServiceRegistry` |
| loadbalancer | `jetleaf_loadbalancer` | discovery | `LoadBalancer`, `ServiceInstanceChooser` |
| gateway | `jetleaf_gateway` | load balancer | route handler, filters |

Startup sequence for an application: read `jetleaf.cloud.*`; resolve the profile and merge properties; register the starter's configuration Pods; evaluate conditions in dependency order; configure each enabled slice; build the composite health indicator.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| All family packages | Optional dependencies; conditionals decide what to wire |
| Pods | `@ConditionalOnMissingPod` and `@ConditionalOnProperty` |
| Environment | `jetleaf.cloud.*` plus per-package keys |
| Actuator | Composite cloud health and configuration summary |
| Profiles | `dev`, `test`, `prod` defaults |
| Tools | `jetleaf_tools` scans the starter's configuration classes |

```yaml
jetleaf:
  cloud:
    enabled: true
    profile: ${JETLEAF_PROFILE:dev}
    messaging:
      enabled: true
    discovery:
      enabled: true
    loadbalancer:
      enabled: true
    tracing:
      enabled: true
    resilience:
      enabled: true
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class MyCloudOverrides {
  @Pod()
  LoadBalancer customLoadBalancer() => ConsistentHashLoadBalancer(); // replaces the default

  @Pod()
  CloudAutoConfigurationCustomizer customizer() =>
      (registry) => registry.disableSlice(CloudSlice.gateway);
}
```

Every default is declared with `@ConditionalOnMissingPod`, so a user Pod always wins; customizers run after the slice order is resolved.

---

## 9. Verification & Testing Strategy

1. **Conditional Matrix**: For every slice, a table-driven test toggles its property and its required Pod, proving it enables exactly in the expected combination.
2. **Back-Off**: A user Pod of the same type replaces the default and the default is not registered.
3. **Graceful Degradation**: Removing the broker adapter disables messaging with an `INFO` log and the context still starts.
4. **Profile Defaults**: `dev`, `test` and `prod` produce the documented defaults; an unknown profile fails with `CloudStarterException`.
5. **Merge Precedence**: User override beats package-specific, which beats profile, which beats starter default.
6. **Cycle Detection**: A synthetic dependency cycle throws `CloudSliceConfigurationException` instead of looping.
7. **Composite Health**: Enabled and healthy slices yield `UP`; a disabled slice yields `UNKNOWN`; a failing enabled slice yields `DOWN`.
8. **Minimal Fixture App**: An app with the starter and no extra dependencies starts, with every slice that needs an adapter disabled.

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Core auto-config (tracing, resilience) | Conditional matrix test green |
| 2 | Messaging, discovery, load balancer | Fixture app wires a broker and registry |
| 3 | Config, outbox, gateway slices | Each slice enabled by property only |
| 4 | Profiles, health, docs, BOM | Full matrix documented and tested |

Risks: hidden defaults → documented matrix and actuator summary; version skew across the family → a single workspace version; over-automation → every slice can be disabled; optional dependency resolution → compile-time stubs guarded by conditionals; isolate divergence → configuration is immutable after startup.
