# `jetleaf_grpc`

> **gRPC server and client integration for Jetleaf**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_grpc`  
> Depends on: `jetleaf_core`, `jetson`, `jetleaf_tracing` (optional), `jetleaf_discovery` (optional)  
> Benchmark: gRPC-Dart conventions, Spring gRPC

---

## 1. Objective & Scope

Brings gRPC services into the Jetleaf programming model: service classes are Pods, interceptors integrate auth/tracing/exception mapping, client stubs are injectable, and channels are managed per isolate. The IDL and generated code remain standard `protoc` output; this package adds integration, not a new protocol.

In scope: server bootstrap and interceptors, client channel and stub factories, metadata propagation, deadline handling, streaming bridging, exception mapping, discovery/load-balancing hooks.

Non-goals: a protobuf compiler, gRPC-Web in v1, and a replacement for `jetleaf_web`'s HTTP stack.

## 2. Package Layout

```text
packages/jetleaf_grpc/
├── lib/
│   ├── jetleaf_grpc.dart
│   └── src/
│       ├── annotation/    # @GrpcService, @GrpcClient, @GrpcMethod
│       ├── server/        # Server factory, service registry, interceptors
│       ├── client/        # Channel factory, stub registry, interceptors
│       ├── interceptor/   # Auth, tracing, exception, deadline
│       ├── metadata/      # Metadata keys and propagation
│       ├── exception/     # Jetleaf exception ↔ gRPC status mapping
│       ├── config/        # GrpcProperties
│       └── health/        # gRPC health service
└── test/
```

## 3. Core Contracts

```dart
@Target({TargetKind.classType})
final class GrpcService extends ReflectableAnnotation {
  final String? name;
  const GrpcService({this.name});
  @override
  Type get annotationType => GrpcService;
}

@Target({TargetKind.field, TargetKind.parameter})
final class GrpcClient extends ReflectableAnnotation {
  final String channel;
  const GrpcClient({this.channel = 'default'});
  @override
  Type get annotationType => GrpcClient;
}

abstract interface class GrpcServerInterceptor {
  Future<GrpcResponse> interceptCall(GrpcCall call, GrpcServerCallHandler next);
}

abstract interface class GrpcClientInterceptor {
  Future<GrpcResponse> interceptCall(GrpcCall call, GrpcClientCallHandler next);
}

final class GrpcMetadata {
  final Map<String, List<String>> _values;
  const GrpcMetadata([this._values = const {}]);
  List<String>? getAll(String key) => _values[key];
  void add(String key, String value) => (_values[key] ??= []).add(value);
}
```

## 4. Runtime Behaviour

1. `@GrpcService` classes are registered as Pods and bound into the gRPC server by their generated service name.
2. Server interceptors run in order: tracing → auth → deadline → exception mapping.
3. `GrpcClient` fields receive generated stubs backed by a channel per isolate.
4. Metadata propagates `traceparent`, `authorization`, `jl_tenant_id` and deadlines.
5. Deadlines are converted to `Duration` and enforced by the gRPC runtime; a timeout maps to `DEADLINE_EXCEEDED`.
6. Jetleaf exceptions map to canonical gRPC status codes (`NotFound`, `InvalidArgument`, `Unauthenticated`, `PermissionDenied`, `Internal`, ...) through a pluggable mapper, and the reverse mapping applies on the client.
7. Streaming RPCs expose Dart `Stream`s; `jetleaf_reactor` adapters are optional.
8. Channels resolve addresses through discovery/load balancing when `lb://` style targets are configured.
9. The server exposes the standard gRPC health service and reflection in development only.
10. TLS/mTLS is configured from `Environment`; plaintext is refused in `prod` unless explicitly overridden.

## 5. Configuration

```yaml
jetleaf:
  grpc:
    server:
      enabled: true
      port: 9090
      max-message-size: 4194304
      reflection: false
      tls:
        enabled: true
        certificate: ${TLS_CERT}
        private-key: ${TLS_KEY}
    client:
      default-channel:
        target: dns:///localhost:9090
        connect-timeout: 5s
        idle-timeout: 30m
      channels:
        inventory:
          target: lb://inventory-service
          max-retries: 3
    interceptors:
      tracing: true
      auth: true
```

## 6. Jetleaf Integration

| Integration | Mechanism |
|---|---|
| Pods | Service and client stubs are Pods with lifecycle hooks |
| Security | Auth interceptor reuses `jetleaf_security` tokens |
| Discovery | Channel target resolution through `jetleaf_discovery` |
| Load balancer | Client-side selection for gRPC channels |
| Tracing | Metadata injection and server/client spans |
| Actuator | Active calls, latency histogram, error codes |
| Reactor | Optional adapters for streaming RPCs |

## 7. Extensibility

```dart
@Configuration()
final class GrpcConfig {
  @Pod()
  GrpcClientInterceptor tenantInterceptor() => TenantMetadataInterceptor();

  @Pod()
  GrpcExceptionMapper exceptionMapper() => CompanyGrpcExceptionMapper();

  @Pod()
  GrpcServerCustomizer tlsCustomizer(Environment environment) =>
      (server) => server.enableTls(environment);
}
```

## 8. Verification, Delivery & Risks

Tests: unary and streaming interop against a real server; metadata propagation; deadline mapping; exception ↔ status round-trip; auth rejection; discovery target resolution; TLS handshake; health service.

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Server bootstrap + service registry | Unary call works |
| 2 | Client channels + stubs | Injected stub calls the server |
| 3 | Interceptors (trace/auth/deadline/exceptions) | Metadata and status tests green |
| 4 | Streaming, discovery, TLS, health | Streaming and TLS interop green |

Risks: codegen friction → document the protoc pipeline; per-isolate channels → bounded channel registry; metadata leakage → allow-list; TLS misconfiguration → fail closed in production.
