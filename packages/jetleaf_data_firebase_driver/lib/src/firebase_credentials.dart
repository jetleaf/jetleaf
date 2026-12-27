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

import 'dart:convert' show jsonDecode;
import 'dart:io' show File;

import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta.dart';

/// {@template firebase_access_token_supplier}
/// Supplies a short-lived OAuth 2 access token for Firebase requests.
///
/// The REST transports append the token as the `auth` query parameter, and the
/// WebSocket transport uses it during its handshake. A supplier is a function
/// rather than a stored string because tokens expire: the caller decides how to
/// refresh them, typically by reading `client.credentials.accessToken.data`
/// from an auto-refreshing client, and each request asks for a fresh value.
///
/// Returning `null` means "send no token", which is what public Realtime rules
/// and the emulators accept.
/// {@endtemplate}
typedef FirebaseAccessTokenSupplier = Future<String?> Function();

/// {@template firebase_credentials}
/// Loaded Google service-account credentials for Firebase administration.
///
/// Firestore and the Realtime Database are Google APIs, so both transports
/// authenticate with an OAuth 2 access token minted from a service account. This
/// type owns the JSON handling and the scope choice; the transports only ask it
/// for a client or a token.
///
/// The service-account JSON is the file Google Cloud downloads for a key of
/// type `service_account`, containing `client_email`, `private_key` and
/// `project_id`. It can be supplied as a path, as raw JSON or as an already
/// decoded map, and [fromEnvironment] reads `GOOGLE_APPLICATION_CREDENTIALS`,
/// the variable Google client libraries use.
///
/// ### Contract and invariants
/// - Construction never performs network I/O; only [obtainAccessCredentials]
///   and [createAuthClient] do.
/// - Malformed JSON, a non service-account document and unreadable files are
///   reported as Jetleaf exceptions, never as [FormatException] or
///   [ArgumentError].
/// - [equalizedProperties] covers the client email and project id, not the
///   private key, so two instances loaded from the same file are equal.
///
/// ### Subclassing
/// The type is not final, so an application can decide how credentials are
/// processed depending on where they come from: a file, inline JSON, a secret
/// manager, application default credentials or an emulator. The driver
/// registers a default [FirebaseCredentials] pod and backs off when the
/// application defines its own, including a subclass, so the overridden pod is
/// what the transports receive.
///
/// Override [obtainAccessCredentials] and [createAuthClient] when the source of
/// the token differs from a service account; override [clientEmail] when the
/// identity is not the service account's email; and override
/// [resolveServiceAccount] when the same service account can be computed once
/// for both token paths. A subclass must:
/// - pass a non-null service account to `super` so the inherited defaults and
///   [clientEmail] keep working;
/// - keep construction free of network I/O, doing any remote lookup inside the
///   asynchronous methods;
/// - throw Jetleaf exceptions ([IllegalStateException],
///   [IllegalArgumentException], or a `DataAccessException` subtype) rather
///   than core Dart ones;
/// - preserve value semantics, overriding [equalizedProperties] if its
///   identity is not described by the client email and project id.
///
/// ### Example
/// ```dart
/// final credentials = FirebaseCredentials.fromEnvironment({
///   'GOOGLE_APPLICATION_CREDENTIALS': '/secrets/service-account.json',
/// });
/// final client = await credentials.createAuthClient();
/// // client is an AutoRefreshingAuthClient usable by the transports.
/// ```
///
/// ### See Also
/// - [FirebaseAccessTokenSupplier]
/// - `FirebaseDriverConfig`
/// {@endtemplate}
class FirebaseCredentials with EqualsAndHashCode {
  /// {@template firebase_credentials_firestore_scope}
  /// OAuth scope that grants read/write access to Firestore and Datastore,
  /// `https://www.googleapis.com/auth/datastore`.
  ///
  /// It is the narrowest scope that covers every Firestore document
  /// operation, so it is preferred over the broader
  /// [CLOUD_PLATFORM_SCOPE] for Firestore-only applications.
  /// {@endtemplate}
  static const String FIRESTORE_SCOPE = 'https://www.googleapis.com/auth/datastore';

  /// {@template firebase_credentials_database_scope}
  /// OAuth scope for the Firebase Realtime Database,
  /// `https://www.googleapis.com/auth/firebase.database`.
  ///
  /// Admin access to Realtime data (bypassing security rules) requires it, so
  /// it is part of [DEFAULT_SCOPES] whenever both stores may be used.
  /// {@endtemplate}
  static const String DATABASE_SCOPE = 'https://www.googleapis.com/auth/firebase.database';

  /// {@template firebase_credentials_cloud_platform_scope}
  /// The broad Google Cloud Platform scope,
  /// `https://www.googleapis.com/auth/cloud-platform`.
  ///
  /// Include it when an application also manages Firebase projects,
  /// databases or security rules through other Google APIs.
  /// {@endtemplate}
  static const String CLOUD_PLATFORM_SCOPE = 'https://www.googleapis.com/auth/cloud-platform';

  /// {@template firebase_credentials_default_scopes}
  /// Scopes requested when the caller does not choose: Firestore, Realtime
  /// Database and Cloud Platform.
  ///
  /// Requesting all three keeps one authenticated client usable by both
  /// transports and by administrative calls; narrow it when the application
  /// only touches one store.
  /// {@endtemplate}
  static const List<String> DEFAULT_SCOPES = [
    FIRESTORE_SCOPE,
    DATABASE_SCOPE,
    CLOUD_PLATFORM_SCOPE,
  ];

  /// {@template firebase_credentials_service_account}
  /// The underlying service-account credentials from `googleapis_auth`.
  ///
  /// They carry the client email, client id and RSA private key used to sign
  /// the JWT assertion that Google exchanges for an access token.
  /// {@endtemplate}
  final ServiceAccountCredentials credentials;

  /// {@template firebase_credentials_project_id}
  /// The project id declared in the service-account JSON, or `null` when the
  /// document did not contain `project_id`.
  ///
  /// It is a convenience for callers building a `FirebaseDriverConfig`; the
  /// transports do not read it.
  /// {@endtemplate}
  final String? projectId;

  /// {@template firebase_credentials_constructor}
  /// Creates credentials from an already parsed service-account object.
  ///
  /// Use it when the JSON was decoded elsewhere, for example from a secret
  /// manager. The other factories ([fromJson], [fromJsonString], [fromFile]
  /// and [fromEnvironment]) delegate here.
  ///
  /// ### Parameters
  /// - [credentials]: the parsed `googleapis_auth` credentials.
  /// - [projectId]: optional project id taken from the same JSON document.
  ///
  /// ### Notes
  /// Subclasses call it with `super(credentials, projectId: projectId)`. The
  /// driver's default pod builds it with [fromFile]; the other factories
  /// construct the base type, not the subclass.
  /// {@endtemplate}
  const FirebaseCredentials(this.credentials, {this.projectId});

  /// {@template firebase_credentials_from_json}
  /// Parses credentials from a decoded service-account document.
  ///
  /// [json] may be a `Map` or a JSON string; anything else, a document of
  /// another type, or a document missing `client_email`, `client_id` or
  /// `private_key` is rejected.
  ///
  /// ### Parameters
  /// - [json]: the decoded document or its JSON encoding.
  /// - [projectId]: overrides `project_id` from the document when given.
  ///
  /// ### Returns
  /// Loaded credentials.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the document is not a valid
  /// service-account JSON.
  /// {@endtemplate}
  factory FirebaseCredentials.fromJson(Object? json, {String? projectId}) {
    final decoded = _decode(json);
    try {
      final credentials = ServiceAccountCredentials.fromJson(decoded);
      final declared = decoded['project_id'];
      return FirebaseCredentials(
        credentials,
        projectId: projectId ?? (declared is String ? declared : null),
      );
    } on ArgumentError catch (error) {
      throw IllegalArgumentException('Invalid service-account credentials: ${error.message}');
    }
  }

  /// {@template firebase_credentials_from_json_string}
  /// Parses credentials from the raw JSON text of a service-account file.
  ///
  /// It exists so callers that already hold the text (an environment secret,
  /// an HTTP response) need not decode it themselves. Malformed JSON is
  /// reported as [IllegalArgumentException].
  ///
  /// ### Parameters
  /// - [source]: the JSON text.
  /// - [projectId]: overrides `project_id` from the document when given.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [source] is not valid JSON or not a
  /// service-account document.
  /// {@endtemplate}
  factory FirebaseCredentials.fromJsonString(
    String source, {
    String? projectId,
  }) => FirebaseCredentials.fromJson(source, projectId: projectId);

  /// {@template firebase_credentials_from_file}
  /// Reads a service-account JSON file from [path].
  ///
  /// ### Parameters
  /// - [path]: absolute or relative path to the JSON file.
  /// - [projectId]: overrides `project_id` from the document when given.
  ///
  /// ### Returns
  /// Loaded credentials.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the file cannot be read or its content is
  /// not a service-account document.
  /// {@endtemplate}
  factory FirebaseCredentials.fromFile(String path, {String? projectId}) {
    if (path.isEmpty) {
      throw IllegalArgumentException('A credentials path is required to load a service-account file.');
    }
    final String content;
    try {
      content = File(path).readAsStringSync();
    } on Object catch (error) {
      throw IllegalArgumentException('Cannot read the service-account file at "$path": $error');
    }
    return FirebaseCredentials.fromJsonString(content, projectId: projectId);
  }

  /// {@template firebase_credentials_from_environment}
  /// Loads credentials from `GOOGLE_APPLICATION_CREDENTIALS`.
  ///
  /// That variable holds the path to a service-account JSON file and is the
  /// conventional way Google tooling discovers credentials. The caller owns
  /// the environment: a binary passes `Platform.environment`, while a pod
  /// passes the Jetleaf [Environment] value it was given.
  ///
  /// ### Parameters
  /// - [environment]: variable map; required, there is no implicit process
  ///   environment fallback.
  /// - [variable]: the variable name, defaults to
  ///   `GOOGLE_APPLICATION_CREDENTIALS`.
  /// - [projectId]: overrides `project_id` from the document when given.
  ///
  /// ### Returns
  /// Loaded credentials.
  ///
  /// ### Throws
  /// [IllegalStateException] when the variable is unset or blank;
  /// [IllegalArgumentException] when the file cannot be read or parsed.
  /// {@endtemplate}
  factory FirebaseCredentials.fromEnvironment(
    Map<String, String> environment, {
    String variable = 'GOOGLE_APPLICATION_CREDENTIALS',
    String? projectId,
  }) {
    final path = environment[variable]?.trim();
    if (path == null || path.isEmpty) {
      throw IllegalStateException(
        'The environment variable $variable is not set; point it at a '
        'service-account JSON file or construct FirebaseCredentials directly.',
      );
    }
    return FirebaseCredentials.fromFile(path, projectId: projectId);
  }

  /// {@template firebase_credentials_resolve_service_account}
  /// Returns the service account used by the inherited token methods.
  ///
  /// It is the hook for a subclass whose service account is not the field
  /// passed to the constructor, for example one that is computed from a
  /// secret. [clientEmail], [obtainAccessCredentials] and [createAuthClient]
  /// all go through it, so overriding it alone changes the whole
  /// authentication path without reimplementing token exchange.
  ///
  /// ### Returns
  /// The service account to authenticate as; [credentials] by default.
  ///
  /// ### Notes
  /// It is synchronous and must not perform I/O. Load remote secrets before
  /// calling the asynchronous methods, or override those methods instead.
  /// {@endtemplate}
  @protected
  ServiceAccountCredentials resolveServiceAccount() => credentials;

  /// {@template firebase_credentials_client_email}
  /// The service account's email address, for example
  /// `admin@my-project.iam.gserviceaccount.com`.
  ///
  /// It is the identity Firestore and Realtime Database see in audit logs and
  /// IAM checks. It never contains key material, so it is safe to log.
  ///
  /// ### Notes
  /// It reads [resolveServiceAccount], so a subclass that overrides that hook
  /// gets a consistent identity. Override the getter directly when the
  /// identity is not described by a service account at all.
  /// {@endtemplate}
  String get clientEmail => resolveServiceAccount().email;

  /// {@template firebase_credentials_obtain_access_credentials}
  /// Exchanges the service account for OAuth 2 access credentials.
  ///
  /// It signs a JWT assertion with the private key and posts it to Google's
  /// token endpoint using [client]; Google answers with a bearer token and its
  /// expiry. The returned credentials are not refreshed automatically - use
  /// [createAuthClient] when the client must outlive one token.
  ///
  /// ### Parameters
  /// - [client]: HTTP client used for the token request.
  /// - [scopes]: requested scopes; defaults to [DEFAULT_SCOPES].
  ///
  /// ### Returns
  /// The access token and, for service accounts, its expiry.
  ///
  /// ### Throws
  /// The `googleapis_auth` exception when the token exchange fails, for
  /// example on an invalid key or insufficient scopes.
  ///
  /// ### Notes
  /// It is an extension point: a subclass may override it to mint tokens for
  /// a different source, such as an emulator or a secret manager, while
  /// [createAuthClient] keeps its own default. The inherited implementation
  /// authenticates [resolveServiceAccount].
  /// {@endtemplate}
  Future<AccessCredentials> obtainAccessCredentials(
    http.Client client, {
    List<String> scopes = DEFAULT_SCOPES,
  }) => obtainAccessCredentialsViaServiceAccount(
    resolveServiceAccount(),
    scopes,
    client,
  );

  /// {@template firebase_credentials_create_auth_client}
  /// Creates an auto-refreshing authenticated HTTP client.
  ///
  /// The client refreshes the access token before it expires, which is what
  /// long-lived server processes need. Pass [baseClient] to reuse an existing
  /// connection pool; otherwise a new `http.Client` is created and closed with
  /// the returned client.
  ///
  /// ### Parameters
  /// - [baseClient]: optional underlying client.
  /// - [scopes]: requested scopes; defaults to [DEFAULT_SCOPES].
  ///
  /// ### Returns
  /// A client that adds an `Authorization: Bearer` header to every request and
  /// can be handed to `FirestoreApi` or the Realtime transport.
  ///
  /// ### Throws
  /// The `googleapis_auth` exception when the token exchange fails.
  ///
  /// ### Notes
  /// It is an extension point like [obtainAccessCredentials]; the inherited
  /// implementation authenticates [resolveServiceAccount] and refreshes the
  /// token automatically. Override it when the caller needs a different client
  /// shape, such as an unauthenticated emulator client.
  /// {@endtemplate}
  Future<AutoRefreshingAuthClient> createAuthClient({
    http.Client? baseClient,
    List<String> scopes = DEFAULT_SCOPES,
  }) => clientViaServiceAccount(
    resolveServiceAccount(),
    scopes,
    baseClient: baseClient,
  );

  @override
  List<Object?> equalizedProperties() => [clientEmail, projectId];

  /// Coerces [json] into the map shape the auth library expects.
  static Map<String, Object?> _decode(Object? json) {
    if (json is Map) {
      return {for (final entry in json.entries) '${entry.key}': entry.value};
    }
    if (json is String) {
      final Object? decoded;
      try {
        decoded = jsonDecode(json);
      } on FormatException catch (error) {
        throw IllegalArgumentException('The service-account document is not valid JSON: ${error.message}');
      }
      if (decoded is Map) {
        return {
          for (final entry in decoded.entries) '${entry.key}': entry.value,
        };
      }
    }
    throw IllegalArgumentException(
      'The service-account document must be a JSON object, '
      'got ${json.runtimeType}.',
    );
  }
}
