# Release Tracker

Pending changes per package. Update the package's `CHANGELOG.md` and bump its version before publishing, in the order below.

## jetleaf_core (2.1.0) — publish first

### Added

- `MaterializedLibrary.registerTypeHierarchy`, `superClassOfType`, `interfacesOfType`, `qualifiedNameOfType`.
- `Constant.REGISTRY_SDK_TYPES_FILE_NAME` and `Constant.SYNTHETIC_PACKAGE`.

### Fixed

- `@ExceptionHandler(StateError)` not matching synthesized Dart SDK error types in AOT reflection. Synthesized SDK declarations now get their superclass/interface links from generated metadata instead of hardcoded lists.

### Changed

- Replaced repeated `'package:synthetic'` literals with `Constant.SYNTHETIC_PACKAGE`.

## jetleaf_tools (1.1.3) — publish after jetleaf_core

### Added

- `AotSdkTypeRegistryWriter` generates `registry_sdk_types.g.dart` from the installed Dart SDK sources using analyzer (no `dart:mirrors`).
- `AotRegistrarWriter` adds the generated part and SDK imports, and calls the hierarchy registration in `_initRuntime()`.

### Changed

- Bump the `jetleaf_core` dependency once core is published.
- Replaced repeated `'package:synthetic'` literals with `Constant.SYNTHETIC_PACKAGE`.

## jetleaf (2.1.2) — after jetleaf_core and jetleaf_tools

- No source changes. Update dependency constraints and `CHANGELOG.md` if the root package should require the new releases.

No other packages have pending changes.
