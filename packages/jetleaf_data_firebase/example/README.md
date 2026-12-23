# jetleaf_data_firebase example

A runnable, offline tour of the adapter. It defines two in-memory transports -
one `FirestoreTransport` and one `RealtimeTransport` - so it needs no Firebase
project, credentials or network.

## Run

From the package directory:

```bash
dart run example/main.dart
```

The program prints a one-line summary and exits with code `0` when every check
passes, or lists the failed checks and exits with code `1`.

## What it shows

- **Firestore** through `FirestoreDatabaseClient`: `insertDocument`,
  `findDocuments` with a filter, sort and limit, `countDocuments`,
  `updateDocuments`, `deleteDocuments` and a query stream.
- **Realtime Database** through `RealtimeDatabaseClient`: path `set`, `get`,
  `update`, `remove`, an `onValue` stream and the document view
  (`findDocuments`) over map-valued children.

## The in-memory transports

`InMemoryFirestoreTransport` and `InMemoryRealtimeTransport` are defined at the
bottom of `main.dart`. They are intentionally part of the example: they show
what a transport implementation owes the adapter (documents are plain maps,
copies are returned, streams re-emit snapshots and can be cancelled) without
pulling the REST driver into an example.

`jetleaf_data_firebase_driver` supplies the real Firestore and Realtime
Database REST transports; an application swaps the in-memory transport for the
driver one and keeps the same client code.
