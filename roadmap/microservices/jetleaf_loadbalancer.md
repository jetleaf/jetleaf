# `jetleaf_loadbalancer`: Architectural Specification & Implementation Roadmap

> **Client-Side Service Selection Integrated with Jetleaf's RestClient**  
> Status: Canonical Production Specification  
> Package: `packages/jetleaf_loadbalancer`  
> Depends on: `jetleaf_discovery`, `jetleaf_web`, `jetleaf_core`  
> Architectural Benchmark: Spring Cloud LoadBalancer

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_loadbalancer` turns a logical `lb://service-id` target into a concrete instance and spreads traffic across the healthy ones:
- **Pluggable Algorithms**: round-robin, weighted, least-connections, random, consistent hash.
- **Transparent Integration**: an interceptor on the existing `RestClient`/`RequestSpec`, so application code does not change.
- **Failure Feedback**: a failed instance is cooled down and the next one is tried.
- **Bounded Retries**: no retry storms.
- **Per-Isolate Honesty**: state is per isolate, and the documentation says exactly what that means.
- **Extensibility**: algorithms and instance suppliers are Jetleaf Pods.

### 1.2 Separation of Concerns
```
┌────────────────────────────────────────────────────────────────────────┐
│                     APPLICATION RestClient                             │
│              client.get('lb://user-service/users')                     │
└───────────────────────────────────┬────────────────────────────────────┘
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                LoadBalancerInterceptor (RestInterceptor)               │
│    parse lb:// │ choose instance │ rewrite URI │ failover              │
└───────────────────────────────────┬────────────────────────────────────┘
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     SELECTION ENGINE                                   │
│   RoundRobin │ Weighted │ LeastConnections │ Random │ ConsistentHash   │
│   instance health cooldown │ per-isolate statistics                    │
└───────────────────────────────────┬────────────────────────────────────┘
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                   jetleaf_discovery DiscoveryClient                    │
└────────────────────────────────────────────────────────────────────────┘
```

### 1.3 Non-Goals
- Server-side balancing or proxying (the gateway owns that).
- Cross-isolate shared counters without an external store.
- Circuit breaking (compose with `jetleaf_resilience`).

---

## 2. Package File Structure (`packages/jetleaf_loadbalancer`)

```text
packages/jetleaf_loadbalancer/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_loadbalancer.dart
│   └── src/
│       ├── core/                        # Contracts
│       │   ├── load_balancer.dart
│       │   ├── service_instance_chooser.dart
│       │   ├── load_balancer_client.dart
│       │   ├── instance_supplier.dart
│       │   └── exceptions.dart
│       ├── impl/                        # Algorithms
│       │   ├── round_robin_load_balancer.dart
│       │   ├── weighted_load_balancer.dart
│       │   ├── least_connections_load_balancer.dart
│       │   ├── random_load_balancer.dart
│       │   └── consistent_hash_load_balancer.dart
│       ├── interceptor/                 # RestClient integration
│       │   ├── load_balancer_interceptor.dart
│       │   └── load_balanced_request.dart
│       ├── cache/                       # Instance cache
│       │   ├── instance_cache.dart
│       │   └── cached_service_instance_supplier.dart
│       ├── health/                      # Failure tracking
│       │   └── instance_health_tracker.dart
│       ├── config/                      # Properties
│       │   └── load_balancer_properties.dart
│       └── metrics/                     # Actuator metrics
│           └── load_balancer_metrics.dart
└── test/
    ├── impl/
    │   ├── round_robin_test.dart
    │   ├── weighted_test.dart
    │   └── least_connections_test.dart
    ├── interceptor/
    │   └── lb_uri_rewrite_test.dart
    ├── health/
    │   └── cooldown_test.dart
    └── integration/
        └── discovery_integration_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Properties

```dart
final class LoadBalancerProperties {
  final bool enabled;
  final String defaultAlgorithm;
  final Map<String, ServiceLoadBalancerProperties> services;
  final CacheProperties cache;
  const LoadBalancerProperties({
    this.enabled = true,
    this.defaultAlgorithm = 'round-robin',
    this.services = const {},
    this.cache = const CacheProperties(),
  });
}

final class ServiceLoadBalancerProperties {
  final String? algorithm;
  final RetryProperties retry;
  const ServiceLoadBalancerProperties({this.algorithm, this.retry = const RetryProperties()});
}

final class RetryProperties {
  final int maxRetries;
  final Duration cooldown;
  const RetryProperties({
    this.maxRetries = 2,
    this.cooldown = const Duration(seconds: 30),
  });
}

final class CacheProperties {
  final Duration ttl;
  final int maxInstances;
  const CacheProperties({
    this.ttl = const Duration(seconds: 30),
    this.maxInstances = 256,
  });
}
```

### 3.2 Exceptions

```dart
sealed class LoadBalancerException implements Exception {
  final String message;
  const LoadBalancerException(this.message);
}

final class NoInstancesAvailableException extends LoadBalancerException {
  final String serviceId;
  const NoInstancesAvailableException(this.serviceId)
      : super('No instances available for service.');
}

final class NoHealthyInstanceException extends LoadBalancerException {
  final String serviceId;
  const NoHealthyInstanceException(this.serviceId)
      : super('All instances are in cooldown.');
}
```

---

## 4. Abstraction Hierarchy

```dart
/// Chooses one instance from a list.
abstract interface class LoadBalancer {
  Future<ServiceInstance> choose(String serviceId, List<ServiceInstance> instances);
}

/// Resolves a service ID to an instance.
abstract interface class ServiceInstanceChooser {
  Future<ServiceInstance> choose(String serviceId);
}

/// Executes a request against a resolved instance.
abstract interface class LoadBalancerClient implements ServiceInstanceChooser {
  Future<T> execute<T>(String serviceId, Future<T> Function(ServiceInstance instance) request);
}

/// Supplies instances (normally backed by DiscoveryClient).
abstract interface class InstanceSupplier {
  Future<List<ServiceInstance>> get(String serviceId);
}
```

---

## 5. Selection Engine Specification

### 5.1 Algorithms

```dart
/// Cycles through instances, one counter per service, per isolate.
final class RoundRobinLoadBalancer implements LoadBalancer {
  final Map<String, int> _positions = {};

  @override
  Future<ServiceInstance> choose(String serviceId, List<ServiceInstance> instances) async {
    if (instances.isEmpty) throw NoInstancesAvailableException(serviceId);
    final position = (_positions[serviceId] ?? 0) % instances.length;
    _positions[serviceId] = position + 1;
    return instances[position];
  }
}

/// Weighted by metadata['weight'] (default 1), smoothed weighted round-robin.
final class WeightedLoadBalancer implements LoadBalancer { /* ... */ }

/// Tracks per-isolate in-flight counts; approximate across isolates.
final class LeastConnectionsLoadBalancer implements LoadBalancer {
  final Map<String, int> _active = {};

  @override
  Future<ServiceInstance> choose(String serviceId, List<ServiceInstance> instances) async {
    instances.sort((a, b) => (_active[a.instanceId] ?? 0).compareTo(_active[b.instanceId] ?? 0));
    return instances.first;
  }
}

/// Hashes a request attribute onto a ring for sticky selection.
final class ConsistentHashLoadBalancer implements LoadBalancer { /* ... */ }

/// Uniform random, useful when instances are homogeneous.
final class RandomLoadBalancer implements LoadBalancer { /* ... */ }
```

### 5.2 Algorithm Comparison

| Algorithm | Preserves stickiness | Needs shared state | Best for |
|---|---|---|---|
| Round-robin | No | No | Homogeneous stateless services |
| Weighted | No | No | Heterogeneous capacity |
| Least-connections | No | Approximate | Variable request cost |
| Consistent hash | Yes | No | Cache affinity, tenant routing |
| Random | No | No | Uniform workloads |

### 5.3 Failure Tracking

- A connection failure or a `5xx` (configurable) marks the instance unavailable for `cooldown`.
- The next attempt chooses another instance, up to `max-retries`.
- Cooldown entries expire automatically; there is no permanent blacklist.
- All tracking is per isolate, which is explicitly documented. An `InstanceHealthStore` can be supplied for a shared view.

---

## 6. RestClient Integration

```dart
final class LoadBalancerInterceptor implements RestInterceptor {
  final ServiceInstanceChooser chooser;
  final LoadBalancerProperties properties;
  final InstanceHealthTracker health;

  LoadBalancerInterceptor(this.chooser, this.properties, this.health);

  @override
  Future<RestHttpResponse> intercept(RestHttpRequest request, InterceptorChain chain) async {
    final uri = request.getURI();
    if (uri.scheme != 'lb') return chain.proceed(request);

    final serviceId = uri.host;
    var attempts = 0;
    while (true) {
      final instance = await chooser.choose(serviceId);
      final rewritten = request.withURI(
        uri.replace(scheme: instance.uri.scheme, host: instance.host, port: instance.port),
      );
      try {
        final response = await chain.proceed(rewritten);
        health.recordSuccess(instance);
        return response;
      } catch (error) {
        health.recordFailure(instance);
        if (++attempts > properties.services[serviceId]?.retry.maxRetries ?? 2) rethrow;
      }
    }
  }
}
```

Rules:

1. Only `lb://` URIs are rewritten; everything else passes through untouched.
2. The rewritten URI keeps path, query and fragment.
3. An empty instance list throws `NoInstancesAvailableException`, surfaced as `503`.
4. Retries are bounded and only for connection-level failures by default.
5. The chosen instance is attached to the request as an attribute for tracing (`peer.service`, `net.peer.name`).
6. The interceptor composes outside authentication and tracing so headers are preserved.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Discovery | `DiscoveryClient` supplies instances |
| Web client | `RestInterceptor` registered on `RestClient` |
| Actuator | Chosen instance, failures, cooldown entries, cache hits |
| Resilience | Composes with circuit breaking and retry |
| Tracing | Span attributes for service and instance |
| Reactor | Async instance resolution without blocking |

```yaml
jetleaf:
  loadbalancer:
    enabled: true
    default-algorithm: round-robin
    services:
      user-service:
        algorithm: least-connections
        retry:
          max-retries: 2
          cooldown: 30s
    cache:
      ttl: 30s
      max-instances: 256
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class LoadBalancerConfig {
  @Pod()
  LoadBalancer consistentHashLoadBalancer() => ConsistentHashLoadBalancer();

  @Pod()
  LoadBalancerAlgorithmResolver tenantResolver() => TenantAwareAlgorithmResolver();

  @Pod()
  InstanceHealthTracker sharedHealthTracker(RedisClient redis) =>
      RedisInstanceHealthTracker(redis);

  @Pod()
  InstanceSupplier customInstanceSupplier(DiscoveryClient discovery) =>
      FilteredInstanceSupplier(discovery, (instance) => instance.metadata['zone'] == Zone.current.name);
}
```

---

## 9. Verification & Testing Strategy

1. **Algorithm Tests**: Deterministic selection with fixed instance lists; distribution tests over many calls; weights respected.
2. **URI Rewrite Tests**: `lb://` becomes the instance URI; non-`lb` requests are untouched; path/query preserved.
3. **Failover Tests**: First instance fails → cooldown recorded → second instance succeeds; retries are bounded.
4. **Empty/Unhealthy Tests**: Clear `503`-worthy exceptions when no instance or all are cooling down.
5. **Cache Tests**: TTL expiry and max entries.
6. **Per-Isolate Tests**: Two isolates do not share round-robin counters (proven by isolate tests).
7. **Integration Tests**: With `jetleaf_discovery` and a fake registry, `lb://` requests reach a real test server.
8. **Metrics Tests**: Chosen instances, failures and cooldown gauges are correct.
