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
- `collectSourceFileEntries` (shared source manifest used by the cache writer and validator).
- Regression tests for cache invalidation and runtime declaration cleanup.

### Fixed

- The binary cache was written with an empty file manifest, so `CacheManager.isValid` always returned `true`: modified, added and deleted sources were never detected.
- Cache validation now compares the complete current file set with exact mtimes (no 1000ms tolerance, added files included).
- `jl dev` retriggered its own warm forever because generated `lib/_jetleaf` writes were treated as source changes.
- File changes were dropped while a warm was running; they are now queued and replayed.
- Deleted files aborted the reload compile batch; they are filtered from compilation but kept in the delta.
- `jl run` could hang for ten minutes when the entry VM died before its command server was ready.
- Reload and restart reused stale runtime declarations; the isolate now clears and rescans them.
- Entry isolates dispatched through a stale AOT registry; warm now regenerates both the main and test registries.
- The watcher ignored asset edits (`.yaml`, `.properties`, `.jtl`, `.html`, `.env`, ...); it now watches them.

### Changed

- Bump the `jetleaf_core` dependency once core is published.
- Replaced repeated `'package:synthetic'` literals with `Constant.SYNTHETIC_PACKAGE`.
- Structural changes (constructor, hierarchy, members) reboot the entry isolate from a freshly compiled dill; body-only edits keep the in-place hot reload. In-place structural reload was tested and produces mixed old/new code, so it is not enabled.

## jetleaf (2.1.2) — after jetleaf_core and jetleaf_tools

- No source changes. Update dependency constraints and `CHANGELOG.md` if the root package should require the new releases.

No other packages have pending changes.
