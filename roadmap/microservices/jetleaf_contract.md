# `jetleaf_contract`: Architectural Specification & Implementation Roadmap

> **Consumer-Driven Contract Testing for HTTP and Messaging in Dart**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_contract`  
> Depends on: `jetleaf_web`, `jetleaf_messaging`, `jetleaf_core`, `test`  
> Architectural Benchmark: Pact

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective
`jetleaf_contract` prevents integration breakage between services without running the whole system. Consumers declare what they expect; providers verify they still honour it in CI.
- **One Contract Model**: HTTP (method, path, request, expected response) and messaging (destination, payload, headers) share `Contract` and `Interaction`.
- **Consumer Records, Provider Verifies**: a mock provider records real interactions during consumer tests; the provider replays them in its own process.
- **Provider States**: `given('user 1 exists')` sets up the world before an interaction and tears it down afterwards.
- **Immutable Versions**: a published `(consumer, provider, version)` can never change its content.
- **File Broker Today, HTTP Broker Tomorrow**: the same JSON schema, no hosted service required in v1.
- **Isolate and Wire Honesty**: the contract file is the only channel between consumer and provider, and messaging contracts are checked at the serialized wire level.

### 1.2 Separation of Concerns & DRY Principles
```
┌────────────────────────────────────────────────────────────────────────┐
│                          CONSUMER TEST SUITE                           │
│   MockHttpProvider / MockMessageBroker  →  recorded Interaction        │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │ publish
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                       CONTRACT BROKER (FILE / HTTP)                    │
│        Contract(consumer, provider, version) → immutable JSON         │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │ fetchForProvider
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     PROVIDER VERIFICATION ENGINE                       │
│   State hooks │ Replay │ Matchers │ VerificationResult                 │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                          PROVIDER UNDER TEST                           │
│   jetleaf_web HttpServer (in-process)  │  jetleaf_messaging handler    │
└────────────────────────────────────────────────────────────────────────┘
```

The consumer side never imports provider code, and the provider side never imports consumer code. Both sides depend only on the contract model and the broker interface, which is what makes the file broker and a future HTTP broker interchangeable.

### 1.3 Non-Goals
- End-to-end tests, performance testing and UI testing.
- A hosted broker in v1 (the file broker is the reference implementation).
- Sharing memory between consumer and provider processes.

---

## 2. Package File Structure (`packages/jetleaf_contract`)

```text
packages/jetleaf_contract/
├── pubspec.yaml
├── README.md
├── lib/
│   ├── jetleaf_contract.dart
│   └── src/
│       ├── core/                      # Contract, Interaction, VerificationResult
│       │   ├── contract.dart
│       │   ├── interaction.dart
│       │   ├── verification_result.dart
│       │   └── exceptions.dart
│       ├── http/                      # HTTP interactions
│       │   ├── http_interaction.dart
│       │   ├── mock_http_provider.dart
│       │   └── http_verifier.dart
│       ├── messaging/                 # Messaging interactions
│       │   └── message_interaction.dart
│       ├── provider/                  # Verification state hooks
│       │   └── provider_state_handler.dart
│       ├── broker/                    # File broker and publishing
│       │   ├── contract_broker.dart
│       │   └── file_contract_broker.dart
│       ├── matcher/                   # JSON, header and status matchers
│       │   ├── matcher.dart
│       │   └── regex_matcher.dart
│       └── config/
│           └── contract_properties.dart
└── test/
    ├── http/
    │   └── http_verification_test.dart
    └── matcher/
        └── matcher_test.dart
```

---

## 3. Domain Modeling Specification

### 3.1 Contract and Interactions

```dart
final class Contract {
  final String consumer;
  final String provider;
  final String version;
  final List<Interaction> interactions;
  const Contract({
    required this.consumer,
    required this.provider,
    required this.version,
    required this.interactions,
  });

  String get key => '$provider/$consumer';
}

sealed class Interaction {
  final String description;
  final String? state;
  const Interaction(this.description, {this.state});
}

final class HttpInteraction extends Interaction {
  final String method;
  final String path;
  final Object? requestBody;
  final int expectedStatus;
  final Object? expectedBody;
  const HttpInteraction({
    required super.description,
    required this.method,
    required this.path,
    required this.expectedStatus,
    super.state,
    this.requestBody,
    this.expectedBody,
  });
}

final class MessageInteraction extends Interaction {
  final String destination;
  final Map<String, Object?> payload;
  final Map<String, Object?> expectedHeaders;
  const MessageInteraction({
    required super.description,
    required this.destination,
    required this.payload,
    super.state,
    this.expectedHeaders = const {},
  });
}
```

### 3.2 Matchers and Enums

```dart
enum MatchRule { exact, type, regex, any }

abstract interface class Matcher {
  bool matches(Object? actual);
  String describe();
}

final class RegexMatcher implements Matcher {
  final RegExp pattern;
  RegexMatcher(String pattern) : pattern = RegExp(pattern);
  @override
  bool matches(Object? actual) => actual is String && pattern.hasMatch(actual);
  @override
  String describe() => 'matching ${pattern.pattern}';
}

final class AnyMatcher implements Matcher {
  const AnyMatcher();
  @override
  bool matches(Object? actual) => true;
  @override
  String describe() => 'any value';
}
```

`TypeMatcher` covers `int`, `double`, `String`, `bool`, `List` and `Map`; `MatchRule` is the serialized form used in contract JSON.

### 3.3 Exceptions and Configuration

```dart
sealed class ContractException implements Exception {
  final String message;
  const ContractException(this.message);
}

final class ContractVerificationException extends ContractException {
  final List<String> failures;
  ContractVerificationException(this.failures)
      : super('${failures.length} interaction(s) failed verification.');
}

final class ProviderStateException extends ContractException {
  ProviderStateException(String state, Object cause)
      : super('Provider state "$state" failed: $cause');
}
```

`ContractProperties` groups `broker` (`type`, `directory`, `url`), `provider` (`name`, `base-url`, `state-setup-timeout`, `fail-fast`), `consumer` (`name`, `version`), `matching` (`strict-body`, `ignore-headers`) and `publish` (`enabled`, `tag`).

---

## 4. Abstraction Hierarchy

```dart
abstract interface class ContractBroker {
  Future<void> publish(Contract contract);
  Future<List<Contract>> fetchForProvider(String provider);
  Future<List<Contract>> fetchForConsumer(String consumer, String provider);
  Future<void> delete(Contract contract);
}

abstract interface class ContractVerifier {
  Future<VerificationResult> verify(Contract contract);
}

abstract interface class ProviderStateHandler {
  Future<void> setUp(String state);
  Future<void> tearDown(String state);
}

final class VerificationResult {
  final bool success;
  final List<String> failures;
  const VerificationResult(this.success, this.failures);
}
```

`InteractionResult` carries the matched flag, the failure messages and the observed status/body for diagnostics.

---

## 5. Consumer/Provider Verification Engine

### 5.1 Consumer Recording

The consumer test runs against `MockHttpProvider` (or `MockMessageBroker`). The mock records an `HttpInteraction` for every request the consumer code actually makes, including the configured response, and `buildContract(consumer:, provider:, version:)` freezes the list only when all consumer expectations pass.

### 5.2 Provider Verification

```dart
Future<VerificationResult> verify(Contract contract) async {
  final failures = <String>[];

  for (final interaction in contract.interactions) {
    final state = interaction.state;
    try {
      if (state != null) await stateHandler.setUp(state);
      final result = switch (interaction) {
        HttpInteraction i => await _verifyHttp(i),
        MessageInteraction m => await _verifyMessage(m),
      };
      failures.addAll(result.failures);
    } catch (error) {
      failures.add('${interaction.description}: $error');
    } finally {
      if (state != null) await stateHandler.tearDown(state);
    }
  }

  return VerificationResult(failures.isEmpty, failures);
}
```

State hooks run inside the provider process, exactly like production: there is no shared memory with the consumer, only the contract file. A state timeout surfaces as `ProviderStateException` and fails that interaction, not the whole run.

### 5.3 Matching Algorithm

```dart
List<String> matchJson(Object? expected, Object? actual, String path) {
  final failures = <String>[];

  switch (expected) {
    case Matcher matcher:
      if (!matcher.matches(actual)) failures.add('$path: expected ${matcher.describe()}');
    case Map<String, Object?> map:
      if (actual is! Map) {
        failures.add('$path: expected object, got ${actual.runtimeType}');
        break;
      }
      for (final entry in map.entries) {
        if (!actual.containsKey(entry.key)) {
          failures.add('$path.${entry.key}: missing');
          continue;
        }
        failures.addAll(matchJson(entry.value, actual[entry.key], '$path.${entry.key}'));
      }
    default:
      if (expected != actual) failures.add('$path: expected $expected, got $actual');
  }

  return failures;
}
```

### 5.4 Behavioural Rules

1. The consumer test records a contract file only when all consumer expectations pass.
2. Contracts are keyed by `(consumer, provider, version)` and published to the broker.
3. Provider CI fetches every contract for its name and replays each interaction against a running provider or an in-process test server.
4. State hooks (`given('user 1 exists')`) set up provider state before each interaction.
5. Matching supports exact values, type matching, regex and any-value for volatile fields (IDs, timestamps).
6. Messaging contracts assert the serialized payload and headers a consumer expects.
7. An incompatible change (removed field, changed type, changed status) fails verification and blocks the build.
8. Contract versions are immutable; publishing the same version with different content is rejected.
9. The file broker stores JSON under `.jetleaf/contracts/<provider>/<consumer>.json` by default.
10. Contract files are data, never code: verification instantiates no class named in a contract (AOT-safe, no mirrors).

---

## 6. Broker & Verification Transport Architecture

### 6.1 Broker Writes

Writes are atomic (temporary file plus rename) and guarded by an advisory lock, so concurrent publishers never interleave; tags and git metadata live inside the JSON, not in directory names. The default layout is `.jetleaf/contracts/<provider>/<consumer>.json`.

### 6.2 Contract JSON

The file mirrors the model: `consumer`, `provider`, `version` and `interactions`, each tagged `http` or `message`, with matchers serialized as `{"match": "regex", "value": "..."}`.

### 6.3 HTTP and Messaging Verification

HTTP verification builds each request from the interaction exactly (method, path, headers, body), sends it through `RestClient` to `provider.base-url`, and matches status and body with `matchJson`. Messaging verification publishes the recorded payload through the `InMemoryBrokerAdapter` from `jetleaf_messaging`, lets the provider's listener handle it, and asserts the serialized output and headers. In both cases the provider runs in its own isolate: nothing but the wire payload crosses the boundary.

---

## 7. Jetleaf Integration & Configuration

| Integration | Mechanism |
|---|---|
| Web | Reuses `RestClient` and `HttpServer` for verification |
| Messaging | Verifies message payloads through `jetleaf_messaging` codecs |
| Tools | Contracts generated from fixture projects in the `jl test` pipeline |
| CI | Exit codes and JUnit-style reports |

```yaml
jetleaf:
  contract:
    enabled: true
    broker:
      type: file
    provider:
      name: inventory-service
      base-url: http://localhost:8080
      state-setup-timeout: 5s
    consumer:
      name: checkout-service
    matching:
      ignore-headers: [date, server]
    publish:
      enabled: true
      tag: ${GIT_BRANCH}
```

---

## 8. Extensibility: Overriding Built-In Implementations

```dart
@Configuration()
final class ContractConfig {
  @Pod()
  ContractBroker companyBroker() => HttpContractBroker(Uri.parse('https://pacts.company.io'));

  @Pod()
  Matcher idMatcher() => RegexMatcher(r'^[0-9a-f-]{36}$');
}
```

`Matcher`, `ContractBroker`, `ProviderStateHandler` and `ContractVerifier` are interfaces, so a company can supply its own broker or matcher without forking the package.

---

## 9. Verification & Testing Strategy

1. **Broker Round-Trip**: Publish a contract, fetch it by provider and by consumer, and delete it; the JSON is identical after decode.
2. **Version Immutability**: Publishing the same version with different content fails with `ContractException`.
3. **HTTP Verification**: A compatible provider passes; a removed field, changed type or changed status fails with a path-specific message.
4. **State Hooks**: `setUp` runs before and `tearDown` after each interaction, even when the interaction throws; a state timeout is reported.
5. **Matchers**: Exact, type, regex and any-value rules accept and reject the documented cases.
6. **Messaging Verification**: A recorded payload and headers are verified against the provider's handler through the in-memory broker.
7. **Wire Fidelity**: Verification uses the production codec, so an encoding difference fails the contract.
8. **Atomic Publishing**: Two concurrent publishers produce valid JSON and one wins; no partial file is ever readable.

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Contract model + file broker | Publish/fetch round-trip |
| 2 | HTTP consumer + provider verification | Compatible change passes; breaking change fails |
| 3 | Messaging contracts + matchers | Payload/header verification green |
| 4 | CI reports, tags | Pipeline integration proven |

Risks: flaky provider state → isolated fixtures and timeouts; over-strict contracts → matchers for volatile fields; contract sprawl → versioning and tags; no hosted broker → the file broker is limited to CI artifacts.
