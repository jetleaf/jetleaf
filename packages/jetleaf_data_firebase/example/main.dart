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

// A runnable, offline tour of jetleaf_data_firebase.
//
// Run it with:
//   dart run example/main.dart
//
// The two transports below are deliberately defined in the example: they show
// what a transport implementation owes the adapter and let the example run
// without a network or Firebase project. jetleaf_data_firebase_driver supplies
// the real REST transports in production.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_firebase/firebase.dart';

Future<void> main() async {
  final failures = <String>[];
  var checks = 0;

  void check(bool condition, String description) {
    checks++;
    if (!condition) failures.add(description);
  }

  // -------------------------------------------------------------------------
  // Firestore: insert, find, update, delete, count.
  // -------------------------------------------------------------------------
  final firestoreTransport = InMemoryFirestoreTransport();
  final firestore = FirestoreDatabaseClient(firestoreTransport);

  final ada = await firestore.insertDocument('users', {
    'name': 'Ada',
    'age': 36,
    'active': true,
  });
  final grace = await firestore.insertDocument('users', {
    'name': 'Grace',
    'age': 45,
    'active': true,
  });
  final linus = await firestore.insertDocument('users', {
    'name': 'Linus',
    'age': 16,
    'active': false,
  });

  check(ada[FirestoreDatabaseClient.DOCUMENT_ID_FIELD] != null, 'insert returns a document id');
  check(grace[FirestoreDatabaseClient.DOCUMENT_ID_FIELD] != null, 'insert returns a document id');
  check(linus[FirestoreDatabaseClient.DOCUMENT_ID_FIELD] != null, 'insert returns a document id');

  final everyone = await firestore.findDocuments('users', {});
  check(everyone.length == 3, 'find without a filter returns every document');

  final adults = await firestore.findDocuments(
    'users',
    {
      'age': {'\$gte': 18},
    },
    sort: {'name': -1},
    limit: 2,
  );
  check(adults.length == 2, 'find honours limit');
  check(adults.first['name'] == 'Grace', 'find honours descending sort');

  final activeCount = await firestore.countDocuments('users', {'active': true});
  check(activeCount == 2, 'count matches the filter');

  final updated = await firestore.updateDocuments(
    'users',
    {'active': true},
    {
      '\$set': {'verified': true},
    },
  );
  check(updated == 2, 'update reports the number of modified documents');
  final verified = await firestore.findDocuments('users', {'verified': true});
  check(verified.length == 2, 'update wrote the field');

  final deleted = await firestore.deleteDocuments('users', {'active': false});
  check(deleted == 1, 'delete reports the number of removed documents');
  check((await firestore.findDocuments('users', {})).length == 2, 'delete removed the document');
  check(await firestore.countDocuments('users', {}) == 2, 'count after delete');

  // Streaming is optional on a transport; this in-memory one implements it.
  final snapshots = <List<Map<String, Object?>>>[];
  final settled = Completer<void>();
  final subscription = firestore.streamDocuments('users').listen((snapshot) {
    snapshots.add(snapshot);
    if (snapshot.length == 3 && !settled.isCompleted) settled.complete();
  });
  await firestore.insertDocument('users', {'name': 'Margaret', 'age': 85});
  await settled.future.timeout(const Duration(seconds: 2), onTimeout: () {});
  await subscription.cancel();
  check(snapshots.isNotEmpty && snapshots.last.length == 3, 'stream emits updated snapshots');

  await firestore.close();

  // -------------------------------------------------------------------------
  // Realtime Database: set, get, update, stream.
  // -------------------------------------------------------------------------
  final realtimeTransport = InMemoryRealtimeTransport();
  final realtime = RealtimeDatabaseClient(realtimeTransport);

  await realtime.set('presence/ada', {'online': true, 'since': 'morning'});
  final adaPresence = await realtime.get('presence/ada');
  check(adaPresence is Map && adaPresence['online'] == true, 'realtime set and get round-trip');

  await realtime.update('presence/ada', {'online': false});
  final updatedPresence = await realtime.get('presence/ada');
  check(
    updatedPresence is Map && updatedPresence['online'] == false && updatedPresence['since'] == 'morning',
    'realtime update merges fields without dropping siblings',
  );

  final events = <RealtimeEvent>[];
  final firstEvents = Completer<void>();
  final eventSubscription = realtime.onValue('presence').listen((event) {
    events.add(event);
    if (events.length >= 3 && !firstEvents.isCompleted) firstEvents.complete();
  });
  await realtime.set('presence/grace', {'online': true});
  await realtime.set('presence/linus', {'online': true});
  await firstEvents.future.timeout(const Duration(seconds: 2), onTimeout: () {});
  await eventSubscription.cancel();
  check(events.length >= 3, 'onValue emits the initial snapshot and later changes');
  final lastValue = events.isEmpty ? null : events.last.getValue();
  check(
    lastValue is Map && (lastValue['grace'] as Map?)?['online'] == true,
    'onValue carries the current subtree',
  );

  final realtimeDocuments = await realtime.findDocuments('presence', {
    'online': true,
  });
  check(realtimeDocuments.length == 2, 'realtime document view filters map children');

  await realtime.remove('presence/linus');
  check(await realtime.get('presence/linus') == null, 'realtime remove deletes a subtree');

  await realtime.close();

  // -------------------------------------------------------------------------
  // Summary.
  // -------------------------------------------------------------------------
  if (failures.isEmpty) {
    stdout.writeln('jetleaf_data_firebase example: $checks checks passed');
    return;
  }

  stdout.writeln('jetleaf_data_firebase example: ${failures.length} of $checks checks failed');
  for (final failure in failures) {
    stdout.writeln('  - $failure');
  }
  exitCode = 1;
}

// ---------------------------------------------------------------------------
// In-memory transports
// ---------------------------------------------------------------------------

/// An offline [FirestoreTransport] backed by nested maps.
///
/// It implements the full firestore seam the adapter uses: document CRUD,
/// filter-based writes, ordered queries, counting and query streaming. Filters
/// support equality and `$ne`, `$gt`, `$gte`, `$lt`, `$lte`, `$in`, `$nin`,
/// `$exists` and `$regex`; transactions are not supported.
final class InMemoryFirestoreTransport implements FirestoreTransport {
  final Map<String, Map<String, Map<String, Object?>>> _collections = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int _sequence = 0;
  bool _closed = false;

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
    _collection(collectionPath)[id] = stored;
    _notify();
    return _copy(stored);
  }

  @override
  Future<Map<String, Object?>?> getDocument(String collectionPath, String documentId) async {
    _checkOpen();
    final document = _collection(collectionPath)[documentId];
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
    final collection = _collection(collectionPath);
    final stored = merge
        ? <String, Object?>{...?collection[documentId], ..._copy(document)}
        : _copy(document);
    stored[FirestoreDatabaseClient.DOCUMENT_ID_FIELD] = documentId;
    collection[documentId] = stored;
    _notify();
  }

  @override
  Future<void> updateDocument(
    String collectionPath,
    String documentId,
    Map<String, Object?> update,
  ) async {
    _checkOpen();
    final collection = _collection(collectionPath);
    final current = collection[documentId];
    if (current == null) return;
    collection[documentId] = _applyUpdate(current, update);
    _notify();
  }

  @override
  Future<void> deleteDocument(String collectionPath, String documentId) async {
    _checkOpen();
    if (_collection(collectionPath).remove(documentId) != null) _notify();
  }

  @override
  Future<int> updateDocuments(
    String collectionPath,
    Map<String, Object?> filter,
    Map<String, Object?> update, {
    int? limit,
  }) async {
    _checkOpen();
    final collection = _collection(collectionPath);
    var count = 0;
    for (final entry in collection.entries.toList()) {
      if (limit != null && count >= limit) break;
      if (!_matches(entry.value, filter)) continue;
      collection[entry.key] = _applyUpdate(entry.value, update);
      count++;
    }
    if (count > 0) _notify();
    return count;
  }

  @override
  Future<int> deleteDocuments(
    String collectionPath,
    Map<String, Object?> filter, {
    int? limit,
  }) async {
    _checkOpen();
    final collection = _collection(collectionPath);
    var count = 0;
    for (final key in collection.keys.toList()) {
      if (limit != null && count >= limit) break;
      if (!_matches(collection[key]!, filter)) continue;
      collection.remove(key);
      count++;
    }
    if (count > 0) _notify();
    return count;
  }

  @override
  Future<List<Map<String, Object?>>> queryDocuments(FirestoreQuery query) async {
    _checkOpen();
    final documents = <Map<String, Object?>>[
      for (final document in _collection(query.getCollectionPath()).values)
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
    var count = 0;
    for (final document in _collection(collectionPath).values) {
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
  bool supportsTransactions() => false;

  @override
  Future<FirestoreTransaction> beginTransaction() {
    throw UnsupportedOperationException('The in-memory Firestore transport does not support transactions');
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _changes.close();
  }

  Map<String, Map<String, Object?>> _collection(String path) =>
      _collections.putIfAbsent(path, () => <String, Map<String, Object?>>{});

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void _checkOpen() {
    if (_closed) throw IllegalStateException('The in-memory Firestore transport is closed');
  }

  Map<String, Object?> _copy(Map<String, Object?> source) => <String, Object?>{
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
            result[change.key] = ((current is num ? current : 0) + (change.value as num));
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
            : jsonEncode(a).compareTo(jsonEncode(b));
        if (compared != 0) return compared * order.getDirection();
      }
      return 0;
    });
  }
}

/// An offline [RealtimeTransport] backed by a flat path-to-value map.
///
/// Writes flatten maps into leaf paths, so a later write to a nested path does
/// not have to split a stored map. Reads rebuild the nested value from the
/// leaves. `onValue` and `onChild` re-emit on every write; `onChild` diffs the
/// children by their JSON encoding.
final class InMemoryRealtimeTransport implements RealtimeTransport {
  final Map<String, Object?> _tree = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int _sequence = 0;
  bool _closed = false;

  @override
  Future<Object?> get(String path) async {
    _checkOpen();
    final normalized = _normalize(path);
    if (_tree.containsKey(normalized) && _tree[normalized] is! Map) {
      return _tree[normalized];
    }
    final result = <String, Object?>{};
    final prefix = normalized == '/' ? '' : '$normalized/';
    for (final entry in _tree.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final relative = entry.key.substring(prefix.length).split('/');
      var cursor = result;
      for (var i = 0; i < relative.length - 1; i++) {
        final next = cursor[relative[i]];
        if (next is Map<String, Object?>) {
          cursor = next;
        } else {
          final created = <String, Object?>{};
          cursor[relative[i]] = created;
          cursor = created;
        }
      }
      cursor[relative.last] = entry.value;
    }
    if (result.isEmpty) return _tree[normalized];
    return result;
  }

  @override
  Future<void> set(String path, Object? value) async {
    _checkOpen();
    _write(path, value);
    _notify();
  }

  @override
  Future<void> update(String path, Map<String, Object?> values) async {
    _checkOpen();
    for (final entry in values.entries) {
      _write(_join(path, entry.key), entry.value);
    }
    _notify();
  }

  @override
  Future<String> push(String path, Object? value) async {
    _checkOpen();
    final key = 'key-${++_sequence}';
    _write(_join(path, key), value);
    _notify();
    return key;
  }

  @override
  Future<void> remove(String path) async {
    _checkOpen();
    _write(path, null);
    _notify();
  }

  @override
  Stream<RealtimeEvent> onValue(String path) {
    _checkOpen();
    final normalized = _normalize(path);
    late final StreamController<RealtimeEvent> controller;
    StreamSubscription<void>? changes;

    Future<void> emit() async {
      try {
        final value = await get(normalized);
        if (!controller.isClosed) controller.add(RealtimeEvent(normalized, value));
      } on Object catch (error, stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }
    }

    controller = StreamController<RealtimeEvent>(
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
  Stream<RealtimeChildEvent> onChild(String path) {
    _checkOpen();
    final normalized = _normalize(path);
    late final StreamController<RealtimeChildEvent> controller;
    StreamSubscription<void>? changes;
    var previous = <String, Object?>{};
    var initialized = false;
    var pending = Future<void>.value();

    Future<void> emit() async {
      final current = await _children(normalized);
      if (!initialized) {
        initialized = true;
        for (final entry in current.entries) {
          controller.add(RealtimeChildEvent(RealtimeChildEventType.added, normalized, entry.key, entry.value));
        }
      } else {
        for (final key in previous.keys) {
          if (!current.containsKey(key)) {
            controller.add(RealtimeChildEvent(RealtimeChildEventType.removed, normalized, key, null));
          }
        }
        for (final entry in current.entries) {
          if (!previous.containsKey(entry.key)) {
            controller.add(RealtimeChildEvent(RealtimeChildEventType.added, normalized, entry.key, entry.value));
          } else if (jsonEncode(previous[entry.key]) != jsonEncode(entry.value)) {
            controller.add(RealtimeChildEvent(RealtimeChildEventType.changed, normalized, entry.key, entry.value));
          }
        }
      }
      previous = current;
    }

    void schedule() {
      pending = pending.then((_) => emit()).catchError((Object error, StackTrace stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      });
    }

    controller = StreamController<RealtimeChildEvent>(
      onListen: () {
        schedule();
        changes = _changes.stream.listen((_) => schedule());
      },
      onCancel: () async {
        await changes?.cancel();
        await pending;
      },
    );
    return controller.stream;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _changes.close();
  }

  Future<Map<String, Object?>> _children(String path) async {
    final value = await get(path);
    if (value is! Map<String, Object?>) return <String, Object?>{};
    return value;
  }

  void _write(String path, Object? value) {
    final normalized = _normalize(path);
    final prefix = normalized == '/' ? '' : '$normalized/';
    _tree.removeWhere((key, _) => key == normalized || key.startsWith(prefix));
    if (value == null) return;
    if (value is Map) {
      for (final entry in value.entries) {
        _write(_join(normalized, '${entry.key}'), entry.value);
      }
      return;
    }
    _tree[normalized] = value is List ? List<Object?>.from(value) : value;
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void _checkOpen() {
    if (_closed) throw IllegalStateException('The in-memory Realtime transport is closed');
  }

  String _normalize(String path) {
    final collapsed = path.trim().replaceAll(RegExp('/+'), '/');
    if (collapsed.isEmpty || collapsed == '/') return '/';
    var normalized = collapsed;
    if (normalized.startsWith('/')) normalized = normalized.substring(1);
    if (normalized.endsWith('/')) normalized = normalized.substring(0, normalized.length - 1);
    return normalized;
  }

  String _join(String parent, String child) {
    final base = _normalize(parent);
    final relative = _normalize(child);
    if (base == '/') return relative;
    if (relative == '/') return base;
    return '$base/$relative';
  }
}
