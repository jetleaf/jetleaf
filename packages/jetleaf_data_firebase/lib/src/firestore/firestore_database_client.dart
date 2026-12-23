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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/driver.dart';

import '../transport/firestore_transport.dart';

/// {@template jetleaf_firestore_database_client}
/// A [DatabaseClient] backed by a [FirestoreTransport].
///
/// It is the document half of a Firestore connection: SQL is not available
/// ([supportsSql] is `false`), document operations are ([supportsDocuments] is
/// `true`), and the `DocumentCapableClient` methods map Jetleaf's
/// collection/filter/sort/limit/skip shape onto [FirestoreQuery] and the
/// transport's CRUD calls.
///
/// The client also exposes id-addressed reads and writes ([getDocument],
/// [setDocument], [updateDocument], [deleteDocument]) because a document store
/// addresses one record by id, not only by filter, and the
/// `DocumentCapableClient` contract has no id parameter.
///
/// Transactions are available only when the transport supports them. When it
/// does, [beginTransaction] opens one and every document operation on this
/// client runs inside it until [commitTransaction] or [rollbackTransaction].
///
/// ### Contract and invariants
/// - Every transport failure is translated through
///   [DatabaseExceptionTranslator], so callers see [DataAccessException]
///   subtypes instead of raw driver errors.
/// - Unsupported capabilities throw [UnsupportedOperationException] with the
///   reason; they never silently do nothing.
/// - After [close] the client rejects operations with [IllegalStateException].
/// - One client is not shared between isolates; a connection factory hands out
///   one per lease.
///
/// ### Example
/// ```dart
/// final client = FirestoreDatabaseClient(transport);
/// await client.insertDocument('users', {'name': 'Ada'});
/// final adults = await client.findDocuments(
///   'users',
///   {'age': {'\$gte': 18}},
///   sort: {'name': 1},
///   limit: 10,
/// );
/// ```
///
/// ### See Also
/// - [FirestoreTransport]
/// - [FirestoreQuery]
/// - [FirestoreTransaction]
/// {@endtemplate}
final class FirestoreDatabaseClient extends DatabaseClient implements DocumentCapableClient {
  /// {@template jetleaf_firestore_database_client_class}
  /// Reflective [Class] handle for [FirestoreDatabaseClient].
  ///
  /// It identifies the client type in the runtime registry without mirrors
  /// and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirestoreDatabaseClient> CLASS = Class<FirestoreDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_firestore_database_client_document_id_field}
  /// The field name the client and transports use to carry a document id
  /// inside a returned field map.
  ///
  /// Firestore keeps the id in the document path, but
  /// `DocumentCapableClient` returns only maps. Transports therefore add the
  /// id under this key, and the client accepts it as an explicit id on insert.
  /// It is `_id`, the same convention document stores use, so mapping code has
  /// one name to look for.
  /// {@endtemplate}
  static const String DOCUMENT_ID_FIELD = '_id';

  /// {@template jetleaf_firestore_database_client_transport}
  /// The transport this client sends every operation to.
  ///
  /// Set once in the constructor and never replaced. Whether [close] closes it
  /// depends on [_ownsTransport]: a client built directly around a transport
  /// owns it, while one leased by [FirestoreConnectionFactory] does not,
  /// because the factory shares a single transport between all leases and
  /// closes it itself.
  /// {@endtemplate}
  final FirestoreTransport _transport;

  /// {@template jetleaf_firestore_database_client_owns_transport}
  /// Whether [close] is responsible for closing [_transport].
  ///
  /// It is `true` for a directly constructed client - the usual case when an
  /// application creates its own transport - and `false` for a client handed
  /// out by [FirestoreConnectionFactory], whose transport outlives individual
  /// leases. The flag only affects [close]; every operation still uses the
  /// shared transport.
  /// {@endtemplate}
  final bool _ownsTransport;

  /// {@template jetleaf_firestore_database_client_translator}
  /// The translator that turns transport errors into Jetleaf exceptions.
  ///
  /// Defaults to [DefaultDatabaseExceptionTranslator]; a driver with structured
  /// error codes injects its own.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_firestore_database_client_transaction}
  /// The active transaction, or `null` when operations run against the live
  /// store.
  ///
  /// Every document operation reads it and prefers it over the transport, so
  /// opening a transaction changes where subsequent calls go without changing
  /// the call sites.
  /// {@endtemplate}
  FirestoreTransaction? _transaction;

  /// {@template jetleaf_firestore_database_client_closed}
  /// Whether [close] has run.
  ///
  /// It makes [close] idempotent and lets [checkOpen] reject later operations.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_firestore_database_client_constructor}
  /// Creates a client over [transport].
  ///
  /// ### Parameters
  /// - [transport]: the Firestore transport that performs the actual reads and
  ///   writes.
  /// - [ownsTransport]: whether [close] should close [transport]. Defaults to
  ///   `true`, which suits a client that created or received the transport for
  ///   its own use. [FirestoreConnectionFactory] passes `false` because it
  ///   shares one transport between leases and closes it when the factory is
  ///   closed.
  /// - [translator]: the error translator; defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  FirestoreDatabaseClient(
    this._transport, {
    bool ownsTransport = true,
    DatabaseExceptionTranslator translator = const DefaultDatabaseExceptionTranslator(),
  })  : _ownsTransport = ownsTransport,
        _translator = translator;

  /// {@template jetleaf_firestore_database_client_get_transport}
  /// Returns the transport this client is bound to.
  ///
  /// ### Returns
  /// The transport supplied to the constructor, never `null`.
  ///
  /// ### Notes
  /// Exposing it lets a caller reach transport-only features such as
  /// [FirestoreTransport.streamDocuments] without rebuilding the client.
  /// {@endtemplate}
  FirestoreTransport getTransport() => _transport;

  /// {@template jetleaf_firestore_database_client_is_in_transaction}
  /// Reports whether a transaction is currently open on this client.
  ///
  /// ### Returns
  /// `true` between a successful [beginTransaction] and the following
  /// [commitTransaction] or [rollbackTransaction].
  /// {@endtemplate}
  bool isInTransaction() => _transaction != null;

  @override
  bool supportsSql() => false;

  @override
  bool supportsDocuments() => true;

  @override
  bool supportsStreaming() => _transport.supportsStreaming();

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) {
    throw UnsupportedOperationException('Firestore does not support SQL statements; use the document operations instead');
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) {
    throw UnsupportedOperationException('Firestore does not support SQL statements; use the document operations instead');
  }

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) {
    throw UnsupportedOperationException('Firestore has no SQL cursor; stream documents with streamDocuments instead');
  }

  @override
  Future<int?> getLastInsertId() {
    throw UnsupportedOperationException('Firestore document ids are strings carried in $DOCUMENT_ID_FIELD; there is no integer last insert id');
  }

  @override
  Future<void> beginTransaction() async {
    _checkOpen();
    if (!_transport.supportsTransactions()) {
      throw UnsupportedOperationException('${_transport.runtimeType} does not support Firestore transactions');
    }
    if (_transaction != null) {
      throw IllegalStateException('A Firestore transaction is already active on this client');
    }
    _transaction = await _guard('beginTransaction', _transport.beginTransaction);
  }

  @override
  Future<void> commitTransaction() async {
    _checkOpen();
    final transaction = _transaction;
    if (transaction == null) {
      throw IllegalStateException('There is no active Firestore transaction to commit');
    }
    try {
      await _guard('commitTransaction', transaction.commit);
    } finally {
      _transaction = null;
    }
  }

  @override
  Future<void> rollbackTransaction() async {
    _checkOpen();
    final transaction = _transaction;
    if (transaction == null) {
      throw IllegalStateException('There is no active Firestore transaction to roll back');
    }
    try {
      await _guard('rollbackTransaction', transaction.rollback);
    } finally {
      _transaction = null;
    }
  }

  @override
  Future<void> setReadOnly(bool readOnly) {
    throw UnsupportedOperationException('Firestore transactions have no read-only hint; the transport decides what a transaction may read');
  }

  @override
  Future<void> resetTransactionState() async {
    final transaction = _transaction;
    _transaction = null;
    if (transaction != null) {
      await transaction.rollback();
    }
  }

  @override
  bool supportsIsolationLevels() => false;

  @override
  Future<void> setIsolationLevel(Isolation isolation) {
    throw UnsupportedOperationException('Firestore does not support transaction isolation levels');
  }

  @override
  bool supportsSavepoints() => false;

  @override
  Future<void> createSavepoint(String name) {
    throw UnsupportedOperationException('Firestore does not support savepoints');
  }

  @override
  Future<void> rollbackToSavepoint(String name) {
    throw UnsupportedOperationException('Firestore does not support savepoints');
  }

  @override
  Future<void> releaseSavepoint(String name) {
    throw UnsupportedOperationException('Firestore does not support savepoints');
  }

  /// {@template jetleaf_firestore_database_client_get_document}
  /// Reads one document by id.
  ///
  /// ### Parameters
  /// - [collection]: the collection path.
  /// - [documentId]: the document id.
  ///
  /// ### Returns
  /// The stored field map, or `null` when the document does not exist.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<Map<String, Object?>?> getDocument(String collection, String documentId) {
    _checkOpen();
    return _guard('getDocument($collection/$documentId)', () {
      final transaction = _transaction;
      return transaction == null
          ? _transport.getDocument(collection, documentId)
          : transaction.getDocument(collection, documentId);
    });
  }

  /// {@template jetleaf_firestore_database_client_set_document}
  /// Writes one document by id.
  ///
  /// ### Parameters
  /// - [collection]: the collection path.
  /// - [documentId]: the id to write.
  /// - [document]: the field map.
  /// - [merge]: when `true`, keeps fields absent from [document]; defaults to
  ///   replacing the whole document.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<void> setDocument(
    String collection,
    String documentId,
    Map<String, Object?> document, {
    bool merge = false,
  }) {
    _checkOpen();
    return _guard('setDocument($collection/$documentId)', () {
      final transaction = _transaction;
      return transaction == null
          ? _transport.setDocument(collection, documentId, document, merge: merge)
          : transaction.setDocument(collection, documentId, document, merge: merge);
    });
  }

  /// {@template jetleaf_firestore_database_client_update_document}
  /// Patches one document by id.
  ///
  /// ### Parameters
  /// - [collection]: the collection path.
  /// - [documentId]: the id to patch.
  /// - [update]: field values or update operators to apply.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<void> updateDocument(String collection, String documentId, Map<String, Object?> update) {
    _checkOpen();
    return _guard('updateDocument($collection/$documentId)', () {
      final transaction = _transaction;
      return transaction == null
          ? _transport.updateDocument(collection, documentId, update)
          : transaction.updateDocument(collection, documentId, update);
    });
  }

  /// {@template jetleaf_firestore_database_client_delete_document}
  /// Deletes one document by id.
  ///
  /// Deleting a missing document is not an error, matching Firestore.
  ///
  /// ### Parameters
  /// - [collection]: the collection path.
  /// - [documentId]: the id to delete.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or a
  /// [DataAccessException] subtype when the transport fails.
  /// {@endtemplate}
  Future<void> deleteDocument(String collection, String documentId) {
    _checkOpen();
    return _guard('deleteDocument($collection/$documentId)', () {
      final transaction = _transaction;
      return transaction == null
          ? _transport.deleteDocument(collection, documentId)
          : transaction.deleteDocument(collection, documentId);
    });
  }

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) {
    _checkOpen();
    return _guard('insertDocument($collection)', () async {
      final transaction = _transaction;
      if (transaction == null) {
        return _transport.insertDocument(collection, document);
      }
      final explicitId = document[DOCUMENT_ID_FIELD];
      final documentId = explicitId is String && explicitId.isNotEmpty
          ? explicitId
          : _transport.newDocumentId();
      await transaction.setDocument(collection, documentId, document);
      return {...document, DOCUMENT_ID_FIELD: documentId};
    });
  }

  @override
  Future<int> updateDocuments(
    String collection,
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) {
    _checkOpen();
    return _guard('updateDocuments($collection)', () {
      final transaction = _transaction;
      return transaction == null
          ? _transport.updateDocuments(collection, filter, update)
          : transaction.updateDocuments(collection, filter, update);
    });
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) {
    _checkOpen();
    return _guard('deleteDocuments($collection)', () {
      final transaction = _transaction;
      return transaction == null
          ? _transport.deleteDocuments(collection, filter)
          : transaction.deleteDocuments(collection, filter);
    });
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    _checkOpen();
    final query = FirestoreQuery.fromSortDocument(
      collection,
      sort: sort,
      filter: filter,
      limit: limit,
      offset: skip,
    );
    return _guard('findDocuments($collection)', () {
      final transaction = _transaction;
      return transaction == null
          ? _transport.queryDocuments(query)
          : transaction.queryDocuments(query);
    });
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) {
    _checkOpen();
    return _guard('countDocuments($collection)', () {
      final transaction = _transaction;
      return transaction == null
          ? _transport.countDocuments(collection, filter)
          : transaction.countDocuments(collection, filter);
    });
  }

  /// {@template jetleaf_firestore_database_client_stream_documents}
  /// Streams the documents matching a filter as query snapshots.
  ///
  /// Each event is the full current result set, not a delta, so a listener can
  /// replace its state on every event.
  ///
  /// ### Parameters
  /// - [collection]: the collection path.
  /// - [filter]: the match document; defaults to empty, which matches all.
  /// - [sort]: optional sort document (`{field: 1 | -1}`).
  /// - [limit], [skip]: optional bounds.
  ///
  /// ### Returns
  /// A stream of matching document lists. Transport errors are translated
  /// like request errors.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed or a transaction is
  /// active, and [UnsupportedOperationException] when the transport cannot
  /// stream.
  /// {@endtemplate}
  Stream<List<Map<String, Object?>>> streamDocuments(
    String collection, {
    Map<String, Object?> filter = const {},
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    _checkOpen();
    if (_transaction != null) {
      throw IllegalStateException('Cannot stream Firestore documents while a transaction is active');
    }
    if (!_transport.supportsStreaming()) {
      throw UnsupportedOperationException(
        '${_transport.runtimeType} does not support Firestore query streaming',
      );
    }
    final query = FirestoreQuery.fromSortDocument(
      collection,
      sort: sort,
      filter: filter,
      limit: limit,
      offset: skip,
    );
    return _guardStream('streamDocuments($collection)', _transport.streamDocuments(query));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final transaction = _transaction;
    _transaction = null;
    if (transaction != null) {
      try {
        await transaction.rollback();
      } on Object {
        if (_ownsTransport) await _transport.close();
        rethrow;
      }
    }
    if (_ownsTransport) await _transport.close();
  }

  /// {@template jetleaf_firestore_database_client_guard}
  /// Runs [action], translating transport errors into Jetleaf exceptions.
  ///
  /// A [RuntimeException] from `jetleaf_core` or `jetleaf_data` is already a
  /// Jetleaf exception and is rethrown unchanged; anything else that is an
  /// [Exception] is passed to [DatabaseExceptionTranslator.translate] with
  /// [description] as the failing statement. Dart `Error`s propagate because
  /// they indicate a programming mistake, not a data-access failure.
  ///
  /// ### Parameters
  /// - [description]: the operation label used in the translated message.
  /// - [action]: the transport call to run.
  ///
  /// ### Returns
  /// The value produced by [action].
  ///
  /// ### Throws
  /// [DataAccessException] (or a subtype) for translated transport errors.
  /// {@endtemplate}
  Future<T> _guard<T>(String description, Future<T> Function() action) async {
    try {
      return await action();
    } on RuntimeException {
      rethrow;
    } on Exception catch (error) {
      throw _translator.translate(error, sql: description);
    }
  }

  /// {@template jetleaf_firestore_database_client_guard_stream}
  /// Wraps [source] so its errors are translated like [_guard]'s.
  ///
  /// Jetleaf exceptions pass through, other [Exception]s are translated, and
  /// `Error`s are forwarded unchanged. The stream's data and done events are
  /// untouched.
  ///
  /// ### Parameters
  /// - [description]: the operation label used in translated messages.
  /// - [source]: the transport stream.
  ///
  /// ### Returns
  /// A stream with the same events and translated errors.
  /// {@endtemplate}
  Stream<T> _guardStream<T>(String description, Stream<T> source) {
    return source.transform(
      StreamTransformer<T, T>.fromHandlers(
        handleError: (error, stackTrace, sink) {
          if (error is RuntimeException) {
            sink.addError(error, stackTrace);
          } else if (error is Exception) {
            sink.addError(_translator.translate(error, sql: description), stackTrace);
          } else {
            sink.addError(error, stackTrace);
          }
        },
      ),
    );
  }

  /// {@template jetleaf_firestore_database_client_check_open}
  /// Throws when the client has already been closed.
  ///
  /// Every operation that touches the transport calls it first so a stale
  /// reference fails fast instead of writing through a closed connection.
  ///
  /// ### Throws
  /// [IllegalStateException] when [close] has run.
  /// {@endtemplate}
  void _checkOpen() {
    if (_closed) {
      throw IllegalStateException('This FirestoreDatabaseClient has been closed');
    }
  }
}
