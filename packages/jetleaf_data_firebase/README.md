# jetleaf_data_firebase

Firebase support for Jetleaf Data: a Firestore document adapter and a Realtime Database client over pluggable transports.

[![pub package](https://img.shields.io/badge/version-1.0.0-blue)](https://pub.dev/packages/jetleaf_data_firebase)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](#license)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)

---

## Overview

`jetleaf_data_firebase` is the transport-agnostic Firebase layer of Jetleaf Data. It defines *what* a Firebase backend must do, not *how* to reach it over the network:

- **Seams** — `FirestoreTransport` (document CRUD, filter writes, batched queries, optional streaming and transactions) and `RealtimeTransport` (path-based get/set/update/push/remove and `onValue`/`onChild` streams).
- **Clients** — `FirestoreDatabaseClient` and `RealtimeDatabaseClient`, both `DatabaseClient`s that map Jetleaf's document operations onto the seams.
- **Connection factories** — `FirestoreConnectionFactory` and `RealtimeConnectionFactory`, which lease clients over one shared transport.
- **Dialect** — `FirestoreDialect`, `FirestoreTypeMapper` and `FirestoreDialectContributor`.
- **Configuration** — `FirebaseConfig` and `FirebaseAutoConfiguration`.

The real REST transports live in `jetleaf_data_firebase_driver`, which depends on this package. This package never depends on the driver and contains no network code, so applications and tests can supply in-memory transports.

Dependency direction:

```
jetleaf_data_firebase  ->  jetleaf_data  ->  jetleaf_core
jetleaf_data_firebase_driver  ->  jetleaf_data_firebase
```

## Features

- `FirestoreTransport`: single-document CRUD, filter-based `updateDocuments`/`deleteDocuments`, `FirestoreQuery`/`FirestoreOrder` batched reads, optional streaming (`supportsStreaming`, `streamDocuments`) and optional transactions (`supportsTransactions`, `beginTransaction`).
- `FirestoreTransaction`: id-addressed reads and writes, filter writes, queries and counts inside one atomic unit.
- `FirestoreDatabaseClient`: a `DatabaseClient` and `DocumentCapableClient` over the transport, with transaction routing and error translation.
- `RealtimeDatabaseClient`: path operations (`get`, `set`, `update`, `push`, `remove`), `onValue`/`onChild` streams and a document view of the tree.
- `RealtimeEvent`, `RealtimeChildEvent` and `RealtimeChildEventType`.
- `FirestoreConnectionFactory` and `RealtimeConnectionFactory`.
- `FirestoreDialect`, `FirestoreTypeMapper` and `FirestoreDialectContributor`.
- `FirebaseConfig` and `FirebaseAutoConfiguration`, discovered through `resources/meta_config/resource_configure.yaml`.

## Installation

```yaml
dependencies:
  jetleaf_data: ^2.3.0
  jetleaf_data_firebase: ^1.0.0
  jetleaf_data_firebase_driver: ^1.0.0   # the real REST transports
```

```sh
dart pub get
```

Add only this package when you supply your own transport (an in-memory store in tests, for example). Add the driver when you want the Firestore and Realtime Database REST transports.

## Quick start

A transport comes from `jetleaf_data_firebase_driver` in production, or from your own implementation in tests.

```dart
import 'package:jetleaf_data_firebase/firebase.dart';

Future<void> demo(FirestoreTransport transport) async {
  final client = FirestoreDatabaseClient(transport);
  try {
    final saved = await client.insertDocument('users', {'name': 'Ada', 'age': 36});
    final adults = await client.findDocuments(
      'users',
      {'age': {r'$gte': 18}},
      sort: {'name': 1},
      limit: 20,
    );
    final total = await client.countDocuments('users', {});
    await client.updateDocuments('users', {'age': 36}, {r'$set': {'verified': true}});
    await client.deleteDocuments('users', {'active': false});
    print([saved, adults, total]);
  } finally {
    await client.close();
  }
}
```

```dart
import 'package:jetleaf_data_firebase/realtime.dart';

Future<void> presence(RealtimeTransport transport) async {
  final client = RealtimeDatabaseClient(transport);
  try {
    await client.set('presence/ada', {'online': true});
    await client.update('presence/ada', {'online': false});
    await for (final event in client.onValue('presence')) {
      print(event.getValue());
    }
  } finally {
    await client.close();
  }
}
```

## Core concepts

### Transport seams

`FirestoreTransport` owns document CRUD, filter writes, queries, counting, id generation and lifecycle. Streaming and transactions are optional; `supportsStreaming()` and `supportsTransactions()` are pure probes that default to `false`, and the matching methods throw `UnsupportedOperationException` when a transport does not implement them.

`RealtimeTransport` models the JSON tree: `get`, `set`, `update`, `push`, `remove`, `onValue`, `onChild` and `close`. Paths are slash separated and implementations normalize leading, trailing and duplicate separators, so `users/ada`, `/users/ada` and `users/ada/` address the same node.

### Clients

Both clients are `DatabaseClient`s and `DocumentCapableClient`s:

- `FirestoreDatabaseClient` maps collection/filter/sort/limit/skip onto `FirestoreQuery` and the transport calls. It also exposes id-addressed `getDocument`, `setDocument`, `updateDocument` and `deleteDocument`.
- `RealtimeDatabaseClient` treats a collection name as a tree path and each map-valued child as a document, with the child key exposed as `_id`.

`FirestoreDatabaseClient.DOCUMENT_ID_FIELD` and `RealtimeDatabaseClient.DOCUMENT_ID_FIELD` are both `_id`. Firestore keeps the id in the document path, so transports add it to the returned map. The Realtime client adds it on read and strips it before every write.

### Connection factories

`FirestoreConnectionFactory(transport, {maxConnections})` and `RealtimeConnectionFactory(transport, {maxConnections})` hand each caller a `PooledConnection` wrapping a fresh client over the shared transport. Closing a lease releases the client; closing the factory closes the transport. `maxConnections` is advisory: the factories report it through `getMaxConnections()` but do not queue callers.

### Dialect

`FirestoreDialect` is a `DocumentDialect`. Its `renderQuery` output is a Firestore filter document, and the rendered SQL string is a human-readable diagnostic only. `FirestoreDialectContributor` registers it under the names `firestore` and `firebase` and adds a URL pattern matching `firestore`.

### Configuration

`FirebaseConfig` holds `projectId`, `databaseUrl`, `credentialsPath`, `firestoreEmulatorHost` and `databaseEmulatorHost`. Every field is optional and nothing is validated at construction. `FirebaseAutoConfiguration` registers the package name with `DataPackageNames`; transport and client wiring lives in the driver.

## Examples

### Firestore CRUD and querying

```dart
import 'package:jetleaf_data_firebase/firestore.dart';

Future<void> users(FirestoreDatabaseClient client) async {
  await client.insertDocument('users', {'name': 'Ada', 'age': 36});
  await client.insertDocument('users', {'name': 'Linus', 'age': 16});

  final adults = await client.findDocuments(
    'users',
    {'age': {r'$gte': 18}},
    sort: {'age': -1},
    limit: 10,
  );

  final id = adults.single[FirestoreDatabaseClient.DOCUMENT_ID_FIELD] as String;
  await client.updateDocument('users', id, {r'$inc': {'age': 1}});
  await client.setDocument('users', id, {'name': 'Ada'}, merge: true);
  await client.deleteDocument('users', id);
}
```

### Firestore transactions

Transactions are available only when the transport implements them:

```dart
Future<void> transfer(FirestoreDatabaseClient client) async {
  await client.beginTransaction();
  try {
    await client.insertDocument('users', {'name': 'Ada'});
    await client.commitTransaction();
  } on Object {
    await client.rollbackTransaction();
    rethrow;
  }
}
```

While a transaction is open, every document operation on the client runs inside it.

### Realtime Database with streams

```dart
import 'package:jetleaf_data_firebase/realtime.dart';

Future<void> watchPresence(RealtimeTransport transport) async {
  final client = RealtimeDatabaseClient(transport);
  final subscription = client.onChild('presence').listen((event) {
    print('${event.getType().name} ${event.getChildPath()} = ${event.getValue()}');
  });

  await client.set('presence/ada', {'online': true});
  await client.push('presence', {'online': false});
  await client.remove('presence/ada');

  await subscription.cancel();
  await client.close();
}
```

`onValue` delivers the whole subtree on each change; `onChild` delivers added, changed and removed events for direct children.

### Leasing clients from a factory

```dart
import 'package:jetleaf_data_firebase/firestore.dart';

Future<void> batch(FirestoreTransport transport) async {
  final factory = FirestoreConnectionFactory(transport, maxConnections: 4);
  final connection = await factory.getConnection();
  try {
    await connection.insertDocument('users', {'name': 'Ada'});
  } finally {
    await connection.close();
    await factory.close();
  }
}
```

## Caveats and limitations

- **No network code here.** This package ships only the adapter and seams; use `jetleaf_data_firebase_driver` for REST transports.
- **Firestore has no SQL.** `supportsSql()` is `false`; `query`, `execute` and `openCursor` throw `UnsupportedOperationException`.
- **No integer insert id.** Firestore document ids are strings carried in `_id`; `getLastInsertId()` throws.
- **Transactions are transport-dependent.** When `supportsTransactions()` is `false`, `beginTransaction` throws. Firestore has no isolation levels, savepoints or read-only hint; those methods throw.
- **Streaming is transport-dependent.** `streamDocuments` throws when `supportsStreaming()` is `false`, and it is rejected while a transaction is active.
- **Realtime Database has no transactions.** `beginTransaction`, `commitTransaction` and `rollbackTransaction` throw. Filter-based updates and deletes read the children, decide in Dart, then write them back; they are not atomic and a concurrent writer can interleave.
- **The Realtime document view skips non-map children.** Primitive, list and `null` children have no field structure, so they do not appear as documents.
- **Dialect limits.** Firestore has no server-side `LIKE`, regular expression, emptiness, existence, geo predicate or case-insensitive equality. `FirestoreDialect` throws `QueryDerivationException` for those operators instead of emitting a filter that would match the wrong documents.
- **Client isolation.** One client is not shared between isolates; a connection factory hands out one per lease.
- **Advisory pooling.** The Firebase connection factories do not apply back-pressure; treat `maxConnections` as sizing information.

## Testing

The tests use in-memory transports and never touch the network:

```sh
dart test
```

## Resources

| Resource | Link |
| --- | --- |
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Data docs | [jetleaf.hapnium.com/docs/data](https://jetleaf.hapnium.com/docs/data) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |
| Project builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |

## License

BSD 2-Clause License. See [LICENSE](LICENSE).
