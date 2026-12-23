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
import 'package:jetleaf_data_firebase/firestore.dart';

/// An in-memory [FirestoreTransport] for tests.
///
/// It implements document CRUD, filter-based writes, ordered queries, counting,
/// streaming and (optionally) snapshot transactions. Filters support equality
/// and `$ne`, `$gt`, `$gte`, `$lt`, `$lte`, `$in`, `$nin`, `$exists` and
/// `$regex`. Set [failReads] to make reads throw a plain [Exception] and
/// exercise the client's error translation.
final class InMemoryFirestoreTransport implements FirestoreTransport {
  InMemoryFirestoreTransport({this.transactionsEnabled = true});

  /// Whether [supportsTransactions] is true and [beginTransaction] works.
  final bool transactionsEnabled;

  /// When true, every read throws `Exception('connection reset by peer')`.
  bool failReads = false;

  final Map<String, Map<String, Map<String, Object?>>> _collections = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int _sequence = 0;
  bool _closed = false;

  /// Returns the mutable collection at [path], creating it when absent.
  Map<String, Map<String, Object?>> collection(String path) =>
      _collections.putIfAbsent(path, () => <String, Map<String, Object?>>{});

  /// Returns a deep copy of the whole store.
  Map<String, Map<String, Map<String, Object?>>> snapshotStore() => {
    for (final collection in _collections.entries)
      collection.key: {
        for (final document in collection.value.entries) document.key: _copy(document.value),
      },
  };

  /// Replaces the store with [snapshot] and notifies listeners.
  void restoreStore(Map<String, Map<String, Map<String, Object?>>> snapshot) {
    _collections
      ..clear()
      ..addAll(snapshot);
    notify();
  }

  /// Emits one change event unless the transport is closed.
  void notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  String newDocumentId() => 'doc-${++_sequence}';

  @override
  Future<Map<String, Object?>> insertDocument(
    String collectionPath,
    Map<String, Object?> document, {
    String? documentId,
  }) async {
    _checkOpen();
    final id = documentId ?? newDocumentId();
    final stored = <String, Object?>{
      ..._copy(document),
      FirestoreDatabaseClient.DOCUMENT_ID_FIELD: id,
    };
    collection(collectionPath)[id] = stored;
    notify();
    return _copy(stored);
  }

  @override
  Future<Map<String, Object?>?> getDocument(String collectionPath, String documentId) async {
    _checkOpen();
    _checkReads();
    final document = collection(collectionPath)[documentId];
    return document == null ? null : _copy(document);
  }

  @override
  Future<void> setDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> document, {
    bool merge = false,
  }) async {
    _checkOpen();
    final documents = collection(collectionPath);
    final stored = merge
        ? <String, Object?>{...?documents[documentId], ..._copy(document)}
        : _copy(document);
    stored[FirestoreDatabaseClient.DOCUMENT_ID_FIELD] = documentId;
    documents[documentId] = stored;
    notify();
  }

  @override
  Future<void> updateDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> update,
  ) async {
    _checkOpen();
    final documents = collection(collectionPath);
    final current = documents[documentId];
    if (current == null) return;
    documents[documentId] = _applyUpdate(current, update);
    notify();
  }

  @override
  Future<void> deleteDocument(String collectionPath, String documentId) async {
    _checkOpen();
    if (collection(collectionPath).remove(documentId) != null) notify();
  }

  @override
  Future<int> updateDocuments(
    String collectionPath,
    Map<String, Object?> filter,
    Map<String, Object?> update, {
    int? limit,
  }) async {
    _checkOpen();
    final documents = collection(collectionPath);
    var count = 0;
    for (final entry in documents.entries.toList()) {
      if (limit != null && count >= limit) break;
      if (!_matches(entry.value, filter)) continue;
      documents[entry.key] = _applyUpdate(entry.value, update);
      count++;
    }
    if (count > 0) notify();
    return count;
  }

  @override
  Future<int> deleteDocuments(
    String collectionPath,
    Map<String, Object?> filter, {
    int? limit,
  }) async {
    _checkOpen();
    final documents = collection(collectionPath);
    var count = 0;
    for (final key in documents.keys.toList()) {
      if (limit != null && count >= limit) break;
      if (!_matches(documents[key]!, filter)) continue;
      documents.remove(key);
      count++;
    }
    if (count > 0) notify();
    return count;
  }

  @override
  Future<List<Map<String, Object?>>> queryDocuments(FirestoreQuery query) async {
    _checkOpen();
    _checkReads();
    final documents = <Map<String, Object?>>[
      for (final document in collection(query.getCollectionPath()).values)
        if (_matches(document, query.getFilter())) _copy(document),
    ];
    _sort(documents, query.getOrderBy());
    final offset = query.getOffset() ?? 0;
    if (offset >= documents.length) return const <Map<String, Object?>>[];
    final limit = query.getLimit();
    final end = limit == null ? documents.length : offset + limit;
    return documents.sublist(offset, end > documents.length ? documents.length : end);
  }

  @override
  Future<int> countDocuments(String collectionPath, Map<String, Object?> filter) async {
    _checkOpen();
    _checkReads();
    var count = 0;
    for (final document in collection(collectionPath).values) {
      if (_matches(document, filter)) count++;
    }
    return count;
  }

  @override
  bool supportsStreaming() => true;

  @override
  Stream<List<Map<String, Object?>>> streamDocuments(FirestoreQuery query) {
    _checkOpen();
    late final StreamController<List<Map<String, Object?>>> controller;
    StreamSubscription<void>? changes;

    Future<void> emit() async {
      try {
        final documents = await queryDocuments(query);
        if (!controller.isClosed) controller.add(documents);
      } on Object catch (error, stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }
    }

    controller = StreamController<List<Map<String, Object?>>>(
      onListen: () {
        emit();
        changes = _changes.stream.listen((_) => emit());
      },
      onCancel: () async {
        await changes?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  bool supportsTransactions() => transactionsEnabled;

  @override
  Future<FirestoreTransaction> beginTransaction() async {
    _checkOpen();
    if (!transactionsEnabled) {
      throw UnsupportedOperationException('Transactions are disabled on this transport');
    }
    return _SnapshotFirestoreTransaction(this);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _changes.close();
  }

  void _checkOpen() {
    if (_closed) throw IllegalStateException('The in-memory Firestore transport is closed');
  }

  void _checkReads() {
    if (failReads) throw Exception('connection reset by peer');
  }

  Map<String, Object?> _copy(Map<String, Object?> source) => {
    for (final entry in source.entries) entry.key: _copyValue(entry.value),
  };

  Object? _copyValue(Object? value) {
    if (value is Map<String, Object?>) return _copy(value);
    if (value is List) return List<Object?>.from(value);
    return value;
  }

  Map<String, Object?> _applyUpdate(Map<String, Object?> document, Map<String, Object?> update) {
    final result = _copy(document);
    for (final entry in update.entries) {
      switch (entry.key) {
        case '\$set':
          result.addAll(entry.value as Map<String, Object?>);
        case '\$unset':
          final fields = entry.value;
          if (fields is Iterable) {
            for (final field in fields) {
              result.remove('$field');
            }
          }
        case '\$inc':
          for (final change in (entry.value as Map<String, Object?>).entries) {
            final current = result[change.key];
            result[change.key] = (current is num ? current : 0) + (change.value as num);
          }
        default:
          result[entry.key] = entry.value;
      }
    }
    return result;
  }

  bool _matches(Map<String, Object?> document, Map<String, Object?> filter) {
    for (final entry in filter.entries) {
      final actual = document[entry.key];
      final expected = entry.value;
      if (expected is Map<String, Object?>) {
        for (final operator in expected.entries) {
          final operand = operator.value;
          final matched = switch (operator.key) {
            '\$ne' => actual != operand,
            '\$gt' => _compare(actual, operand, (value) => value > 0),
            '\$gte' => _compare(actual, operand, (value) => value >= 0),
            '\$lt' => _compare(actual, operand, (value) => value < 0),
            '\$lte' => _compare(actual, operand, (value) => value <= 0),
            '\$in' => operand is Iterable && operand.any((item) => item == actual),
            '\$nin' => operand is Iterable && !operand.any((item) => item == actual),
            '\$exists' => (actual != null) == (operand == true),
            '\$regex' => actual is String && RegExp(operand.toString()).hasMatch(actual),
            _ => throw UnsupportedOperationException(
                'InMemoryFirestoreTransport does not support operator "${operator.key}"',
              ),
          };
          if (!matched) return false;
        }
        continue;
      }
      if (actual != expected) return false;
    }
    return true;
  }

  bool _compare(Object? actual, Object? expected, bool Function(int) test) {
    if (actual is num && expected is num) return test(actual.compareTo(expected));
    if (actual is String && expected is String) return test(actual.compareTo(expected));
    if (actual is DateTime && expected is DateTime) return test(actual.compareTo(expected));
    return false;
  }

  void _sort(List<Map<String, Object?>> documents, List<FirestoreOrder> orderBy) {
    if (orderBy.isEmpty) return;
    documents.sort((left, right) {
      for (final order in orderBy) {
        final a = left[order.getField()];
        final b = right[order.getField()];
        if (a == null && b == null) continue;
        if (a == null) return 1;
        if (b == null) return -1;
        final compared = a is Comparable && b.runtimeType == a.runtimeType
            ? a.compareTo(b)
            : '$a'.compareTo('$b');
        if (compared != 0) return compared * order.getDirection();
      }
      return 0;
    });
  }
}

/// A [FirestoreTransaction] that writes through to the store and restores a
/// snapshot on rollback.
final class _SnapshotFirestoreTransaction implements FirestoreTransaction {
  _SnapshotFirestoreTransaction(this._transport) : _snapshot = _transport.snapshotStore();

  final InMemoryFirestoreTransport _transport;
  final Map<String, Map<String, Map<String, Object?>>> _snapshot;
  bool _finished = false;

  void _check() {
    if (_finished) throw IllegalStateException('The transaction has already finished');
  }

  @override
  Future<Map<String, Object?>?> getDocument(String collectionPath, String documentId) {
    _check();
    return _transport.getDocument(collectionPath, documentId);
  }

  @override
  Future<void> setDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> document, {
    bool merge = false,
  }) {
    _check();
    return _transport.setDocument(collectionPath, documentId, document, merge: merge);
  }

  @override
  Future<void> updateDocument(String collectionPath, String documentId, Map<String, Object?> update) {
    _check();
    return _transport.updateDocument(collectionPath, documentId, update);
  }

  @override
  Future<void> deleteDocument(String collectionPath, String documentId) {
    _check();
    return _transport.deleteDocument(collectionPath, documentId);
  }

  @override
  Future<int> updateDocuments(
    String collectionPath,
    Map<String, Object?> filter,
    Map<String, Object?> update, {
    int? limit,
  }) {
    _check();
    return _transport.updateDocuments(collectionPath, filter, update, limit: limit);
  }

  @override
  Future<int> deleteDocuments(
    String collectionPath,
    Map<String, Object?> filter, {
    int? limit,
  }) {
    _check();
    return _transport.deleteDocuments(collectionPath, filter, limit: limit);
  }

  @override
  Future<List<Map<String, Object?>>> queryDocuments(FirestoreQuery query) {
    _check();
    return _transport.queryDocuments(query);
  }

  @override
  Future<int> countDocuments(String collectionPath, Map<String, Object?> filter) {
    _check();
    return _transport.countDocuments(collectionPath, filter);
  }

  @override
  Future<void> commit() async {
    _check();
    _finished = true;
    _transport.notify();
  }

  @override
  Future<void> rollback() async {
    _check();
    _finished = true;
    _transport.restoreStore(_snapshot);
  }
}
