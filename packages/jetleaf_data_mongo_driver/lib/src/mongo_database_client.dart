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

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/driver.dart';
import 'package:meta/meta.dart';
import 'package:mongo_dart/mongo_dart.dart';

import './mongo_exception_translator.dart';
import './mongo_gateway.dart';

/// {@template jetleaf_mongo_driver_database_client}
/// [DatabaseClient] for MongoDB, backed by `mongo_dart`.
///
/// It implements the document capability and rejects the SQL one:
/// [supportsDocuments] is `true`, [supportsSql] is `false`, and every document
/// operation is forwarded to the collection named by its first argument.
/// Filters, update documents, sort order, limit and skip are passed through
/// unchanged, so the full MongoDB query language is available; returned
/// documents are materialized maps owned by the caller.
///
/// ### Transactions
/// `mongo_dart` exposes neither MongoDB client sessions nor the transaction
/// commands built on them. This client therefore reports
/// [hasTransactionSupport] as `false` and every transaction control method
/// ([beginTransaction], [commitTransaction], [rollbackTransaction] and
/// [setReadOnly]) throws [UnsupportedOperationException] with the reason,
/// instead of silently pretending the work is transactional. Isolation levels
/// and savepoints are likewise unsupported.
///
/// ### Lifecycle
/// The client owns the `Db` it is given: [close] closes it. The database must
/// already be open when the client is used; opening is the job of
/// `MongoConnectionFactory` or of the application.
///
/// ### Usage Example
/// ```dart
/// final db = await Db.create('mongodb://localhost:27017/shop');
/// await db.open();
/// final client = MongoDatabaseClient(db);
/// try {
///   final saved = await client.insertDocument('users', {'name': 'Ada'});
///   final matches = await client.findDocuments('users', {'name': 'Ada'});
///   print(matches);
/// } finally {
///   await client.close();
/// }
/// ```
///
/// ### Contract and invariants
/// - Capability probes are pure and perform no I/O.
/// - Driver errors are translated to the Jetleaf Data exception hierarchy by
///   `MongoExceptionTranslator`; raw `mongo_dart` errors never cross the API.
/// - Returned documents are copies, not live store handles.
///
/// ### See Also
/// - `MongoConnectionConfig`
/// - `MongoConnectionFactory`
/// - [DocumentCapableClient]
/// {@endtemplate}
final class MongoDatabaseClient extends DatabaseClient {
  /// {@template jetleaf_mongo_driver_database_client_class}
  /// Reflective [Class] handle for [MongoDatabaseClient].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, carrying
  /// [PackageNames.DATA] so the container and reflection utilities can find
  /// the type by name.
  /// {@endtemplate}
  static final Class<MongoDatabaseClient> CLASS = Class<MongoDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_driver_database_client_reason}
  /// Explanation attached to every unsupported capability error.
  ///
  /// It names the exact limitation so a caller can tell "this driver cannot do
  /// it" from "this call was wrong": `mongo_dart` has no client sessions, and
  /// MongoDB transactions require one.
  /// {@endtemplate}
  static const String _transactionUnsupportedReason =
      'mongo_dart does not expose MongoDB client sessions or transactions, so MongoDatabaseClient cannot control a transaction';

  /// {@template jetleaf_mongo_driver_database_client_connection}
  /// The connection seam every operation goes through.
  ///
  /// In production it is a [MongoDartConnection] over a `Db`; in tests it is a
  /// fake implementing [MongoConnectionGateway]. The client never replaces it.
  /// {@endtemplate}
  final MongoConnectionGateway _connection;

  /// {@template jetleaf_mongo_driver_database_client_translator}
  /// Translates raw driver errors into Jetleaf Data exceptions.
  ///
  /// Defaults to a [MongoExceptionTranslator] but can be replaced through the
  /// constructors so an application can install its own classification.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_mongo_driver_database_client_constructor}
  /// Creates a client over an open `mongo_dart` [database].
  ///
  /// ### Parameters
  /// - [database]: the MongoDB handle to use. The client closes it on [close]
  ///   but does not open it; open it first with `Db.open`.
  /// - [translator]: optional error translator. When omitted, a
  ///   `MongoExceptionTranslator` is used.
  ///
  /// ### See Also
  /// - `MongoConnectionFactory`, which opens the database for you.
  /// {@endtemplate}
  MongoDatabaseClient(Db database, {DatabaseExceptionTranslator? translator})
      : _connection = MongoDartConnection(database),
        _translator = translator ?? const MongoExceptionTranslator();

  /// {@template jetleaf_mongo_driver_database_client_from_gateway}
  /// Creates a client over a [connection] seam instead of a real `Db`.
  ///
  /// This constructor exists so unit tests can drive the document operations
  /// with a fake connection and no server. Production code uses
  /// `MongoDatabaseClient(Db)`; the seam is internal to the driver.
  ///
  /// ### Parameters
  /// - [connection]: the connection to forward to.
  /// - [translator]: optional error translator. When omitted, a
  ///   `MongoExceptionTranslator` is used.
  /// {@endtemplate}
  @visibleForTesting
  MongoDatabaseClient.fromGateway(
    this._connection, {
    DatabaseExceptionTranslator? translator,
  }) : _translator = translator ?? const MongoExceptionTranslator();

  /// {@template jetleaf_mongo_driver_database_client_has_transaction_support}
  /// Reports whether this client can run MongoDB transactions.
  ///
  /// Always `false`: `mongo_dart` does not implement client sessions, and a
  /// MongoDB transaction is scoped to a session. Callers that need atomic
  /// multi-document work must implement it at the application level or use a
  /// driver that exposes sessions.
  ///
  /// ### Returns
  /// `false`, unconditionally.
  ///
  /// ### See Also
  /// - [beginTransaction]
  /// - [commitTransaction]
  /// - [rollbackTransaction]
  /// {@endtemplate}
  @override
  bool hasTransactionSupport() => false;

  @override
  bool supportsSql() => false;

  @override
  bool supportsDocuments() => true;

  @override
  Future<bool> isValid([String validationQuery = 'SELECT 1']) async {
    try {
      await _guard('ping MongoDB', _connection.ping);
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    throw UnsupportedOperationException('MongoDatabaseClient does not support SQL queries; use the document operations instead');
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    throw UnsupportedOperationException('MongoDatabaseClient does not support SQL statements; use the document operations instead');
  }

  @override
  Future<Map<String, Object?>> insertDocument(
    String collection,
    Map<String, Object?> document,
  ) => _guard(
    'insertOne into $collection',
    () => _connection.collection(collection).insertOne(document),
    parameters: [document],
  );

  @override
  Future<int> updateDocuments(
    String collection,
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) => _guard(
    'updateMany in $collection',
    () => _connection.collection(collection).updateMany(filter, update),
    parameters: [filter, update],
  );

  @override
  Future<int> deleteDocuments(
    String collection,
    Map<String, Object?> filter,
  ) => _guard(
    'deleteMany from $collection',
    () => _connection.collection(collection).deleteMany(filter),
    parameters: [filter],
  );

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    if (limit != null && limit < 0) {
      throw IllegalArgumentException('MongoDB find limit must not be negative: $limit');
    }
    if (skip != null && skip < 0) {
      throw IllegalArgumentException('MongoDB find skip must not be negative: $skip');
    }
    if (sort != null) {
      for (final entry in sort.entries) {
        if (entry.value == null) {
          throw IllegalArgumentException('MongoDB sort direction for "${entry.key}" must not be null');
        }
      }
    }

    return _guard(
      'find in $collection',
      () => _connection.collection(collection).find(
        filter,
        sort: sort,
        limit: limit,
        skip: skip,
      ),
      parameters: [filter, sort, limit, skip],
    );
  }

  @override
  Future<int> countDocuments(
    String collection,
    Map<String, Object?> filter,
  ) => _guard(
    'count in $collection',
    () => _connection.collection(collection).count(filter),
    parameters: [filter],
  );

  @override
  Future<void> beginTransaction() async {
    throw UnsupportedOperationException(_transactionUnsupportedReason);
  }

  @override
  Future<void> commitTransaction() async {
    throw UnsupportedOperationException(_transactionUnsupportedReason);
  }

  @override
  Future<void> rollbackTransaction() async {
    throw UnsupportedOperationException(_transactionUnsupportedReason);
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    throw UnsupportedOperationException(_transactionUnsupportedReason);
  }

  @override
  Future<void> close() => _guard('close MongoDB connection', _connection.close);

  /// {@template jetleaf_mongo_driver_database_client_guard}
  /// Runs [action], translating non-Jetleaf failures through [_translator].
  ///
  /// Jetleaf exceptions (anything that is a [RuntimeException], which includes
  /// [DataAccessException] and [UnsupportedOperationException]) are rethrown
  /// unchanged so an intentional error is never wrapped again. Everything else
  /// - `MongoDartError`, BSON errors, implicit Dart errors - is translated into
  /// a [DataAccessException] with the original error as cause, preserving the
  /// original stack trace.
  ///
  /// ### Parameters
  /// - [operation]: a short description of the work, passed as the statement
  ///   context to the translator.
  /// - [action]: the asynchronous work to run.
  /// - [parameters]: optional values involved in the operation, passed to the
  ///   translator for diagnostics.
  /// {@endtemplate}
  Future<T> _guard<T>(
    String operation,
    Future<T> Function() action, {
    List<Object?>? parameters,
  }) async {
    try {
      return await action();
    } on RuntimeException {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _translator.translate(error, sql: operation, parameters: parameters),
        stackTrace,
      );
    }
  }
}
