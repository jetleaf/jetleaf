# `jetleaf_discovery`: Architectural Specification & Implementation Roadmap

> **Service Registry, Registration Lifecycle and Client-Side Lookup for Dart**  
> Status: Canonical Production Specification  
> Package: `packages/jetleaf_discovery`  
> Depends on: `jetleaf_core`, `jetleaf_web` (HTTP client), `jetleaf_actuator`  
> Architectural Benchmark: Spring Cloud Commons / Consul Discovery / Eureka

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_discovery` lets a Jetleaf service find its peers by logical service ID instead of a hard-coded `host:port`, and lets it announce itself to the cluster:
- **Unified Contracts**: `ServiceInstance`, `DiscoveryClient` and `ServiceRegistry` are backend-neutral.
- **Full Registration Lifecycle**: register on start, heartbeat while healthy, deregister on shutdown.
- **Health-Gated Advertising**: only instances whose actuator health is `UP` are registered.
- **Resilient Lookups**: TTL cache with watch invalidation; a backend outage falls back to the last known good list instead of returning empty.
- **Multiple Backends**: Consul, Kubernetes (EndpointSlices) and etcd behind one interface.
- **Enterprise Extensibility**: every backend, cache and metadata contributor is a Jetleaf Pod.

### 1.2 Separation of Concerns & DRY Principles
```
┌────────────────────────────────────────────────────────────────────────┐
│                      APPLICATION / LOAD BALANCER                       │
│            ServiceInstanceChooser, RestClient lb:// resolution         │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     DISCOVERY CONTRACT LAYER                           │
│        ServiceInstance │ DiscoveryClient │ ServiceRegistry             │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                REGISTRATION & CACHE ENGINE                             │
│   Heartbeat │ Health gate │ TTL cache │ Events │ Metadata              │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                        BACKEND ADAPTERS                                │
│         Consul HTTP │ Kubernetes API/DNS │ etcd v3                     │
└────────────────────────────────────────────────────────────────────────┘
```

### 1.3 Non-Goals
- A registry server of Jetleaf's own.
- Server-side load balancing (the gateway handles that).
- DNS-based discovery beyond what the Kubernetes backend provides.
- Sharing registration state across isolates (registration is idempotent by instance ID).

---

## 2. Package File Structure (`packages/jetleaf_discovery`)

```text
packages/jetleaf_discovery/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_discovery.dart
│   └── src/
│       ├── core/                        # Contracts
│       │   ├── service_instance.dart
│       │   ├── discovery_client.dart
│       │   ├── service_registry.dart
│       │   ├── registration.dart
│       │   ├── discovery_client_customizer.dart
│       │   └── exceptions.dart
│       ├── consul/                      # Consul backend
│       │   ├── consul_discovery_client.dart
│       │   ├── consul_client.dart
│       │   └── consul_properties.dart
│       ├── kubernetes/                  # Kubernetes backend
│       │   ├── kubernetes_discovery_client.dart
│       │   ├── endpoint_slice_reader.dart
│       │   └── kubernetes_properties.dart
│       ├── etcd/                        # etcd backend
│       │   ├── etcd_discovery_client.dart
│       │   └── etcd_properties.dart
│       ├── cache/                       # Cached lookups
│       │   ├── cached_discovery_client.dart
│       │   └── instance_cache.dart
│       ├── events/                      # Lifecycle events
│       │   └── discovery_events.dart
│       ├── config/                      # DiscoveryProperties
│       │   └── discovery_properties.dart
│       └── health/                      # Health indicator
│           └── discovery_health_indicator.dart
└── test/
    ├── core/
    │   └── discovery_contract_test.dart
    ├── cache/
    │   └── cached_discovery_client_test.dart
    ├── consul/
    │   └── consul_discovery_client_test.dart
    ├── kubernetes/
    │   └── kubernetes_discovery_client_test.dart
    └── lifecycle/
        └── registration_lifecycle_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Service Instance

```dart
/// A single addressable endpoint of a service.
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

  ServiceInstance copyWith({String? host, int? port, bool? secure, Map<String, String>? metadata}) =>
      ServiceInstance(
        serviceId: serviceId,
        instanceId: instanceId,
        host: host ?? this.host,
        port: port ?? this.port,
        secure: secure ?? this.secure,
        metadata: metadata ?? this.metadata,
      );
}
```

### 3.2 Registration

```dart
final class Registration {
  final String serviceId;
  final String instanceId;
  final String host;
  final int port;
  final bool secure;
  final Duration heartbeatInterval;
  final Duration ttl;
  final Map<String, String> metadata;

  const Registration({
    required this.serviceId,
    required this.instanceId,
    required this.host,
    required this.port,
    this.secure = false,
    this.heartbeatInterval = const Duration(seconds: 10),
    this.ttl = const Duration(seconds: 30),
    this.metadata = const {},
  });

  ServiceInstance toInstance() => ServiceInstance(
        serviceId: serviceId,
        instanceId: instanceId,
        host: host,
        port: port,
        secure: secure,
        metadata: metadata,
      );
}
```

### 3.3 Exceptions

```dart
sealed class DiscoveryException implements Exception {
  final String message;
  const DiscoveryException(this.message);
}

final class ServiceUnavailableException extends DiscoveryException {
  final String serviceId;
  const ServiceUnavailableException(this.serviceId)
      : super('No instances available for service.');
}

final class RegistrationException extends DiscoveryException {
  const RegistrationException(super.message);
}

final class DiscoveryBackendException extends DiscoveryException {
  final Object? cause;
  const DiscoveryBackendException(super.message, {this.cause});
}
```

---

## 4. Abstraction Hierarchy

```dart
/// Read and write access to a service registry.
abstract interface class DiscoveryClient {
  String get id;
  Future<List<ServiceInstance>> getInstances(String serviceId);
  Future<List<String>> getServices();
  Future<void> register(ServiceInstance instance);
  Future<void> deregister(ServiceInstance instance);
  Future<void> heartbeat(ServiceInstance instance);
}

/// A DiscoveryClient that also tracks local registration state.
abstract interface class ServiceRegistry implements DiscoveryClient {
  bool get isRegistered;
  Future<void> close();
}

/// Customises a client after construction.
abstract interface class DiscoveryClientCustomizer {
  void customize(DiscoveryClient client);
}

/// Chooses an instance; implemented by the load-balancer package.
abstract interface class ServiceInstanceChooser {
  Future<ServiceInstance> choose(String serviceId);
}
```

---

## 5. Registration & Cache Engine

### 5.1 Lifecycle Algorithm

```dart
final class RegistrationLifecycle implements InitializingPod, DisposablePod {
  final ServiceRegistry registry;
  final Registration registration;
  final HealthChecker health;
  Timer? _heartbeat;

  @override
  Future<void> onReady() async {
    if (!await health.isHealthy()) return;
    await registry.register(registration.toInstance());
    _heartbeat = Timer.periodic(registration.heartbeatInterval, (_) async {
      if (await health.isHealthy()) {
        await registry.heartbeat(registration.toInstance());
      }
    });
  }

  @override
  Future<void> onDestroy() async {
    _heartbeat?.cancel();
    await registry.deregister(registration.toInstance());
    await registry.close();
  }
}
```

### 5.2 Behavioural Rules

1. Registration happens after the context starts and the health indicator is `UP`.
2. Heartbeat interval defaults to 10 s with a 30 s TTL; a missed TTL deregisters the instance in the backend.
3. Deregistration runs on graceful shutdown; a crash relies on TTL expiry.
4. Lookups are cached for `cache-ttl` (30 s default) and invalidated by watches where the backend supports them.
5. A backend failure returns the last known good cache and marks the indicator `DEGRADED`; it never silently returns an empty list.
6. Instance metadata includes version, zone, secure flag and the actuator health path.
7. Registration is idempotent by `instanceId`, so multiple isolates registering the same instance do not duplicate entries.
8. `getInstances` filters instances whose metadata marks them as draining or unhealthy.

### 5.3 Cache

```dart
final class CachedDiscoveryClient implements DiscoveryClient {
  final DiscoveryClient _delegate;
  final Duration _ttl;
  final Map<String, _CacheEntry> _cache = {};
  CachedDiscoveryClient(this._delegate, this._ttl);

  @override
  Future<List<ServiceInstance>> getInstances(String serviceId) async {
    final entry = _cache[serviceId];
    if (entry != null && !entry.isExpired()) return entry.instances;
    try {
      final instances = await _delegate.getInstances(serviceId);
      _cache[serviceId] = _CacheEntry(instances, DateTime.now().add(_ttl));
      return instances;
    } catch (_) {
      if (entry != null) return entry.instances; // last known good
      rethrow;
    }
  }
  // register/deregister/heartbeat delegate directly
}
```

---

## 6. Backend Architecture

### 6.1 Consul
- HTTP agent API: `PUT /v1/agent/service/register`, `PUT /v1/agent/check/pass/:checkId`, `PUT /v1/agent/service/deregister/:id`, `GET /v1/health/service/:name`.
- TTL check with the heartbeat interval slightly shorter than the TTL.
- Metadata becomes service tags and `meta` entries.
- Optional ACL token and datacenter.
- Blocking queries (`?index=`) provide watch-based invalidation.

### 6.2 Kubernetes
- Reads `EndpointSlice` (preferred) or `Endpoints` through the Kubernetes API using the in-cluster service account.
- No registration is needed: the pod is registered by the cluster when it becomes ready.
- `metadata.namespace` defaults to the pod namespace from `/var/run/secrets/...`.
- Headless DNS is an optional fallback.
- Health gating is the pod's readiness probe, which the actuator health endpoint feeds.

### 6.3 etcd
- v3 gRPC-gateway HTTP API: `PUT /v3/kv/put` with a lease, `POST /v3/lease/grant`, `POST /v3/lease/keepalive`, `GET /v3/kv/range` with a prefix.
- Instances live under `/jetleaf/services/<serviceId>/<instanceId>`.
- Heartbeat renews the lease; expiry removes the key.
- Watches invalidate the cache.

### 6.4 Backend Comparison

| Concern | Consul | Kubernetes | etcd |
|---|---|---|---|
| Registration | Client | Cluster | Client |
| Health source | TTL check | Readiness probe | Lease |
| Watch | Blocking query | Watch API | Watch |
| Metadata | Tags/meta | Labels/annotations | JSON value |
| Best for | VM/bare metal | K8s-native | Custom control planes |

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Environment | `jetleaf.application.name`, `server.host`, `server.port` |
| Lifecycle | `InitializingPod` / `DisposablePod` and context events |
| Actuator | Registration state, cached services, last heartbeat, backend latency |
| Load balancer | `DiscoveryClient` is injected into `jetleaf_loadbalancer` |
| Security | Auth headers for Consul/etcd through `RestClient` interceptors |
| Events | `ServiceRegisteredEvent`, `ServiceDeregisteredEvent`, `ServiceInstancesChangedEvent` |
| Reactor | Optional async refresh on watch events |

```yaml
jetleaf:
  discovery:
    enabled: true
    provider: consul            # consul | kubernetes | etcd
    service-id: ${jetleaf.application.name}
    instance-id: ${HOSTNAME}:${server.port}
    host: ${POD_IP}
    port: ${server.port}
    secure: false
    metadata:
      zone: ${AVAILABILITY_ZONE}
      version: ${APP_VERSION}
    heartbeat-interval: 10s
    ttl: 30s
    cache-ttl: 30s
    consul:
      host: localhost
      port: 8500
      token: ${CONSUL_TOKEN}
      datacenter: dc1
    kubernetes:
      namespace: ${POD_NAMESPACE}
      use-endpoint-slices: true
    etcd:
      endpoints: ["http://localhost:2379"]
      lease-ttl: 30s
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class DiscoveryConfig {
  @Pod()
  DiscoveryClient companyDiscovery(Environment environment) =>
      CompanyDiscoveryClient(environment);

  @Pod()
  DiscoveryClientCustomizer metadataCustomizer(Environment environment) =>
      (client) => client.register(ServiceInstance(
            serviceId: environment.getRequired('jetleaf.application.name'),
            instanceId: environment.getRequired('HOSTNAME'),
            host: environment.getRequired('POD_IP'),
            port: environment.getRequired('server.port'),
            metadata: {'owner': 'payments'},
          ));

  @Pod()
  InstanceCache instanceCache() => LruInstanceCache(maxEntries: 512);
}
```

---

## 9. Verification & Testing Strategy

1. **Contract Tests**: A fake registry runs register, lookup, heartbeat expiry, deregister and idempotent registration.
2. **Lifecycle Tests**: Registration only after health is UP; deregistration on shutdown; heartbeat stops after dispose.
3. **Cache Tests**: TTL expiry, last-known-good fallback on backend failure, watch invalidation.
4. **Backend Integration**: Consul and etcd containers; a Kubernetes fake API server (or kind) for EndpointSlices.
5. **Multi-Instance Tests**: Two fake instances register; lookup returns both; one deregisters and disappears.
4. **Health Tests**: A DOWN health indicator prevents registration and marks the client degraded.
5. **Metadata Tests**: Version/zone/secure metadata round-trips through each backend.
