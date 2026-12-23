---
title: Firebase driver
description: Firestore and Realtime Database transports, credentials, configuration and emulator setup for Jetleaf Data.
---

# Firebase driver

`jetleaf_data_firebase_driver` is the transport half of Jetleaf's Firebase
support. It implements the `FirestoreTransport` and `RealtimeTransport` seams
declared by `jetleaf_data_firebase` with real network calls: the Firebase Admin
SDK for Firestore, and REST plus the WebSocket wire protocol for the Realtime
Database. It also owns service-account loading, environment configuration,
endpoint derivation and Firebase error translation.

Use this page when you want a Jetleaf application to read and write a real
Firebase project or the Firebase emulator suite. The programming model
(entities, repositories, clients) belongs to the adapter; this page covers the
driver underneath it.

## What the driver is

The Firebase stack has three layers, and the driver is the bottom one:

```text
jetleaf_data_firebase_driver -> jetleaf_data_firebase -> jetleaf_data -> jetleaf_core
```

The adapter declares *what* a Firebase backend must do. The driver decides
*how* to reach it. Document mapping, query rendering and repository behavior
stay in `jetleaf_data_firebase`; the driver converts wire formats, builds
requests, authenticates them and translates failures.

It exposes these public types:

| Type | Role |
| --- | --- |
| `FirebaseCredentials` | Loads a service-account JSON document and mints OAuth 2 clients or tokens. |
| `FirebaseAccessTokenSupplier` | A function that returns a short-lived access token, or `null` for none. |
| `FirebaseDriverConfig` | Reads `FirebaseConfig` from a Jetleaf `Environment`. |
| `FirebaseDriverEndpoints` | An extension that derives Firestore and Realtime URLs and paths. |
| `FirestoreRestTransport` | The `FirestoreTransport` over the Firebase Admin SDK. |
| `FirestoreAdminTransport` | An alias for `FirestoreRestTransport`. |
| `RealtimeRestTransport` | The `RealtimeTransport` over REST and WebSocket. |
| `RealtimeChannelFactory` | The WebSocket opener, injectable for tests. |
| `FirebaseExceptionTranslator` | Maps Firebase failures to `DataAccessException` subtypes. |
| `FirebaseDriverAutoConfiguration` | Registers the package and the driver pods. |

The focused imports are `package:jetleaf_data_firebase_driver/firestore.dart`
for Firestore and `.../realtime.dart` for the Realtime Database. The main barrel
`jetleaf_data_firebase_driver.dart` exports everything, including credentials and
configuration.

## When to use it

Use the driver when all of these hold:

- Your data lives in Firestore or the Realtime Database, not a relational
  engine.
- You need real network access, not an in-memory double.
- You run on a server or CLI where `dart:io` and a service account are
  available. The Firebase Admin SDK is a server-side SDK.
- You accept the capability limits below, especially that Firestore query
  streaming is not supported.

Do not use it when:

- You need live Firestore query streams. The driver reports
  `supportsStreaming()` as `false`; poll instead.
- You need SQL, joins, server-side full-text search or `LIKE`/regular
  expression filtering.
- You need transactions on the Realtime Database. Its client rejects them.
- You only test repository logic. Use an in-memory transport from
  `jetleaf_data_firebase` instead of a network driver.
- You are writing a Flutter client application. The Admin SDK uses privileged
  credentials and bypasses security rules; it is not a client SDK.

## Package pairing

| Package | Supplies | Pull it in for |
| --- | --- | --- |
| `jetleaf_core` | Runtime, DI, annotations, `Environment`. | Every application. |
| `jetleaf_data` | Engine-neutral contracts, repositories, transactions. | Every data application. |
| `jetleaf_data_firebase` | Transport seams, clients, dialect, `FirebaseConfig`. | Firebase document operations. |
| `jetleaf_data_firebase_driver` | Firestore and Realtime transports, credentials, configuration, error translation. | A live Firebase connection. |
| `firebase_admin_sdk` / `google_cloud_firestore` | The Firestore Admin SDK and its Firestore client. | Only when you use their types directly. |
| `googleapis_auth` | Service-account OAuth 2 exchange. | Only when you implement a custom credentials pod. |
| `http` | REST requests for the Realtime Database and token exchange. | Only when you inject a client. |
| `web_socket_channel` | The Realtime Database WebSocket. | Only when you inject a channel factory. |

The driver declares the SDK and transport dependencies, so you normally list
only the Jetleaf packages.

## Installation

```yaml title="pubspec.yaml"
dependencies:
  jetleaf_data: ^2.4.0
  jetleaf_data_firebase: ^1.0.0
  jetleaf_data_firebase_driver: ^1.0.0
```

```sh
dart pub get
```

The driver requires Dart `^3.9.0`. Add only `jetleaf_data_firebase` when you
supply your own transport, for example an in-memory store in tests.

## Credentials

Firestore and the Realtime Database are Google APIs, so both transports
authenticate with an OAuth 2 access token minted from a service account. The
service-account JSON is the file Google Cloud downloads for a key of type
`service_account`; it contains `client_email`, `private_key` and `project_id`.

`FirebaseCredentials` is a value object around a `googleapis_auth`
`ServiceAccountCredentials`. Build it with one of these factories:

| Factory | Source |
| --- | --- |
| `FirebaseCredentials.fromFile(path)` | A service-account JSON file on disk. |
| `FirebaseCredentials.fromJson(json)` | A decoded map or a JSON string. |
| `FirebaseCredentials.fromJsonString(source)` | Raw JSON text. |
| `FirebaseCredentials.fromEnvironment(environment)` | The path in `GOOGLE_APPLICATION_CREDENTIALS` inside the map you pass. |

Construction performs no network I/O. Only `createAuthClient()` and
`obtainAccessCredentials()` do. `createAuthClient()` returns an auto-refreshing
HTTP client for long-lived processes; `obtainAccessCredentials(client)` performs
one exchange and returns a token with an expiry.

`FirebaseCredentials.fromEnvironment` reads only the map it is given. It never
falls back to `Platform.environment`, so pass `Platform.environment` yourself
when you want process variables.

The following application supplies credentials and a Firestore client as
pods, injects both into a service, and runs the service from the starter:

```dart title="lib/credentials_app.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

@JetleafApplicationStarter()
class CredentialsApplication implements CommandLineRunner {
  CredentialsApplication(this._tokens);

  final TokenService _tokens;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    print(await _tokens.describe());
  }
}

@Configuration()
class CredentialsConfig {
  @Pod()
  @Primary()
  FirebaseConfig firebaseConfig() => const FirebaseConfig(
        projectId: 'demo-project',
        credentialsPath: '/secrets/service-account.json',
      );

  @Pod()
  FirebaseCredentials firebaseCredentials(FirebaseConfig config) =>
      FirebaseCredentials.fromFile(config.getCredentialsPath()!);

  @Pod(destroyMethods: ['close'])
  FirestoreDatabaseClient firestoreClient(
    FirebaseConfig config,
    FirebaseCredentials credentials,
  ) =>
      FirestoreDatabaseClient(
        FirestoreRestTransport(config: config, credentials: credentials),
      );
}

@Service()
class TokenService {
  TokenService(this._credentials, this._firestore);

  final FirebaseCredentials _credentials;
  final FirestoreDatabaseClient _firestore;

  Future<String> describe() async {
    final client = await _credentials.createAuthClient();
    try {
      await _firestore.setDocument('heartbeats', 'driver', {
        'email': _credentials.clientEmail,
        'at': DateTime.now().toUtc().toIso8601String(),
      });
      return '${_credentials.clientEmail}: '
          '${client.credentials.accessToken.data}';
    } finally {
      client.close();
    }
  }
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/credentials_app.dart';

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(CredentialsApplication, args);
  await context?.close();
}
```

The `@Primary()` on the configuration pod matters when `firebase.project-id`
is also set: the driver auto-configuration then registers its own
`FirebaseConfig`, and the primary one wins injection.

### Scopes

`FirebaseCredentials.DEFAULT_SCOPES` requests three scopes:

| Constant | Scope |
| --- | --- |
| `FIRESTORE_SCOPE` | `https://www.googleapis.com/auth/datastore` |
| `DATABASE_SCOPE` | `https://www.googleapis.com/auth/firebase.database` |
| `CLOUD_PLATFORM_SCOPE` | `https://www.googleapis.com/auth/cloud-platform` |

Requesting all three keeps one client usable by both transports and by
administrative calls. Pass `scopes:` to narrow them when the application touches
only one store.

### Replacing the credentials pod

`FirebaseCredentials` is not final. You can subclass it to load credentials
from a secret manager, to use application default credentials, or to target an
emulator. Override `obtainAccessCredentials` and `createAuthClient` when the
token source differs from a service account, override `clientEmail` when the
identity is not the service account's email, and override the protected
`resolveServiceAccount()` when one computed account should feed every inherited
method.

A subclass must:

- pass a non-null service account to `super`;
- keep construction free of network I/O;
- throw Jetleaf exceptions rather than core Dart ones;
- preserve value semantics, overriding `equalizedProperties` when its identity
  is not described by the client email and project id.

:::warning

A service-account key grants administrative access to the whole project. Keep
it out of source control, load it from a secret store in production, and
remember that `FirebaseCredentials` equality uses the client email and project
id, not the private key.

:::

## Configuration

`FirebaseDriverConfig.from(environment)` reads a `FirebaseConfig` from a Jetleaf
`Environment`. Each setting is read from its canonical `firebase.*` property
first and falls back to the matching process variable, so an already configured
machine keeps working. Blank values are trimmed and treated as absent.

| Property | Environment fallback | Field | Default |
| --- | --- | --- | --- |
| `firebase.project-id` | `FIREBASE_PROJECT_ID` | `projectId` | `null` |
| `firebase.database-url` | `FIREBASE_DATABASE_URL` | `databaseUrl` | `null` |
| `firebase.credentials-path` | `GOOGLE_APPLICATION_CREDENTIALS` | `credentialsPath` | `null` |
| `firebase.firestore-emulator-host` | `FIRESTORE_EMULATOR_HOST` | `firestoreEmulatorHost` | `null` |
| `firebase.database-emulator-host` | `FIREBASE_DATABASE_EMULATOR_HOST` | `databaseEmulatorHost` | `null` |

Emulator hosts are `host:port` strings, for example `localhost:8080`. The URI
helpers validate them and throw `IllegalArgumentException` for malformed input.

`FirebaseConfig` validates nothing at construction. The driver validates when it
needs a value:

- `validateFirestore()` throws `IllegalArgumentException` when no project id is
  configured.
- `validateRealtime()` throws `IllegalArgumentException` when neither a database
  URL nor a project id is configured, or when the URL is not an absolute
  `http(s)`/`ws(s)` URL with a host.

### Derived endpoints

`FirebaseDriverEndpoints` is an extension on `FirebaseConfig`. It never mutates
the configuration; every getter derives a value or throws.

| Getter | Value |
| --- | --- |
| `usesFirestoreEmulator` | Whether a Firestore emulator host is configured. |
| `usesDatabaseEmulator` | Whether a Realtime Database emulator host is configured. |
| `firestoreRootUrl` | The Firestore emulator URI with a trailing `/`, otherwise `https://firestore.googleapis.com/`. |
| `documentsParent([databaseId])` | `projects/{project}/databases/{databaseId}/documents`; the database defaults to `(default)`. |
| `realtimeHost` | The host of `databaseUrl`, otherwise `{project}-default-rtdb.firebaseio.com`. |
| `realtimeNamespace` | The first label of `realtimeHost`, such as `demo-default-rtdb`. |
| `realtimeRestBaseUri` | The Realtime emulator URI, otherwise `https://{realtimeHost}`. |
| `realtimeWebSocketUri` | `realtimeRestBaseUri` with a `ws`/`wss` scheme. |

Emulator settings win over production hosts. The namespace is mainly needed by
emulators, which address a database by name rather than by host.

Reading the configuration from the container environment. This is a
standalone building block, not a complete application; the examples below show
it wired into a configuration pod:

```dart title="lib/firebase_config.dart"
import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

FirebaseConfig loadConfig() => FirebaseDriverConfig.from(GlobalEnvironment());
```

### Auto-configuration

`FirebaseDriverAutoConfiguration` is discovered through the package's
`resources/meta_config/resource_configure.yaml`. On construction it registers
the package name under the `data_firebase_driver` key with `DataPackageNames`,
so the Data family can resolve this driver's reflective types.

Its pods are conditional:

| Pod | Condition |
| --- | --- |
| `FirebaseConfig` | `firebase.project-id` is set. |
| `FirebaseCredentials` | The config exists, `firebase.credentials-path` is set, and no application pod of type `FirebaseCredentials` exists. |
| `FirestoreRestTransport` | The config exists and no application pod of that type exists. |
| `RealtimeRestTransport` | The config exists and no application pod of that type exists. |

The credentials pod backs off for any `FirebaseCredentials` pod, including a
subclass. Both transports receive the winning credentials pod, so replacing it
changes authentication for Firestore and Realtime together. Defining your own
transport pod, for example one with an authenticated `http.Client`, also
suppresses the default one.

The container reads settings from the Jetleaf `Environment`; the process
environment is never read directly by the pods. `FirebaseDriverConfig.from`
applies the environment-variable fallbacks when the environment contains them.

## Firestore Admin transport

`FirestoreRestTransport` implements `FirestoreTransport` on the Firebase Admin
SDK. `FirestoreAdminTransport` is a typedef for the same class; the historical
name says REST while the implementation now uses the SDK.

Each instance initializes its own `FirebaseApp` with a unique name
(`jetleaf-{projectId}-{n}`), takes the app's Firestore service, and closes that
app when the transport closes. Two transports therefore do not terminate each
other's clients.

Credentials are chosen in this order:

1. The `credentials` constructor argument, when supplied.
2. The service-account file named by `FirebaseConfig.credentialsPath`, loaded
   with `FirebaseCredentials.fromFile`.
3. Application default credentials.

A Firestore emulator host is passed to the SDK as its
`FIRESTORE_EMULATOR_HOST` environment override, so the emulator wins over the
production endpoint and bypasses credential negotiation.

Wire the client as a pod and inject it into a service. The starter and `main`
appear once on this page, in the credentials example, so they are omitted here.

```dart title="lib/firestore_feature.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

@Configuration()
class FirestoreConfig {
  @Pod()
  @Primary()
  FirebaseConfig firebaseConfig() => const FirebaseConfig(
        projectId: 'demo-project',
        credentialsPath: '/secrets/service-account.json',
      );

  @Pod()
  FirebaseCredentials firebaseCredentials(FirebaseConfig config) =>
      FirebaseCredentials.fromFile(config.getCredentialsPath()!);

  @Pod(destroyMethods: ['close'])
  FirestoreDatabaseClient firestoreClient(
    FirebaseConfig config,
    FirebaseCredentials credentials,
  ) =>
      FirestoreDatabaseClient(
        FirestoreRestTransport(config: config, credentials: credentials),
      );
}

@Service()
class UserService {
  UserService(this._firestore);

  final FirestoreDatabaseClient _firestore;

  Future<String> register(String name, int age) async {
    final saved = await _firestore.insertDocument(
      'users',
      {'name': name, 'age': age},
    );
    return saved[FirestoreDatabaseClient.DOCUMENT_ID_FIELD] as String;
  }

  Future<List<Map<String, Object?>>> adults() => _firestore.findDocuments(
        'users',
        {'age': {r'$gte': 18}},
        sort: {'age': -1},
        limit: 10,
      );
}
```

The client pod is registered with `destroyMethods: ['close']`, so the
container closes the transport when the application context shuts down. A
directly constructed client owns its transport by default; the pod here relies
on that and registers only the client.

### Supported filters

A `FirestoreQuery` filter maps a field to a literal (equality) or to an operator
map. The transport supports:

| Operator | Meaning |
| --- | --- |
| `$eq` | Equal; `$eq: null` becomes an `IS NULL` check. |
| `$ne` | Not equal; `$ne: null` becomes an `IS NOT NULL` check. |
| `$gt`, `$gte` | Greater than, greater than or equal. |
| `$lt`, `$lte` | Less than, less than or equal. |
| `$in`, `$nin` | Membership in a list; both require a `List` value. |
| `$array-contains` | The array field contains the value. |
| `$and`, `$or` | Top-level combinators taking a non-empty list of filter documents. |

Several field conditions in one filter document are combined with AND.
`$regex`, `$exists` and any other operator are rejected with
`UnsupportedOperationException` because Firestore cannot evaluate them.

Firestore also rejects some valid-looking combinations. `$nin`, `$ne` and range
filters require a matching `orderBy`, and a composite index may be required.
The SDK reports those failures; the driver translates them (see
[Error mapping](#error-mapping)).

### Supported updates

`updateDocument`, `updateDocuments` and their transaction equivalents accept
plain field values and three operators:

| Operator | Value | Effect |
| --- | --- | --- |
| `$set` | A field map. | Writes each field. |
| `$unset` | A list of field names or a map. | Deletes each field. |
| `$inc` | A map of numbers. | Applies a server-side increment transform. |

`$inc` uses Firestore field transforms, so the server applies it without a
read-modify-write race. Any other `$`-prefixed key is rejected with
`UnsupportedOperationException`.

### Document ids and returned maps

Returned documents carry their id under `_id`, the convention of
`FirestoreDatabaseClient.DOCUMENT_ID_FIELD`. The id is injected into results and
is not written into stored fields unless the caller supplied it. On insert, an
explicit `documentId` argument wins, then an `_id` already in the document, then
a generated 20-character id from `newDocumentId()`.

Collection paths must be a non-empty sequence of segments separated by `/`.
A document id must be non-empty and must not contain `/`. `getDocument` returns
`null` for a missing document, and deleting a missing document is not an error.

The `client` constructor parameter is retained only for compatibility with the
auto-configuration. The Admin SDK owns Firestore's HTTP stack, so the client is
not used for Firestore traffic; `close()` closes it only when `ownsClient` is
`true`. Passing `ownsClient: true` without a client throws
`IllegalArgumentException`.

## Realtime REST and WebSocket transport

`RealtimeRestTransport` implements `RealtimeTransport` with two channels:

- **REST** for `get`, `set`, `update`, `push` and `remove`. A path gets `.json`
  appended and is sent as `GET`, `PUT`, `PATCH`, `POST` or `DELETE`.
- **WebSocket** for `onValue` and `onChild`, over the Realtime Database wire
  protocol at `/.ws?v=5`.

Paths are relative to the database root and may be empty for the root. Leading,
trailing and duplicate slashes are normalized, so `users/ada`, `/users/ada` and
`users/ada/` address the same node. A REST response with an empty body, such as
`204 No Content`, is returned as `null`. A body that is not valid JSON becomes a
`DataAccessException`.

Authentication is optional at this layer, with this precedence:

1. An `accessToken` supplier, when given. It wins.
2. A `credentials` pod, which mints a token cached until one minute before it
   expires.
3. No token, which public security rules and emulators accept.

REST requests carry the token as the `auth` query parameter. The WebSocket sends
an `auth` frame with the token as `cred` after the server handshake. The token is
never placed in the socket URI, so it does not appear in URI logs.

For the Realtime Database, build the transport and client as pods and inject
the client into a service:

```dart title="lib/realtime_feature.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

@Configuration()
class RealtimeConfig {
  @Pod()
  @Primary()
  FirebaseConfig firebaseConfig() => const FirebaseConfig(
        projectId: 'demo-project',
        databaseUrl: 'https://demo-project-default-rtdb.firebaseio.com',
      );

  @Pod()
  FirebaseCredentials firebaseCredentials() =>
      FirebaseCredentials.fromFile('/secrets/service-account.json');

  @Pod(destroyMethods: ['close'])
  RealtimeRestTransport realtimeTransport(
    FirebaseConfig config,
    FirebaseCredentials credentials,
  ) =>
      RealtimeRestTransport(config: config, credentials: credentials);

  @Pod(destroyMethods: ['close'])
  RealtimeDatabaseClient realtimeClient(RealtimeRestTransport transport) =>
      RealtimeDatabaseClient(transport, ownsTransport: false);
}

@Service()
class PresenceService {
  PresenceService(this._realtime);

  final RealtimeDatabaseClient _realtime;

  Future<void> markOnline(String user, bool online) =>
      _realtime.set('presence/$user', {'online': online});

  Stream<RealtimeEvent> watch() => _realtime.onValue('presence');
}
```

The client is registered with `ownsTransport: false` because the transport is
its own pod with its own destroy method. Both are closed by the container, in
order, instead of the client closing the transport twice.

`set` replaces the node, `update` merges the given keys shallowly, `push`
appends under a generated chronologically ordered key, and `remove` deletes a
subtree. Passing `null` to `set` deletes the node.

`onValue` emits the whole subtree on connect and after every change; a removed
subtree arrives with a `null` value. `onChild` emits `added`, `changed` and
`removed` events for direct children. Listeners are cold streams: each
subscription opens its own WebSocket, and cancelling it sends an `unlisten`
request and closes the socket. Many concurrent listeners therefore mean many
sockets.

The transport's constructor accepts:

| Parameter | Default | Purpose |
| --- | --- | --- |
| `config` | Required. | Database URL, namespace and emulator settings. |
| `client` | A new `http.Client()`. | REST traffic; the transport owns and closes it only when it created it. |
| `accessToken` | `null`. | Token supplier, highest precedence. |
| `credentials` | `null`. | Token source when no supplier is given. |
| `translator` | `FirebaseExceptionTranslator()`. | Error translation. |
| `channelFactory` | `WebSocketChannel.connect`. | WebSocket opener, injectable for tests. |
| `connectTimeout` | 30 seconds. | Maximum time for the WebSocket handshake. |

## Connection lifecycle

Both transports follow the same lifecycle rules:

- A transport is usable until `close()` completes.
- `close()` is idempotent and terminal. Later operations throw
  `IllegalStateException`.
- Firestore closes its `FirebaseApp` (or its injected executor in test mode) and
  optionally its HTTP client. Realtime ends active listeners and closes the
  client only when it owns it.
- A transport is not shared between isolates. The adapter's connection
  factories hand out one client per lease; the driver's transports are the
  long-lived resources behind them.

Keep one transport per isolate and close it in a `finally` block. If you share a
transport between leases, let the owner close it, not each lease.

## Transactions and retries

Firestore supports transactions. `FirestoreRestTransport.supportsTransactions()`
returns `true`, and `beginTransaction()` returns a `FirestoreTransaction` whose
reads and writes run against one atomic unit.

The transaction is bridged onto the SDK's callback transaction. Firestore
requires that every read precedes every write, and the session buffers writes
until `commit()`. Exactly one of `commit()` or `rollback()` ends the transaction;
any operation afterwards throws `IllegalStateException`, including after a
failed commit. End it in a `finally` block.

:::caution

The SDK may retry a transaction on transient failures. Reads are delivered once,
from the first attempt, while writes are replayed on each attempt. Keep the work
inside a transaction free of side effects outside Firestore, or a retry can
repeat them.

:::

The Realtime Database has no transaction API in this driver. Its client's
`beginTransaction`, `commitTransaction` and `rollbackTransaction` throw
`UnsupportedOperationException`. Filter-based updates and deletes on the
Realtime document view read the children, decide in Dart, then write them back;
they are not atomic, and a concurrent writer can interleave.

Outside an explicit transaction, Firestore's filter-based `updateDocuments` and
`deleteDocuments` first run a query and then commit the resulting writes as one
batch. The batch is atomic, but the read that chose its documents is not, so a
concurrent writer can change the match set between the two steps.

The driver adds no retry policy of its own. Firestore retries inside the Admin
SDK. For application-level retries around `DataAccessException` subtypes, use
[Retry](../../ecosystem/retry.md).

## Error mapping

`FirebaseExceptionTranslator` converts transport failures into the Jetleaf Data
exception hierarchy. A `DataAccessException` passed in is returned unchanged,
and the original error is preserved as the cause.

| Failure | Jetleaf exception |
| --- | --- |
| HTTP 404, Firestore `notFound` | `EntityNotFoundException` |
| HTTP 409, Firestore `alreadyExists` | `DuplicateKeyException` |
| HTTP 412, Firestore `failedPrecondition` | `OptimisticLockException` |
| HTTP 429, Firestore `resourceExhausted` | `QueryTimeoutException` |
| HTTP 503, Firestore `unavailable` | `DataAccessResourceFailureException` |
| Other 4xx/5xx, other Firestore codes | `DataAccessException` |

Admin SDK errors are classified by their `service/code` string. Network
timeouts and deadline errors become `QueryTimeoutException`; other network
errors become `DataAccessResourceFailureException`; `already-exists` and
`duplicate` become `DuplicateKeyException`; `failed-precondition` becomes
`OptimisticLockException`; `not-found` and `no-app` become
`EntityNotFoundException`; everything else stays a `DataAccessException` with
its cause.

An `http.ClientException`, meaning a request never reached the service, maps to
`DataAccessResourceFailureException`. Errors that are not Firebase failures are
delegated to `DefaultDatabaseExceptionTranslator`.

In the Firestore transport, SDK argument, state and unsupported errors are also
normalized: `ArgumentError` becomes `IllegalArgumentException`, `StateError`
becomes `IllegalStateException`, and `UnsupportedError` becomes
`UnsupportedOperationException`.

## Streaming limits

Firestore query streaming is not supported. `FirestoreRestTransport` reports
`supportsStreaming()` as `false`, and `streamDocuments(query)` throws
`UnsupportedOperationException` with a message telling you to poll
`queryDocuments` instead.

Poll when you need change notification:

- Run `queryDocuments` on a timer and diff the `_id` sets yourself.
- Or use Jetleaf's [scheduling](../../ecosystem/scheduling.md) support to run
  the poll on an interval.
- Keep the query bounded with `limit`, `orderBy` and a filter on a timestamp
  field so each poll is cheap.

The Realtime Database is different: `onValue` and `onChild` are real WebSocket
streams. They are not query streams, though. You watch one path and receive the
whole subtree or child diffs; server-side filtering does not apply.

The Realtime wire protocol is undocumented and may change. The parser ignores
unknown frames and reacts only to the data actions it knows, but a protocol
change can still break listening.

## Emulator setup

The Firebase Emulator Suite runs Firestore and the Realtime Database locally.
Start it from a directory with a `firebase.json`:

```sh
firebase emulators:start --only firestore,database
```

Then point the driver at the emulator ports. You do not need a service account:
the Firestore emulator bypasses credential negotiation, and the database
emulator accepts unauthenticated requests under its default open rules. If you
install rules that require authentication, supply credentials or an
`accessToken` supplier.

Point both clients at the emulator ports by building the configuration and
clients as pods, then inject them into a service:

```dart title="lib/emulator_feature.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

@Configuration()
class EmulatorConfig {
  @Pod()
  @Primary()
  FirebaseConfig firebaseConfig() => const FirebaseConfig(
        projectId: 'demo',
        firestoreEmulatorHost: 'localhost:8080',
        databaseEmulatorHost: 'localhost:9000',
      );

  @Pod(destroyMethods: ['close'])
  FirestoreDatabaseClient firestoreClient(FirebaseConfig config) =>
      FirestoreDatabaseClient(FirestoreRestTransport(config: config));

  @Pod(destroyMethods: ['close'])
  RealtimeDatabaseClient realtimeClient(FirebaseConfig config) =>
      RealtimeDatabaseClient(RealtimeRestTransport(config: config));
}

@Service()
class EmulatorCheckService {
  EmulatorCheckService(this._firestore, this._realtime);

  final FirestoreDatabaseClient _firestore;
  final RealtimeDatabaseClient _realtime;

  Future<void> seed() async {
    await _firestore.setDocument('users', 'ada', {'name': 'Ada'});
    await _realtime.set('presence/ada', {'online': true});
  }

  Future<String> readBack() async {
    final user = await _firestore.getDocument('users', 'ada');
    final presence = await _realtime.get('presence/ada');
    return 'user=$user presence=$presence';
  }
}
```

The Realtime emulator requests carry a `ns` query parameter derived from the
project id, such as `demo-default-rtdb`, because emulators address databases by
name. When you set `databaseUrl`, its host supplies the namespace instead.

## Capabilities and limitations

| Capability | Firestore | Realtime Database |
| --- | --- | --- |
| SQL statements | No | No |
| Document operations | Yes | Yes, through the document view |
| Server-side filtering and ordering | Yes | No; the document view filters in Dart |
| Query streaming | No | `onValue`/`onChild` path streams only |
| Transactions | Yes | No |
| Count aggregation | Yes | Not exposed by the transport seam |
| Multi-path update | No | Yes, through `update` keys containing `/` |
| Optimistic concurrency | Through Firestore preconditions and transactions | None |

Other limits to design around:

- **Subcollections survive deletes.** Deleting a Firestore document does not
  delete its subcollections.
- **No SQL surface.** Firestore has no SQL, joins, `LIKE`, regular expressions
  or full-text search, and this driver exposes only count aggregation. The
  Realtime Database has none of these either.
- **Realtime filter writes are not atomic.** They read then write in Dart.
- **The Realtime document view skips non-map children.** Primitive, list and
  `null` children have no field structure, so they do not appear as documents.
- **The Realtime WebSocket protocol is undocumented.** See the streaming
  section above.
- **Firestore document ids are strings.** There is no integer last-insert id.
- **A service-account key is an admin credential.** It bypasses security rules.
- **One transport per isolate.** Do not share a transport across isolates.

## Testing with emulators and fakes

The driver's own test suite runs offline:

```sh
dart test
```

It uses an in-memory executor fake for Firestore, a mock HTTP client and an
in-memory `WebSocketChannel` for Realtime, and a fake service-account fixture
with a throwaway RSA key for credentials.

For your application tests:

- **Firestore**: use the emulator, or implement `FirestoreTransport` from
  `jetleaf_data_firebase` with an in-memory store and hand it to
  `FirestoreDatabaseClient`. The driver also has a `@visibleForTesting`
  `FirestoreRestTransport.withExecutor` constructor for its own executor seam,
  but `FirestoreExecutor` lives under `lib/src` and is not public API.
- **Realtime**: inject an `http.Client` such as `MockClient` for REST, and a
  `channelFactory` returning an in-memory `WebSocketChannel` for listeners.
- **Credentials**: build them with `FirebaseCredentials.fromJsonString` from a
  fixture, or subclass and override `obtainAccessCredentials` to return a fake
  token without a network call.
- **Configuration**: construct `FirebaseConfig` directly, or pass a
  `MapPropertySource` to a `GlobalEnvironment` in a test so process variables
  cannot change the result.

Running repository tests against the emulator keeps Firestore's real query
semantics, which an in-memory fake may not reproduce.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `IllegalArgumentException: A Firestore connection needs a project id` | No project id in the configuration. | Set `firebase.project-id` or `FIREBASE_PROJECT_ID`. |
| `IllegalArgumentException: Cannot read the service-account file` | Wrong path, missing file or unreadable permissions. | Fix the path or mount the secret. |
| `IllegalArgumentException: Invalid firestore emulator host` | The emulator host is not `host:port`. | Use a value such as `localhost:8080`. |
| Permission denied from Firestore | The service account lacks IAM permissions, or a token has the wrong scopes. | Grant the Firestore role, or use the default scopes. |
| Realtime listener ends with `DataAccessException` saying the listener was cancelled | Security rules deny read at that path. | Grant read, or send a token through `accessToken`/`credentials`. |
| Realtime listener ends with an authentication failure | The token is invalid or expired. | Supply a fresh token supplier or valid credentials. |
| WebSocket handshake times out | Emulator or database is not reachable, or a proxy blocks it. | Check the host and port, and raise `connectTimeout` if the network is slow. |
| `UnsupportedOperationException` from `streamDocuments` | Firestore streaming is not supported by this driver. | Poll `queryDocuments`. |
| `UnsupportedOperationException` for `$regex` or `$exists` | Firestore cannot evaluate the operator. | Rewrite the query with a supported operator. |
| Firestore rejects a query with `failedPrecondition`, surfaced as `OptimisticLockException` | Often a missing composite index or an invalid filter/`orderBy` combination, not a version conflict. | Inspect the message and cause, add the index, or add the required `orderBy`. |
| `DuplicateKeyException` on insert | A document with that id already exists. | Use `setDocument`/`updateDocument`, or generate a new id. |
| `IllegalArgumentException` for a document id | The id is empty or contains `/`. | Use a non-empty id without slashes. |
| `IllegalStateException` after an operation | The transport or transaction was already closed, committed or rolled back. | Create a new transport, or end each transaction exactly once. |
| Emulator connection refused | The emulator is not running or the port is wrong. | Start `firebase emulators:start`, and match the configured ports. |

For the adapter's client and dialect behavior, read [Firebase](./firebase.md).
For the surrounding data model, read [Data overview](../overview.md),
[Dialects](../dialects.md), [Data configuration](../configuration.md) and
[Data exceptions](../errors.md). The driver list is in [Drivers](./index.md),
and configuration properties are collected in the
[configuration properties reference](../../reference/configuration-properties.md).
