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

import '../dialect/mongo/mongo_document_support.dart';
import '../dialect/mongo/tailable_document_client.dart';

/// One operation observed by [InMemoryDocumentClient].
///
/// Operations are recorded for assertions in tests: a test can inspect the
/// filter, sort, limit or update that a repository or template actually sent to
/// the driver instead of only checking the final documents.
///
/// ### See Also
/// - [DocumentOperationRecorder]
/// - [InMemoryDocumentClient]
final class RecordedDocumentOperation with EqualsAndHashCode {
  /// Operation family, such as `insert`, `update`, `delete`, `find`, `count`,
  /// `tail`, `begin`, `commit`, `rollback`, `savepoint` or `sql-query`.
  final String kind;

  /// Target collection, or an empty string for transaction and SQL verbs.
  final String collection;

  /// Filter supplied to a read or write operation.
  final Map<String, Object?>? filter;

  /// Insert payload or update document.
  final Map<String, Object?>? document;

  /// Sort specification supplied to a find.
  final Map<String, Object?>? sort;

  /// Limit supplied to a find.
  final int? limit;

  /// Skip supplied to a find.
  final int? skip;

  /// Extra recorded values, such as a savepoint name, pipeline or SQL text.
  final List<Object?> extra;

  /// Creates a recorded operation.
  ///
  /// Every optional value defaults to absent, so a transaction verb only needs
  /// its [kind].
  const RecordedDocumentOperation(
    this.kind,
    this.collection, {
    this.filter,
    this.document,
    this.sort,
    this.limit,
    this.skip,
    this.extra = const [],
  });

  /// Whether this operation changed stored documents.
  bool get isWrite => kind == 'insert' || kind == 'update' || kind == 'delete';

  @override
  List<Object?> equalizedProperties() => [kind, collection, filter, document, sort, limit, skip, extra];

  @override
  String toString() {
    final buffer = StringBuffer('$kind${collection.isEmpty ? '' : ' $collection'}');
    if (filter != null) buffer.write(' filter=$filter');
    if (document != null) buffer.write(' document=$document');
    if (sort != null) buffer.write(' sort=$sort');
    if (limit != null) buffer.write(' limit=$limit');
    if (skip != null) buffer.write(' skip=$skip');
    if (extra.isNotEmpty) buffer.write(' extra=$extra');
    return buffer.toString();
  }
}

/// Shared log of the operations an [InMemoryDocumentClient] performed.
///
/// It also collects contract violations, so a test can assert that a driver
/// double was used correctly (for example that no SQL leaked into a document
/// application) in addition to inspecting the recorded calls.
///
/// ### Usage Example
/// ```dart
/// final client = InMemoryDocumentClient();
/// await client.insertDocument('users', {'name': 'Ada'});
///
/// final recorder = client.recorder;
/// assert(recorder.ofKind('insert').single.collection == 'users');
/// ```
///
/// ### See Also
/// - [RecordedDocumentOperation]
/// - [InMemoryDocumentClient]
final class DocumentOperationRecorder {
  final List<RecordedDocumentOperation> _operations = [];
  final List<String> _violations = [];

  /// Every recorded operation, in call order, as an unmodifiable view.
  List<RecordedDocumentOperation> get operations => List.unmodifiable(_operations);

  /// Every recorded contract violation, in order, as an unmodifiable view.
  List<String> get violations => List.unmodifiable(_violations);

  /// Returns the operations whose [RecordedDocumentOperation.kind] is [kind].
  List<RecordedDocumentOperation> ofKind(String kind) =>
      [for (final operation in _operations) if (operation.kind == kind) operation];

  /// Returns the operations recorded against [collection].
  List<RecordedDocumentOperation> onCollection(String collection) =>
      [for (final operation in _operations) if (operation.collection == collection) operation];

  /// The most recent operation, or `null` when nothing was recorded.
  RecordedDocumentOperation? get last => _operations.isEmpty ? null : _operations.last;

  /// Appends [operation] to the log.
  void record(RecordedDocumentOperation operation) => _operations.add(operation);

  /// Removes every operation matching [test].
  ///
  /// It lets a test discard calls it provoked on purpose before asserting that
  /// nothing else happened.
  void discardWhere(bool Function(RecordedDocumentOperation operation) test) => _operations.removeWhere(test);

  /// Appends [message] to the violation list.
  void violation(String message) => _violations.add(message);

  /// Clears only the recorded violations.
  void clearViolations() => _violations.clear();

  /// Clears both operations and violations.
  void clear() {
    _operations.clear();
    _violations.clear();
  }

  @override
  String toString() => 'DocumentOperationRecorder(${_operations.length} ops, ${_violations.length} violations)';
}

/// {@template jetleaf_in_memory_document_client}
/// A deterministic in-memory [DatabaseClient] for tests and examples.
///
/// It implements the document capability over plain Dart collections and the
/// transaction primitives, so repositories, [MongoTemplate] and aggregation can
/// be exercised without a MongoDB server. Every call is recorded in
/// [recorder] for assertions.
///
/// ### Behaviour
/// - **Documents**: insert, update, delete, find and count; filters use
///   [documentMatchesFilter] (equality, comparison, `$in`/`$nin`, `$exists`,
///   regex, `$not`, `$all`, `$size`, `$elemMatch`, `$and`/`$or`/`$nor` and
///   dotted paths), updates use [applyDocumentUpdate], and finds honour
///   `sort`, `limit` and `skip`.
/// - **Cursors**: [supportsDocumentStreaming] is `true` and
///   [openDocumentCursor] returns a cursor that pulls matching documents one at
///   a time (sorting still buffers them, as it must); [tailDocuments] streams
///   them and, with `awaitData`, polls for later inserts. SQL cursors report no
///   streaming support because the client rejects SQL.
/// - **Transactions**: [beginTransaction] snapshots the collections,
///   [rollbackTransaction] restores them, and named savepoints snapshot within
///   the transaction.
/// - **SQL**: [supportsSql] is `false`; [query] and [execute] record the attempt
///   and throw [UnsupportedOperationException].
///
/// ### Usage Example
/// ```dart
/// final client = InMemoryDocumentClient();
/// final template = MongoTemplate(client);
/// await template.insert('users', {'name': 'Ada', 'age': 36});
///
/// final adults = await template.find('users', criteria: MongoCriteria().gte('age', 18));
/// print(client.recorder.ofKind('find').single.filter);
/// ```
///
/// ### See Also
/// - [DocumentOperationRecorder]
/// - [RecordedDocumentOperation]
/// - `MongoTemplate`
/// {@endtemplate}
final class InMemoryDocumentClient extends DatabaseClient implements TailableDocumentClient {
  /// Documents per collection, in insertion order.
  final Map<String, List<Map<String, Object?>>> _collections;

  /// The shared operation log.
  final DocumentOperationRecorder recorder;

  int _idSequence = 0;
  int _begins = 0;
  int _commits = 0;
  int _rollbacks = 0;
  int _closeCount = 0;
  bool _inTransaction = false;
  bool? _readOnly;
  Map<String, List<Map<String, Object?>>>? _transactionSnapshot;
  final Map<String, Map<String, List<Map<String, Object?>>>> _savepoints = {};

  /// Creates an in-memory client.
  ///
  /// ### Parameters
  /// - [collections]: optional initial collections; the map is used directly,
  ///   so a test can share data with another client. Defaults to an empty map.
  /// - [recorder]: optional shared recorder. Defaults to a new one.
  InMemoryDocumentClient({
    Map<String, List<Map<String, Object?>>>? collections,
    DocumentOperationRecorder? recorder,
  })  : _collections = collections ?? {},
        recorder = recorder ?? DocumentOperationRecorder();

  /// Number of transactions begun on this client.
  int get beginCount => _begins;

  /// Number of transactions committed on this client.
  int get commitCount => _commits;

  /// Number of transactions rolled back on this client.
  int get rollbackCount => _rollbacks;

  /// Number of times [close] was called.
  int get closeCount => _closeCount;

  /// The last read-only value passed to [setReadOnly], or `null`.
  bool? get readOnlyFlag => _readOnly;

  /// Whether a transaction is currently active.
  bool get inTransaction => _inTransaction;

  /// Names of the savepoints that currently exist.
  Set<String> get savepointNames => _savepoints.keys.toSet();

  /// The raw collections, for tests that need to inspect storage directly.
  ///
  /// Documents are the live stored maps; prefer [documentsOf] when the test
  /// should not mutate the store.
  Map<String, List<Map<String, Object?>>> get collections => _collections;

  /// Returns a deep copy of the documents stored in [collection].
  List<Map<String, Object?>> documentsOf(String collection) => [
    for (final document in _collections[collection] ?? const <Map<String, Object?>>[])
      _copyDocument(document),
  ];

  /// Number of stored documents in [collection].
  int sizeOf(String collection) => _collections[collection]?.length ?? 0;

  /// Seeds [collection] with [documents] without recording an operation.
  ///
  /// It is the setup counterpart of the recorded operations: fixtures can be
  /// loaded before the assertions start.
  void seed(String collection, Iterable<Map<String, Object?>> documents) {
    _collections.putIfAbsent(collection, () => []).addAll(
          [for (final document in documents) _copyDocument(document)],
        );
  }

  /// Clears all data, recording and transaction state.
  void reset() {
    _collections.clear();
    recorder.clear();
    _savepoints.clear();
    _inTransaction = false;
    _transactionSnapshot = null;
    _readOnly = null;
    _idSequence = 0;
    _begins = _commits = _rollbacks = 0;
  }

  @override
  bool supportsSql() => false;

  @override
  bool supportsDocuments() => true;

  @override
  bool supportsDocumentStreaming() => true;

  @override
  bool supportsStreaming() => false;

  @override
  bool hasTransactionSupport() => true;

  @override
  bool supportsSavepoints() => true;

  @override
  bool supportsIsolationLevels() => false;

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    recorder.record(RecordedDocumentOperation('sql-query', '', extra: [sql, parameters]));
    throw UnsupportedOperationException(
      '$runtimeType stores documents only; run SQL statements through a SQL driver.',
    );
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    recorder.record(RecordedDocumentOperation('sql-execute', '', extra: [sql, parameters]));
    throw UnsupportedOperationException(
      '$runtimeType stores documents only; run SQL statements through a SQL driver.',
    );
  }

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    if (requireStreaming) {
      throw UnsupportedOperationException(
        '$runtimeType stores documents only; SQL cursors are not supported.',
      );
    }

    final result = await query(sql, parameters: parameters);
    return QueryCursor.fromRows(result.getRows());
  }

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) async {
    recorder.record(
      RecordedDocumentOperation('insert', collection, document: _copyDocument(document)),
    );

    final stored = _copyDocument(document);
    stored.putIfAbsent('_id', () => 'doc-${++_idSequence}');
    _collections.putIfAbsent(collection, () => []).add(stored);
    return _copyDocument(stored);
  }

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) async {
    recorder.record(
      RecordedDocumentOperation(
        'update',
        collection,
        filter: _copyDocument(filter),
        document: _copyDocument(update),
      ),
    );

    if (update.isEmpty) {
      throw IllegalArgumentException('update: must not be empty');
    }

    var affected = 0;
    for (final document in _collections[collection] ?? const <Map<String, Object?>>[]) {
      if (!documentMatchesFilter(document, filter)) continue;
      applyDocumentUpdate(document, update);
      affected++;
    }
    return affected;
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) async {
    recorder.record(
      RecordedDocumentOperation('delete', collection, filter: _copyDocument(filter)),
    );

    final store = _collections[collection];
    if (store == null) return 0;
    final before = store.length;
    store.removeWhere((document) => documentMatchesFilter(document, filter));
    return before - store.length;
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    recorder.record(
      RecordedDocumentOperation(
        'find',
        collection,
        filter: _copyDocument(filter),
        sort: sort == null ? null : _copyDocument(sort),
        limit: limit,
        skip: skip,
      ),
    );

    _validateWindow(limit, skip);
    return _matchingDocuments(
      collection,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
    ).toList();
  }

  @override
  Future<List<Map<String, Object?>>> findDocumentsWithOptions(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
    StatementOptions options = StatementOptions.defaults,
  }) async {
    recorder.record(
      RecordedDocumentOperation(
        'find-options',
        collection,
        filter: _copyDocument(filter),
        sort: sort == null ? null : _copyDocument(sort),
        limit: limit,
        skip: skip,
        extra: [options.getHints(), options.getQueryTimeout(), options.getFetchSize(), options.getMaxRows()],
      ),
    );

    _validateWindow(limit, skip);
    return _matchingDocuments(
      collection,
      filter,
      sort: sort,
      limit: limit,
      skip: skip,
    ).toList();
  }

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    recorder.record(
      RecordedDocumentOperation(
        'document-cursor',
        collection,
        filter: _copyDocument(filter),
        sort: sort == null ? null : _copyDocument(sort),
        limit: limit,
        skip: skip,
      ),
    );

    _validateWindow(limit, skip);
    return _InMemoryDocumentCursor(
      _matchingDocuments(
        collection,
        filter,
        sort: sort,
        limit: limit,
        skip: skip,
      ).iterator,
    );
  }

  /// Rejects a negative [limit] or [skip] before any work starts.
  void _validateWindow(int? limit, int? skip) {
    if (limit != null && limit < 0) {
      throw IllegalArgumentException('limit: must not be negative (got $limit)');
    }
    if (skip != null && skip < 0) {
      throw IllegalArgumentException('skip: must not be negative (got $skip)');
    }
  }

  /// Lazily yields matching documents, copying each one as it is pulled.
  ///
  /// A sort must see every match before it can order them, so that path buffers
  /// the references first; without a sort the filter, skip and limit are applied
  /// through lazy iterables and no result list is built.
  Iterable<Map<String, Object?>> _matchingDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    Iterable<Map<String, Object?>> rows =
        (_collections[collection] ?? const <Map<String, Object?>>[])
            .where((document) => documentMatchesFilter(document, filter));

    if (sort != null) {
      rows = sortDocuments(rows.toList(), sort);
    }
    if (skip != null) rows = rows.skip(skip);
    if (limit != null) rows = rows.take(limit);
    return rows.map(_copyDocument);
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) async {
    recorder.record(
      RecordedDocumentOperation('count', collection, filter: _copyDocument(filter)),
    );
    return (_collections[collection] ?? const <Map<String, Object?>>[])
        .where((document) => documentMatchesFilter(document, filter))
        .length;
  }

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) async* {
    recorder.record(
      RecordedDocumentOperation(
        'tail',
        collection,
        filter: _copyDocument(filter),
        extra: [awaitData, maxAwaitTimeMS],
      ),
    );

    final seen = <String>{};
    while (true) {
      final rows = <Map<String, Object?>>[
        for (final document in _collections[collection] ?? const <Map<String, Object?>>[])
          if (!seen.contains(_documentKey(document)) && documentMatchesFilter(document, filter))
            _copyDocument(document),
      ];
      for (final row in rows) {
        seen.add(_documentKey(row));
        yield row;
      }
      if (!awaitData) return;
      await Future<void>.delayed(
        Duration(milliseconds: maxAwaitTimeMS == null || maxAwaitTimeMS <= 0 ? 5 : maxAwaitTimeMS),
      );
    }
  }

  @override
  Future<void> beginTransaction() async {
    _begins++;
    recorder.record(const RecordedDocumentOperation('begin', ''));
    if (_inTransaction) {
      throw IllegalStateException('beginTransaction called while a transaction is already active');
    }
    _inTransaction = true;
    _transactionSnapshot = _snapshot();
  }

  @override
  Future<void> commitTransaction() async {
    _commits++;
    recorder.record(const RecordedDocumentOperation('commit', ''));
    if (!_inTransaction) {
      throw IllegalStateException('commitTransaction called without an active transaction');
    }
    _inTransaction = false;
    _transactionSnapshot = null;
    _savepoints.clear();
  }

  @override
  Future<void> rollbackTransaction() async {
    _rollbacks++;
    recorder.record(const RecordedDocumentOperation('rollback', ''));
    if (!_inTransaction) {
      throw IllegalStateException('rollbackTransaction called without an active transaction');
    }
    final snapshot = _transactionSnapshot;
    if (snapshot != null) _restore(snapshot);
    _inTransaction = false;
    _transactionSnapshot = null;
    _savepoints.clear();
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    _readOnly = readOnly;
    recorder.record(RecordedDocumentOperation('read-only', '', extra: [readOnly]));
  }

  @override
  Future<void> createSavepoint(String name) async {
    recorder.record(RecordedDocumentOperation('savepoint', '', extra: [name]));
    if (!_inTransaction) {
      throw IllegalStateException('createSavepoint($name) outside a transaction');
    }
    _savepoints[name] = _snapshot();
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    recorder.record(RecordedDocumentOperation('rollback-to-savepoint', '', extra: [name]));
    final snapshot = _savepoints[name];
    if (snapshot == null) {
      throw IllegalStateException('rollbackToSavepoint($name): unknown savepoint');
    }
    _restore(snapshot);
  }

  @override
  Future<void> releaseSavepoint(String name) async {
    recorder.record(RecordedDocumentOperation('release-savepoint', '', extra: [name]));
    if (_savepoints.remove(name) == null) {
      throw IllegalStateException('releaseSavepoint($name): unknown savepoint');
    }
  }

  @override
  Future<void> close() async {
    _closeCount++;
    recorder.record(const RecordedDocumentOperation('close', ''));
  }

  /// Snapshots the collections for transaction and savepoint rollback.
  Map<String, List<Map<String, Object?>>> _snapshot() => {
    for (final entry in _collections.entries)
      entry.key: [for (final document in entry.value) _copyDocument(document)],
  };

  /// Restores a snapshot produced by [_snapshot].
  void _restore(Map<String, List<Map<String, Object?>>> snapshot) {
    _collections
      ..clear()
      ..addAll(snapshot);
  }

  /// Returns a stable identity key for a stored document.
  String _documentKey(Map<String, Object?> document) =>
      document['_id']?.toString() ?? document.toString();

  /// Returns a deep copy of [document].
  Map<String, Object?> _copyDocument(Map<String, Object?> document) => {
    for (final entry in document.entries) entry.key: _copyValue(entry.value),
  };

  /// Copies maps and lists recursively; other values are returned as is.
  Object? _copyValue(Object? value) {
    if (value is Map) {
      return {for (final entry in value.entries) entry.key: _copyValue(entry.value)};
    }
    if (value is List) return [for (final item in value) _copyValue(item)];
    return value;
  }
}

/// [QueryCursor] over the lazily produced rows of an in-memory document read.
///
/// It adapts an [Iterable] iterator to the cursor contract so
/// [InMemoryDocumentClient.openDocumentCursor] exercises the same pull-based
/// path as a native driver: rows are produced on demand as [nextRow] is called,
/// not collected into a result list up front.
final class _InMemoryDocumentCursor extends AbstractRowCursor {
  final Iterator<Map<String, Object?>> _rows;
  int _position = 0;

  _InMemoryDocumentCursor(this._rows);

  /// Number of rows handed out so far.
  int getPosition() => _position;

  @override
  Future<Map<String, Object?>?> nextRow() async {
    if (isClosed()) return null;
    if (!_rows.moveNext()) {
      await close();
      return null;
    }
    _position++;
    return _rows.current;
  }
}
