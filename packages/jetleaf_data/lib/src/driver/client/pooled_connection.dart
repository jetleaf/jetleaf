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
import 'package:jetleaf_core/logging.dart';

import '../../annotation/transactional.dart';
import '../execution/row_cursor.dart';
import '../execution/statement_options.dart';
import '../execution/tailable_query_client.dart';
import './database_client.dart';
import './query_result.dart';

/// {@template jetleaf_closeable_pooled_connection}
/// Callback invoked when a [PooledConnection] lease is closed.
///
/// The pool installs it to reclaim the physical connection. It receives the
/// lease that is closing and whether a transaction was still active when
/// [PooledConnection.close] ran, so the pool can discard the connection
/// instead of reusing it. The returned future is awaited by [close], which lets
/// an asynchronous pool update its counters before the caller continues.
///
/// ### Parameters
/// - [connection]: the lease being returned.
/// - [wasInTransaction]: `true` when the lease still had an open transaction
///   at close time; [close] rolls it back before invoking the callback.
/// {@endtemplate}
typedef CloseablePooledConnection = FutureOr<void> Function(PooledConnection connection, bool wasInTransaction);

/// {@template jetleaf_pooled_connection}
/// A leased [DatabaseClient] connection checkout managed by a
/// `ConnectionFactory` or `ConnectionPool`.
///
/// Forwards all operations to [getDelegate] while active and returns the
/// underlying connection to the pool when [close] is invoked. If a transaction
/// remains uncommitted when [close] is called, [PooledConnection]
/// automatically rolls it back before returning the connection to the pool.
///
/// ### Contract and invariants
/// - Every operation that touches the delegate first checks that the lease is
///   open; after [close] they throw [IllegalStateException].
/// - [close] is idempotent and never closes the delegate: it returns it to the
///   pool through the close callback.
/// - A transaction left open at [close] is rolled back on a best-effort basis.
/// - [close] only resets session state the lease actually changed, and reports
///   a failed rollback or reset through its logger instead of swallowing it.
/// - The capability probes ([supportsSql], [supportsDocuments],
///   [hasTransactionSupport], [supportsStreaming],
///   [supportsDocumentStreaming], [supportsIsolationLevels],
///   [supportsSavepoints]) and [resetTransactionState] forward without the open
///   check.
///
/// ### See Also
/// - [DatabaseClient]
/// - `ConnectionPool`
/// {@endtemplate}
final class PooledConnection extends DatabaseClient implements TailableQueryClient {
  /// {@template jetleaf_pooled_connection_class}
  /// Reflective [Class] handle for [PooledConnection].
  ///
  /// [Class] is Jetleaf's runtime type descriptor, carrying
  /// [PackageNames.DATA]; it identifies the type to the container and
  /// reflection utilities and does not participate in pooling.
  /// {@endtemplate}
  static final Class<PooledConnection> CLASS = Class<PooledConnection>(null, PackageNames.DATA);

  /// {@template jetleaf_pooled_connection_delegate}
  /// The physical client this lease forwards to.
  ///
  /// Set once in the constructor and never replaced, so every operation on the
  /// lease reaches the same connection. It is exposed through [getDelegate]
  /// and is not closed by [close]; the pool owns its lifecycle.
  /// {@endtemplate}
  final DatabaseClient _delegate;
  /// {@template jetleaf_pooled_connection_on_close}
  /// Optional pool callback invoked at the end of [close].
  ///
  /// When `null`, closing the lease only marks it closed and resets session
  /// state; the physical connection is not reclaimed. Pools always supply it
  /// so the connection can be returned or discarded.
  /// {@endtemplate}
  final CloseablePooledConnection? _onClose;

  /// {@template jetleaf_pooled_connection_in_transaction}
  /// Whether a transaction is currently active on this lease.
  ///
  /// Toggled by [markTransactionStarted], [markTransactionEnded] and the
  /// begin/commit/rollback overrides. [close] reads it to decide whether a
  /// best-effort rollback is needed and passes it to the close callback.
  /// {@endtemplate}
  bool _inTransaction = false;
  /// {@template jetleaf_pooled_connection_session_state_dirty}
  /// Whether this lease changed session state that must be reset.
  ///
  /// It is set after a successful [setReadOnly] or [setIsolationLevel] and
  /// cleared once [close] has reset the delegate. [close] uses it to avoid
  /// calling [resetTransactionState] on a pristine lease, which would otherwise
  /// push an unsupported read-only hint into drivers that never had one set.
  /// {@endtemplate}
  bool _sessionStateDirty = false;
  /// {@template jetleaf_pooled_connection_logger}
  /// Logger for failures while returning a lease to its pool.
  ///
  /// Rollback and session-reset errors are reported here instead of being
  /// swallowed, but they never prevent the lease from being returned.
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog('pooledConnection');
  /// {@template jetleaf_pooled_connection_closed}
  /// Whether this lease has been returned to the pool.
  ///
  /// Once `true`, [_checkOpen] rejects further operations and [close] becomes
  /// a no-op. It is flipped only after transaction cleanup and session reset
  /// have run.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_pooled_connection_constructor}
  /// Creates a lease that forwards to a physical client.
  ///
  /// The constructor is lightweight: it stores the delegate and the optional
  /// close callback; no connection is opened and no pool state changes until
  /// the lease is used or closed. Pools create instances in their checkout
  /// path.
  ///
  /// ### Parameters
  /// - The positional [DatabaseClient]: the physical client to forward to.
  /// - `onClose`: called with this lease and the transaction flag when [close]
  ///   finishes. Defaults to `null`, which leaves the connection unreclaimed.
  ///
  /// ### Example
  /// ```dart
  /// final lease = PooledConnection(client);
  /// final result = await lease.query('SELECT 1');
  /// await lease.close();
  /// ```
  /// {@endtemplate}
  PooledConnection(this._delegate, {
    CloseablePooledConnection? onClose,
  }) : _onClose = onClose;

  /// {@template jetleaf_pooled_connection_get_delegate}
  /// Returns the physical [DatabaseClient] behind this lease.
  ///
  /// Use it when a caller needs connection-specific features or identity, for
  /// example to configure the driver or to compare against the client handed
  /// out by the pool. Unlike the forwarded operations it does not check
  /// whether the lease is open, so use it only while the lease is valid.
  ///
  /// ### Returns
  /// The delegate passed to the constructor; never `null`.
  /// {@endtemplate}
  DatabaseClient getDelegate() => _delegate;

  /// {@template jetleaf_pooled_connection_is_open}
  /// Reports whether this lease can still be used.
  ///
  /// It is the negation of [isClosed], provided because
  /// `while (lease.isOpen())` reads better than the double negative. It does
  /// not check the health of the underlying connection; validate the delegate
  /// for that.
  ///
  /// ### Returns
  /// `true` until [close] marks the lease closed.
  /// {@endtemplate}
  bool isOpen() => !_closed;

  /// {@template jetleaf_pooled_connection_is_closed}
  /// Reports whether this lease has been returned to the pool.
  ///
  /// Once closed, operations that check the lease state throw
  /// [IllegalStateException]. The flag is set before the close callback runs.
  ///
  /// ### Returns
  /// The internal closed flag.
  /// {@endtemplate}
  bool isClosed() => _closed;

  /// {@template jetleaf_pooled_connection_is_in_transaction}
  /// Reports whether a transaction is active on this lease.
  ///
  /// The flag is maintained by the transaction overrides and by
  /// [markTransactionStarted] and [markTransactionEnded], so it reflects what
  /// the lease observed, not what the database reports. It is advisory and can
  /// be stale if the transaction was aborted outside this object.
  ///
  /// ### Returns
  /// `true` between a successful begin and the following commit or rollback.
  /// {@endtemplate}
  bool isInTransaction() => _inTransaction;

  /// {@template jetleaf_pooled_connection_mark_transaction_started}
  /// Records that a transaction is now active on this lease.
  ///
  /// Called by the [beginTransaction] override after the delegate succeeds,
  /// and available to manual transaction code that drives the delegate
  /// directly. [close] uses the flag to roll back unfinished work.
  /// {@endtemplate}
  void markTransactionStarted() => _inTransaction = true;

  /// {@template jetleaf_pooled_connection_mark_transaction_ended}
  /// Records that the active transaction has finished.
  ///
  /// Called by the [commitTransaction] and [rollbackTransaction] overrides
  /// after the delegate completes. Clearing the flag stops [close] from
  /// attempting a rollback.
  /// {@endtemplate}
  void markTransactionEnded() => _inTransaction = false;

  @override
  bool supportsSql() => _delegate.supportsSql();

  @override
  bool supportsDocuments() => _delegate.supportsDocuments();

  @override
  bool hasTransactionSupport() => _delegate.hasTransactionSupport();

  @override
  bool supportsStreaming() => _delegate.supportsStreaming();

  @override
  bool supportsDocumentStreaming() => _delegate.supportsDocumentStreaming();

  @override
  Future<bool> isValid([String validationQuery = 'SELECT 1']) {
    _checkOpen();
    return _delegate.isValid(validationQuery);
  }

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) {
    _checkOpen();
    return _delegate.query(sql, parameters: parameters);
  }

  @override
  Future<int> execute(String sql, {
    List<Object?> parameters = const [],
  }) {
    _checkOpen();
    return _delegate.execute(sql, parameters: parameters);
  }

  @override
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) {
    _checkOpen();
    return _delegate.queryWithOptions(sql, parameters: parameters, options: options);
  }

  @override
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) {
    _checkOpen();
    return _delegate.executeWithOptions(sql, parameters: parameters, options: options);
  }

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) {
    _checkOpen();
    return _delegate.openCursor(
      sql,
      parameters: parameters,
      requireStreaming: requireStreaming,
    );
  }

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    _checkOpen();
    return _delegate.openDocumentCursor(
      collection,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
    );
  }

  @override
  Future<List<Map<String, Object?>>> findDocumentsWithOptions(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
    StatementOptions options = StatementOptions.defaults,
  }) {
    _checkOpen();
    return _delegate.findDocumentsWithOptions(
      collection,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
      options: options,
    );
  }

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) {
    _checkOpen();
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
  Future<void> beginTransaction() {
    _checkOpen();
    return _delegate.beginTransaction().then((_) => markTransactionStarted());
  }

  @override
  Future<void> commitTransaction() async {
    _checkOpen();
    await _delegate.commitTransaction();
    markTransactionEnded();
  }

  @override
  Future<void> rollbackTransaction() async {
    _checkOpen();
    await _delegate.rollbackTransaction();
    markTransactionEnded();
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    _checkOpen();
    await _delegate.setReadOnly(readOnly);
    _sessionStateDirty = true;
  }

  @override
  bool supportsIsolationLevels() => _delegate.supportsIsolationLevels();

  @override
  Future<void> setIsolationLevel(Isolation isolation) async {
    _checkOpen();
    await _delegate.setIsolationLevel(isolation);
    _sessionStateDirty = true;
  }

  @override
  bool supportsSavepoints() => _delegate.supportsSavepoints();

  @override
  Future<void> createSavepoint(String name) {
    _checkOpen();
    return _delegate.createSavepoint(name);
  }

  @override
  Future<void> rollbackToSavepoint(String name) {
    _checkOpen();
    return _delegate.rollbackToSavepoint(name);
  }

  @override
  Future<void> releaseSavepoint(String name) {
    _checkOpen();
    return _delegate.releaseSavepoint(name);
  }

  @override
  Future<void> resetTransactionState() async {
    await _delegate.resetTransactionState();
    _sessionStateDirty = false;
  }

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) {
    _checkOpen();
    return _delegate.insertDocument(collection, document);
  }

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) {
    _checkOpen();
    return _delegate.updateDocuments(collection, filter, update);
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) {
    _checkOpen();
    return _delegate.deleteDocuments(collection, filter);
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
    return _delegate.findDocuments(
      collection,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
    );
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) {
    _checkOpen();
    return _delegate.countDocuments(collection, filter);
  }

  @override
  Future<int?> getLastInsertId() {
    _checkOpen();
    return _delegate.getLastInsertId();
  }

  @override
  Future<void> close() async {
    if (_closed) return;

    final wasInTransaction = _inTransaction;
    if (_inTransaction) {
      try {
        await _delegate.rollbackTransaction();
      } on Object catch (error, stackTrace) {
        _logger.warn(
          'Failed to roll back the transaction before returning $this to the pool: $error',
          error: error,
          stacktrace: stackTrace,
        );
      }
      _inTransaction = false;
    }

    // Only reset when this lease changed something. A pristine lease must not
    // push setReadOnly(false) into a driver that rejects unsupported hints.
    if (_sessionStateDirty) {
      try {
        await _delegate.resetTransactionState();
        _sessionStateDirty = false;
      } on Object catch (error, stackTrace) {
        _logger.warn(
          'Failed to reset transaction state before returning $this to the pool: $error',
          error: error,
          stacktrace: stackTrace,
        );
      }
    }

    _closed = true;
    await _onClose?.call(this, wasInTransaction);
  }

  /// {@template jetleaf_pooled_connection_check_open}
  /// Throws when this lease has already been returned to the pool.
  ///
  /// Every forwarding operation calls it first, so a stale reference fails
  /// fast instead of writing through a connection another borrower may now
  /// own.
  ///
  /// ### Throws
  /// [IllegalStateException] when the closed flag is set.
  /// {@endtemplate}
  void _checkOpen() {
    if (_closed) {
      throw IllegalStateException('This PooledConnection has been returned to the pool and is no longer usable');
    }
  }
}