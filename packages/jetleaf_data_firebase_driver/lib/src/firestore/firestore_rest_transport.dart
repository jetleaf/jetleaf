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

import 'dart:async' show Future, Stream;
import 'dart:math' show Random;

import 'package:firebase_admin_sdk/firebase_admin_sdk.dart' show AppOptions, Credential, FirebaseApp;
import 'package:google_cloud_firestore/google_cloud_firestore.dart' show Settings;
import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart' hide Document;
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:meta/meta.dart';

import '../firebase_credentials.dart';
import '../firebase_driver_config.dart';
import '../firebase_exception_translator.dart';
import './firestore_admin_executor.dart';

/// Firestore transport backed by the Firebase Admin SDK.
///
/// It initializes a [FirebaseApp] from the loaded [FirebaseCredentials] (or
/// from application default credentials when the configuration has no
/// credentials path), takes the app's Firestore service, and implements
/// [FirestoreTransport] on top of it. The generated REST client is no longer
/// used: document CRUD, queries, count aggregations and transactions all go
/// through the SDK, which owns authentication, retries and the wire format.
///
/// The class keeps the historical `FirestoreRestTransport` name because it is
/// wired by name in the adapter's auto-configuration. [FirestoreAdminTransport]
/// is an alias for the same type.
///
/// ### Supported filter operators
/// A [FirestoreQuery] filter is a field map. A literal value means equality.
/// An operator map supports `$eq`, `$ne`, `$gt`, `$gte`, `$lt`, `$lte`, `$in`,
/// `$nin` and `$array-contains`, plus the top-level `$and` and `$or`
/// combinators. `$eq: null` and `$ne: null` become the Firestore null checks.
/// Anything else, such as `$regex` or `$exists`, is rejected with
/// [UnsupportedOperationException] because Firestore cannot evaluate it.
///
/// ### Update operators
/// [updateDocument], [updateDocuments] and the transaction equivalents accept
/// plain field values, which are written, and the operators `$set`, `$unset`
/// and `$inc`. `$inc` uses Firestore field transforms, so it is applied by the
/// server without a read-modify-write race.
///
/// ### Contract and invariants
/// - A project id is required; `validateFirestore` rejects a
///   configuration without one.
/// - When the configuration has a credentials path, the app uses that service
///   account; otherwise it uses application default credentials.
/// - A configured Firestore emulator host is handed to the SDK through its
///   environment override, so the emulator wins over the production endpoint.
/// - Returned documents carry the document id under `_id`, the convention of
///   `FirestoreDatabaseClient.DOCUMENT_ID_FIELD`; the id is not written into
///   the stored fields unless the caller supplied it.
/// - Every failure leaves as a [DataAccessException] subtype, never as a
///   `FirestoreException` or a `FirebaseAppException`.
/// - [getDocument] treats a missing document as absent, not as an error.
/// - [close] is idempotent and terminal: later operations throw
///   [IllegalStateException].
///
/// ### Notes
/// The SDK owns its HTTP stack, so the [client] constructor parameter is kept
/// only for source compatibility with the existing auto-configuration. It is
/// not used for Firestore traffic; it is closed by [close] when `ownsClient`
/// is `true`.
///
/// ### Example
/// ```dart
/// final transport = FirestoreRestTransport(
///   config: FirebaseConfig(
///     projectId: 'demo',
///     credentialsPath: '/secrets/service-account.json',
///   ),
/// );
/// final query = FirestoreQuery('users', filter: {'age': {'\$gte': 18}});
/// for (final user in await transport.queryDocuments(query)) {
///   print(user['_id']);
/// }
/// ```
///
/// ### See Also
/// - [FirestoreQuery]
/// - [FirebaseExceptionTranslator]
/// - [FirebaseCredentials]
final class FirestoreRestTransport implements FirestoreTransport {
  /// Number of transports created in this isolate.
  ///
  /// Each real transport owns its own [FirebaseApp] so closing one cannot
  /// terminate the Firestore client of another. The counter makes the app
  /// names unique within the isolate.
  static int _instances = 0;

  /// The adapter configuration providing project, credentials and emulator
  /// settings.
  final FirebaseConfig config;

  /// The Firestore database id addressed by this transport, `(default)` when
  /// not set.
  final String databaseId;

  /// Translator applied to errors raised by the SDK.
  final DatabaseExceptionTranslator translator;

  /// The backend operations used by this transport.
  final FirestoreExecutor _executor;

  /// The app this transport created, or `null` when an executor was injected.
  final FirebaseApp? _app;

  /// The HTTP client kept only to close it when this transport owns it.
  final http.Client? _client;

  /// Whether [close] closes [_client].
  final bool _ownsClient;

  /// Whether [close] has run.
  bool _closed = false;

  /// Creates a Firestore transport over the Firebase Admin SDK.
  ///
  /// ### Parameters
  /// - [config]: project, credentials and emulator settings. A project id is
  ///   required.
  /// - [credentials]: already loaded service account; when omitted, the
  ///   credentials file named by [FirebaseConfig.getCredentialsPath] is loaded,
  ///   and application default credentials are used when that is absent too.
  /// - [client]: retained for compatibility with the auto-configuration. The
  ///   SDK owns Firestore's HTTP stack, so this client is not used for
  ///   Firestore requests.
  /// - [databaseId]: the Firestore database, `(default)` by default.
  /// - [translator]: error translator; defaults to
  ///   [FirebaseExceptionTranslator].
  /// - [ownsClient]: whether [close] closes [client]. Defaults to `false`
  ///   because a client can be shared.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when no project id is configured, when the
  /// credentials file cannot be loaded, or when [ownsClient] is `true` without
  /// a [client].
  factory FirestoreRestTransport({
    required FirebaseConfig config,
    FirebaseCredentials? credentials,
    http.Client? client,
    String databaseId = '(default)',
    DatabaseExceptionTranslator translator = const FirebaseExceptionTranslator(),
    bool ownsClient = false,
  }) {
    if (ownsClient && client == null) {
      throw IllegalArgumentException('ownsClient can only be true when an http.Client is supplied.');
    }
    final app = _initializeApp(config, credentials);
    try {
      final firestore = app.firestore(
        databaseId: databaseId,
        settings: buildSettings(config, databaseId),
      );
      return FirestoreRestTransport._(
        config: config,
        app: app,
        executor: GoogleFirestoreExecutor(firestore),
        client: client,
        databaseId: databaseId,
        translator: translator,
        ownsClient: ownsClient,
      );
    } on Object {
      // The app was created only for this client; do not leave it registered
      // when the client cannot be built.
      app.close().ignore();
      rethrow;
    }
  }

  /// Creates a transport with already resolved parts.
  FirestoreRestTransport._({
    required this.config,
    required FirebaseApp app,
    required FirestoreExecutor executor,
    required http.Client? client,
    required this.databaseId,
    required this.translator,
    required bool ownsClient,
  }) : _app = app,
       _executor = executor,
       _client = client,
       _ownsClient = ownsClient;

  /// Creates a transport over an already built [FirestoreExecutor].
  ///
  /// It exists for tests: the executor can be an in-memory fake, so no
  /// network, credentials or Firebase app are needed. The transport does not
  /// create an app in this mode, and [close] closes [executor] instead of an
  /// app.
  ///
  /// ### Parameters
  /// - [config]: project and database settings used for validation and paths.
  /// - [executor]: the backend operations to delegate to.
  /// - [databaseId]: the Firestore database, `(default)` by default.
  /// - [translator]: error translator; defaults to
  ///   [FirebaseExceptionTranslator].
  @visibleForTesting
  FirestoreRestTransport.withExecutor({
    required this.config,
    required FirestoreExecutor executor,
    this.databaseId = '(default)',
    this.translator = const FirebaseExceptionTranslator(),
  }) : _executor = executor,
       _app = null,
       _client = null,
       _ownsClient = false;

  /// Initializes the Firebase app used by a real transport.
  ///
  /// [credentials], when supplied, is used as-is; otherwise a configured
  /// credentials path is loaded with [FirebaseCredentials] and turned into a
  /// service-account credential. Without either, the SDK uses application
  /// default credentials. The app name is unique per transport so [close] can
  /// delete it without affecting another transport.
  static FirebaseApp _initializeApp(
    FirebaseConfig config,
    FirebaseCredentials? credentials,
  ) {
    config.validateFirestore();
    final projectId = config.getProjectId()!;
    final name = 'jetleaf-$projectId-${_instances++}';
    final credentialsPath = config.getCredentialsPath();

    final loaded =
        credentials ??
        (credentialsPath != null && credentialsPath.trim().isNotEmpty
            ? FirebaseCredentials.fromFile(
                credentialsPath,
                projectId: projectId,
              )
            : null);

    if (loaded != null) {
      final account = loaded.credentials;
      return FirebaseApp.initializeApp(
        name: name,
        options: AppOptions(
          projectId: projectId,
          credential: Credential.fromServiceAccountParams(
            email: account.email,
            privateKey: account.privateKey,
            projectId: loaded.projectId ?? projectId,
            clientId: account.clientId.identifier,
          ),
        ),
      );
    }

    return FirebaseApp.initializeApp(
      name: name,
      options: AppOptions(
        projectId: projectId,
        credential: Credential.fromApplicationDefaultCredentials(),
      ),
    );
  }

  /// Builds the SDK settings for [config] and [databaseId].
  ///
  /// It sets the project and database explicitly and, when an emulator host is
  /// configured, overrides `FIRESTORE_EMULATOR_HOST`. Credentials are filled in
  /// by the admin SDK from the app, so they are not set here.
  ///
  /// ### Parameters
  /// - [config]: the Firebase configuration.
  /// - [databaseId]: the Firestore database id.
  ///
  /// ### Returns
  /// Settings ready to be handed to [FirebaseApp.firestore].
  @visibleForTesting
  static Settings buildSettings(FirebaseConfig config, String databaseId) {
    final emulator = config.getFirestoreEmulatorHost();
    return Settings(
      projectId: config.getProjectId(),
      databaseId: databaseId,
      environmentOverride: emulator == null
          ? null
          : {'FIRESTORE_EMULATOR_HOST': emulator},
    );
  }

  @override
  String newDocumentId() {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return List.generate(
      20,
      (_) => alphabet[random.nextInt(alphabet.length)],
      growable: false,
    ).join();
  }

  @override
  Future<Map<String, Object?>> insertDocument(
    String collectionPath,
    Map<String, Object?> document, {
    String? documentId,
  }) async {
    _ensureOpen();
    final explicitId = document['_id'];
    final id =
        documentId ??
        (explicitId is String && explicitId.isNotEmpty
          ? explicitId
          : newDocumentId());
    final path = _documentPath(collectionPath, id);
    final stored = await _guard(
      'inserting document $path',
      () => _executor.createDocument(path, document),
    );
    return {...stored.data, '_id': stored.id};
  }

  @override
  Future<Map<String, Object?>?> getDocument(
    String collectionPath,
    String documentId,
  ) async {
    _ensureOpen();
    final path = _documentPath(collectionPath, documentId);
    final stored = await _guard(
      'getting document $path',
      () => _executor.getDocument(path),
    );
    return stored == null ? null : {...stored.data, '_id': stored.id};
  }

  @override
  Future<void> setDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> document, {
    bool merge = false,
  }) {
    _ensureOpen();
    final path = _documentPath(collectionPath, documentId);
    return _guard(
      'writing document $path',
      () => _executor.setDocument(path, document, merge: merge),
    );
  }

  @override
  Future<void> updateDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> update,
  ) {
    _ensureOpen();
    final updates = _buildUpdates(update);
    if (updates.isEmpty) return Future<void>.value();
    final path = _documentPath(collectionPath, documentId);
    return _guard(
      'updating document $path',
      () => _executor.updateDocument(path, updates),
    );
  }

  @override
  Future<void> deleteDocument(String collectionPath, String documentId) {
    _ensureOpen();
    final path = _documentPath(collectionPath, documentId);
    return _guard(
      'deleting document $path',
      () => _executor.deleteDocument(path),
    );
  }

  @override
  Future<int> updateDocuments(
    String collectionPath,
    Map<String, Object?> filter,
    Map<String, Object?> update, {
    int? limit,
  }) async {
    _ensureOpen();
    final documents = await _queryRaw(
      FirestoreQuery(collectionPath, filter: filter, limit: limit),
    );
    final writes = <FirestoreWrite>[];
    for (final document in documents) {
      final updates = _buildUpdates(update);
      if (updates.isEmpty) continue;
      writes.add(
        FirestoreUpdateWrite(
          _documentPath(collectionPath, document.id),
          updates,
        ),
      );
    }
    if (writes.isEmpty) return 0;
    await _guard(
      'updating documents in $collectionPath',
      () => _executor.commit(writes),
    );
    return writes.length;
  }

  @override
  Future<int> deleteDocuments(
    String collectionPath,
    Map<String, Object?> filter, {
    int? limit,
  }) async {
    _ensureOpen();
    final documents = await _queryRaw(
      FirestoreQuery(collectionPath, filter: filter, limit: limit),
    );
    if (documents.isEmpty) return 0;
    final writes = <FirestoreWrite>[
      for (final document in documents)
        FirestoreDeleteWrite(_documentPath(collectionPath, document.id)),
    ];
    await _guard(
      'deleting documents in $collectionPath',
      () => _executor.commit(writes),
    );
    return writes.length;
  }

  @override
  Future<List<Map<String, Object?>>> queryDocuments(FirestoreQuery query) async {
    _ensureOpen();
    final documents = await _queryRaw(query);
    return [
      for (final document in documents)
        {...document.data, '_id': document.id},
    ];
  }

  @override
  Future<int> countDocuments(String collectionPath, Map<String, Object?> filter) {
    _ensureOpen();
    _validateCollectionPath(collectionPath);
    final spec = FirestoreQuerySpec(
      collectionPath,
      filter: _buildFilter(filter),
    );
    return _guard(
      'counting documents in $collectionPath',
      () => _executor.count(spec),
    );
  }

  @override
  bool supportsTransactions() => true;

  @override
  Future<FirestoreTransaction> beginTransaction() async {
    _ensureOpen();
    final session = await _guard(
      'beginning a transaction',
      () => _executor.beginTransaction(),
    );
    return FirestoreRestTransaction(this, session);
  }

  @override
  bool supportsStreaming() => false;

  @override
  Stream<List<Map<String, Object?>>> streamDocuments(FirestoreQuery query) {
    throw UnsupportedOperationException(
      'The Firestore Admin SDK exposed by this driver has no live query '
      'stream; poll queryDocuments instead.',
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      final app = _app;
      if (app != null) {
        await FirebaseApp.deleteApp(app);
      } else {
        await _executor.close();
      }
    } finally {
      if (_ownsClient) {
        _client?.close();
      }
    }
  }

  /// Runs [action], translating every failure into a Jetleaf type.
  ///
  /// Jetleaf exceptions are rethrown unchanged. The SDK's argument, state and
  /// unsupported errors become the matching Jetleaf exception, and everything
  /// else - Firestore and app failures included - goes through [translator].
  Future<T> _guard<T>(String operation, Future<T> Function() action) async {
    try {
      return await action();
    } on RuntimeException {
      rethrow;
    } on ArgumentError catch (error) {
      throw IllegalArgumentException('Invalid Firestore request while $operation: ${error.message}');
    } on StateError catch (error) {
      throw IllegalStateException('Firestore is not in a usable state while $operation: ${error.message}');
    } on UnsupportedError catch (error) {
      throw UnsupportedOperationException('Firestore cannot perform this operation while $operation: ${error.message}');
    } on Exception catch (error) {
      throw translator.translate(error, sql: operation);
    } on Error catch (error) {
      throw translator.translate(error, sql: operation);
    }
  }

  /// Reads [query] through the executor.
  Future<List<FirestoreDocument>> _queryRaw(FirestoreQuery query) {
    final spec = FirestoreQuerySpec(
      query.getCollectionPath(),
      filter: _buildFilter(query.getFilter()),
      orderBy: [
        for (final order in query.getOrderBy())
          FirestoreSortOrder(
            order.getField(),
            descending: order.isDescending(),
          ),
      ],
      limit: query.getLimit(),
      offset: query.getOffset(),
    );
    return _guard(
      'querying collection ${query.getCollectionPath()}',
      () => _executor.query(spec),
    );
  }

  /// Parses a Jetleaf filter document into a filter tree.
  ///
  /// Returns `null` for an empty document. Several conditions are combined
  /// with AND, matching the adapter's documented filter semantics.
  FirestoreFilterNode? _buildFilter(Map<String, Object?> filter) {
    if (filter.isEmpty) return null;
    final conditions = <FirestoreFilterNode>[];
    for (final entry in filter.entries) {
      final key = entry.key;
      if (key == r'$and' || key == r'$or') {
        final branches = entry.value;
        if (branches is! List || branches.isEmpty) {
          throw IllegalArgumentException('The "$key" filter needs a non-empty list of filter documents.');
        }
        final nested = <FirestoreFilterNode>[];
        for (final branch in branches) {
          if (branch is! Map) {
            throw IllegalArgumentException('Every "$key" branch must be a filter document, got ${branch.runtimeType}.');
          }
          final built = _buildFilter({
            for (final item in branch.entries) '${item.key}': item.value,
          });
          if (built != null) nested.add(built);
        }
        if (nested.isEmpty) continue;
        conditions.add(
          nested.length == 1
              ? nested.single
              : FirestoreCompositeCondition(key == r'$and', nested),
        );
        continue;
      }
      if (key.startsWith(r'$')) {
        throw UnsupportedOperationException('The Firestore transport does not support the "$key" filter operator.');
      }
      final value = entry.value;
      if (value is Map) {
        for (final operator in value.entries) {
          conditions.add(_operatorCondition(key, '${operator.key}', operator.value));
        }
      } else {
        conditions.add(FirestoreFieldCondition(key, FirestoreFilterOperator.equal, value));
      }
    }
    if (conditions.isEmpty) return null;
    return conditions.length == 1
      ? conditions.single
      : FirestoreCompositeCondition(true, conditions);
  }

  /// Converts one field operator (`$gte`, `$in`, ...) into a condition.
  ///
  /// Null checks use the dedicated operators because Firestore represents
  /// them as unary filters. Unknown operators are rejected instead of being
  /// silently ignored.
  FirestoreFieldCondition _operatorCondition(
    String field,
    String operator,
    Object? value,
  ) {
    switch (operator) {
      case r'$eq':
        return value == null
          ? FirestoreFieldCondition(field, FirestoreFilterOperator.isNull)
          : FirestoreFieldCondition(
              field,
              FirestoreFilterOperator.equal,
              value,
            );
      case r'$ne':
        return value == null
          ? FirestoreFieldCondition(field, FirestoreFilterOperator.isNotNull)
          : FirestoreFieldCondition(
              field,
              FirestoreFilterOperator.notEqual,
              value,
            );
      case r'$gt':
        return FirestoreFieldCondition(
          field,
          FirestoreFilterOperator.greaterThan,
          value,
        );
      case r'$gte':
        return FirestoreFieldCondition(
          field,
          FirestoreFilterOperator.greaterThanOrEqual,
          value,
        );
      case r'$lt':
        return FirestoreFieldCondition(
          field,
          FirestoreFilterOperator.lessThan,
          value,
        );
      case r'$lte':
        return FirestoreFieldCondition(
          field,
          FirestoreFilterOperator.lessThanOrEqual,
          value,
        );
      case r'$in':
        return FirestoreFieldCondition(
          field,
          FirestoreFilterOperator.isIn,
          _requireList(field, operator, value),
        );
      case r'$nin':
        return FirestoreFieldCondition(
          field,
          FirestoreFilterOperator.notIn,
          _requireList(field, operator, value),
        );
      case r'$array-contains':
        return FirestoreFieldCondition(
          field,
          FirestoreFilterOperator.arrayContains,
          value,
        );
      default:
        throw UnsupportedOperationException('The Firestore transport does not support the "$operator" filter operator on "$field".');
    }
  }

  /// Validates that a list-only operator received a list.
  List<Object?> _requireList(String field, String operator, Object? value) {
    if (value is List) return value;
    throw IllegalArgumentException('The "$operator" filter on "$field" needs a List value, got ${value.runtimeType}.');
  }

  /// Parses a Jetleaf update document into field updates.
  ///
  /// Plain keys and `$set` become set updates, `$unset` becomes unset updates
  /// and `$inc` becomes an increment transform. An empty result means there is
  /// nothing to write.
  List<FirestoreFieldUpdate> _buildUpdates(Map<String, Object?> update) {
    final updates = <FirestoreFieldUpdate>[];
    for (final entry in update.entries) {
      final key = entry.key;
      final value = entry.value;
      switch (key) {
        case r'$set':
          if (value is! Map) {
            throw IllegalArgumentException('The "\$set" update needs a field map, got ${value.runtimeType}.');
          }
          for (final item in value.entries) {
            updates.add(FirestoreSetField('${item.key}', item.value));
          }
        case r'$unset':
          if (value is List) {
            for (final item in value) {
              updates.add(FirestoreUnsetField('$item'));
            }
          } else if (value is Map) {
            for (final item in value.keys) {
              updates.add(FirestoreUnsetField('$item'));
            }
          } else {
            throw IllegalArgumentException('The "\$unset" update needs a list of field names or a map, got ${value.runtimeType}.');
          }
        case r'$inc':
          if (value is! Map) {
            throw IllegalArgumentException('The "\$inc" update needs a field map, got ${value.runtimeType}.');
          }
          for (final item in value.entries) {
            final delta = item.value;
            if (delta is! num) {
              throw IllegalArgumentException('The "\$inc" value for "${item.key}" must be a number, got ${delta.runtimeType}.');
            }
            updates.add(FirestoreIncrementField('${item.key}', delta));
          }
        default:
          if (key.startsWith(r'$')) {
            throw UnsupportedOperationException('The Firestore transport does not support the "$key" update operator.');
          }
          updates.add(FirestoreSetField(key, value));
      }
    }
    return updates;
  }

  /// Rejects operations after [close].
  void _ensureOpen() {
    if (_closed) {
      throw IllegalStateException('This FirestoreRestTransport has been closed');
    }
  }

  /// Validates a collection path and returns the document path inside it.
  String _documentPath(String collectionPath, String documentId) {
    _validateCollectionPath(collectionPath);
    if (documentId.isEmpty || documentId.contains('/')) {
      throw IllegalArgumentException('A Firestore document id must be non-empty and must not contain "/", got "$documentId".');
    }
    return '$collectionPath/$documentId';
  }

  /// Rejects a collection path with an empty segment.
  void _validateCollectionPath(String collectionPath) {
    final segments = collectionPath.split('/');
    if (segments.isEmpty || segments.any((segment) => segment.isEmpty)) {
      throw IllegalArgumentException('A Firestore collection path must be a non-empty sequence of segments separated by "/", got "$collectionPath".');
    }
  }
}

/// Alias for [FirestoreRestTransport] named after its actual backend.
///
/// The type is the same class; the alias exists because the historical name
/// says REST while the implementation now uses the Firebase Admin SDK.
typedef FirestoreAdminTransport = FirestoreRestTransport;

/// [FirestoreTransaction] backed by a Firebase Admin SDK transaction session.
///
/// Reads execute against the transaction snapshot. Writes are buffered by the
/// session and applied by [commit] atomically, which both satisfies
/// Firestore's rule that reads precede writes and makes a failed commit leave
/// nothing applied.
///
/// ### Contract and invariants
/// - Exactly one of [commit] or [rollback] ends the transaction; any operation
///   afterwards throws [IllegalStateException], including after a failed
///   commit.
/// - The transaction stays open until it is ended, so callers should end it in
///   a `finally`.
///
/// ### Notes
/// The underlying SDK transaction may be retried on transient failures. Reads
/// are delivered once, from the first attempt, while writes are replayed on
/// each attempt; keep the work inside a transaction free of side effects
/// outside Firestore.
///
/// ### See Also
/// - [FirestoreTransaction]
/// - [FirestoreRestTransport]
final class FirestoreRestTransaction implements FirestoreTransaction {
  /// Transport that owns the executor and configuration.
  final FirestoreRestTransport _transport;

  /// The backend transaction session.
  final FirestoreExecutorSession _session;

  /// Whether [commit] or [rollback] already ran.
  bool _finished = false;

  /// Creates a transaction handle; only [FirestoreRestTransport] does.
  FirestoreRestTransaction(this._transport, this._session);

  @override
  Future<Map<String, Object?>?> getDocument(
    String collectionPath,
    String documentId,
  ) {
    _ensureActive();
    final path = _transport._documentPath(collectionPath, documentId);
    return _transport._guard(
      'getting document $path in a transaction',
      () async {
        final stored = await _session.getDocument(path);
        return stored == null
            ? null
            : {...stored.data, '_id': stored.id};
      },
    );
  }

  @override
  Future<void> setDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> document, {
    bool merge = false,
  }) {
    _ensureActive();
    _session.setDocument(
      _transport._documentPath(collectionPath, documentId),
      document,
      merge: merge,
    );
    return Future<void>.value();
  }

  @override
  Future<void> updateDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> update,
  ) {
    _ensureActive();
    final updates = _transport._buildUpdates(update);
    if (updates.isEmpty) return Future<void>.value();
    _session.updateDocument(
      _transport._documentPath(collectionPath, documentId),
      updates,
    );
    return Future<void>.value();
  }

  @override
  Future<void> deleteDocument(String collectionPath, String documentId) {
    _ensureActive();
    _session.deleteDocument(
      _transport._documentPath(collectionPath, documentId),
    );
    return Future<void>.value();
  }

  @override
  Future<int> updateDocuments(
    String collectionPath,
    Map<String, Object?> filter,
    Map<String, Object?> update, {
    int? limit,
  }) async {
    _ensureActive();
    final spec = FirestoreQuerySpec(
      collectionPath,
      filter: _transport._buildFilter(filter),
      limit: limit,
    );
    final documents = await _transport._guard(
      'querying collection $collectionPath in a transaction',
      () => _session.query(spec),
    );
    var updated = 0;
    for (final document in documents) {
      final updates = _transport._buildUpdates(update);
      if (updates.isEmpty) continue;
      _session.updateDocument(
        _transport._documentPath(collectionPath, document.id),
        updates,
      );
      updated++;
    }
    return updated;
  }

  @override
  Future<int> deleteDocuments(
    String collectionPath,
    Map<String, Object?> filter, {
    int? limit,
  }) async {
    _ensureActive();
    final spec = FirestoreQuerySpec(
      collectionPath,
      filter: _transport._buildFilter(filter),
      limit: limit,
    );
    final documents = await _transport._guard(
      'querying collection $collectionPath in a transaction',
      () => _session.query(spec),
    );
    for (final document in documents) {
      _session.deleteDocument(
        _transport._documentPath(collectionPath, document.id),
      );
    }
    return documents.length;
  }

  @override
  Future<List<Map<String, Object?>>> queryDocuments(FirestoreQuery query) {
    _ensureActive();
    final spec = FirestoreQuerySpec(
      query.getCollectionPath(),
      filter: _transport._buildFilter(query.getFilter()),
      orderBy: [
        for (final order in query.getOrderBy())
          FirestoreSortOrder(
            order.getField(),
            descending: order.isDescending(),
          ),
      ],
      limit: query.getLimit(),
      offset: query.getOffset(),
    );
    return _transport._guard(
      'querying collection ${query.getCollectionPath()} in a transaction',
      () async {
        final documents = await _session.query(spec);
        return [
          for (final document in documents)
            {...document.data, '_id': document.id},
        ];
      },
    );
  }

  @override
  Future<int> countDocuments(
    String collectionPath,
    Map<String, Object?> filter,
  ) {
    _ensureActive();
    _transport._validateCollectionPath(collectionPath);
    final spec = FirestoreQuerySpec(
      collectionPath,
      filter: _transport._buildFilter(filter),
    );
    return _transport._guard(
      'counting documents in $collectionPath in a transaction',
      () => _session.count(spec),
    );
  }

  @override
  Future<void> commit() async {
    _ensureActive();
    _finished = true;
    await _transport._guard(
      'committing a transaction',
      _session.commit,
    );
  }

  @override
  Future<void> rollback() async {
    _ensureActive();
    _finished = true;
    await _transport._guard(
      'rolling back a transaction',
      _session.rollback,
    );
  }

  /// Rejects use after [commit] or [rollback].
  void _ensureActive() {
    _transport._ensureOpen();
    if (_finished) {
      throw IllegalStateException(
        'This Firestore transaction has already been committed or rolled back',
      );
    }
  }
}
