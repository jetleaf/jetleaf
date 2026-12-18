# `jetleaf_grpc`: Architectural Specification & Implementation Roadmap

> **gRPC Server and Client Integration for Jetleaf**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_grpc`  
> Depends on: `jetleaf_core`, `jetson`, `jetleaf_tracing` (optional), `jetleaf_discovery` (optional)  
> Architectural Benchmark: gRPC-Dart conventions, Spring gRPC

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_grpc` brings gRPC services into the Jetleaf programming model: service classes are Pods, interceptors integrate auth/tracing/exception mapping, client stubs are injectable, and channels are managed per isolate. The IDL and generated code remain standard `protoc` output; this package adds integration, not a new protocol.
- **Pod-Native Services**: `@GrpcService` implementations are discovered and bound by their generated service name.
- **Injectable Stubs**: `@GrpcClient` fields receive generated stubs backed by a named channel.
- **One Interceptor Pipeline**: tracing, authentication, deadlines, tenancy and exception mapping compose in a documented order on both sides.
- **Explicit Metadata**: trace, tenant, authorization and deadline values travel per call, never through shared mutable state.
- **Isolate Honesty**: a channel belongs to the isolate that created it; nothing is shared across isolates.

### 1.2 Separation of Concerns & DRY Principles
```
┌────────────────────────────────────────────────────────────────────────┐
│                       APPLICATION SERVICES                             │
│      @GrpcService implementations  │  @GrpcClient stub fields         │
└───────────────────────────────┬───────────────────┬────────────────────┘
                                │                   │
                                ▼                   ▼
┌──────────────────────────────────────┐  ┌──────────────────────────────┐
│          SERVER PIPELINE             │  │        CLIENT PIPELINE       │
│  Registry → trace → auth → deadline  │  │  Stub registry → interceptors│
│  → exception mapping → handler       │  │  → channel → call            │
└───────────────┬──────────────────────┘  └──────────────┬───────────────┘
                │                                        │
                ▼                                        ▼
┌────────────────────────────────────────────────────────────────────────┐
│                 METADATA, STATUS AND DEADLINE MAPPING                  │
│   GrpcMetadata │ HeaderNames │ GrpcExceptionMapper │ grpc-timeout      │
└───────────────────────────────┬────────────────────────────────────────┘
                                │
                                ▼
┌────────────────────────────────────────────────────────────────────────┐
│                    gRPC RUNTIME (HTTP/2 over TCP)                      │
│     ServerSocket listener │ ClientChannel │ TLS credentials           │
└────────────────────────────────────────────────────────────────────────┘
```

The server pipeline and client pipeline share the interceptor contracts, the metadata model and the exception mapper, so a status produced on one side round-trips on the other. Neither pipeline imports application code.

### 1.3 Non-Goals
- A protobuf compiler: `protoc` and generated Dart code are assumed.
- gRPC-Web in v1.
- A replacement for `jetleaf_web`'s HTTP stack.
- Sharing channels or stubs between isolates.

---

## 2. Package File Structure (`packages/jetleaf_grpc`)

```text
packages/jetleaf_grpc/
├── pubspec.yaml
├── lib/
│   ├── jetleaf_grpc.dart
│   └── src/
│       ├── annotation/                 # @GrpcService, @GrpcClient, @GrpcMethod
│       │   └── grpc_annotations.dart
│       ├── server/                     # Bootstrap, registry, lifecycle
│       │   ├── grpc_server_builder.dart
│       │   ├── grpc_service_registry.dart
│       │   └── grpc_server_lifecycle.dart
│       ├── client/                     # Channels, stubs, injection
│       │   ├── grpc_channel_registry.dart
│       │   └── grpc_stub_registry.dart
│       ├── interceptor/                # Auth, tracing, deadline, exceptions
│       │   ├── interceptor_chain.dart
│       │   ├── auth_interceptor.dart
│       │   └── deadline_interceptor.dart
│       ├── metadata/                   # Metadata keys and propagation
│       │   ├── grpc_metadata.dart
│       │   └── grpc_header_names.dart
│       ├── exception/                  # Jetleaf exception ↔ gRPC status
│       │   └── grpc_exception_mapper.dart
│       ├── config/
│       │   └── grpc_properties.dart
└── test/
    ├── server/
    │   └── grpc_server_bootstrap_test.dart
    ├── interceptor/
    │   └── interceptor_order_test.dart
    ├── exception/
    │   └── status_mapping_test.dart
    └── integration/
        └── unary_interop_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Annotations

```dart
@Target({TargetKind.classType})
final class GrpcService extends ReflectableAnnotation {
  final String? name; // defaults to the generated service name
  const GrpcService({this.name});
}

@Target({TargetKind.field, TargetKind.parameter})
final class GrpcClient extends ReflectableAnnotation {
  final String channel; // a key in jetleaf.grpc.client.channels
  const GrpcClient({this.channel = 'default'});
}
```

### 3.2 Metadata and Header Names

```dart
/// Case-sensitive gRPC metadata; values are immutable lists.
final class GrpcMetadata {
  final Map<String, List<String>> _values;
  const GrpcMetadata([this._values = const {}]);

  List<String>? getAll(String key) => _values[key];

  GrpcMetadata withValue(String key, String value) =>
      GrpcMetadata({..._values, key: [...?_values[key], value]});
}

abstract final class GrpcHeaderNames {
  static const String traceParent = 'traceparent';
  static const String traceState = 'tracestate';
  static const String authorization = 'authorization';
  static const String tenantId = 'jl_tenant_id';
  static const String deadline = 'grpc-timeout';
}
```

Metadata keys are lowercase ASCII on the wire; the framework writes canonical names and lowercases user keys. Binary metadata keys end in `-bin` and carry base64 values.

### 3.3 Configuration Classes and Enums

```dart
enum GrpcTlsMode { plaintext, serverTls, mutualTls }
```

`GrpcProperties` groups `GrpcServerProperties` (`enabled`, `host`, `port`, `maxMessageSize`, `reflection`, TLS fields), `GrpcClientProperties` (a default channel plus named channels) and `GrpcInterceptorProperties`. `ChannelProperties` holds `target`, `connectTimeout`, `idleTimeout`, `maxRetries`, `retryIdempotentOnly`, `tlsMode`, `certificate` and `privateKey`.

### 3.4 Exceptions

```dart
sealed class GrpcException implements Exception {
  final String message;
  const GrpcException(this.message);
}

final class GrpcClientException extends GrpcException {
  const GrpcClientException(super.message);
}

final class GrpcChannelUnavailableException extends GrpcException {
  GrpcChannelUnavailableException(String target) : super('No endpoint available for $target.');
}
```

---

## 4. Abstraction Hierarchy

```dart
abstract interface class GrpcServerInterceptor {
  Future<GrpcResponse> interceptCall(GrpcCall call, GrpcCallHandler next);
}

abstract interface class GrpcClientInterceptor {
  Future<GrpcResponse> interceptCall(GrpcCall call, GrpcCallHandler next);
}

abstract interface class GrpcCallHandler {
  Future<GrpcResponse> handle(GrpcCall call);
}

/// Resolves dns:///, ipv4:///, unix:/// and lb:// service targets.
abstract interface class GrpcAddressResolver {
  Future<GrpcEndpoint> resolve(String target);
}

abstract interface class GrpcExceptionMapper {
  GrpcStatus map(Object error);
  Object fromStatus(GrpcStatus status);
}

final class GrpcCall {
  final String serviceName;
  final String methodName;
  final GrpcMetadata metadata;
  final Duration? deadline;
  final Object? request;
  const GrpcCall({required this.serviceName, required this.methodName,
      this.metadata = const GrpcMetadata(), this.deadline, this.request});
}

final class GrpcResponse {
  final Object? value;
  final GrpcMetadata headers;
  final int statusCode;
  final String? statusMessage;
  const GrpcResponse({this.value, this.headers = const GrpcMetadata(),
      this.statusCode = 0, this.statusMessage});
}
```

---

## 5. Server/Client Channel & Interceptor Pipeline

### 5.1 Interceptor Chain

Interceptors are composed once at startup; the first in the list is outermost.

```dart
Future<GrpcResponse> invokeServerChain(
  List<GrpcServerInterceptor> interceptors,
  GrpcCall call,
  GrpcCallHandler terminal,
) {
  Future<GrpcResponse> invokeAt(int index) {
    if (index == interceptors.length) return terminal.handle(call);
    final next = _NextHandler((nextCall) => invokeAt(index + 1));
    return interceptors[index].interceptCall(call, next);
  }
  return invokeAt(0);
}

final class _NextHandler implements GrpcCallHandler {
  final Future<GrpcResponse> Function(GrpcCall call) _next;
  const _NextHandler(this._next);

  @override
  Future<GrpcResponse> handle(GrpcCall call) => _next(call);
}
```

The server order is **tracing → auth → deadline → exception mapping**. Exception mapping is installed closest to the service so it converts service-thrown errors; interceptors before it must return their own status directly (for example `unauthenticated`). The client uses the mirrored order with metadata injection before the call.

### 5.2 Server Bootstrap

`GrpcServerLifecycle` implements `InitializingPod` and `DisposablePod`. On ready it collects the `ServerService` bindings from `GrpcServiceRegistry`, calls `Server.create(services: ..., options: GrpcServerBuilder.options)` and starts `serve()` without awaiting it, because `serve()` completes only on shutdown. On destroy it awaits `server.shutdown()` and clears the reference. An empty registry logs an informational message and starts nothing.

### 5.3 Channel and Stub Registries

`GrpcChannelRegistry` is a Pod-local singleton keyed by channel name. `channelFor(name)` resolves the target through `GrpcAddressResolver` (discovery for `lb://`, direct parse otherwise), then lazily builds a `ClientChannel` with the configured credentials, connect timeout and idle timeout. Channels are cached per isolate and shut down in `dispose()`. `GrpcStubRegistry` maps generated stub types to factories `(ClientChannel) => Stub`, so `@GrpcClient` fields are injected with `stubFor<InventoryServiceClient>('inventory')` by a Pod post-processor. A stub or channel is never stored in a static field.

### 5.4 Deadlines and Status Mapping

The `grpc-timeout` header is `<digits><unit>` with units `H`, `M`, `S`, `m`, `u`, `n`; the deadline interceptor parses it into a `Duration`, clamps it to the configured maximum, attaches it to the call and races the handler against it. A deadline expiry maps to `StatusCode.deadlineExceeded`. Jetleaf exceptions map through `GrpcExceptionMapper`:

```dart
final class DefaultGrpcExceptionMapper implements GrpcExceptionMapper {
  const DefaultGrpcExceptionMapper();

  @override
  GrpcStatus map(Object error) => switch (error) {
        NotFoundException(:final message) => GrpcStatus(StatusCode.notFound, message),
        ValidationException(:final message) => GrpcStatus(StatusCode.invalidArgument, message),
        AuthenticationException(:final message) => GrpcStatus(StatusCode.unauthenticated, message),
        AccessDeniedException(:final message) => GrpcStatus(StatusCode.permissionDenied, message),
        _ => const GrpcStatus(StatusCode.internal, 'Internal server error.'),
      };

}
```

### 5.5 Behavioural Rules

1. `@GrpcService` classes are Pods bound into the server by their generated service name.
2. Server interceptors run in the order tracing → auth → deadline → exception mapping.
3. `@GrpcClient` fields receive generated stubs backed by a channel per isolate.
4. Metadata propagates `traceparent`, `tracestate`, `authorization`, `jl_tenant_id` and the deadline.
5. Deadlines are `Duration`s enforced by the runtime; a timeout maps to `DEADLINE_EXCEEDED`.
6. Exceptions map to canonical statuses (`NotFound`, `InvalidArgument`, `Unauthenticated`, `PermissionDenied`, `Internal`, ...) and back on the client.
7. Streaming RPCs expose Dart `Stream`s; `jetleaf_reactor` adapters are optional.
8. `lb://` targets resolve through discovery and load balancing; direct targets skip both.
9. The health service is always exposed; reflection only in development.
10. TLS is configured from the environment; plaintext is refused in `prod` unless overridden.
11. Retries apply only to methods marked idempotent; gRPC retries are at-least-once, so handlers stay idempotent.
12. The authenticated principal travels in a `Zone` value (per isolate), never in a static mutable field.

---

## 6. Transport Architecture (HTTP/2, Channels, TLS)

### 6.1 Server

The server listens on an HTTP/2 TCP socket (`ServerSocket`), with `host` and `port` from properties. `ServerOptions` carries codec registry, message size limits and keepalive. Generated service bindings are registered in a single `Server`; each call gets a fresh `ServerCall` context. Shutdown drains in-flight calls up to the configured grace period.

### 6.2 Client Channels and Target Resolution

A `ClientChannel` is HTTP/2 multiplexed over one TCP connection per resolved endpoint, with reconnect and idle eviction handled by the runtime. Supported target schemes: `dns:///host:port`, `ipv4:///host:port`, `unix:///path` and `lb://service-id`. `DiscoveryAddressResolver` asks `jetleaf_discovery` for instances and throws `GrpcChannelUnavailableException` when none are healthy:

```dart
final class DiscoveryAddressResolver implements GrpcAddressResolver {
  final DiscoveryClient _discovery;
  const DiscoveryAddressResolver(this._discovery);
  @override
  Future<GrpcEndpoint> resolve(String target) async {
    final serviceId = target.replaceFirst('lb://', '');
    final instances = await _discovery.getInstances(serviceId);
    if (instances.isEmpty) throw GrpcChannelUnavailableException(target);
    return GrpcEndpoint(instances.first.host, instances.first.port);
  }
}
```

### 6.3 TLS

`GrpcTlsMode.serverTls` verifies the server with the platform trust store; `mutualTls` presents `certificate` and `privateKey` and optionally requires a client certificate. Credentials are `ChannelCredentials.secure(...)` on the client and `ServerTlsCredentials(...)` on the server. `allowUntrusted` exists for tests only and is rejected when the active profile is `prod`.

### 6.4 Streaming and Health

Unary, server-streaming, client-streaming and bidirectional RPCs are bridged to `Future`/`Stream` by the streaming bridge; cancellation of the Dart subscription cancels the RPC. The standard `grpc.health.v1.Health` service reports serving status per service name, and reflection is registered only when `reflection: true` and the profile is not `prod`.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Pods | Service and client stubs are Pods with lifecycle hooks |
| Security | Auth interceptor reuses `jetleaf_security` tokens |
| Discovery | Channel target resolution through `jetleaf_discovery` |
| Load balancer | Client-side selection for gRPC channels |
| Tracing | Metadata injection and server/client spans |
| Actuator | Active calls, latency histogram, error codes |

```yaml
jetleaf:
  grpc:
    server:
      enabled: true
      host: 0.0.0.0
      port: 9090
      tls:
        enabled: true
        certificate: ${TLS_CERT}
        private-key: ${TLS_KEY}
    client:
      default-channel:
        target: dns:///localhost:9090
        connect-timeout: 5s
      channels:
        inventory:
          target: lb://inventory-service
    interceptors:
      tracing: true
      auth: true
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class GrpcConfig {
  @Pod()
  GrpcExceptionMapper exceptionMapper() => CompanyGrpcExceptionMapper();

  @Pod()
  GrpcAddressResolver addressResolver(DiscoveryClient discovery) =>
      DiscoveryAddressResolver(discovery);
}
```

Defaults are declared with `@ConditionalOnMissingPod`, so any Pod of these types replaces the built-in implementation without touching the starter.

---

## 9. Verification & Testing Strategy

1. **Unary Interop**: A generated client stub calls a `@GrpcService` over a loopback server; request and response round-trip.
2. **Streaming Interop**: Server-streaming, client-streaming and bidi calls complete, and cancelling the Dart subscription cancels the RPC.
3. **Metadata Propagation**: `traceparent`, `authorization`, `jl_tenant_id` and `grpc-timeout` arrive at the server and are echoed where expected.
4. **Deadline Mapping**: An expired deadline returns `DEADLINE_EXCEEDED` on both sides; the header parser handles every unit.
5. **Exception ↔ Status Round-Trip**: Each mapped Jetleaf exception produces the expected code and reconstructs the same type on the client.
6. **Auth Rejection**: A missing, malformed or expired bearer token returns `Unauthenticated` without invoking the service.
7. **Interceptor Order**: A recording chain proves tracing → auth → deadline → exception mapping.
8. **Discovery Resolution**: `lb://` resolves to a discovered instance; an empty registry throws `GrpcChannelUnavailableException`.
9. **Per-Isolate Channels**: Two isolates each build their own channel; shutting one down does not affect the other.
10. **TLS**: A handshake with a test certificate succeeds; plaintext in `prod` fails closed; `mutualTls` rejects a client without a certificate.

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Server bootstrap + service registry | Unary call works |
| 2 | Client channels + stubs | Injected stub calls the server |
| 3 | Interceptors (trace/auth/deadline/exceptions) | Metadata and status tests green |
| 4 | Streaming, discovery, TLS, health | Streaming and TLS interop green |

Risks: codegen friction → document the `protoc` pipeline; per-isolate channels → bounded channel registry; metadata leakage → allow-list of propagated keys; TLS misconfiguration → fail closed in production.
