# jetleaf_data_firebase_driver

Firebase transport driver for Jetleaf Data: Firestore through the Firebase Admin SDK and Realtime Database over REST plus the WebSocket wire protocol.

[![pub package](https://img.shields.io/badge/version-1.0.0-blue)](https://pub.dev/packages/jetleaf_data_firebase_driver)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](#license)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)

---

## Overview

`jetleaf_data_firebase` is the adapter package: it owns the transport interfaces (`FirestoreTransport`, `FirestoreTransaction`, `RealtimeTransport`), the `DatabaseClient` implementations, the Firestore dialect and the `FirebaseConfig` value object. This package implements those interfaces with real network calls:

```text
jetleaf_data_firebase_driver -> jetleaf_data_firebase -> jetleaf_data -> jetleaf_core
```

No adapter logic is duplicated here. Document mapping, query rendering and repository behavior stay in `jetleaf_data_firebase`; this package converts wire formats, builds requests and translates errors.

## Features

- **Credentials** — `FirebaseCredentials` loads a service-account JSON from a path, a string or an explicit environment map, and builds auto-refreshing OAuth clients with Firestore, Realtime Database and Cloud Platform scopes. It is an extensible pod: the driver registers a default one and an application can replace it with a subclass.
- **Configuration** — `FirebaseDriverConfig.from(Environment)` reads the `firebase.*` properties with fallbacks to the standard environment variables, and the `FirebaseDriverEndpoints` extension derives root URLs, document paths and the Realtime namespace.
- **Firestore** — `FirestoreRestTransport` implements every `FirestoreTransport` method on the Firebase Admin SDK: document CRUD, filter operators, ordering, limit/offset, count aggregations and transactions. `FirestoreAdminTransport` is an alias for the same type.
- **Realtime Database** — `RealtimeRestTransport` implements `RealtimeTransport` with REST CRUD and `onValue`/`onChild` streams over WebSocket.
- **Errors** — `FirebaseExceptionTranslator` maps HTTP statuses and Firestore error codes to `DataAccessException` subtypes.
- **Auto-configuration** — `FirebaseDriverAutoConfiguration` registers the package and provides the config, credentials and transport pods.

## Installation

```yaml
dependencies:
  jetleaf_data_firebase: ^1.0.0
  jetleaf_data_firebase_driver: ^1.0.0
```

```sh
dart pub get
```

## Quick start

```dart
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/firestore.dart';

Future<void> main() async {
  final config = FirebaseConfig(
    projectId: 'demo-project',
    credentialsPath: '/secrets/service-account.json',
  );

  final transport = FirestoreRestTransport(config: config);
  try {
    final client = FirestoreDatabaseClient(transport);
    final stored = await client.insertDocument('users', {'name': 'Ada'});
    final adults = await client.findDocuments(
      'users',
      {'age': {r'$gte': 18}},
      sort: {'age': -1},
      limit: 10,
    );
    print([stored, adults]);
  } finally {
    await transport.close();
  }
}
```

## Core concepts

### Credentials

`FirebaseCredentials` is a value object around a `googleapis_auth` service account. Build it with `fromFile`, `fromJson`, `fromJsonString` or `fromEnvironment`, then call `createAuthClient()` for an auto-refreshing client or `obtainAccessCredentials()` for a single token. Construction performs no I/O; only those two methods do.

`fromEnvironment(map)` reads only the map it is given and never falls back to `Platform.environment`. `DEFAULT_SCOPES` requests Firestore (`datastore`), Realtime Database (`firebase.database`) and `cloud-platform`; pass `scopes:` to narrow them.

### Configuration and endpoints

`FirebaseDriverConfig.from(environment)` fills a `FirebaseConfig` from `firebase.project-id`, `firebase.database-url`, `firebase.credentials-path`, `firebase.firestore-emulator-host` and `firebase.database-emulator-host`, falling back to `FIREBASE_PROJECT_ID`, `FIREBASE_DATABASE_URL`, `GOOGLE_APPLICATION_CREDENTIALS`, `FIRESTORE_EMULATOR_HOST` and `FIREBASE_DATABASE_EMULATOR_HOST`. Blank values become `null`.

`FirebaseDriverEndpoints` derives `firestoreRootUrl`, `documentsParent()`, `realtimeHost`, `realtimeNamespace`, `realtimeRestBaseUri` and `realtimeWebSocketUri` from it, and `validateFirestore()` / `validateRealtime()` check that the required values exist. Emulator settings win over production hosts.

### Firestore transport

`FirestoreRestTransport` initializes a `FirebaseApp` per instance from `FirebaseCredentials` (or from the configured credentials path, or application default credentials), then uses the app's Firestore service. The SDK owns authentication, retries and the wire format.

Supported filter operators are `$eq`, `$ne`, `$gt`, `$gte`, `$lt`, `$lte`, `$in`, `$nin`, `$array-contains`, plus the top-level `$and` and `$or` combinators. `$eq: null` and `$ne: null` become Firestore null checks. Supported update operators are `$set`, `$unset` and `$inc`; `$inc` uses server-side field transforms.

Returned documents carry their id under `_id`, the convention of `FirestoreDatabaseClient.DOCUMENT_ID_FIELD`. The id is injected into results and is not written into stored fields unless the caller supplied it.

### Realtime transport

`RealtimeRestTransport` performs reads and writes over REST (`.json` paths) and listens over the Realtime Database wire protocol at `/.ws?v=5`. Each subscription opens its own WebSocket; cancelling it sends an `unlisten` request and closes the socket.

Authentication is optional: an `accessToken` supplier wins, otherwise a `credentials` pod mints a token cached until shortly before expiry, otherwise no token is sent (public rules or an emulator). Tokens travel as the `auth` query parameter for REST and as an `auth` frame for the socket, never in the socket URI.

### Error translation

`FirebaseExceptionTranslator` maps failures to Jetleaf Data exceptions:

| Failure | Jetleaf exception |
| --- | --- |
| HTTP 404 / Firestore `notFound` | `EntityNotFoundException` |
| HTTP 409 / `alreadyExists` | `DuplicateKeyException` |
| HTTP 412 / `failedPrecondition` | `OptimisticLockException` |
| HTTP 429 / `resourceExhausted` | `QueryTimeoutException` |
| HTTP 503 / `unavailable` | `DataAccessResourceFailureException` |
| other 4xx/5xx and codes | `DataAccessException` |

## Examples

### Load credentials and create an auth client

```dart
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

Future<void> auth() async {
  final credentials = FirebaseCredentials.fromEnvironment({
    'GOOGLE_APPLICATION_CREDENTIALS': '/secrets/service-account.json',
  });
  final client = await credentials.createAuthClient();
  print(client.credentials.accessToken.data);
  client.close();
}
```

### Realtime Database read and listen

```dart
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase/realtime.dart';
import 'package:jetleaf_data_firebase_driver/realtime.dart';

Future<void> presence(FirebaseConfig config) async {
  final transport = RealtimeRestTransport(config: config);
  final client = RealtimeDatabaseClient(transport);
  try {
    await client.set('presence/ada', {'online': true});
    await for (final event in client.onValue('presence')) {
      print(event.getValue());
    }
  } finally {
    await client.close();
  }
}
```

`onValue` emits the whole subtree on connect and after every change. `onChild` emits `added`, `changed` and `removed` events per child key.

### Replace the credentials pod

The driver registers a default `FirebaseCredentials` pod when `firebase.credentials-path` is set. Any application pod of that type, including a subclass, replaces it, and both transports receive the replacement:

```dart
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart';

final class SecretManagerCredentials extends FirebaseCredentials {
  SecretManagerCredentials(super.credentials, {super.projectId});

  @override
  Future<AccessCredentials> obtainAccessCredentials(
    http.Client client, {
    List<String> scopes = FirebaseCredentials.DEFAULT_SCOPES,
  }) {
    // Fetch or transform the token here; keep Jetleaf exceptions.
    return super.obtainAccessCredentials(client, scopes: scopes);
  }
}
```

A subclass must pass a non-null service account to `super`, keep construction free of I/O and preserve value semantics (override `equalizedProperties` when its identity differs from the client email and project id).

### Emulator configuration

```sh
firebase emulators:start --only firestore,database
export FIREBASE_PROJECT_ID=demo
export FIRESTORE_EMULATOR_HOST=localhost:8080
export FIREBASE_DATABASE_EMULATOR_HOST=localhost:9000
dart run example/main.dart
```

The Firestore emulator host reaches the Admin SDK as its `FIRESTORE_EMULATOR_HOST` override, which bypasses credential negotiation, so no service account is needed there.

## Caveats and limitations

- **Firestore streaming is unsupported.** `supportsStreaming()` returns `false` and `streamDocuments` throws `UnsupportedOperationException`; poll `queryDocuments` for changes.
- **Transactions are bridged onto the SDK's callback transaction.** The SDK may retry a transaction: reads are delivered once from the first attempt while writes are replayed. Keep transactions free of side effects outside Firestore.
- **The Realtime WebSocket protocol is undocumented** and may change. The parser ignores unknown frames and reacts only to documented actions, but a protocol change can still break listening.
- **Operator limits.** Firestore rejects `$regex`, `$exists` and any other filter operator it cannot evaluate; the transport throws `UnsupportedOperationException`. `$nin`, `$ne` and range filters require a matching `orderBy`, and Firestore rejects invalid combinations.
- **Subcollections survive deletes.** Deleting a Firestore document does not delete its subcollections.
- **The `client` parameter is not used for Firestore traffic.** The Admin SDK owns its HTTP stack; the parameter is kept for compatibility and closed by `close()` only when `ownsClient` is `true`.
- **Credential handling.** A service-account key grants admin access. Keep it out of source control, and remember that a `FirebaseCredentials` instance compares by client email and project id, not by private key.

## Testing

The suite runs offline: Firestore tests use an in-memory executor fake and the Admin SDK's testing seams, Realtime tests use a mock HTTP client and an in-memory `WebSocketChannel`, and credentials tests use a fake service-account fixture with a throwaway RSA key.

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
