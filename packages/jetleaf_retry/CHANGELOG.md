## [2.1.1] - 2026-12-23

### Fixed

- **Empty retryable-exception list**: `SimpleRetryPolicy` now treats an empty inclusion list as "every exception is retryable" instead of retrying nothing.

### Documentation

- **README rewrite**: the retry documentation was rewritten and condensed.

### Changed

- **Dependency alignment**: `jetleaf_core ^2.1.0` (compatible with `2.3.0`).

## [2.1.0]

### Fixed

- **Retry executor**: Fixed execution handling in `DefaultRetryExecutor`.
- **Backoff Policy Resolution**: The exponential `BackoffPolicy` registered by the retry auto-configuration is now designated `@Primary` so type-based injection resolves to it when both exponential and fixed policies are registered; the fixed policy no longer claims `matchIfMissing: true`, eliminating the ambiguous `BackoffPolicy` diamond and divergent JIT/AOT injection order.

### Documentation

- **Terminology refresh**: "dart:mirrors" / "mirrors" mentions replaced by "runtime reflection"; no functional changes.

### Changed

- **Dependency Bump**: `jetleaf_core: ^2.1.0`.

---

## [2.0.0]

### Breaking Changes
- **Unified Core Dependency**: Migrated from individual satellite dependencies (`jetleaf_lang`, `jetleaf_logging`, `jetleaf_pod`) to unified `jetleaf_core: ^2.0.0`.
- **Pure Dart Ahead-Of-Time (AOT) Compatibility**: 100% compliant with Ahead-Of-Time compilation (zero reflection, zero `runtime reflection`).

### Enhancements
- Robust retry policies: `SimpleRetryPolicy`, `TimeoutRetryPolicy`, `CircuitBreakerRetryPolicy`, and composite policies.
- Pluggable backoff policies: `FixedBackOffPolicy`, `ExponentialBackOffPolicy`, `ExponentialRandomBackOffPolicy`, and `UniformRandomBackOffPolicy`.
- Circuit breaker state machine with `CLOSED`, `OPEN`, and `HALF_OPEN` states.
- Declarative `@Retryable` and `@Recover` method interception in Jetleaf IoC containers.

---

## [1.1.5]

### Changed
- Updated dependencies: `jetleaf_core`, `jetleaf_pod`.

---

## [1.1.4]

### Changed
- Updated dependencies: `jetleaf_core`, `jetleaf_pod`.

---

## [1.1.3]

### Changed
- Updated dependencies: `jetleaf_core`, `jetleaf_pod`.

---

## [1.1.2]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_core`, `jetleaf_logging`, `jetleaf_pod`.

---

## [1.1.1]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_core`, `jetleaf_logging`, `jetleaf_pod`.

---

## [1.1.0]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_core`, `jetleaf_logging`, `jetleaf_pod`.

---

## [1.0.0]

### Added
- Initial stable release of Jetleaf Retry resilience module.