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

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_firebase_config}
/// Connection settings for the Firebase services used by this package.
///
/// It groups the five values a Firebase-backed application usually supplies:
/// the project id, the Realtime Database URL, the credentials file path and the
/// two emulator hosts. It is a plain immutable value: it validates nothing at
/// construction and performs no I/O, so it can be built from environment
/// variables, a properties file or command-line flags by the driver.
///
/// Firestore needs only [getProjectId]; the Realtime Database needs
/// [getDatabaseUrl]. [isConfigured] therefore requires both, while
/// [hasProjectId] and [hasDatabaseUrl] let a single-service application check
/// only what it uses.
///
/// ### Contract and invariants
/// - Instances are immutable and value-equal through [EqualsAndHashCode].
/// - Blank strings are treated as absent by the `has...` predicates, but are
///   stored verbatim by the getters.
/// - Emulator hosts are `host:port` strings; the URI helpers validate them and
///   throw [IllegalArgumentException] for malformed input.
///
/// ### Example
/// ```dart
/// const config = FirebaseConfig(
///   projectId: 'demo-project',
///   databaseUrl: 'https://demo-project.firebaseio.com',
///   firestoreEmulatorHost: 'localhost:8080',
/// );
/// print(config.getFirestoreEmulatorUri()); // http://localhost:8080
/// ```
///
/// ### See Also
/// - [FirebaseAutoConfiguration]
/// {@endtemplate}
@ConfigurationProperty(prefix: FirebaseConfig.PREFIX)
final class FirebaseConfig with EqualsAndHashCode {
  /// {@template jetleaf_firebase_config_class}
  /// Reflective [Class] handle for [FirebaseConfig].
  ///
  /// It identifies the configuration value in the runtime registry without
  /// mirrors and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirebaseConfig> CLASS = Class<FirebaseConfig>(null, PackageNames.DATA);

  /// {@template jetleaf_firebase_config_prefix}
  /// Configuration prefix, `firebase`.
  ///
  /// Every bindable field is `firebase.<kebab-case field name>`, for example
  /// [projectId] is `firebase.project-id` and [databaseUrl] is
  /// `firebase.database-url`. It is also the value of the
  /// [ConfigurationProperty] annotation.
  /// {@endtemplate}
  static const String PREFIX = 'firebase';

  /// {@template jetleaf_firebase_config_project_id}
  /// The Firebase project id, or `null` when unset.
  ///
  /// It identifies the project for Firestore and for credential lookup, and is
  /// read by [getProjectId] and [hasProjectId].
  /// {@endtemplate}
  final String? projectId;

  /// {@template jetleaf_firebase_config_database_url}
  /// The Realtime Database URL, or `null` when unset.
  ///
  /// It looks like `https://<project>-default-rtdb.firebaseio.com` and is the
  /// base of every path operation. Read by [getDatabaseUrl],
  /// [hasDatabaseUrl] and [getDatabaseUri].
  /// {@endtemplate}
  final String? databaseUrl;

  /// {@template jetleaf_firebase_config_credentials_path}
  /// The path to the service-account credentials file, or `null` when the
  /// driver should use application default credentials.
  ///
  /// It is a local filesystem path; this package never reads it, the driver
  /// does. Read by [getCredentialsPath] and [hasCredentialsPath].
  /// {@endtemplate}
  final String? credentialsPath;

  /// {@template jetleaf_firebase_config_firestore_emulator_host}
  /// The Firestore emulator host as `host:port`, or `null` to use the service.
  ///
  /// It is validated and turned into a URI by [getFirestoreEmulatorUri]. When
  /// set, a driver should route Firestore calls to it instead of the cloud
  /// endpoint.
  /// {@endtemplate}
  final String? firestoreEmulatorHost;

  /// {@template jetleaf_firebase_config_database_emulator_host}
  /// The Realtime Database emulator host as `host:port`, or `null` to use the
  /// service.
  ///
  /// It is validated and turned into a URI by [getDatabaseEmulatorUri].
  /// {@endtemplate}
  final String? databaseEmulatorHost;

  /// {@template jetleaf_firebase_config_constructor}
  /// Creates a Firebase configuration.
  ///
  /// Every value is optional because a configuration is often assembled in
  /// layers (a defaults object, then environment overrides). Validation is
  /// deferred to the predicates and URI helpers rather than done here.
  ///
  /// ### Parameters
  /// - [projectId]: the Firebase project id.
  /// - [databaseUrl]: the Realtime Database URL.
  /// - [credentialsPath]: the service-account credentials file path.
  /// - [firestoreEmulatorHost]: the Firestore emulator as `host:port`.
  /// - [databaseEmulatorHost]: the Realtime Database emulator as `host:port`.
  ///
  /// ### Example
  /// ```dart
  /// const config = FirebaseConfig(projectId: 'demo-project');
  /// ```
  /// {@endtemplate}
  const FirebaseConfig({
    this.projectId,
    this.databaseUrl,
    this.credentialsPath,
    this.firestoreEmulatorHost,
    this.databaseEmulatorHost,
  });

  /// {@template jetleaf_firebase_config_get_project_id}
  /// Returns the configured project id, or `null`.
  ///
  /// ### Returns
  /// The string supplied to the constructor, verbatim; use [hasProjectId] to
  /// test whether it is usable.
  /// {@endtemplate}
  String? getProjectId() => projectId;

  /// {@template jetleaf_firebase_config_get_database_url}
  /// Returns the configured Realtime Database URL, or `null`.
  ///
  /// ### Returns
  /// The string supplied to the constructor, verbatim; use [hasDatabaseUrl]
  /// to test whether it is usable.
  /// {@endtemplate}
  String? getDatabaseUrl() => databaseUrl;

  /// {@template jetleaf_firebase_config_get_credentials_path}
  /// Returns the configured credentials file path, or `null`.
  ///
  /// ### Returns
  /// The path supplied to the constructor, verbatim.
  /// {@endtemplate}
  String? getCredentialsPath() => credentialsPath;

  /// {@template jetleaf_firebase_config_get_firestore_emulator_host}
  /// Returns the configured Firestore emulator host, or `null`.
  ///
  /// ### Returns
  /// The `host:port` string supplied to the constructor; use
  /// [getFirestoreEmulatorUri] for the validated form.
  /// {@endtemplate}
  String? getFirestoreEmulatorHost() => firestoreEmulatorHost;

  /// {@template jetleaf_firebase_config_get_database_emulator_host}
  /// Returns the configured Realtime Database emulator host, or `null`.
  ///
  /// ### Returns
  /// The `host:port` string supplied to the constructor; use
  /// [getDatabaseEmulatorUri] for the validated form.
  /// {@endtemplate}
  String? getDatabaseEmulatorHost() => databaseEmulatorHost;

  /// {@template jetleaf_firebase_config_has_project_id}
  /// Reports whether a non-blank project id is configured.
  ///
  /// ### Returns
  /// `true` when [getProjectId] is neither `null` nor whitespace.
  /// {@endtemplate}
  bool hasProjectId() => projectId?.trim().isNotEmpty ?? false;

  /// {@template jetleaf_firebase_config_has_database_url}
  /// Reports whether a non-blank Realtime Database URL is configured.
  ///
  /// ### Returns
  /// `true` when [getDatabaseUrl] is neither `null` nor whitespace.
  /// {@endtemplate}
  bool hasDatabaseUrl() => databaseUrl?.trim().isNotEmpty ?? false;

  /// {@template jetleaf_firebase_config_has_credentials_path}
  /// Reports whether a non-blank credentials file path is configured.
  ///
  /// ### Returns
  /// `true` when [getCredentialsPath] is neither `null` nor whitespace.
  /// {@endtemplate}
  bool hasCredentialsPath() => credentialsPath?.trim().isNotEmpty ?? false;

  /// {@template jetleaf_firebase_config_is_configured}
  /// Reports whether both a project id and a database URL are configured.
  ///
  /// It is the conservative check: an application that only uses Firestore
  /// can rely on [hasProjectId] instead, and one that only uses the Realtime
  /// Database on [hasDatabaseUrl].
  ///
  /// ### Returns
  /// `true` when [hasProjectId] and [hasDatabaseUrl] are both `true`.
  /// {@endtemplate}
  bool isConfigured() => hasProjectId() && hasDatabaseUrl();

  /// {@template jetleaf_firebase_config_get_database_uri}
  /// Returns the Realtime Database URL parsed as a [Uri], if it is valid.
  ///
  /// ### Returns
  /// The parsed URI, or `null` when no URL is configured or it cannot be
  /// parsed. It never throws: invalid configuration is reported as `null` so
  /// callers can decide whether to fail or fall back.
  ///
  /// ### Notes
  /// An invalid URL is a configuration mistake; the driver is expected to
  /// reject it with a Jetleaf exception before opening a transport.
  /// {@endtemplate}
  Uri? getDatabaseUri() {
    final url = databaseUrl;
    if (url == null || url.trim().isEmpty) return null;
    return Uri.tryParse(url.trim());
  }

  /// {@template jetleaf_firebase_config_get_firestore_emulator_uri}
  /// Returns the Firestore emulator address as a URI, or `null` when unset.
  ///
  /// ### Returns
  /// An `http` URI such as `http://localhost:8080`, or `null` when no host is
  /// configured.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the configured host is not a valid
  /// `host:port` value.
  ///
  /// ### See Also
  /// - [getDatabaseEmulatorUri]
  /// {@endtemplate}
  Uri? getFirestoreEmulatorUri() => _emulatorUri(firestoreEmulatorHost, 'firestore emulator');

  /// {@template jetleaf_firebase_config_get_database_emulator_uri}
  /// Returns the Realtime Database emulator address as a URI, or `null` when
  /// unset.
  ///
  /// ### Returns
  /// An `http` URI such as `http://localhost:9000`, or `null` when no host is
  /// configured.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the configured host is not a valid
  /// `host:port` value.
  ///
  /// ### See Also
  /// - [getFirestoreEmulatorUri]
  /// {@endtemplate}
  Uri? getDatabaseEmulatorUri() => _emulatorUri(databaseEmulatorHost, 'database emulator');

  /// {@template jetleaf_firebase_config_emulator_uri}
  /// Parses a `host:port` emulator address into an `http` URI.
  ///
  /// The value is parsed leniently with [Uri.tryParse] so a malformed string is
  /// reported as a Jetleaf [IllegalArgumentException] instead of leaking a
  /// core [FormatException]. A host and an explicit port are required; the
  /// path must be empty because an emulator address has none.
  ///
  /// ### Parameters
  /// - [host]: the configured `host:port`, or `null`.
  /// - [label]: a human-readable name used in the error message.
  ///
  /// ### Returns
  /// The URI, or `null` when [host] is `null` or blank.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [host] is non-blank but not `host:port`.
  /// {@endtemplate}
  Uri? _emulatorUri(String? host, String label) {
    if (host == null || host.trim().isEmpty) return null;
    final value = host.trim();
    final uri = Uri.tryParse('http://$value');
    if (uri == null || uri.host.isEmpty || !uri.hasPort || uri.path.isNotEmpty) {
      throw IllegalArgumentException('Invalid $label host "$host": expected host:port');
    }
    return uri;
  }

  @override
  List<Object?> equalizedProperties() => [
    projectId,
    databaseUrl,
    credentialsPath,
    firestoreEmulatorHost,
    databaseEmulatorHost,
  ];
}
