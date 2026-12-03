## [1.2.0]

### Changed

- **Statistics storage moved from Supabase to Cloud Firestore**: `/api/metric` and `/api/metric/update` now read/write the `generated` collection in Firestore via a Dart-VM REST client authenticated with a Firebase service account. Supabase dependency and configuration removed.
- Added `FIREBASE_PROJECT_ID` and either `GOOGLE_APPLICATION_CREDENTIALS` or `FIREBASE_SERVICE_ACCOUNT_JSON` as required runtime configuration.

## Unreleased

### Documentation

- **AOT registrar import**: `bin/server.dart` updated to import `lib/_jetleaf/main.dart` and pass `registerGeneratedArtifacts` (renamed from `aot_registry.g.dart` / `registerGeneratedAotPods`).

---

# Changelog

## [1.1.0]

### Changed

- **Dependency Bump**: `jetleaf_tools: ^1.1.2`.

---