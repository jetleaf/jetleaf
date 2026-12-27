// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_firebase/firebase.dart';

/// {@template firebase_driver_config}
/// Environment loading and endpoint derivation for the Firebase driver.
///
/// The connection settings themselves are owned by the adapter package as
/// [FirebaseConfig]: project id, database URL, credentials path and emulator
/// hosts. This namespace only knows how to read them from the process
/// environment, and the [FirebaseDriverEndpoints] extension turns that value
/// into the concrete URIs and document paths the transports need. Keeping the
/// split means there is one configuration value in the Firebase stack instead
/// of a driver copy that could drift from the adapter's.
///
/// ### Contract and invariants
/// - [from] treats blank properties as absent.
/// - Emulator variables are `host:port` strings, parsed by
///   [FirebaseConfig.getFirestoreEmulatorUri] and
///   [FirebaseConfig.getDatabaseEmulatorUri], which throw
///   [IllegalArgumentException] for malformed values.
/// - The extension never mutates the configuration; every getter derives a
///   value or throws.
///
/// ### Example
/// ```dart
/// final config = FirebaseDriverConfig.from(environment);
/// if (config.hasProjectId()) {
///   print(config.firestoreRootUrl);
/// }
/// ```
///
/// ### See Also
/// - [FirebaseDriverEndpoints]
/// - [FirebaseConfig]
/// {@endtemplate}
abstract final class FirebaseDriverConfig {
  /// {@template firebase_driver_config_project_id_key}
  /// Environment variable holding the Google Cloud project id.
  /// {@endtemplate}
  static const String PROJECT_ID_KEY = 'FIREBASE_PROJECT_ID';

  /// {@template firebase_driver_config_database_url_key}
  /// Environment variable holding the Realtime Database URL, for example
  /// `https://my-project-default-rtdb.firebaseio.com`.
  /// {@endtemplate}
  static const String DATABASE_URL_KEY = 'FIREBASE_DATABASE_URL';

  /// {@template firebase_driver_config_credentials_path_key}
  /// Environment variable holding the path to the service-account JSON file.
  ///
  /// It is the variable Google client libraries use, so an already configured
  /// machine needs no extra setup.
  /// {@endtemplate}
  static const String CREDENTIALS_PATH_KEY = 'GOOGLE_APPLICATION_CREDENTIALS';

  /// {@template firebase_driver_config_firestore_emulator_host_key}
  /// Environment variable holding the Firestore emulator address as
  /// `host:port`, for example `localhost:8080`.
  /// {@endtemplate}
  static const String FIRESTORE_EMULATOR_HOST_KEY = 'FIRESTORE_EMULATOR_HOST';

  /// {@template firebase_driver_config_database_emulator_host_key}
  /// Environment variable holding the Realtime Database emulator address as
  /// `host:port`, for example `localhost:9000`.
  /// {@endtemplate}
  static const String DATABASE_EMULATOR_HOST_KEY = 'FIREBASE_DATABASE_EMULATOR_HOST';

  /// {@template firebase_driver_config_default_database_id}
  /// The identifier of the default Firestore database, `(default)`.
  ///
  /// Firestore addresses every database as
  /// `projects/{project}/databases/{database}`; the default one always exists
  /// under this id.
  /// {@endtemplate}
  static const String DEFAULT_DATABASE_ID = '(default)';

  /// {@template firebase_driver_config_construction}
  /// Prevents instantiation and extension: the type is a namespace for the
  /// environment keys and the loading factory.
  /// {@endtemplate}
  const FirebaseDriverConfig._();

  /// {@template firebase_driver_config_from}
  /// Reads a [FirebaseConfig] from a Jetleaf [Environment].
  ///
  /// Each setting is read from its canonical `firebase.*` property first
  /// (`firebase.project-id`, `firebase.database-url`,
  /// `firebase.credentials-path`, `firebase.firestore-emulator-host` and
  /// `firebase.database-emulator-host`), which is what
  /// [FirebaseConfig] binds to. When that is absent it falls back to the
  /// matching process variable ([PROJECT_ID_KEY], [DATABASE_URL_KEY],
  /// [CREDENTIALS_PATH_KEY], [FIRESTORE_EMULATOR_HOST_KEY] and
  /// [DATABASE_EMULATOR_HOST_KEY]) so an already configured machine keeps
  /// working. An absent or blank property becomes `null` in the configuration,
  /// so [FirebaseConfig.hasProjectId] and friends keep their usual meaning.
  ///
  /// ### Parameters
  /// - [environment]: the environment to resolve properties from; the caller
  ///   supplies it, there is no implicit process environment fallback.
  ///
  /// ### Returns
  /// A configuration that may be empty; check `hasProjectId()` or
  /// `hasDatabaseUrl()` before using it.
  ///
  /// ### See Also
  /// - [FirebaseConfig]
  /// {@endtemplate}
  static FirebaseConfig from(Environment environment) {
    return FirebaseConfig(
      projectId: _read(environment, '${FirebaseConfig.PREFIX}.project-id', PROJECT_ID_KEY),
      databaseUrl: _read(environment, '${FirebaseConfig.PREFIX}.database-url', DATABASE_URL_KEY),
      credentialsPath: _read(environment, '${FirebaseConfig.PREFIX}.credentials-path', CREDENTIALS_PATH_KEY),
      firestoreEmulatorHost: _read(environment, '${FirebaseConfig.PREFIX}.firestore-emulator-host', FIRESTORE_EMULATOR_HOST_KEY),
      databaseEmulatorHost: _read(environment, '${FirebaseConfig.PREFIX}.database-emulator-host', DATABASE_EMULATOR_HOST_KEY),
    );
  }

  /// Resolves [key], falling back to [legacyKey], and trims the result.
  static String? _read(Environment environment, String key, String legacyKey) {
    final value = (environment.getProperty(key) ?? environment.getProperty(legacyKey))?.trim();
    return value == null || value.isEmpty ? null : value;
  }
}

/// {@template firebase_driver_endpoints}
/// Driver-specific endpoints and validation derived from a [FirebaseConfig].
///
/// The adapter's configuration stores what the application set; this
/// extension computes what the transports must call: the Firestore root URL
/// (cloud or emulator), the documents parent path, the Realtime host,
/// namespace and base URIs. It is an extension rather than a second value
/// class so a configuration has exactly one representation and one equality.
///
/// ### Contract and invariants
/// - Emulator settings win over production hosts.
/// - [firestoreRootUrl] always ends with `/`, because `FirestoreApi` appends
///   `v1/...` to it.
/// - The Realtime namespace is the first label of the host, which is the
///   database name Firebase assigns, and is mainly needed by emulators.
///
/// ### See Also
/// - [FirebaseDriverConfig]
/// - [FirebaseConfig]
/// {@endtemplate}
extension FirebaseDriverEndpoints on FirebaseConfig {
  /// {@template firebase_driver_endpoints_uses_firestore_emulator}
  /// Whether a Firestore emulator host is configured.
  /// {@endtemplate}
  bool get usesFirestoreEmulator => getFirestoreEmulatorUri() != null;

  /// {@template firebase_driver_endpoints_uses_database_emulator}
  /// Whether a Realtime Database emulator host is configured.
  /// {@endtemplate}
  bool get usesDatabaseEmulator => getDatabaseEmulatorUri() != null;

  /// {@template firebase_driver_endpoints_firestore_root_url}
  /// Base URL passed to `FirestoreApi`.
  ///
  /// It is the emulator URI with a trailing `/` when one is configured, and
  /// `https://firestore.googleapis.com/` otherwise.
  /// {@endtemplate}
  Uri get firestoreRootUrl {
    final emulator = getFirestoreEmulatorUri();
    if (emulator != null) {
      return emulator.replace(path: '/');
    }
    return Uri.parse('https://firestore.googleapis.com/');
  }

  /// {@template firebase_driver_endpoints_documents_parent}
  /// The Firestore documents root for this project,
  /// `projects/{project}/databases/{database}/documents`.
  ///
  /// ### Parameters
  /// - [databaseId]: the Firestore database id; defaults to the adapter's
  ///   default database, `(default)`.
  /// {@endtemplate}
  String documentsParent([String databaseId = '(default)']) => 'projects/${getProjectId() ?? ''}/databases/$databaseId/documents';

  /// {@template firebase_driver_endpoints_realtime_host}
  /// Host used for Realtime Database REST and WebSocket traffic.
  ///
  /// It comes from the configured database URL when present, otherwise from
  /// `{project}-default-rtdb.firebaseio.com`, the host Firebase assigns to a
  /// project's default Realtime instance.
  /// {@endtemplate}
  String get realtimeHost {
    final uri = getDatabaseUri();
    if (uri != null && uri.host.isNotEmpty) return uri.host;
    return '${getProjectId() ?? ''}-default-rtdb.firebaseio.com';
  }

  /// {@template firebase_driver_endpoints_realtime_namespace}
  /// Namespace (`ns`) sent to the Realtime Database, mainly for emulators.
  ///
  /// It is the first label of [realtimeHost], for example
  /// `my-project-default-rtdb`.
  /// {@endtemplate}
  String get realtimeNamespace {
    final host = realtimeHost;
    final dot = host.indexOf('.');
    return dot <= 0 ? host : host.substring(0, dot);
  }

  /// {@template firebase_driver_endpoints_realtime_rest_base_uri}
  /// Base URI for Realtime Database REST calls.
  ///
  /// It is the emulator URI when configured, otherwise
  /// `https://{realtimeHost}`. The transport appends `/{path}.json`.
  /// {@endtemplate}
  Uri get realtimeRestBaseUri =>
      getDatabaseEmulatorUri() ?? Uri.parse('https://$realtimeHost');

  /// {@template firebase_driver_endpoints_realtime_websocket_uri}
  /// Base URI for the Realtime Database WebSocket protocol.
  ///
  /// It is [realtimeRestBaseUri] with a `ws`/`wss` scheme; the transport
  /// appends `/.ws?v=5`.
  /// {@endtemplate}
  Uri get realtimeWebSocketUri {
    final rest = realtimeRestBaseUri;
    return rest.replace(scheme: rest.scheme == 'http' ? 'ws' : 'wss');
  }

  /// {@template firebase_driver_endpoints_validate_firestore}
  /// Checks that Firestore can be addressed.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when no project id is configured.
  /// {@endtemplate}
  void validateFirestore() {
    if (!hasProjectId()) {
      throw IllegalArgumentException(
        'A Firestore connection needs a project id; set '
        '${FirebaseDriverConfig.PROJECT_ID_KEY} or construct FirebaseConfig '
        'with projectId.',
      );
    }
  }

  /// {@template firebase_driver_endpoints_validate_realtime}
  /// Checks that the Realtime Database can be addressed.
  ///
  /// It accepts a project id, from which the default database host is
  /// derived, or an explicit database URL.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when neither is configured, or when the URL is
  /// not an absolute http(s)/ws(s) URI.
  /// {@endtemplate}
  void validateRealtime() {
    final uri = getDatabaseUri();
    if (uri == null) {
      if (!hasProjectId()) {
        throw IllegalArgumentException(
          'A Realtime Database connection needs a database URL or a project '
          'id; set ${FirebaseDriverConfig.DATABASE_URL_KEY} or '
          '${FirebaseDriverConfig.PROJECT_ID_KEY}.',
        );
      }
      return;
    }
    if (uri.host.isEmpty || !(uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'ws' || uri.scheme == 'wss')) {
      throw IllegalArgumentException(
        'The Realtime Database URL "$uri" is not an absolute http(s) or '
        'ws(s) URL.',
      );
    }
  }
}
