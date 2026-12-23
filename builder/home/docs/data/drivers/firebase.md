---
title: Firebase
description: Use Firestore and Realtime Database with Jetleaf Data through the transport adapter, its clients, dialect and configuration.
---

# Firebase

`jetleaf_data_firebase` connects Jetleaf Data to two Firebase databases:
Firestore, a document store, and the Realtime Database, a single JSON tree.
The package defines the transport seams, the clients that map Jetleaf
operations onto them, the Firestore dialect and the Firebase configuration
value. It contains no network code, so you can run it against in-memory
transports in tests and against the real services in production.

This page explains what the adapter owns, how to choose between the two
databases, how to install and configure it, and which capabilities you lose
compared with a relational database.

## What the adapter is

The adapter is one layer in a three-package stack:

- `jetleaf_data_firebase` (this package) owns the transport interfaces,
  `FirestoreDatabaseClient`, `RealtimeDatabaseClient`, the connection
  factories, `FirestoreDialect`, `FirebaseConfig` and
  `FirebaseAutoConfiguration`.
- `jetleaf_data_firebase_driver` implements the transport interfaces with the
  Firebase Admin SDK for Firestore and REST plus WebSocket for the Realtime
  Database, and translates Firebase errors.
- `jetleaf_data` and `jetleaf_core` supply `DatabaseClient`,
  `DocumentCapableClient`, document dialects, entity metadata and the
  exception hierarchy.

The dependency direction is one way:

```text
jetleaf_data_firebase_driver -> jetleaf_data_firebase -> jetleaf_data -> jetleaf_core
```

An application can therefore use the adapter with its own transport, and the
adapter never depends on the driver.

## Firestore or Realtime Database

Both are `DocumentCapableClient`s in Jetleaf, but they store data very
differently. Choose by the shape of the data and the kind of access you need.

| Question | Firestore | Realtime Database |
| --- | --- | --- |
| Data model | Collections of documents, with nested subcollections | One JSON tree addressed by path |
| Reads | Filter, order, limit and offset through `FirestoreQuery` | Path reads; the document view filters in Dart |
| Live updates | `streamDocuments` when the transport supports it | `onValue` and `onChild` streams |
| Writes | Per document, plus filter-based update and delete | `set`, `update`, `push`, `remove`; filter writes read then write |
| Transactions | Optional, transport dependent | Not exposed by the client |
| Good fit | Structured records, several collections, queries with filters and ordering | A small tree, presence, feeds, counters, values you watch live |
| Poor fit | Deep relational joins, SQL, full-text search | Large collections that need server-side filtering |

Use Firestore when your data is a set of documents you query by field, when you
want subcollections, or when you need the optional transaction support. Use the
Realtime Database when the data is naturally one tree, when a path is enough to
address it, or when you want every connected listener to receive the whole
subtree after each change.

Do not reach for either when you need SQL, joins, aggregations beyond a count,
savepoints or server-side full-text search. A relational engine through
`jetleaf_data_sql` is the better base for those, and the adapter does not
pretend to provide them.

## How the two databases map to Jetleaf

`FirestoreDatabaseClient` implements `DatabaseClient` and
`DocumentCapableClient`. A collection is a collection path, a document is a
field map, and `_id` carries the document id. Ids live in the document path in
Firestore, so the transport adds `_id` to returned maps.
`FirestoreDatabaseClient.DOCUMENT_ID_FIELD` is `_id`.

`RealtimeDatabaseClient` also implements both interfaces, but the primary API
is path based: `get`, `set`, `update`, `push`, `remove`, `onValue` and
`onChild`. Its document view treats a collection name as a tree path and each
map-valued child as a document, with the child key exposed as `_id`. The client
adds `_id` on read and strips it before every write, so the tree never stores
the synthetic id. Primitive, list and `null` children are skipped because they
have no field structure.

Paths are normalized. Leading, trailing and duplicate `/` are ignored, so
`users/ada`, `/users/ada` and `users/ada/` address the same node. The empty
path and `/` address the root.

## Install

Add Jetleaf, the adapter and, when you want the real REST transports, the
driver:

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.5
  jetleaf_data: ^2.4.0
  jetleaf_data_firebase: ^1.0.0
  jetleaf_data_firebase_driver: ^1.0.0
```

```sh
dart pub get
```

Add only `jetleaf_data_firebase` when you supply your own transport, for
example an in-memory store in tests.

## Configure

`FirebaseConfig` is an immutable value with five optional fields. It validates
nothing at construction and performs no I/O.

| Field | Property | Used by |
| --- | --- | --- |
| `projectId` | `firebase.project-id` | Firestore, credential lookup |
| `databaseUrl` | `firebase.database-url` | Realtime Database |
| `credentialsPath` | `firebase.credentials-path` | The driver's credentials |
| `firestoreEmulatorHost` | `firebase.firestore-emulator-host` | Firestore emulator |
| `databaseEmulatorHost` | `firebase.database-emulator-host` | Realtime Database emulator |

Firestore needs only a project id, and the Realtime Database needs only a
database URL. `isConfigured()` is the conservative check that requires both;
`hasProjectId()` and `hasDatabaseUrl()` let a single-service application check
only what it uses. Blank strings count as absent for the `has...` predicates
but are returned verbatim by the getters.

```yaml title="resources/application.yaml"
firebase:
  project-id: demo-project
  database-url: https://demo-project-default-rtdb.firebaseio.com
  credentials-path: /secrets/service-account.json
```

The driver reads those properties and falls back to the standard environment
variables `FIREBASE_PROJECT_ID`, `FIREBASE_DATABASE_URL`,
`GOOGLE_APPLICATION_CREDENTIALS`, `FIRESTORE_EMULATOR_HOST` and
`FIREBASE_DATABASE_EMULATOR_HOST`. Blank values become `null`.

A configuration class provides the value, and a small service consumes it:

```dart title="lib/firebase_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

@Configuration()
@EnableAutoConfiguration(exclude: [ClassType<FirebaseDriverAutoConfiguration>()])
class FirebaseDataConfig {
  @Pod()
  FirebaseConfig firebaseConfig(Environment environment) =>
      FirebaseDriverConfig.from(environment);
}

@Service()
class FirebaseStatusService {
  FirebaseStatusService(this._config);

  final FirebaseConfig _config;

  bool get isConfigured => _config.isConfigured();

  Uri? get firestoreEmulator => _config.getFirestoreEmulatorUri();
}
```

The `exclude` keeps the driver's auto-configuration from declaring a second
`FirebaseConfig` when `firebase.project-id` is set; this configuration
declares it itself. If you prefer the driver's wiring, drop the pod and inject
the configuration it registers.

The application starter and entry point are shown once. Every snippet after
this one adds pods or classes to the same application.

```dart title="lib/application.dart"
import 'package:jetleaf/jetleaf.dart';

@JetleafApplicationStarter()
class MyApplication {}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/application.dart';

@JetleafEntry()
Future<void> main(List<String> args) async {
  await JetleafApplication.run(MyApplication(), args);
}
```

`getDatabaseUri()` parses the database URL and returns `null` instead of
throwing when it is absent or invalid. `getFirestoreEmulatorUri()` and
`getDatabaseEmulatorUri()` are stricter: they validate a `host:port` string and
throw `IllegalArgumentException` for malformed input. The driver is expected to
reject a bad URL with a Jetleaf exception before opening a transport.

`FirebaseAutoConfiguration` is discovered through
`resources/meta_config/resource_configure.yaml`. Its constructor registers the
package name with `DataPackageNames` under the `data_firebase` key; it creates
no transports. The driver's own auto-configuration provides `FirebaseConfig`,
credentials and transport pods when you do not exclude it, and the dialect and
client pods remain yours to register.

## Set up a Firestore client

The adapter ships no transport, so an application either constructs one from
the driver or supplies its own. Register the client as a pod and inject it where
you need it:

```dart title="lib/user_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

@Configuration()
class FirestoreDataConfig {
  @Pod()
  FirestoreDatabaseClient firestoreClient(FirebaseConfig config) =>
      FirestoreDatabaseClient(FirestoreRestTransport(config: config));
}

@Service()
class UserService {
  UserService(this._firestore);

  final FirestoreDatabaseClient _firestore;

  Future<List<Map<String, Object?>>> createAndFindAdults() async {
    final saved = await _firestore.insertDocument(
      'users',
      {'name': 'Ada', 'age': 36},
    );
    final id = saved[FirestoreDatabaseClient.DOCUMENT_ID_FIELD] as String;

    final adults = await _firestore.findDocuments(
      'users',
      {'age': {r'$gte': 18}},
      sort: {'age': -1},
      limit: 20,
    );

    await _firestore.updateDocuments(
      'users',
      {'name': 'Ada'},
      {r'$set': {'verified': true}},
    );

    print('$id: ${adults.length} adults');
    return adults;
  }
}
```

A directly constructed client owns its transport by default
(`ownsTransport: true`), so `client.close()` also closes the transport.

The filter shape is a field mapped to a literal for equality or to an operator
map such as `$gte`. An empty filter matches every document. `findDocuments`
accepts `sort`, `limit` and `skip`, and converts them to a `FirestoreQuery`.

Id-addressed methods are also available: `getDocument`, `setDocument`,
`updateDocument` and `deleteDocument`. `setDocument` replaces the document
unless you pass `merge: true`. `insertDocument` returns the stored map with
`_id` set.

## Set up a Realtime Database client

The Realtime Database follows the same shape. The service exposes a stream and
the path writes:

```dart title="lib/presence_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

@Configuration()
class RealtimeDataConfig {
  @Pod()
  RealtimeDatabaseClient realtimeClient(FirebaseConfig config) =>
      RealtimeDatabaseClient(RealtimeRestTransport(config: config));
}

@Service()
class PresenceService {
  PresenceService(this._realtime);

  final RealtimeDatabaseClient _realtime;

  Stream<RealtimeEvent> watch() => _realtime.onValue('presence');

  Future<void> markOnline(bool online) async {
    await _realtime.set('presence/ada', {'online': online});
    await _realtime.update('presence/ada', {'online': !online});
    await _realtime.push('presence', {'online': online});
  }
}
```

`set` replaces the node, `update` merges the given keys shallowly, and `push`
appends under a generated child key that sorts chronologically with its
siblings. Passing `null` to `set` deletes the node, which is how the Realtime
Database expresses removal through a write. `remove` deletes a subtree, and
removing a missing path is not an error.

`onValue` emits the whole subtree as a `RealtimeEvent` on connect and after
every change; a removed subtree arrives with a `null` value. `onChild` emits
`RealtimeChildEvent`s of type `added`, `changed` or `removed` for direct
children, with the parent path in `getPath()`, the child key in `getKey()` and
the full address in `getChildPath()`.

## Use the document view on the Realtime Database

The document methods let repository-style code work against the tree. Add this
service beside the Realtime client:

```dart title="lib/presence_directory.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';

@Service()
class PresenceDirectory {
  PresenceDirectory(this._client);

  final RealtimeDatabaseClient _client;

  Future<List<Map<String, Object?>>> online() {
    return _client.findDocuments('presence', {'online': true});
  }

  Future<void> markOnline(String user) {
    return _client.set('presence/$user', {'online': true});
  }
}
```

`findDocuments` reads the children of the path, keeps the map-valued ones,
applies the filter in Dart, then sorts and pages the result. The filter
understands equality plus `$eq`, `$ne`, `$gt`, `$gte`, `$lt`, `$lte`, `$in`,
`$nin`, `$exists`, `$regex` with `$options` and `$not`. Dotted keys address
nested fields.

## A repository flow

Repositories go through the same runtime as any other engine. The application
registers the Firestore dialect and a database client as pods, and the
repository runtime renders and executes the query.

```dart title="lib/user.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  String? id;

  @Column()
  String name = '';

  @Column()
  int age = 0;
}
```

```dart title="lib/user_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

import 'user.dart';

@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, String> {
  Future<List<User>> findByAgeGreaterThanEqual(int age);

  Future<User?> findByName(String name);

  Future<int> countByAgeLessThan(int age);
}
```

The client pod comes from the Firestore section. Register the matching dialect
and inject the repository into a service:

```dart title="lib/user_wiring.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_firebase/firebase.dart';

import 'user.dart';
import 'user_repository.dart';

@Configuration()
class UserRepositoryConfig {
  @Pod()
  DatabaseDialect firestoreDialect() => const FirestoreDialect();
}

@Service()
class UserService {
  UserService(this._users);

  final UserRepository _users;

  Future<List<User>> adults() => _users.findByAgeGreaterThanEqual(18);

  Future<User?> byName(String name) => _users.findByName(name);

  Future<int> minors() => _users.countByAgeLessThan(18);
}
```

The dialect is not optional. As with every Jetleaf data package, the
repository factory falls back to `SqliteDialect` when no `DatabaseDialect` pod
exists, which would silently render SQL for a Firestore client. Register
`FirestoreDialect` explicitly and run `jl build` so the repository contract is
generated.

`FirestoreDialect` renders a filter document, not SQL. Its `renderQuery`
returns the filter in `RenderedQuery.getDocument()`; the string in `getSql()` is
a human-readable diagnostic. It supports equality, inequality, ranges,
`between`, `in`/`notIn`, null and boolean tests, and `$or` disjunctions. It
throws `QueryDerivationException` for operators Firestore cannot express
server-side, such as `LIKE`, regular expressions, emptiness, existence and
case-insensitive equality, instead of emitting a filter that would match the
wrong documents.

`FirestoreDialectContributor` registers the dialect under the names
`firestore` and `firebase` and adds a URL pattern matching `firestore`, for code
that selects a dialect from a connection string. Registering the dialect as a
pod is enough for the repository runtime; the contributor is for a
`ConfigurableDialectRegistry`. See [Dialects](../dialects.md) for the rendering
model.

## Transactions

Firestore transactions are optional and depend on the transport. The driver
implements them; an in-memory fake may not. `beginTransaction` throws
`UnsupportedOperationException` when `supportsTransactions()` is `false`.

Inject the Firestore client into a service and keep the transaction inside one
method:

```dart title="lib/account_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';

@Service()
class AccountService {
  AccountService(this._firestore);

  final FirestoreDatabaseClient _firestore;

  Future<void> transfer(String from, String to, int cents) async {
    await _firestore.beginTransaction();
    try {
      final sender = await _firestore.getDocument('accounts', from);
      final receiver = await _firestore.getDocument('accounts', to);
      if (sender == null || receiver == null) {
        throw StateError('account missing');
      }

      await _firestore.updateDocument(
        'accounts',
        from,
        {r'$inc': {'balance': -cents}},
      );
      await _firestore.updateDocument(
        'accounts',
        to,
        {r'$inc': {'balance': cents}},
      );

      await _firestore.commitTransaction();
    } on Object {
      if (_firestore.isInTransaction()) {
        await _firestore.rollbackTransaction();
      }
      rethrow;
    }
  }
}
```

While a transaction is open, every document operation on that client runs
inside it, so the call sites do not change. `isInTransaction()` reports the
state, and `commitTransaction` or `rollbackTransaction` ends it.

There is no read-only hint, no isolation level and no savepoint: `setReadOnly`,
`setIsolationLevel`, `createSavepoint`, `rollbackToSavepoint` and
`releaseSavepoint` all throw `UnsupportedOperationException`. Streaming is
rejected while a transaction is active. The Realtime Database client rejects
all transaction methods because its transport seam has no transaction API.

## Connection factories

`FirestoreConnectionFactory` and `RealtimeConnectionFactory` lease clients
over one shared transport. This is a focused leasing building block: in an
application, register the factory as a pod beside the transport and close the
factory with the context.

```dart title="lib/leasing.dart"
import 'package:jetleaf_data_firebase/firebase.dart';

Future<void> lease(FirestoreTransport transport) async {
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

A lease wraps a fresh client with `ownsTransport: false`, so closing the lease
releases the client without closing the shared transport. Closing the factory
closes the transport. `maxConnections` is advisory: the factory reports it
through `getMaxConnections()` but does not queue callers. Its default is `1`,
and `null` means unbounded; a value that is not positive throws
`IllegalArgumentException`. A `PooledConnection` forwards the `DatabaseClient`
document methods but not the id-addressed Firestore methods; use
`getDelegate()` for those.

## Error translation

Both clients wrap transport calls. A Jetleaf `RuntimeException` is rethrown
unchanged, any other `Exception` is passed to `DatabaseExceptionTranslator`,
and a Dart `Error` propagates because it signals a programming mistake. The
same rule applies to stream errors.

The default translator uses conservative message heuristics: it passes
`DataAccessException` through, maps timeouts to `QueryTimeoutException`, and
recognizes common duplicate-key, grammar, locking and connection messages. The
Firebase driver supplies a translator that understands HTTP statuses and
Firestore error codes, so in production you see precise subtypes such as
`EntityNotFoundException`, `DuplicateKeyException`, `OptimisticLockException`
or `QueryTimeoutException`. Branch on the type, never on the message.

Client-level failures have their own types: an operation after `close()` throws
`IllegalStateException`, and an unsupported capability throws
`UnsupportedOperationException` with the reason. See
[Data exceptions](../errors.md) for the hierarchy.

## Capabilities and limitations

| Capability | Firestore client | Realtime Database client |
| --- | --- | --- |
| SQL (`query`, `execute`, `openCursor`) | No | No |
| Document operations | Yes | Yes, over map children |
| Streaming | Transport dependent | Yes, `onValue` and `onChild` |
| Transactions | Transport dependent | No |
| Isolation levels | No | No |
| Savepoints | No | No |
| Integer insert id | No | No |
| Filter-based update and delete | Transport | Read then write, not atomic |

The important caveats:

- **No SQL.** `supportsSql()` is `false` and SQL methods throw. Firestore and
  the Realtime Database are document or tree stores, not relational engines.
- **No isolation or savepoints.** Both clients report no isolation levels and
  no savepoints, and the matching methods throw.
- **Streaming and transactions depend on the transport.** Firestore streaming
  and transactions exist only when the transport implements them. The REST
  driver does not implement Firestore streaming, so poll `queryDocuments`
  there; the Realtime `onValue` and `onChild` streams are part of its seam.
- **Realtime filter writes are not atomic.** `updateDocuments` and
  `deleteDocuments` read the children, decide in Dart, then write each one
  back. A concurrent writer can interleave between those steps.
- **Deleting a document leaves its subcollections.** Firestore deletes only
  the document; nested subcollections must be deleted separately.
- **The Realtime document view skips non-map children.** Primitives, lists and
  `null` have no field structure, so they are not documents.
- **The dialect is narrower than the filter runtime.** The in-memory transport
  and the Realtime client can evaluate more operators than Firestore supports
  server-side, but `FirestoreDialect` never emits them.
- **Pooling is advisory.** The factories do not apply back-pressure, so treat
  `maxConnections` as sizing information, not a hard limit.
- **One client is not shared between isolates.** A connection factory hands
  out one per lease.

:::warning
Deleting a Firestore document does not delete its subcollections. If a user
document has an `orders` subcollection, the orders remain readable after the
user is gone. Delete subcollections explicitly, or design the data so a
document owns everything under it.
:::

:::warning
The Realtime Database has no transaction on this client. Two concurrent
`updateDocuments` calls can read the same children and overwrite each other.
For counters or state that several writers share, keep one writer per path or
use a Firebase operation that is atomic on the server.
:::

## Testing with fakes

Both clients take a transport, and the transports are plain interfaces, so a
test can inject an in-memory implementation. The package's own test suite uses
`InMemoryFirestoreTransport` and `InMemoryRealtimeTransport`; the example
ships similar ones inside `example/main.dart`. Neither is exported for
applications, so write a fake in your own test code.

This focused unit test exercises `UserService` from the Firestore section; it
is not an application entry point. A fake only needs the members the test
uses. Declaring `noSuchMethod` lets you implement the rest of the interface
without writing every method:

```dart title="test/user_service_test.dart"
import 'package:jetleaf_data_firebase/firestore.dart';
import 'package:my_app/user_service.dart';
import 'package:test/test.dart';

final class FakeFirestoreTransport implements FirestoreTransport {
  final List<Map<String, Object?>> writes = [];

  @override
  String newDocumentId() => 'test-1';

  @override
  Future<Map<String, Object?>> insertDocument(
    String collectionPath,
    Map<String, Object?> document, {
    String? documentId,
  }) async {
    final stored = {...document, '_id': documentId ?? newDocumentId()};
    writes.add(stored);
    return stored;
  }

  @override
  Future<List<Map<String, Object?>>> queryDocuments(FirestoreQuery query) async {
    return const [];
  }

  @override
  Future<int> updateDocuments(
    String collectionPath,
    Map<String, Object?> filter,
    Map<String, Object?> update, {
    int? limit,
  }) async {
    return 0;
  }

  @override
  Future<void> close() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('the service inserts a user', () async {
    final transport = FakeFirestoreTransport();
    final client = FirestoreDatabaseClient(transport);
    addTearDown(client.close);

    await UserService(client).createAndFindAdults();

    expect(transport.writes.single['name'], 'Ada');
  });
}
```

To exercise error translation, make a fake read throw a plain `Exception` and
expect a `DataAccessException`. To exercise transactions, implement
`supportsTransactions()` and `beginTransaction()` in the fake; otherwise the
client correctly rejects them.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `UnsupportedOperationException` on `beginTransaction` | The transport does not support transactions | Use a transaction-capable transport, or do without |
| `streamDocuments` throws | The transport does not support streaming | The REST driver does not stream Firestore; poll `queryDocuments` |
| Repository builds SQL for a Firestore client | No `DatabaseDialect` pod, so `SqliteDialect` is used | Register `FirestoreDialect` |
| Query returns nothing | Wrong collection path or field name | Check `@Table` and `@Column` against stored keys |
| `QueryDerivationException` | The query uses an operator Firestore cannot express | Filter in Dart or store a normalized field |
| Realtime `findDocuments` misses entries | Children are primitives, lists or `null` | Store map-valued documents, or read the path directly |
| Realtime update or delete lost a write | Filter writes are not atomic | Serialize writers per path |
| Document still has data after delete | Firestore keeps subcollections | Delete subcollections explicitly |
| `IllegalStateException` after close | The client or factory was closed | Create a new client or lease |
| Emulator not used | Host missing or not `host:port` | Set the property and check the URI helper |
| Credentials error | No credentials path and no application default credentials | Set `firebase.credentials-path` or the standard variable |

## Related pages

The [Firebase driver](./firebase_driver.md) page covers the REST transports,
credentials and endpoint derivation. For the surrounding model, read
[Drivers](./index.md), [Transactions](../transactions.md),
[Queries](../queries.md), [Dialects](../dialects.md),
[Repositories](../repositories.md) and [Data configuration](../configuration.md).
