# `jetleaf_service_client`: Architectural Specification & Implementation Roadmap

> **Declarative HTTP Clients for Service-to-Service Communication in Dart**  
> Status: Canonical Production Specification  
> Package: `packages/jetleaf_service_client`  
> Depends on: `jetleaf_web`, `jetleaf_core`, `jetleaf_tools` (build), optional `jetleaf_loadbalancer`, `jetleaf_tracing`, `jetleaf_resilience`  
> Architectural Benchmark: Spring Cloud OpenFeign / Spring HTTP Interface / Retrofit

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_service_client` turns an annotated Dart interface into a working HTTP client for another microservice. It is the declarative layer above `RestClient` and the load balancer, equivalent to `@FeignClient` in Spring Cloud:

- **Declarative Clients**: `@ServiceClient(name: 'user-service')` on an interface; the framework supplies the implementation.
- **Reused Mapping Vocabulary**: the existing `@GetMapping`, `@PostMapping` and parameter annotations from `jetleaf_web` describe the remote endpoint.
- **Logical Addressing**: `lb://user-service` resolves through `jetleaf_discovery` and `jetleaf_loadbalancer`, while direct URLs remain supported.
- **Composable Policy**: authentication, trace propagation, retry, circuit breaking, timeout and metrics are interceptors, not client code.
- **Streaming-Aware**: `Future<T>`, `Mono<T>`, `Flux<T>` and `Stream<T>` return types are supported, with cancellation propagating to the response.
- **Typed Failures**: HTTP errors become typed exceptions (`ServiceClientResponseException`, `ServiceClientNotFoundException`, ...), optionally decoded from RFC 7807 problem details.
- **AOT-First**: no runtime mirrors. `jetleaf_tools` scans the interfaces and emits the metadata and proxy implementations that survive tree shaking.
- **Enterprise Extensibility**: argument resolvers, return-value handlers, error decoders and interceptors are Jetleaf Pods.

### 1.2 Separation of Concerns & DRY Principles
```
┌────────────────────────────────────────────────────────────────────────┐
│                       APPLICATION SERVICES                             │
│        OrderService ──► UserClient (interface, injected)              │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                   DECLARATIVE CLIENT ENGINE                            │
│  Metadata │ Argument resolvers │ Return-value handlers │ Error decoder │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                    POLICY INTERCEPTOR CHAIN                            │
│   Metrics │ Tracing │ Resilience │ Auth │ Load balancing              │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                   jetleaf_web RestClient TRANSPORT                     │
│              RequestSpec │ HttpHeaders │ RestInterceptor               │
└────────────────────────────────────────────────────────────────────────┘
```

The package owns only the declarative layer. It never reimplements HTTP, service discovery, retry or tracing; it composes the packages that do.

### 1.3 Non-Goals
- A new HTTP stack (that is `jetleaf_web`).
- Service discovery or load-balancing algorithms (those are `jetleaf_discovery` and `jetleaf_loadbalancer`).
- gRPC clients (that is `jetleaf_grpc`).
- GraphQL clients.
- Runtime code generation through mirrors.
- Browser clients; this targets server-side service-to-service calls.

---

## 2. Package File Structure (`packages/jetleaf_service_client`)

```text
packages/jetleaf_service_client/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── lib/
│   ├── jetleaf_service_client.dart
│   └── src/
│       ├── annotation/                  # Declarative client annotations
│       │   ├── service_client.dart
│       │   ├── client_configuration.dart
│       │   └── client_interceptor.dart
│       ├── core/                        # Metadata and contracts
│       │   ├── service_client_metadata.dart
│       │   ├── service_client_method_metadata.dart
│       │   ├── parameter_metadata.dart
│       │   ├── service_client_factory.dart
│       │   ├── service_client_registry.dart
│       │   └── exceptions.dart
│       ├── engine/                      # Invocation pipeline
│       │   ├── service_client_invocation_handler.dart
│       │   ├── default_service_client_invocation_handler.dart
│       │   ├── argument_resolver.dart
│       │   ├── default_argument_resolvers.dart
│       │   ├── return_value_handler.dart
│       │   ├── default_return_value_handlers.dart
│       │   ├── error_decoder.dart
│       │   └── default_error_decoder.dart
│       ├── interceptor/                 # Client-side policy
│       │   ├── service_client_interceptor.dart
│       │   ├── service_client_interceptor_chain.dart
│       │   ├── metrics_interceptor.dart
│       │   ├── tracing_interceptor.dart
│       │   ├── auth_interceptor.dart
│       │   ├── resilience_interceptor.dart
│       │   └── load_balancer_interceptor.dart
│       ├── configuration/               # Properties and customization
│       │   ├── service_client_properties.dart
│       │   ├── service_client_customizer.dart
│       │   └── service_client_builder.dart
│       ├── registrar/                   # Pod registration
│       │   └── service_client_registrar.dart
│       ├── metrics/                     # Actuator metrics
│       │   └── service_client_metrics.dart
│       └── health/                      # Health indicator
│           └── service_client_health_indicator.dart
└── test/
    ├── annotation/
    │   └── service_client_scan_test.dart
    ├── engine/
    │   ├── path_expansion_test.dart
    │   ├── argument_binding_test.dart
    │   ├── return_value_test.dart
    │   └── error_decoding_test.dart
    ├── interceptor/
    │   ├── interceptor_order_test.dart
    │   └── lb_resolution_test.dart
    ├── configuration/
    │   └── service_client_properties_test.dart
    └── integration/
        └── mock_provider_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Declarative Client Annotation

```dart
@Target({TargetKind.classType})
final class ServiceClient extends ReflectableAnnotation {
  /// Logical service ID used for discovery (`lb://<name>`), or a DNS name.
  final String name;

  /// Common path prefix applied to every method.
  final String? path;

  /// Direct base URL; wins over discovery when present.
  final String? url;

  /// Per-client overrides.
  final ServiceClientConfiguration? configuration;

  const ServiceClient({
    required this.name,
    this.path,
    this.url,
    this.configuration,
  });

  @override
  Type get annotationType => ServiceClient;
}
```

### 3.2 Per-Client Configuration

```dart
final class ServiceClientConfiguration {
  final Duration connectTimeout;
  final Duration responseTimeout;
  final RetryConfiguration retry;
  final bool followRedirects;
  final bool decodeProblemDetails;
  final bool traceRequests;

  const ServiceClientConfiguration({
    this.connectTimeout = const Duration(seconds: 2),
    this.responseTimeout = const Duration(seconds: 10),
    this.retry = const RetryConfiguration(),
    this.followRedirects = true,
    this.decodeProblemDetails = true,
    this.traceRequests = true,
  });
}

final class RetryConfiguration {
  final int maxAttempts;
  final Duration initialBackoff;
  final double multiplier;
  final bool retryOnConnectionErrors;
  final Set<int> retryOnStatus;

  const RetryConfiguration({
    this.maxAttempts = 2,
    this.initialBackoff = const Duration(milliseconds: 100),
    this.multiplier = 2.0,
    this.retryOnConnectionErrors = true,
    this.retryOnStatus = const {502, 503, 504},
  });
}
```

### 3.3 Client Interceptor Annotation

```dart
@Target({TargetKind.classType})
final class ClientInterceptor extends ReflectableAnnotation {
  /// Defines the position of this interceptor in the chain.
  final int order;
  const ClientInterceptor({this.order = 0});
  @override
  Type get annotationType => ClientInterceptor;
}
```

### 3.4 Exceptions

```dart
sealed class ServiceClientException implements Exception {
  final String message;
  const ServiceClientException(this.message);

  @override
  String toString() => '$runtimeType: $message';
}

final class ServiceClientDefinitionException extends ServiceClientException {
  const ServiceClientDefinitionException(super.message);
}

final class ServiceClientTransportException extends ServiceClientException {
  final Object? cause;
  const ServiceClientTransportException(super.message, {this.cause});
}

final class ServiceClientResponseException extends ServiceClientException {
  final Uri uri;
  final int statusCode;
  final Object? body;
  final Map<String, List<String>> headers;

  const ServiceClientResponseException({
    required this.uri,
    required this.statusCode,
    required this.headers,
    super.message,
    this.body,
  });
}

final class ServiceClientNotFoundException extends ServiceClientResponseException {
  const ServiceClientNotFoundException({
    required super.uri,
    required super.headers,
    super.body,
  }) : super(statusCode: 404, message: 'Remote resource was not found.');
}

final class ServiceClientDecodingException extends ServiceClientException {
  final Object? cause;
  const ServiceClientDecodingException(super.message, {this.cause});
}
```

---

## 4. Abstraction Hierarchy

```dart
/// Creates a client implementation for an annotated interface.
abstract interface class ServiceClientFactory {
  T create<T>(Type clientType);
}

/// Holds metadata for every scanned client.
abstract interface class ServiceClientRegistry {
  void register(ServiceClientMetadata metadata);
  ServiceClientMetadata? get(Type clientType);
  List<ServiceClientMetadata> getAll();
}

/// Executes one method invocation.
abstract interface class ServiceClientInvocationHandler {
  Future<Object?> invoke(
    ServiceClientMethodMetadata metadata,
    List<Object?> arguments,
  );
}

/// Resolves one method parameter into a request element.
abstract interface class ServiceClientArgumentResolver {
  bool supports(ParameterMetadata metadata);
  Future<Object?> resolve(ServiceClientArgumentResolverContext context);
}

/// Converts a transport response into the declared Dart return type.
abstract interface class ServiceClientReturnValueHandler {
  bool supports(Type returnType);
  Future<Object?> handle(ServiceClientReturnValueHandlerContext context);
}

/// Converts a non-2xx response into a typed exception.
abstract interface class ServiceClientErrorDecoder {
  Object decode(ServiceClientErrorContext context);
}

/// Mutates a client while it is being built.
abstract interface class ServiceClientCustomizer {
  void customize(ServiceClientBuilder builder);
}
```

### 4.1 Metadata Model

```dart
final class ServiceClientMetadata {
  final String name;
  final String? path;
  final String? url;
  final Type clientType;
  final ServiceClientConfiguration configuration;
  final List<ServiceClientMethodMetadata> methods;

  const ServiceClientMetadata({
    required this.name,
    required this.clientType,
    required this.configuration,
    required this.methods,
    this.path,
    this.url,
  });
}

final class ServiceClientMethodMetadata {
  final String httpMethod;
  final String pathTemplate;
  final List<ParameterMetadata> parameters;
  final Type returnType;
  final bool returnsFuture;
  final bool returnsStream;
  final List<String> consumes;
  final List<String> produces;

  const ServiceClientMethodMetadata({
    required this.httpMethod,
    required this.pathTemplate,
    required this.parameters,
    required this.returnType,
    required this.returnsFuture,
    required this.returnsStream,
    this.consumes = const ['application/json'],
    this.produces = const ['application/json'],
  });
}

enum ParameterSource { path, query, header, body, cookie, attribute }

final class ParameterMetadata {
  final int index;
  final ParameterSource source;
  final String? name;
  final bool required;
  final Object? defaultValue;

  const ParameterMetadata({
    required this.index,
    required this.source,
    required this.required,
    this.name,
    this.defaultValue,
  });
}
```

---

## 5. Declarative Client Engine Specification

### 5.1 Build-Time Scanning

`jetleaf_tools` performs the following during `jl build` / `jl dev`:

1. Finds every class annotated with `@ServiceClient`.
2. Rejects non-interfaces, generic clients without a concrete type argument, and methods without an HTTP mapping.
3. Reads each method's mapping annotation (`@GetMapping`, `@PostMapping`, ...) and parameter annotations (`@PathVariable`, `@RequestParam`, `@RequestBody`, `@RequestHeader`, `@CookieValue`, `@RequestAttribute`).
4. Validates path variables against the path template: every `{name}` has exactly one `@PathVariable('name')`, and no declared path variable is missing.
5. Validates that at most one `@RequestBody` exists and that it is not combined with an incompatible mapping.
6. Writes a `ServiceClientMetadata` entry into the generated `_jetleaf` registry.
7. Emits a generated proxy class (`_UserClientImpl implements UserClient`) that delegates to `ServiceClientInvocationHandler`.

Because the proxy is generated source, it is AOT-safe and tree-shaking friendly: the interface and the generated class are both reachable from the Pod registration.

### 5.2 Client Declaration Example

```dart
@ServiceClient(name: 'user-service', path: '/api/users')
abstract interface class UserClient {
  @GetMapping(path: '/{id}')
  Future<User> findById(@PathVariable('id') String id);

  @GetMapping(path: '/')
  Future<List<User>> search(
    @RequestParam('q') String query,
    @RequestParam('page') int page,
    @RequestParam('size') int size,
    @RequestHeader('X-Request-Id') String? requestId,
  );

  @PostMapping(path: '/')
  Future<User> create(@RequestBody User user);

  @DeleteMapping(path: '/{id}')
  Future<void> delete(@PathVariable('id') String id);

  @GetMapping(path: '/stream', produces: 'text/event-stream')
  Flux<User> stream();
}
```

### 5.3 Invocation Algorithm

```dart
final class DefaultServiceClientInvocationHandler implements ServiceClientInvocationHandler {
  final RestClient restClient;
  final ServiceClientInterceptorChain interceptors;
  final List<ServiceClientArgumentResolver> resolvers;
  final List<ServiceClientReturnValueHandler> returnHandlers;
  final ServiceClientErrorDecoder errorDecoder;

  DefaultServiceClientInvocationHandler({
    required this.restClient,
    required this.interceptors,
    required this.resolvers,
    required this.returnHandlers,
    required this.errorDecoder,
  });

  @override
  Future<Object?> invoke(ServiceClientMethodMetadata metadata, List<Object?> arguments) async {
    final spec = restClient.method(HttpMethod(metadata.httpMethod));
    final path = _expandPath(metadata, arguments);

    var hasBody = false;
    for (final parameter in metadata.parameters) {
      final resolver = resolvers.firstWhere((r) => r.supports(parameter));
      final value = await resolver.resolve(
        ServiceClientArgumentResolverContext(
          metadata: parameter,
          arguments: arguments,
          path: path,
        ),
      );

      switch (parameter.source) {
        case ParameterSource.query:
          spec.query(parameter.name!, value);
        case ParameterSource.header:
          spec.header(parameter.name!, '$value');
        case ParameterSource.body:
          spec.body(value!);
          hasBody = true;
        case ParameterSource.cookie:
          spec.header('Cookie', '${parameter.name}=$value');
        case ParameterSource.attribute:
          spec.attribute(parameter.name!, value);
        case ParameterSource.path:
          break; // already expanded
      }
    }

    final response = await interceptors.execute(spec..uri(path));

    if (response.isError()) {
      throw errorDecoder.decode(
        ServiceClientErrorContext(
          uri: path,
          statusCode: response.statusCode,
          headers: response.headers,
          body: response.body,
        ),
      );
    }

    final handler = returnHandlers.firstWhere((h) => h.supports(metadata.returnType));
    return handler.handle(
      ServiceClientReturnValueHandlerContext(
        response: response,
        returnType: metadata.returnType,
        returnsStream: metadata.returnsStream,
      ),
    );
  }
}
```

### 5.4 Behavioural Rules

1. Path variables are URI-encoded with `Uri.encodeComponent`; slashes inside a variable are encoded, not treated as segments.
2. Query parameters that are `null` are omitted; collections are expanded as repeated keys or a join, per configuration.
3. Headers are case-insensitive and merged with the client's default headers.
4. A `@RequestBody` is serialized by the configured `MessageConverter` (JSON through `jetson` by default).
5. `Future<T>` awaits the response and decodes `T`; `Future<T?>` returns `null` for `204` or a configured `404` policy.
6. `void` / `Future<void>` discards the body but still surfaces transport and status errors.
7. `Flux<T>` / `Stream<T>` stream the response using SSE or NDJSON decoding; cancelling the subscription cancels the HTTP response.
8. Non-2xx responses are decoded by `ServiceClientErrorDecoder`; RFC 7807 `application/problem+json` becomes a typed problem exception when enabled.
9. Every call is bounded by the client's connect and response timeouts.
10. Redirects follow `followRedirects`, up to a bounded number, without leaking `Authorization` to a different host.
11. The same interface method is safe to call from multiple concurrent requests; the generated proxy holds no per-call mutable state.

---

## 6. Transport & Interceptor Architecture

### 6.1 Base URI Resolution

```
@ServiceClient.url (direct)
    │ else
jetleaf.service-client.clients.<name>.base-url
    │ else
lb://<name>  ──►  jetleaf_discovery + jetleaf_loadbalancer
    │ else
error: ServiceClientDefinitionException
```

The resolved URI is stored per client and refreshed when configuration changes (hot reload).

### 6.2 Interceptor Chain

```
generated proxy
   │
   ▼
MetricsInterceptor          (count, latency, status, errors)
   │
   ▼
TracingInterceptor          (span per logical call; child per attempt)
   │
   ▼
ResilienceInterceptor       (retry → circuit breaker → timeout)
   │
   ▼
AuthInterceptor             (authorization, tenant, correlation)
   │
   ▼
LoadBalancerInterceptor     (lb:// → instance URI)
   │
   ▼
RestClient transport        (jetleaf_web)
```

Ordering is explicit and configurable per client. The default places resilience outside the load balancer so a retry can pick a different instance. The tracing span covers all attempts and records each attempt as an event.

### 6.3 Interceptor Contract

```dart
abstract interface class ServiceClientInterceptor {
  int get order;
  Future<RestHttpResponse> intercept(
    ServiceClientInterceptorContext context,
    ServiceClientInterceptorChain chain,
  );
}

final class ServiceClientInterceptorContext {
  final Uri uri;
  final String httpMethod;
  final MessageHeaders headers;
  final Object? body;
  final int attempt;
  const ServiceClientInterceptorContext({
    required this.uri,
    required this.httpMethod,
    required this.headers,
    required this.attempt,
    this.body,
  });
}
```

### 6.4 Streaming Pipeline

```
HTTP response body (Stream<List<int>>)
        │
        ▼
SSE / NDJSON decoder
        │
        ▼
Flux<T>  ──►  application subscriber
   │
   └─ cancel → cancel the HTTP response → close the connection
```

The decoder honours backpressure by pausing the HTTP stream when downstream demand is exhausted (when `jetleaf_reactor` is present).

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Pods | `ServiceClientRegistrar` registers a Pod for each `@ServiceClient` interface; the generated implementation is injected |
| Tooling | `jetleaf_tools` scans, validates and generates metadata/proxies into `_jetleaf` |
| Web | `RestClient`/`RequestSpec`/`RestInterceptor` are the transport |
| Discovery | `lb://` resolution through `jetleaf_discovery` |
| Load balancer | `LoadBalancerInterceptor` chooses an instance per attempt |
| Tracing | `traceparent` injection and a span per call |
| Resilience | Retry, circuit breaker and timeout interceptors |
| Security | Authorization/tenant headers propagate from the caller's context |
| Actuator | Per-client requests, latency histogram, errors, retries, open circuits |
| Reactor | `Flux`/`Mono` return types and backpressure |
| Lifecycle | Clients are singleton Pods; configuration changes refresh the base URI |

```yaml
jetleaf:
  service-client:
    enabled: true
    default-configuration:
      connect-timeout: 2s
      response-timeout: 10s
      trace-requests: true
      decode-problem-details: true
    clients:
      user-service:
        base-url: lb://user-service
        retry:
          max-attempts: 2
          initial-backoff: 100ms
          multiplier: 2
          retry-on-status: [502, 503, 504]
      payments:
        base-url: https://payments.internal:8443
        connect-timeout: 1s
        response-timeout: 5s
        interceptors: [mtls, idempotency-key]
    interceptors:
      metrics:
        enabled: true
      tracing:
        enabled: true
      auth:
        propagate-authorization: true
        propagate-tenant: true
```

---

## 8. Extensibility: Overriding Built-In Implementations

### 8.1 Custom Argument Resolver

```dart
final class TenantArgumentResolver implements ServiceClientArgumentResolver {
  @override
  bool supports(ParameterMetadata metadata) =>
      metadata.source == ParameterSource.header && metadata.name == 'X-Tenant-Id';

  @override
  Future<Object?> resolve(ServiceClientArgumentResolverContext context) async =>
      TenantContext.currentId();
}
```

### 8.2 Custom Return-Value Handler

```dart
final class CsvReturnValueHandler implements ServiceClientReturnValueHandler {
  @override
  bool supports(Type returnType) => returnType == List<String> && _acceptsCsv;

  bool _acceptsCsv = false;

  @override
  Future<Object?> handle(ServiceClientReturnValueHandlerContext context) async {
    final body = await context.response.bodyAsString();
    return body.split('\n').where((line) => line.isNotEmpty).toList();
  }
}
```

### 8.3 Custom Error Decoder

```dart
final class ProblemDetailsErrorDecoder implements ServiceClientErrorDecoder {
  final JsonMessageConverter converter = JsonMessageConverter();

  @override
  Object decode(ServiceClientErrorContext context) {
    if (context.statusCode == 404) {
      return ServiceClientNotFoundException(uri: context.uri, headers: context.headers, body: context.body);
    }

    if (context.headers['content-type']?.any((value) => value.contains('problem+json')) ?? false) {
      final problem = converter.fromMessage(
        Message<Object?>(context.body!),
        ProblemDetails,
      ) as ProblemDetails;
      return ServiceClientResponseException(
        uri: context.uri,
        statusCode: context.statusCode,
        headers: context.headers,
        body: problem,
        message: problem.title,
      );
    }

    return ServiceClientResponseException(
      uri: context.uri,
      statusCode: context.statusCode,
      headers: context.headers,
      body: context.body,
      message: 'Remote call failed with ${context.statusCode}.',
    );
  }
}
```

### 8.4 Custom Configuration and Interceptor

```dart
@Configuration()
final class UserClientConfig {
  @Pod()
  ServiceClientCustomizer userClientCustomizer() => (builder) => builder
      .argumentResolver(TenantArgumentResolver())
      .errorDecoder(ProblemDetailsErrorDecoder())
      .interceptor(AuditInterceptor());

  @Pod()
  RequestSpecFactory requestSpecFactory(RestClient client) => DefaultRequestSpecFactory(client);
}
```

---

## 9. Verification & Testing Strategy

1. **Scanning Tests**: Interfaces with every supported mapping and parameter annotation produce the expected metadata; a missing `@PathVariable` or a method without a mapping fails the build with `ServiceClientDefinitionException`.
2. **Generated Proxy Tests**: The generated implementation compiles, implements every interface method, and delegates to the invocation handler (golden source comparison).
3. **Path Expansion Tests**: `{id}` substitution, URI encoding of slashes/spaces/unicode, multiple variables, missing variables, and a base `path` prefix.
4. **Argument Binding Tests**: Query scalars and collections, headers (including case-insensitivity), body serialization, cookies, request attributes, nullable parameters and defaults.
5. **Return-Value Tests**: `Future<T>`, `Future<T?>`, `void`, `Mono<T>`, `Flux<T>` and `Stream<T>`; `204` and `404` policies; decoding failures produce `ServiceClientDecodingException`.
6. **Error Decoding Tests**: 4xx/5xx mapping, RFC 7807 problem details, unknown content types, and body truncation.
7. **Interceptor Order Tests**: The documented order is asserted by recording invocations; retries create new attempts and can switch instances.
8. **Load-Balancer Integration**: A fake `DiscoveryClient` returns two instances; the first fails and the retry reaches the second.
9. **Streaming Tests**: SSE frames decode in order; cancelling the subscription closes the HTTP response (verified by a server-side disconnect).
10. **Propagation Tests**: `authorization`, `traceparent` and tenant headers reach the provider unchanged.
11. **Timeout Tests**: Connect and response timeouts produce transport exceptions, not hangs.
12. **Contract Tests**: The client interface and the provider's `jetleaf_contract` specification agree on method, path, payload and status.
13. **Mock Provider Harness**: A local `HttpServer` implements the provider for end-to-end tests without external services.
14. **Performance Tests**: Generated proxy overhead over a direct `RestClient` call stays below the documented budget (< 1 ms p95 excluding network).
