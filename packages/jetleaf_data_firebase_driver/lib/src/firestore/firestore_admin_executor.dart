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

import 'dart:async' show Completer, Future;

import 'package:google_cloud_firestore/google_cloud_firestore.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta.dart';

/// A document read from or written to Firestore, reduced to what the Jetleaf 
/// transport needs: its id and its plain field map.
///
/// The id is the last segment of the document path. It is kept apart from
/// [data] because the transport injects it under `_id` only in returned
/// documents, never in the stored fields unless the caller supplied it.
@internal
final class FirestoreDocument {
  /// Creates a document value.
  const FirestoreDocument(this.id, this.data);

  /// The document id, the last segment of its path.
  final String id;

  /// The stored fields as plain Dart values.
  final Map<String, Object?> data;
}

/// The comparison operators a Jetleaf filter can be translated to.
///
/// It mirrors what Firestore can evaluate: equality, the four inequalities,
/// membership, array membership and the two null checks. The null checks are
/// separate because Firestore represents them as unary filters rather than
/// field comparisons.
@internal
enum FirestoreFilterOperator {
  equal,
  notEqual,
  greaterThan,
  greaterThanOrEqual,
  lessThan,
  lessThanOrEqual,
  isIn,
  notIn,
  arrayContains,
  isNull,
  isNotNull,
}

/// One node of a parsed Jetleaf filter document.
///
/// Parsing happens in the transport, which owns the Jetleaf filter syntax;
/// the executor only translates this small tree to the SDK's `Filter` type.
@internal
sealed class FirestoreFilterNode {
  const FirestoreFilterNode();
}

/// A single field comparison such as `age >= 18` or `deletedAt IS NULL`.
@internal
final class FirestoreFieldCondition extends FirestoreFilterNode {
  /// Creates a field condition.
  const FirestoreFieldCondition(this.field, this.operator, [this.value]);

  /// The stored field path.
  final String field;

  /// The comparison to apply.
  final FirestoreFilterOperator operator;

  /// The literal to compare against; unused by the null checks.
  final Object? value;
}

/// A conjunction or disjunction of nested conditions.
@internal
final class FirestoreCompositeCondition extends FirestoreFilterNode {
  /// Creates a composite condition.
  const FirestoreCompositeCondition(this.conjunction, this.children);

  /// Whether the children are combined with AND; `false` means OR.
  final bool conjunction;

  /// The nested conditions.
  final List<FirestoreFilterNode> children;
}

/// One ordering clause of a query.
@internal
final class FirestoreSortOrder {
  /// Creates an ordering clause.
  const FirestoreSortOrder(this.field, {this.descending = false});

  /// The stored field to order by.
  final String field;

  /// Whether the order is descending.
  final bool descending;
}

/// Everything a query needs: the collection, the filter tree and the bounds.
@internal
final class FirestoreQuerySpec {
  /// Creates a query specification.
  const FirestoreQuerySpec(
    this.collectionPath, {
    this.filter,
    this.orderBy = const [],
    this.limit,
    this.offset,
  });

  /// The collection path, an odd number of slash-separated segments.
  final String collectionPath;

  /// The parsed filter, or `null` when every document matches.
  final FirestoreFilterNode? filter;

  /// The ordering clauses, applied in list order.
  final List<FirestoreSortOrder> orderBy;

  /// The maximum number of documents to return, or `null`.
  final int? limit;

  /// The number of matching documents to skip, or `null`.
  final int? offset;
}

/// One field change of an update.
@internal
sealed class FirestoreFieldUpdate {
  const FirestoreFieldUpdate(this.field);

  /// The field path the update targets.
  final String field;
}

/// Writes [value] to a field.
@internal
final class FirestoreSetField extends FirestoreFieldUpdate {
  /// Creates a set update.
  const FirestoreSetField(super.field, this.value);

  /// The value to store.
  final Object? value;
}

/// Deletes a field.
@internal
final class FirestoreUnsetField extends FirestoreFieldUpdate {
  /// Creates an unset update.
  const FirestoreUnsetField(super.field);
}

/// Increments a numeric field by [delta] with a server-side transform.
@internal
final class FirestoreIncrementField extends FirestoreFieldUpdate {
  /// Creates an increment update.
  const FirestoreIncrementField(super.field, this.delta);

  /// The amount to add.
  final num delta;
}

/// One buffered write of an atomic batch.
@internal
sealed class FirestoreWrite {
  const FirestoreWrite(this.path);

  /// The document path the write targets.
  final String path;
}

/// Applies field updates to one document.
@internal
final class FirestoreUpdateWrite extends FirestoreWrite {
  /// Creates an update write.
  const FirestoreUpdateWrite(super.path, this.updates);

  /// The field changes to apply.
  final List<FirestoreFieldUpdate> updates;
}

/// Deletes one document.
@internal
final class FirestoreDeleteWrite extends FirestoreWrite {
  /// Creates a delete write.
  const FirestoreDeleteWrite(super.path);
}

/// The operations the Jetleaf transport needs from a Firestore backend.
///
/// Keeping this seam narrow means the transport's Jetleaf semantics -
/// document ids, filter parsing, update operators, counting and transaction
/// lifecycle - can be exercised without a network, while [GoogleFirestoreExecutor]
/// is the only place that depends on `google_cloud_firestore`.
@internal
abstract interface class FirestoreExecutor {
  /// Reads the document at [path], or `null` when it does not exist.
  Future<FirestoreDocument?> getDocument(String path);

  /// Creates the document at [path], failing if it already exists.
  Future<FirestoreDocument> createDocument(
    String path,
    Map<String, Object?> data,
  );

  /// Writes the document at [path], replacing it or merging into it.
  Future<void> setDocument(
    String path,
    Map<String, Object?> data, {
    required bool merge,
  });

  /// Applies [updates] to the document at [path].
  Future<void> updateDocument(String path, List<FirestoreFieldUpdate> updates);

  /// Deletes the document at [path]; a missing document is not an error.
  Future<void> deleteDocument(String path);

  /// Runs [spec] and materializes its documents in query order.
  Future<List<FirestoreDocument>> query(FirestoreQuerySpec spec);

  /// Counts the documents matching [spec] with a count aggregation.
  Future<int> count(FirestoreQuerySpec spec);

  /// Commits [writes] atomically.
  Future<void> commit(List<FirestoreWrite> writes);

  /// Starts a transaction and returns its session.
  Future<FirestoreExecutorSession> beginTransaction();

  /// Releases the backend resources; it is idempotent.
  Future<void> close();
}

/// The read and write operations available inside one Firestore transaction.
///
/// Reads execute against the transaction snapshot. Writes are buffered by the
/// backend and applied by [commit], matching Firestore's rule that every read
/// precedes every write.
@internal
abstract interface class FirestoreExecutorSession {
  /// Reads the document at [path] inside the transaction.
  Future<FirestoreDocument?> getDocument(String path);

  /// Runs [spec] inside the transaction.
  Future<List<FirestoreDocument>> query(FirestoreQuerySpec spec);

  /// Counts the documents matching [spec] inside the transaction.
  Future<int> count(FirestoreQuerySpec spec);

  /// Buffers a write of the document at [path].
  void setDocument(
    String path,
    Map<String, Object?> data, {
    required bool merge,
  });

  /// Buffers an update of the document at [path].
  void updateDocument(String path, List<FirestoreFieldUpdate> updates);

  /// Buffers a delete of the document at [path].
  void deleteDocument(String path);

  /// Commits the buffered writes.
  Future<void> commit();

  /// Rolls the transaction back, discarding its writes.
  Future<void> rollback();
}

/// [FirestoreExecutor] backed by the Firebase Admin SDK's Firestore client.
///
/// It translates the Jetleaf -facing specification types into
/// `google_cloud_firestore` calls: filter nodes become [Filter]s, update
/// operators become [FieldValue] transforms and batches become [WriteBatch]es.
/// Transactions are bridged from the imperative Jetleaf session to the SDK's
/// callback-driven [Firestore.runTransaction].
@internal
final class GoogleFirestoreExecutor implements FirestoreExecutor {
  /// Creates an executor over an initialized Firestore client.
  GoogleFirestoreExecutor(this._firestore);

  final Firestore _firestore;

  @override
  Future<FirestoreDocument?> getDocument(String path) async {
    final snapshot = await _firestore.doc(path).get();
    if (!snapshot.exists) return null;
    return FirestoreDocument(snapshot.id, _dataOf(snapshot));
  }

  @override
  Future<FirestoreDocument> createDocument(
    String path,
    Map<String, Object?> data,
  ) async {
    await _firestore.doc(path).create(data);
    return FirestoreDocument(_idOf(path), Map<String, Object?>.of(data));
  }

  @override
  Future<void> setDocument(
    String path,
    Map<String, Object?> data, {
    required bool merge,
  }) async {
    await _firestore.doc(path).set(
      data,
      options: merge ? SetOptions.merge() : null,
    );
  }

  @override
  Future<void> updateDocument(
    String path,
    List<FirestoreFieldUpdate> updates,
  ) async {
    await _firestore.doc(path).update(_toUpdateMap(updates));
  }

  @override
  Future<void> deleteDocument(String path) async {
    await _firestore.doc(path).delete();
  }

  @override
  Future<List<FirestoreDocument>> query(FirestoreQuerySpec spec) async {
    final snapshot = await _buildQuery(_firestore, spec).get();
    return [
      for (final document in snapshot.docs)
        FirestoreDocument(document.id, _dataOf(document)),
    ];
  }

  @override
  Future<int> count(FirestoreQuerySpec spec) async {
    final snapshot = await _buildQuery(_firestore, spec).count().get();
    return snapshot.count ?? 0;
  }

  @override
  Future<void> commit(List<FirestoreWrite> writes) async {
    final batch = _firestore.batch();
    for (final write in writes) {
      switch (write) {
        case FirestoreUpdateWrite(:final path, :final updates):
          batch.update(_firestore.doc(path), _toUpdateMap(updates));
        case FirestoreDeleteWrite(:final path):
          batch.delete(_firestore.doc(path));
      }
    }
    await batch.commit();
  }

  @override
  Future<FirestoreExecutorSession> beginTransaction() async {
    final session = _GoogleTransactionSession(_firestore);
    await session.ready;
    return session;
  }

  @override
  Future<void> close() => _firestore.terminate();
}

/// Extracts the plain field map of a snapshot.
Map<String, Object?> _dataOf(DocumentSnapshot<Object?> snapshot) =>
    Map<String, Object?>.from(snapshot.data() as Map? ?? const {});

/// Returns the last segment of a document path.
String _idOf(String path) {
  final slash = path.lastIndexOf('/');
  return slash < 0 ? path : path.substring(slash + 1);
}

/// Builds the SDK query for [spec], applying the filter, ordering and bounds.
Query<DocumentData> _buildQuery(Firestore firestore, FirestoreQuerySpec spec) {
  Query<DocumentData> query = firestore.collection(spec.collectionPath);
  final filter = spec.filter;
  if (filter != null) {
    query = query.whereFilter(_toFilter(filter));
  }
  for (final order in spec.orderBy) {
    query = query.orderBy(order.field, descending: order.descending);
  }
  final offset = spec.offset;
  if (offset != null) query = query.offset(offset);
  final limit = spec.limit;
  if (limit != null) query = query.limit(limit);
  return query;
}

/// Converts a parsed filter tree into the SDK's [Filter].
Filter _toFilter(FirestoreFilterNode node) => switch (node) {
  FirestoreFieldCondition(:final field, :final operator, :final value) =>
    Filter.where(field, _whereFilter(operator), value),
  FirestoreCompositeCondition(:final conjunction, :final children) =>
    conjunction
        ? Filter.and([for (final child in children) _toFilter(child)])
        : Filter.or([for (final child in children) _toFilter(child)]),
};

/// Maps a Jetleaf operator to the SDK's [WhereFilter].
///
/// The null checks use equality and inequality with a `null` value, which the
/// SDK renders as the `IS NULL` and `IS NOT NULL` unary filters.
WhereFilter _whereFilter(FirestoreFilterOperator operator) =>
    switch (operator) {
      FirestoreFilterOperator.equal || FirestoreFilterOperator.isNull =>
        WhereFilter.equal,
      FirestoreFilterOperator.notEqual || FirestoreFilterOperator.isNotNull =>
        WhereFilter.notEqual,
      FirestoreFilterOperator.greaterThan => WhereFilter.greaterThan,
      FirestoreFilterOperator.greaterThanOrEqual =>
        WhereFilter.greaterThanOrEqual,
      FirestoreFilterOperator.lessThan => WhereFilter.lessThan,
      FirestoreFilterOperator.lessThanOrEqual => WhereFilter.lessThanOrEqual,
      FirestoreFilterOperator.isIn => WhereFilter.isIn,
      FirestoreFilterOperator.notIn => WhereFilter.notIn,
      FirestoreFilterOperator.arrayContains => WhereFilter.arrayContains,
    };

/// Converts field updates into the map expected by the SDK's write methods.
///
/// A set becomes the value itself, an unset becomes [FieldValue.delete] and an
/// increment becomes [FieldValue.increment], which the server applies without
/// a read-modify-write race.
Map<FieldPath, Object?> _toUpdateMap(List<FirestoreFieldUpdate> updates) => {
  for (final update in updates)
    FieldPath.from(update.field): switch (update) {
      FirestoreSetField(:final value) => value,
      FirestoreUnsetField() => FieldValue.delete,
      FirestoreIncrementField(:final delta) => FieldValue.increment(delta),
    },
};

/// Thrown inside the SDK transaction handler to request a rollback.
final class _RollbackSignal implements Exception {
  const _RollbackSignal();
}

/// What the caller asked the transaction to do when it closed.
enum _TransactionSignal { commit, rollback }

/// One operation replayed on every transaction attempt.
abstract class _TransactionOperation {
  /// Executes the operation against [transaction].
  Future<void> execute(Transaction transaction);
}

/// A read whose first result is delivered to the caller.
///
/// The SDK retries the whole transaction handler on transient failures, so the
/// read may execute more than once. Only the first result is delivered: the
/// caller already observed it, and later attempts exist to rebuild the
/// transaction's state, not to re-answer the caller.
final class _ReadOperation<T> implements _TransactionOperation {
  _ReadOperation(this._read);

  final Future<T> Function(Transaction transaction) _read;
  final Completer<T> _result = Completer<T>();
  bool _delivered = false;

  Future<T> get result => _result.future;

  @override
  Future<void> execute(Transaction transaction) async {
    try {
      final value = await _read(transaction);
      if (!_delivered) {
        _delivered = true;
        _result.complete(value);
      }
    } on Object catch (error, stack) {
      if (!_delivered) {
        _delivered = true;
        _result.completeError(error, stack);
      }
      rethrow;
    }
  }
}

/// A write replayed on every transaction attempt.
final class _WriteOperation implements _TransactionOperation {
  _WriteOperation(this._write);

  final void Function(Transaction transaction) _write;

  @override
  Future<void> execute(Transaction transaction) async => _write(transaction);
}

/// Bridges the imperative [FirestoreExecutorSession] to the SDK's transaction.
///
/// `Firestore.runTransaction` owns the transaction: it opens it on the first
/// read, retries the handler on transient failures and commits when the
/// handler returns. The Jetleaf contract is the opposite shape - the caller
/// begins, reads, writes and then commits or rolls back. This session keeps a
/// handler alive while the caller works: operations are appended to a log and
/// replayed on the current attempt, the handler waits until the caller signals
/// commit or rollback, and a rollback is requested by throwing
/// [_RollbackSignal] so the SDK performs its own rollback.
///
/// ### Notes
/// Because the SDK may retry the handler, reads are delivered once, from the
/// first attempt. A retried transaction therefore sees a fresh snapshot for
/// its writes while the caller keeps the values it already read.
final class _GoogleTransactionSession implements FirestoreExecutorSession {
  _GoogleTransactionSession(this._firestore) {
    _run = _firestore.runTransaction(
      _runHandler,
      transactionOptions: ReadWriteTransactionOptions(),
    );
    _run.then(
      (_) {},
      onError: (Object error, StackTrace stack) {
        if (!_started.isCompleted) _started.completeError(error, stack);
      },
    );
  }

  final Firestore _firestore;
  late final Future<void> _run;
  final Completer<void> _started = Completer<void>();
  final Completer<_TransactionSignal> _finish =
      Completer<_TransactionSignal>();
  final List<_TransactionOperation> _operations = [];

  late Transaction _transaction;
  Future<void> _tail = Future<void>.value();
  int _scheduled = 0;
  bool _attemptActive = false;
  bool _closed = false;
  Object? _failure;
  StackTrace? _failureStack;

  /// Completes when the first attempt has a live transaction.
  Future<void> get ready => _started.future;

  Future<void> _runHandler(Transaction transaction) async {
    _transaction = transaction;
    _attemptActive = true;
    _failure = null;
    _failureStack = null;
    _scheduled = 0;
    _tail = Future<void>.value();
    _schedule();
    if (!_started.isCompleted) _started.complete();

    final signal = await _finish.future;
    _schedule();
    await _tail;
    _attemptActive = false;

    if (signal == _TransactionSignal.rollback) {
      throw const _RollbackSignal();
    }
    final failure = _failure;
    if (failure != null) {
      Error.throwWithStackTrace(failure, _failureStack!);
    }
  }

  /// Appends every not yet scheduled operation to the current attempt's chain.
  ///
  /// Errors are stored instead of escaping: the chain must keep running so a
  /// later operation can still be replayed, and the failure is rethrown once
  /// the attempt is over.
  void _schedule() {
    while (_scheduled < _operations.length) {
      final operation = _operations[_scheduled++];
      _tail = _tail.then((_) => operation.execute(_transaction)).catchError(
        (Object error, StackTrace stack) {
          _failure ??= error;
          _failureStack ??= stack;
        },
      );
    }
  }

  void _add(_TransactionOperation operation) {
    _operations.add(operation);
    if (_attemptActive) _schedule();
  }

  void _ensureOpen() {
    if (_closed) {
      throw IllegalStateException('This Firestore transaction has already ended');
    }
  }

  @override
  Future<FirestoreDocument?> getDocument(String path) {
    _ensureOpen();
    final operation = _ReadOperation<FirestoreDocument?>((transaction) async {
      final snapshot = await transaction.get(_firestore.doc(path));
      if (!snapshot.exists) return null;
      return FirestoreDocument(snapshot.id, _dataOf(snapshot));
    });
    _add(operation);
    return operation.result;
  }

  @override
  Future<List<FirestoreDocument>> query(FirestoreQuerySpec spec) {
    _ensureOpen();
    final operation = _ReadOperation<List<FirestoreDocument>>((
      transaction,
    ) async {
      final snapshot = await transaction.getQuery(_buildQuery(_firestore, spec));
      return [
        for (final document in snapshot.docs)
          FirestoreDocument(document.id, _dataOf(document)),
      ];
    });
    _add(operation);
    return operation.result;
  }

  @override
  Future<int> count(FirestoreQuerySpec spec) {
    _ensureOpen();
    final operation = _ReadOperation<int>((transaction) async {
      final snapshot = await transaction.getAggregateQuery(
        _buildQuery(_firestore, spec).count(),
      );
      return snapshot.count ?? 0;
    });
    _add(operation);
    return operation.result;
  }

  @override
  void setDocument(
    String path,
    Map<String, Object?> data, {
    required bool merge,
  }) {
    _ensureOpen();
    _add(
      _WriteOperation(
        (transaction) => transaction.set(
          _firestore.doc(path),
          data,
          options: merge ? SetOptions.merge() : null,
        ),
      ),
    );
  }

  @override
  void updateDocument(String path, List<FirestoreFieldUpdate> updates) {
    _ensureOpen();
    _add(
      _WriteOperation(
        (transaction) =>
            transaction.update(_firestore.doc(path), _toUpdateMap(updates)),
      ),
    );
  }

  @override
  void deleteDocument(String path) {
    _ensureOpen();
    _add(
      _WriteOperation(
        (transaction) => transaction.delete(_firestore.doc(path)),
      ),
    );
  }

  @override
  Future<void> commit() async {
    _ensureOpen();
    _closed = true;
    _finish.complete(_TransactionSignal.commit);
    await _run;
  }

  @override
  Future<void> rollback() async {
    _ensureOpen();
    _closed = true;
    _finish.complete(_TransactionSignal.rollback);
    try {
      await _run;
    } on _RollbackSignal {
      // The rollback we requested; the SDK already released the transaction.
    }
  }
}
