## [1.1.2] - 2026-12-23

### Changed

- **Instantiation tracking**: `InstancePerformanceTracker` now overrides `isApplicable` to return `true`, so it keeps measuring infrastructure pods now that the container consults the applicability hook instead of skipping infrastructure pods unconditionally.
- **Dependency alignment**: `jetleaf_core ^2.1.0` and `jetson ^2.1.1` (compatible with the current workspace versions).

## [1.1.1]

### Changed

- **Dependency bump**: `jetson: ^2.1.1` — fixes response serialization failures (`Incomplete JSON` / `HttpMessageNotWritableException`) caused by nullable fields and a shared-generator state leak.

## [1.1.0]

### Fixed

- **Monitoring service stability**: Resolved issues in `AbstractMonitoringService` and `DefaultMonitoringService`.

### Documentation

- **Terminology refresh**: "dart:mirrors" / "mirrors" mentions replaced by "runtime reflection"; no functional changes.

### Changed

- **Dependency Bumps**: `jetleaf_core: ^2.1.0`, `jetson: ^2.1.1`.

---

## [1.0.0]

### Added
- Initial release of `jetleaf_actuator` (formerly `jetleaf_monitor`).
- Comprehensive AOT runtime monitoring, actuators, health indicators, and metric collectors.
- Support for structured system diagnostics, JVM/Dart VM memory and process metric reporters.
- Ready-to-use runnable example under `example/`.
- Full integration with `jetleaf_core` 2.0.1 and `jetson` 2.0.1 for high-performance JSON telemetry serialization.

---

## [1.1.0]

### Changed

- Updated dependencies: `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.9]

### Changed

- Updated dependencies: `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.8]

### Changed

- Updated dependencies: `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.7]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_env`, `jetleaf_logging`, `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.6]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_env`, `jetleaf_logging`, `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.5]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_env`, `jetleaf_logging`, `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.4]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_env`, `jetleaf_logging`, `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.3]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_env`, `jetleaf_logging`, `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.2]

### Changed
- Updated dependencies: `jetleaf_lang`, `jetleaf_env`, `jetleaf_logging`, `jetleaf_core`, `jetleaf_pod`.

---

## [1.0.1]

### Changed
- Updated dependencies: `jetleaf_env`, `jetleaf_core`.

---

## [1.0.0]

Initial release.

### Notes
- This package provides a small, ergonomic monitoring surface for JetLeaf-powered
  applications. Refer to the project `README.md` and documentation for usage
  examples and advanced configuration.

---

## Links

- Homepage: https://jetleaf.hapnium.com  
- Documentation: https://jetleaf.hapnium.com/docs/monitor  
- Repository: https://github.com/jetleaf/jetleaf  
- Issues: https://github.com/jetleaf/jetleaf/issues  

---

**Contributors:** Hapnium & JetLeaf contributors