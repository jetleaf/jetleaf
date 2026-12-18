# `jetleaf_config`

> **Centralized configuration server and refreshing client**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_config`  
> Depends on: `jetleaf_core`, `jetleaf_web`, `jetleaf_security`, `jetleaf_resource`  
> Benchmark: Spring Cloud Config

---

## 1. Executive Summary & Core Philosophy

### 1.1 Objective

`jetleaf_config` moves configuration out of each service's repository into a versioned, secured source while keeping Jetleaf's `Environment` model. The package contains both sides:

- **Server**: exposes merged property sources per application/profile/label over HTTP.
- **Client**: fetches at bootstrap, merges into `Environment`, watches for changes and refreshes affected Pods.

Configuration is data, not code: it is versioned in Git, encrypted at rest, authorized per application, and observable. The client is deliberately small, because it runs before the application context is ready.

### 1.2 Separation of Concerns & DRY Principles

```
┌──────────────────────────────────────────────────────────────────────┐
│                   CONFIGURATION SOURCE OF TRUTH                      │
│       Git repository │ Vault / KMS │ Filesystem │ Database           │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                     CONFIG SERVER (jetleaf_web)                      │
│  PropertySourceLocator │ merge & priority │ decrypt │ authorize      │
│  GET /{application}/{profile}[/{label}]                                │
└─────────────────────────────────┬────────────────────────────────────┘
                                  │ HTTP(S) · JSON · ETag
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                     CONFIG CLIENT (bootstrap)                        │
│  fetch │ merge into Environment │ watch │ publish change event       │
└─────────────────────────────────┬────────────────────────────────────┘
                                  ▼
┌──────────────────────────────────────────────────────────────────────┐
│                   APPLICATION PORTS & @RefreshScope                  │
│          Refresh-scoped Pods are rebuilt; stable Pods keep running   │
└──────────────────────────────────────────────────────────────────────┘
```

Both sides share one property-source model (`NamedPropertySource` on the server, `RemotePropertySource` on the client), so merging and redaction have a single implementation. The server never depends on the client, and the client never imports a backend. Encryption lives in one component used by both.

### 1.3 Non-Goals

- Being a secrets vault; Vault, KMS and similar systems are backends.
- A web UI for editing configuration.
- Replacing local configuration in development.
- Service discovery: `lb://` resolution is delegated to `jetleaf_loadbalancer` when present.
- Pushing changes over a broker; refresh is polling or an HTTP push endpoint.

---

## 2. Package File Structure (`packages/jetleaf_config`)

```text
packages/jetleaf_config/
├── pubspec.yaml
├── lib/
│   ├── jetleaf_config.dart
│   └── src/
│       ├── server/              # Endpoints, locators, encryption, health
│       │   ├── config_server_controller.dart
│       │   ├── config_server_properties.dart
│       │   ├── property_source_locator.dart
│       │   ├── file_property_source.dart
│       │   ├── git_property_source.dart
│       │   ├── vault_property_source.dart
│       │   └── environment_encryptor.dart
│       ├── client/             # Bootstrap fetch, merge, watch, refresh
│       │   ├── config_client.dart
│       │   ├── http_config_client.dart
│       │   ├── config_client_customizer.dart
│       │   ├── remote_property_source.dart
│       │   ├── config_client_bootstrap.dart
│       │   └── refresh_event_listener.dart
│       ├── encryption/         # Cipher envelope handling
│       │   └── cipher_property_decryptor.dart
│       ├── config/             # ConfigProperties, @RefreshScope
│       │   ├── config_properties.dart
│       │   └── refresh_scope.dart
│       ├── event/
│       │   └── environment_change_event.dart
│       └── health/             # ConfigServerHealthIndicator
│           └── config_server_health_indicator.dart
└── test/
    ├── server/
    │   ├── config_server_controller_test.dart
    │   └── encryption_test.dart
    ├── client/
    │   ├── config_client_bootstrap_test.dart
    │   └── merge_precedence_test.dart
    └── integration/
        └── server_client_roundtrip_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Property Source Model

```dart
/// A property source as produced by the server.
final class NamedPropertySource {
  final String name;
  final int priority;
  final Map<String, Object?> values;

  const NamedPropertySource({required this.name, required this.priority, required this.values});
}

/// A property source as received by the client.
final class RemotePropertySource {
  final String name;
  final int priority;
  final Map<String, Object?> values;

  const RemotePropertySource({required this.name, required this.priority, required this.values});
}
```

Lower `priority` means higher precedence, matching Jetleaf's ordered-property-source convention. The server returns sources sorted ascending, and the client preserves that order when merging.

### 3.2 Refresh Event

```dart
/// Published when remote configuration changes.
final class EnvironmentChangeEvent extends ApplicationEvent {
  final Set<String> keys;
  const EnvironmentChangeEvent(super.source, this.keys);
}
```

`keys` contains only the property names whose effective values changed, not every key in the new payload. This keeps refresh scoped and avoids rebuilding Pods that nothing touched.

### 3.3 Configuration Classes

```dart
enum ConfigBackendType { git, vault, file, jdbc }

final class ConfigClientProperties {
  final Uri uri;
  final String application;
  final String profile;
  final String? label;
  final bool failFast;
  final Duration refreshInterval;
  final String? username;
  final String? password;

  const ConfigClientProperties({
    required this.uri, required this.application, required this.profile,
    required this.refreshInterval, this.label, this.failFast = true,
    this.username, this.password,
  });
}

// ConfigBackendProperties(type, uri, searchPaths, options) and
// ConfigServerProperties(port, backends, encryptionEnabled, cacheTtl)
// mirror the server YAML below.
```

### 3.4 Exceptions

```dart
sealed class ConfigException implements Exception {
  final String message;
  const ConfigException(this.message);
  @override
  String toString() => '$runtimeType: $message';
}

final class ConfigServerUnavailableException extends ConfigException {
  final Uri uri;
  const ConfigServerUnavailableException(this.uri)
      : super('Config server is unreachable.');
}

final class ConfigFetchException extends ConfigException {
  final int? statusCode;
  const ConfigFetchException(super.message, {this.statusCode});
}

final class InvalidConfigPayloadException extends ConfigException {
  const InvalidConfigPayloadException(super.message);
}
```

---

## 4. Abstraction Hierarchy

```dart
/// Locates property sources on the server side.
abstract interface class PropertySourceLocator {
  Future<List<NamedPropertySource>> locate(
    String application,
    List<String> profiles, {
    String? label,
  });
}

/// Client side.
abstract interface class ConfigClient {
  Future<List<RemotePropertySource>> fetch(
    String application,
    String profile, {
    String? label,
  });
  Stream<List<RemotePropertySource>> watch();
}

/// Mutates the client before bootstrap, e.g. to add tenant headers.
typedef ConfigClientCustomizer = ConfigClient Function(ConfigClient client);

/// Handles `{cipher}` envelopes; the only component that sees plaintext.
abstract interface class CipherPropertyDecryptor {
  Future<String> decrypt(String cipherText);
  bool isEncrypted(String value);
}
```

`fetch` is one shot and used during bootstrap; `watch` is a long-lived stream used after startup. A client that cannot watch returns a stream that emits once and closes, so callers need no special case.

---

## 5. Config Server & Refresh Client Engines

### 5.1 Server Request Pipeline

1. Parse `GET /{application}/{profile}` or `GET /{application}/{profile}/{label}`. Application names must match `[a-zA-Z0-9._-]+`, profiles are comma-separated (maximum five), and labels are optional.
2. Authenticate the caller (basic, JWT or mTLS) and authorize it for the requested application. Unknown applications return `404`; unauthorized ones return `403`, never both.
3. Ask each configured backend, in order, for `NamedPropertySource`s. A backend failure is recorded and the remaining backends still run.
4. Merge by name: a later source with the same name replaces the earlier one; otherwise lower `priority` wins. Sort ascending.
5. Decrypt `{cipher}` values when the server is configured as the decryption boundary; otherwise forward the envelope untouched.
6. Serialize JSON, compute an `ETag` (SHA-256 of the canonical body), and honour `If-None-Match` with `304`.

Response shape:

```json
{
  "name": "orders-service",
  "profiles": ["prod"],
  "label": "main",
  "propertySources": [
    {"name": "vault:secret/orders-service", "source": {"db.password": "{cipher}AQ..."}},
    {"name": "git:orders-service-prod.yml", "source": {"db.url": "jdbc:postgresql://..."}}
  ]
}
```
### 5.2 Client Bootstrap & Merge

Bootstrap runs before Pods that depend on configuration are created. It reads only local `jetleaf.config.client.*` values, fetches once (with bounded retries and jitter), and installs the remote sources into the environment. With `fail-fast: true` an unreachable server aborts startup; with `false` the client keeps local configuration, reports unhealthy, and retries in the background.

Merge precedence is fixed and implemented in one place:

```
command line  >  environment variables  >  remote  >  local files  >  defaults
```

Remote values are inserted below environment and command line, never above them: a deployment flag must always win over a repository file.

### 5.3 Refresh Algorithm

A refresh is coalesced: if one is already running, the request returns immediately. Otherwise the client fetches the new sources, diffs effective keys, and returns without side effects when nothing changed. On change it swaps the sources atomically, publishes one `EnvironmentChangeEvent` with the changed keys, and rebuilds `@RefreshScope` Pods lazily. Any error keeps the last known good configuration and marks health down. Singleton Pods without the scope are not rebuilt; keys that affect immutable infrastructure (server port, datasource URL) are reported in the event but require a restart, and that is documented rather than silently half-applied.

### 5.4 Encryption

Values use the `{cipher}<base64>` envelope. `{plain}value` escapes a literal prefix. AES-GCM is provided by `jetleaf_security`; the key comes from `KeySource` (environment or KMS). Decryption happens at exactly one boundary: the client by default (end-to-end), or the server when `decrypt-at: server`. Plaintext never appears in logs, error messages or actuator output; redaction happens before formatting, not after.

### 5.5 Behavioural Rules

1. Server endpoints: `GET /{application}/{profile}`, `GET /{application}/{profile}/{label}`; the response lists ordered property sources.
2. The client fetches during bootstrap, before Pods that depend on configuration are created.
3. Merge precedence: command line > environment variables > remote > local files > defaults.
4. Changes are detected by polling (`refresh-interval`) or a push event; the client publishes `EnvironmentChangeEvent` and refreshes `@RefreshScope` Pods.
5. `fail-fast: true` (default) aborts startup when the server is unreachable; `false` starts with local configuration and retries in the background.
6. Server responses are authenticated (basic, JWT or mTLS) and authorized per application.
7. Encrypted values use `{cipher}<base64>` and are decrypted with `jetleaf_security`; plaintext never appears in logs or actuator output.
8. Secrets are redacted in diagnostics and the actuator endpoint.
9. A failed refresh never discards the last known good configuration.
10. Concurrent refresh requests are coalesced; a rebuild never runs twice in parallel.

---

## 6. Backend & Transport Architecture

**HTTP.** The server is a normal `@RestController` on `jetleaf_web`, JSON-encoded with `jetson`, gzip-compressed, and cache-friendly through `ETag`/`304`. TLS usually terminates at the ingress.

**Backends.** `GitPropertySource` maintains a local clone, fetches on a schedule, checks out the label, and resolves `{application}-{profile}.yml`, `{application}.yml` and `application.yml` under each search path; a refresh is serialized per repository. `VaultPropertySource` speaks KV v2 over HTTP with token auth and path templates. `FilePropertySource` reads a directory with path-traversal protection. All parse YAML through generated, AOT-safe codecs; no reflection is used.

**Auth.** Basic credentials, JWT bearer tokens and mTLS certificates are supported. Authorization is an application allowlist per principal, evaluated on every request, not only at startup.

**Isolates and AOT.** Each server isolate owns its backend cache and HTTP client; Git operations are serialized per repository inside an isolate. Because Dart isolates share no memory, a cache is per isolate and a stale read is bounded by `cache-ttl`. Codecs and property binding are generated at build time, so `dart compile exe` and `dart compile aot-snapshot` behave identically to the JIT.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Environment | `RemotePropertySource` merged into the existing property source chain |
| Pods | `@RefreshScope` Pods are rebuilt on change |
| Web | Server is a normal `@RestController` on `jetleaf_web` |
| Security | Reuses `jetleaf_security` for auth and crypto |
| Actuator | `/actuator/config` reports source names, last refresh and health (values redacted) |
| Discovery | Client can resolve the config server through `lb://config-server` |

**Client**

```yaml
jetleaf:
  config:
    client:
      uri: http://config-server:8888
      application: ${jetleaf.application.name}
      profile: ${jetleaf.profiles.active:default}
      label: main
      fail-fast: true
      refresh-interval: 30s
      username: ${CONFIG_USER}
      password: ${CONFIG_PASSWORD}
```

**Server**

```yaml
jetleaf:
  config:
    server:
      port: 8888
      backends:
        - type: git
          uri: https://github.com/company/config-repo
          search-paths: ["{application}"]
        - type: vault
          uri: https://vault.internal
      encryption:
        enabled: true
      security:
        users:
          - name: orders-service
            password: ${ORDERS_CONFIG_PASSWORD}
            applications: [orders-service]
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class ConfigBackendConfig {
  @Pod()
  PropertySourceLocator companyConfigSource() => CompanyDatabaseConfigSource();

  @Pod()
  ConfigClientCustomizer tenantCustomizer() =>
      (client) => client.withHeader('jl_tenant_id', TenantContext.currentId());
}
```

A custom `PropertySourceLocator` is tried in the order it is registered and needs no server changes. A `ConfigClientCustomizer` wraps the client without subclassing it. Replacing the decryptor is how an organization plugs in its own KMS.

---

## 9. Verification & Testing Strategy

1. **Merge precedence**: command line beats environment, environment beats remote, remote beats local files, local beats defaults; asserted with a table of overlapping keys.
2. **Server aggregation**: multiple backends return sources ordered by priority; a failing backend does not lose the others.
3. **Endpoint contract**: `200` with the documented JSON shape, `304` on matching `ETag`, `404` for an unknown application, `400` for invalid profiles.
4. **Authorization**: a principal may read only its allowlisted applications; basic, JWT and mTLS paths are covered.
5. **Encryption**: `{cipher}` round-trip, `{plain}` escape, wrong key failure, and no plaintext in logs or actuator output.
6. **Bootstrap**: `fail-fast: true` aborts on an unreachable server; `false` starts with local values and recovers when the server returns.
7. **Refresh**: a changed key publishes one event, `@RefreshScope` Pods are rebuilt, unchanged Pods are not, and a failed refresh keeps the previous values.
8. **Integration**: server and client run together against a temporary Git repository, exercising fetch, change, refresh and rollback.

### 9.1 Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Server endpoints + file backend | Client fetches merged sources |
| 2 | Client bootstrap + merge | Precedence tests green |
| 3 | Refresh + `@RefreshScope` | Live change updates a Pod |
| 4 | Security + encryption + Git/Vault | Auth and redaction tests green |

### 9.2 Risks

- **Bootstrap ordering** → an explicit bootstrap phase runs before configuration-dependent Pods.
- **Secret leakage** → redaction happens before formatting, and tests assert it.
- **Stale configuration** → watch plus versioned responses and a bounded cache TTL.
- **Availability** → the fail-open option is paired with health reporting, never silent.
