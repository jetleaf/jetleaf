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
import 'package:meta/meta.dart';

import '../../annotation/transactional.dart';
import '../../driver/client/database_client.dart';
import '../../driver/client/query_result.dart';
import '../../driver/execution/row_cursor.dart';
import '../../driver/execution/statement_options.dart';
import '../../driver/execution/tailable_query_client.dart';
import '../status/transaction_context.dart';

/// {@template jetleaf_transaction_timeout_database_client}
/// [DatabaseClient] decorator that enforces a transaction timeout around
/// statement execution.
///
/// A transaction timeout normally fires only when the boundary commits, which
/// is too late for a long-running unit of work: the statements have already
/// run. This decorator is handed out by `PooledConnectionTransactionResource`
/// for the duration of a transaction and checks
/// [TransactionContext.checkTimeout] before and after every data operation
/// (queries, updates, cursors and document calls). When the timeout has
/// elapsed the check throws `TransactionTimedOutException` and marks the
/// transaction rollback-only, so the work stops at the next statement boundary.
///
/// ### Contract and invariants
/// - Every data operation is guarded; transaction control, savepoint cleanup
///   and [close] are forwarded without a timeout check so a transaction can
///   still be finished after it timed out.
/// - The decorator does not change results: it returns exactly what the
///   delegate returns.
/// - The check is cooperative. It cannot interrupt a driver call that is
///   already awaiting; it runs before the call and again after it completes.
///   See the notes on [TransactionContext.checkTimeout].
///
/// ### Notes
/// This is framework plumbing, not a general-purpose client. Build one only
/// through a transaction resource that owns the context.
///
/// A cursor is checked when it is opened, not while its rows are consumed: the
/// row iterator belongs to the driver and has no timeout hook. Long row
/// processing is therefore only detected at the next guarded operation or at
/// commit.
///
/// ### See Also
/// - [TransactionContext.checkTimeout]
/// - `PooledConnectionTransactionResource`
/// {@endtemplate}
@internal
final class TransactionTimeoutDatabaseClient extends DatabaseClient
    with EqualsAndHashCode
    implements TailableQueryClient {
  /// {@template jetleaf_transaction_timeout_database_client_delegate}
  /// The client every call is forwarded to.
  ///
  /// Usually the `PooledConnection` leased for the transaction. It is captured
  /// once and never replaced, so one decorator always targets one connection.
  /// {@endtemplate}
  final DatabaseClient _delegate;

  /// {@template jetleaf_transaction_timeout_database_client_context}
  /// The transaction whose timeout is enforced.
  ///
  /// Read on every guarded call through [TransactionContext.checkTimeout]. It
  /// is the shared context of the physical transaction, so a participant sees
  /// the same deadline as the boundary that started it.
  /// {@endtemplate}
  final TransactionContext _context;

  /// {@template jetleaf_transaction_timeout_database_client_constructor}
  /// Creates a timeout-checking view over [delegate].
  ///
  /// ### Parameters
  /// - [delegate]: the client that performs the actual work.
  /// - [context]: the transaction whose timeout is enforced.
  /// {@endtemplate}
  const TransactionTimeoutDatabaseClient(this._delegate, this._context);

  /// {@template jetleaf_transaction_timeout_database_client_get_delegate}
  /// Returns the wrapped client.
  ///
  /// Exposed so callers that need driver-specific features can reach the
  /// original connection instead of the decorator.
  ///
  /// ### Returns
  /// The delegate passed to the constructor.
  /// {@endtemplate}
  DatabaseClient getDelegate() => _delegate;

  /// {@template jetleaf_transaction_timeout_database_client_get_context}
  /// Returns the transaction context this client enforces.
  ///
  /// ### Returns
  /// The context passed to the constructor.
  /// {@endtemplate}
  TransactionContext getContext() => _context;

  /// Runs [operation] between two timeout checks.
  ///
  /// The first check rejects work that is already too late; the second catches
  /// a timeout that elapsed while the operation ran. Errors from [operation]
  /// itself are rethrown unchanged so a driver failure is not masked by the
  /// timeout.
  Future<T> _guarded<T>(Future<T> Function() operation) async {
    _context.checkTimeout();
    final result = await operation();
    _context.checkTimeout();
    return result;
  }

  @override
  bool supportsSql() => _delegate.supportsSql();

  @override
  bool supportsDocuments() => _delegate.supportsDocuments();

  @override
  bool supportsStreaming() => _delegate.supportsStreaming();

  @override
  bool supportsDocumentStreaming() => _delegate.supportsDocumentStreaming();

  @override
  bool hasTransactionSupport() => _delegate.hasTransactionSupport();

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) =>
      _guarded(() => _delegate.query(sql, parameters: parameters));

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) =>
      _guarded(() => _delegate.execute(sql, parameters: parameters));

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) =>
      _guarded(
        () => _delegate.openCursor(
          sql,
          parameters: parameters,
          requireStreaming: requireStreaming,
        ),
      );

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) =>
      _guarded(
        () => _delegate.openDocumentCursor(
          collection,
          filter,
          sort: sort,
          limit: limit,
          skip: skip,
        ),
      );

  @override
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) =>
      _guarded(
        () => _delegate.queryWithOptions(
          sql,
          parameters: parameters,
          options: options,
        ),
      );

  @override
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) =>
      _guarded(
        () => _delegate.executeWithOptions(
          sql,
          parameters: parameters,
          options: options,
        ),
      );

  @override
  Future<bool> isValid([String validationQuery = 'SELECT 1']) async {
    _context.checkTimeout();
    final valid = await _delegate.isValid(validationQuery);
    _context.checkTimeout();
    return valid;
  }

  @override
  Future<int?> getLastInsertId() => _delegate.getLastInsertId();

  @override
  Future<int?> lastInsertId() => _delegate.lastInsertId();

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) =>
      _guarded(() => _delegate.insertDocument(collection, document));

  @override
  Future<int> updateDocuments(
    String collection,
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) =>
      _guarded(() => _delegate.updateDocuments(collection, filter, update));

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) =>
      _guarded(() => _delegate.deleteDocuments(collection, filter));

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) =>
      _guarded(
        () => _delegate.findDocuments(
          collection,
          filter,
          sort: sort,
          limit: limit,
          skip: skip,
        ),
      );

  @override
  Future<List<Map<String, Object?>>> findDocumentsWithOptions(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
    StatementOptions options = StatementOptions.defaults,
  }) =>
      _guarded(
        () => _delegate.findDocumentsWithOptions(
          collection,
          filter,
          sort: sort,
          limit: limit,
          skip: skip,
          options: options,
        ),
      );

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) {
    _context.checkTimeout();
    final delegate = _delegate;
    if (delegate is! TailableQueryClient) {
      throw UnsupportedOperationException(
        '${delegate.runtimeType} does not support tailable cursors.',
      );
    }
    return (delegate as TailableQueryClient).tailDocuments(
      collection,
      filter,
      awaitData: awaitData,
      maxAwaitTimeMS: maxAwaitTimeMS,
    );
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) =>
      _guarded(() => _delegate.countDocuments(collection, filter));

  @override
  Future<void> beginTransaction() => _delegate.beginTransaction();

  @override
  Future<void> commitTransaction() => _delegate.commitTransaction();

  @override
  Future<void> rollbackTransaction() => _delegate.rollbackTransaction();

  @override
  Future<void> setReadOnly(bool readOnly) => _delegate.setReadOnly(readOnly);

  @override
  bool supportsIsolationLevels() => _delegate.supportsIsolationLevels();

  @override
  Future<void> setIsolationLevel(Isolation isolation) => _delegate.setIsolationLevel(isolation);

  @override
  bool supportsSavepoints() => _delegate.supportsSavepoints();

  @override
  Future<void> createSavepoint(String name) => _guarded(() => _delegate.createSavepoint(name));

  @override
  Future<void> rollbackToSavepoint(String name) => _delegate.rollbackToSavepoint(name);

  @override
  Future<void> releaseSavepoint(String name) => _delegate.releaseSavepoint(name);

  @override
  Future<void> resetTransactionState() => _delegate.resetTransactionState();

  @override
  Future<void> close() => _delegate.close();

  @override
  List<Object?> equalizedProperties() => [_delegate, _context];
}
