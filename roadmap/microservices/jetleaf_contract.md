# `jetleaf_contract`

> **Consumer-driven contract testing for HTTP and messaging**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_contract`  
> Depends on: `jetleaf_web`, `jetleaf_messaging`, `jetleaf_core`, `test`  
> Benchmark: Pact

---

## 1. Objective & Scope

Prevents integration breakage between services without running the whole system. Consumers declare what they expect; providers verify they still honour it in CI.

In scope: HTTP contracts (method, path, request, expected response), messaging contracts (destination, payload schema, headers), provider verification, a file-based contract broker, and CI integration.

Non-goals: end-to-end tests, performance testing, UI testing, and a hosted broker in v1.

## 2. Package Layout

```text
packages/jetleaf_contract/
├── lib/
│   ├── jetleaf_contract.dart
│   └── src/
│       ├── core/          # Contract, Interaction, Expectation, ContractVersion
│       ├── http/          # HttpInteraction, MockHttpProvider, HttpVerifier
│       ├── messaging/     # MessageInteraction, MessageVerifier
│       ├── provider/      # Provider verification state hooks
│       ├── broker/        # FileContractBroker, publish/fetch
│       ├── matcher/       # JSON, header, status matchers
│       └── config/        # ContractProperties
└── test/
```

## 3. Core Contracts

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
}

sealed class Interaction {
  final String description;
  const Interaction(this.description);
}

final class HttpInteraction extends Interaction {
  final String method;
  final String path;
  final Map<String, String> requestHeaders;
  final Object? requestBody;
  final int expectedStatus;
  final Map<String, String> expectedHeaders;
  final Object? expectedBody;
  const HttpInteraction({
    required super.description,
    required this.method,
    required this.path,
    required this.expectedStatus,
    this.requestHeaders = const {},
    this.requestBody,
    this.expectedHeaders = const {},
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
    this.expectedHeaders = const {},
  });
}

abstract interface class ContractBroker {
  Future<void> publish(Contract contract);
  Future<List<Contract>> fetchForProvider(String provider);
}

abstract interface class ContractVerifier {
  Future<VerificationResult> verify(Contract contract);
}

final class VerificationResult {
  final bool success;
  final List<String> failures;
  const VerificationResult(this.success, this.failures);
}
```

## 4. Runtime Behaviour

1. The consumer test runs against a mock provider and records a contract file on success.
2. Contracts are keyed by `(consumer, provider, version)` and published to the broker.
3. The provider CI fetches all contracts for its name and replays each interaction against a running provider (or an in-process test server).
4. State hooks (`given('user 1 exists')`) set up provider state before each interaction.
5. Matching rules support exact values, type matching, regex, and "any" for volatile fields (IDs, timestamps).
6. Messaging contracts assert the serialized payload and headers a consumer expects.
7. An incompatible change (removed field, changed type, changed status) fails verification and blocks the build.
8. Contract versions are immutable; publishing the same version with different content is rejected.
9. The file broker stores JSON under `.jetleaf/contracts/<provider>/<consumer>.json` by default.

## 5. Configuration

```yaml
jetleaf:
  contract:
    enabled: true
    broker:
      type: file
      directory: .jetleaf/contracts
    provider:
      base-url: http://localhost:8080
      state-setup-timeout: 5s
    matching:
      strict-body: false
      ignore-headers: [date, server]
    publish:
      enabled: true
      tag: ${GIT_BRANCH}
```

## 6. Jetleaf Integration

| Integration | Mechanism |
|---|---|
| Web | Reuses `RestClient` and `HttpServer` for verification |
| Messaging | Verifies message payloads through `jetleaf_messaging` codecs |
| Tools | Contracts generated from fixture projects in the `jl test` pipeline |
| Actuator | Provider verification results endpoint (optional) |
| CI | Exit codes and JUnit-style reports |

## 7. Extensibility

```dart
@Configuration()
final class ContractConfig {
  @Pod()
  ContractBroker companyBroker() => HttpContractBroker(Uri.parse('https://pacts.company.io'));

  @Pod()
  Matcher idMatcher() => RegexMatcher(r'^[0-9a-f-]{36}$');

  @Pod()
  ProviderStateHandler databaseState() => DatabaseStateHandler();
}
```

## 8. Verification, Delivery & Risks

Tests: contract round-trip through the broker; matching rules; provider state hooks; incompatible change detection; messaging contract verification; version immutability.

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 1 | Contract model + file broker | Publish/fetch round-trip |
| 2 | HTTP consumer + provider verification | Compatible change passes; breaking change fails |
| 3 | Messaging contracts + matchers | Payload/header verification green |
| 4 | CI reports, tags | Pipeline integration proven |

Risks: flaky provider state → isolated fixtures and timeouts; over-strict contracts → matchers for volatile fields; contract sprawl → versioning and tags; no hosted broker → file broker is limited to CI artifacts.
