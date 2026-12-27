# Changelog

All notable changes to `jetleaf_data_firebase` are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the package follows [Semantic Versioning](https://semver.org/).

## 1.0.0

### Added

- `FirestoreTransport`: the Firestore seam with document CRUD, filter-based
  updates and deletes, batched queries (`FirestoreQuery`, `FirestoreOrder`),
  optional query streaming and optional transactions (`FirestoreTransaction`).
- `RealtimeTransport`: the Realtime Database seam with path-based
  get/set/update/push/remove and `onValue`/`onChild` streams, plus
  `RealtimeEvent`, `RealtimeChildEvent` and `RealtimeChildEventType`.
- `FirestoreDatabaseClient`: a `DatabaseClient` and `DocumentCapableClient`
  over `FirestoreTransport`, including transaction routing and error
  translation through `DatabaseExceptionTranslator`.
- `RealtimeDatabaseClient`: a `DatabaseClient` and `DocumentCapableClient`
  over `RealtimeTransport`, exposing path operations, streams and a document
  view of the tree.
- `FirestoreConnectionFactory` and `RealtimeConnectionFactory`.
- `FirestoreDialect`, `FirestoreTypeMapper` and `FirestoreDialectContributor`.
- `FirebaseConfig` and `FirebaseAutoConfiguration`.
- `resources/meta_config/resource_configure.yaml`, an offline example and a
  test suite built on in-memory transports.
