# Changelog

## Unreleased

- `FirebaseCredentials` is now an extensible pod instead of a `final` class.
  Applications can subclass it to change how credentials are processed
  (secret manager, application default credentials, emulator, ...), overriding
  `obtainAccessCredentials`, `createAuthClient`, `clientEmail` or the new
  protected `resolveServiceAccount` hook.
- `FirebaseDriverAutoConfiguration` registers a default `FirebaseCredentials`
  pod from `FirebaseConfig` when `firebase.credentials-path` is set. It backs
  off when the application defines its own credentials pod, including a
  subclass.
- The Firestore and Realtime transport pods receive the registered
  `FirebaseCredentials`; Firestore no longer has to load the configured path
  itself, and Realtime mints its `auth` token from the pod (caching it until
  expiry) when no explicit token supplier is given.
- `FirebaseCredentials.fromEnvironment` remains an explicit-map helper; it does
  not default to `Platform.environment`.
- Added credentials and auto-configuration tests using a fake service-account
  fixture and fake HTTP clients, so they need neither the network nor a real
  service-account file.
- Migrated the Firestore transport from the hand-rolled Firestore Admin REST
  client to the Firebase Admin SDK (`firebase_admin_sdk`). `FirestoreRestTransport`
  now initializes a `FirebaseApp` from `FirebaseCredentials` (or application
  default credentials), uses its `Firestore` service for document CRUD, queries,
  count aggregations and transactions, and keeps the historical class name;
  `FirestoreAdminTransport` is an alias for the same type.
- Firestore errors from the Admin SDK (`FirestoreException`,
  `FirebaseAdminException`) are translated to JetLeaf Data exceptions by
  `FirebaseExceptionTranslator`.
- `FirestoreFieldCodec` is no longer used by the Firestore transport. It stays
  available for callers that work with the `googleapis` Firestore protobuf types.
- The Firestore emulator host is passed to the SDK as its
  `FIRESTORE_EMULATOR_HOST` override.
- Firestore tests now use an in-memory executor fake and the Admin SDK's
  `buildSettingsForTesting` / `initializeDatabase` seams instead of HTTP mocks.

## 1.0.0

- Initial Firebase transport driver for JetLeaf Data.
- `FirestoreRestTransport` implements `FirestoreTransport` over the Firestore
  Admin REST API: document CRUD, filter/order/limit/offset queries, count
  aggregations and transactions.
- `RealtimeRestTransport` implements `RealtimeTransport` over the Realtime
  Database REST API, with `onValue` and `onChild` streams on the WebSocket wire
  protocol.
- `FirestoreFieldCodec` converts JetLeaf field maps to and from Firestore
  values (`mapValue`, `arrayValue`, `integerValue`, `doubleValue`,
  `stringValue`, `booleanValue`, `nullValue`, `timestampValue`, `bytesValue`).
- `FirebaseCredentials` loads service-account JSON and creates auto-refreshing
  OAuth clients.
- `FirebaseDriverConfig` reads configuration from the environment and
  `FirebaseDriverEndpoints` derives Firestore and Realtime endpoints.
- `FirebaseExceptionTranslator` maps Firebase HTTP failures to JetLeaf Data
  exceptions.
- `FirebaseDriverAutoConfiguration` registers the driver package name and pods.
