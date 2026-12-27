// sample_projects/data_app_mongo/lib/support/recording_document_client.dart

import 'dart:async';

import 'package:jetleaf_data/driver.dart' show AbstractRowCursor, QueryCursor;
import 'package:jetleaf_data_mongo/mongo.dart';

/// One operation observed by [RecordingDocumentClient].
final class RecordedOperation {
  /// Operation family: insert/update/delete/find/count/aggregate/command or a
  /// transaction verb such as begin/commit/rollback/savepoint.
  final String kind;

  /// Target collection, or an empty string for transaction verbs.
  final String collection;

  /// Filter document supplied to the operation (read/write queries).
  final Map<String, Object?>? filter;

  /// Insert payload or update document.
  final Map<String, Object?>? document;

  /// Sort document supplied to a find.
  final Map<String, Object?>? sort;

  /// Limit supplied to a find.
  final int? limit;

  /// Skip supplied to a find.
  final int? skip;

  /// Extra recorded values (savepoint name, aggregation pipeline, ...).
  final List<Object?> extra;

  const RecordedOperation(
    this.kind,
    this.collection, {
    this.filter,
    this.document,
    this.sort,
    this.limit,
    this.skip,
    this.extra = const [],
  });

  bool get isWrite => kind == 'insert' || kind == 'update' || kind == 'delete';

  @override
  String toString() {
    final buffer = StringBuffer('$kind ${collection.isEmpty ? '' : collection}');
    if (filter != null) buffer.write(' filter=$filter');
    if (document != null) buffer.write(' document=$document');
    if (sort != null) buffer.write(' sort=$sort');
    if (limit != null) buffer.write(' limit=$limit');
    if (skip != null) buffer.write(' skip=$skip');
    if (extra.isNotEmpty) buffer.write(' extra=$extra');
    return buffer.toString();
  }
}

/// Shared log of everything the recording client did, plus contract
/// violations detected while validating rendered documents.
final class OperationRecorder {
  final List<RecordedOperation> _operations = [];
  final List<String> _violations = [];

  List<RecordedOperation> get operations => List.unmodifiable(_operations);
  List<String> get violations => List.unmodifiable(_violations);

  List<RecordedOperation> ofKind(String kind) =>
      [for (final operation in _operations) if (operation.kind == kind) operation];

  List<RecordedOperation> onCollection(String collection) => [
    for (final operation in _operations)
      if (operation.collection == collection) operation,
  ];

  RecordedOperation? get last => _operations.isEmpty ? null : _operations.last;

  void record(RecordedOperation operation) => _operations.add(operation);

  /// Removes every recorded operation matching [test].
  ///
  /// Used by the parity app to discard operations it provoked on purpose (for
  /// example the SQL attempt of a declared query on a document client) before
  /// it asserts that no SQL was issued.
  void discardWhere(bool Function(RecordedOperation operation) test) => _operations.removeWhere(test);

  /// Clears recorded contract violations (see [discardWhere]).
  void clearViolations() => _violations.clear();

  void violation(String message) => _violations.add(message);

  void clear() {
    _operations.clear();
    _violations.clear();
  }

  @override
  String toString() => 'OperationRecorder(${_operations.length} ops, ${_violations.length} violations)';
}

/// The set of BSON query operators understood by the recorder.
const Set<String> _queryOperators = {
  r'$eq', r'$ne', r'$gt', r'$gte', r'$lt', r'$lte', r'$in', r'$nin',
  r'$exists', r'$regex', r'$options', r'$not', r'$all', r'$elemMatch',
  r'$size', r'$type', r'$mod', r'$and', r'$or', r'$nor',
};

/// The set of BSON update operators understood by the recorder.
const Set<String> _updateOperators = {
  r'$set', r'$unset', r'$inc', r'$mul', r'$min', r'$max', r'$rename',
  r'$setOnInsert', r'$currentDate', r'$push', r'$addToSet', r'$pull',
  r'$pullAll', r'$pop', r'$bit',
};

/// A deterministic, in-memory, recording [DatabaseClient].
///
/// It behaves like a tiny MongoDB for the subset of the driver surface the
/// framework uses:
/// - collections are plain `List<Map<String, Object?>>` documents;
/// - filters support equality, comparison, `$in`/`$nin`, `$exists`, regex,
///   `$not`, `$all`, `$elemMatch`, `$size`, `$and`/`$or`/`$nor` and dotted
///   field paths;
/// - sorts use `{ field: 1 | -1 }` with dotted paths;
/// - updates support the common update operators;
/// - transactions snapshot the collections and restore them on rollback, and
///   named savepoints snapshot within a transaction.
///
/// Every call is recorded in [recorder], and every rendered document is
/// validated: unknown operators, SQL-looking keys, invalid sort directions or
/// negative limits are recorded as violations (and throw [StateError]) instead
/// of being silently accepted.
final class RecordingDocumentClient extends DatabaseClient implements TailableDocumentClient {
  /// The shared in-memory collections, keyed by collection name.
  final Map<String, List<Map<String, Object?>>> collections;

  /// The shared operation log.
  final OperationRecorder recorder;

  int _idSequence = 0;
  int _begins = 0;
  int _commits = 0;
  int _rollbacks = 0;
  bool _inTransaction = false;
  bool? _readOnly;
  Map<String, List<Map<String, Object?>>>? _transactionSnapshot;
  final Map<String, Map<String, List<Map<String, Object?>>>> _savepoints = {};
  int _closeCount = 0;
  bool _sqlCommandRecording = true;

  RecordingDocumentClient({
    Map<String, List<Map<String, Object?>>>? collections,
    OperationRecorder? recorder,
  }) : collections = collections ?? {},
       recorder = recorder ?? OperationRecorder();

  int get beginCount => _begins;
  int get commitCount => _commits;
  int get rollbackCount => _rollbacks;
  int get closeCount => _closeCount;
  bool? get readOnlyFlag => _readOnly;
  bool get inTransaction => _inTransaction;
  Set<String> get savepointNames => _savepoints.keys.toSet();

  /// Number of stored documents in [collection].
  int sizeOf(String collection) => collections[collection]?.length ?? 0;

  /// Seeds [collection] with [documents] without recording an operation.
  void seed(String collection, Iterable<Map<String, Object?>> documents) {
    collections.putIfAbsent(collection, () => []).addAll(
      [for (final document in documents) Map<String, Object?>.from(document)],
    );
  }

  /// Clears all data, recording and transaction state.
  void reset() {
    collections.clear();
    recorder.clear();
    _savepoints.clear();
    _inTransaction = false;
    _transactionSnapshot = null;
    _readOnly = null;
    _idSequence = 0;
    _begins = _commits = _rollbacks = 0;
  }

  // ===========================================================================
  // Capabilities
  // ===========================================================================

  @override
  bool supportsSql() => false;

  @override
  bool supportsDocuments() => true;

  @override
  bool supportsDocumentStreaming() => true;

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    recorder.record(RecordedOperation(
      'document-cursor',
      collection,
      filter: Map<String, Object?>.from(filter),
      sort: sort == null ? null : Map<String, Object?>.from(sort),
      limit: limit,
      skip: skip,
    ));
    _validateFilter(filter);
    if (sort != null) _validateSort(sort);
    if (limit != null && limit < 0) _fail('cursor $collection: negative limit $limit');
    if (skip != null && skip < 0) _fail('cursor $collection: negative skip $skip');

    Iterable<Map<String, Object?>> rows = [
      for (final document in collections[collection] ?? <Map<String, Object?>>[])
        if (matches(document, filter)) Map<String, Object?>.from(document),
    ];
    if (sort != null && sort.isNotEmpty) {
      rows = rows.toList()
        ..sort((left, right) {
          for (final entry in sort.entries) {
            final direction = entry.value == -1 ? -1 : 1;
            final comparison = compareValues(readPath(left, entry.key), readPath(right, entry.key));
            if (comparison != 0) return direction < 0 ? -comparison : comparison;
          }
          return 0;
        });
    }
    if (skip != null) rows = rows.skip(skip);
    if (limit != null) rows = rows.take(limit);

    return _RecordingDocumentCursor(rows.iterator);
  }

  @override
  bool supportsSavepoints() => true;

  @override
  bool supportsIsolationLevels() => false;

  // ===========================================================================
  // Document operations
  // ===========================================================================

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) async {
    recorder.record(RecordedOperation('insert', collection, document: Map<String, Object?>.from(document)));
    _validateDocumentPayload(collection, document);

    final stored = Map<String, Object?>.from(document);
    stored.putIfAbsent('_id', () => 'rec-${++_idSequence}');
    collections.putIfAbsent(collection, () => []).add(stored);
    return Map<String, Object?>.from(stored);
  }

  @override
  Future<int> updateDocuments(String collection, Map<String, Object?> filter, Map<String, Object?> update) async {
    recorder.record(RecordedOperation(
      'update',
      collection,
      filter: Map<String, Object?>.from(filter),
      document: Map<String, Object?>.from(update),
    ));
    _validateFilter(filter);
    _validateUpdate(update);

    var affected = 0;
    for (final document in collections[collection] ?? <Map<String, Object?>>[]) {
      if (!matches(document, filter)) continue;
      _applyUpdate(document, update);
      affected++;
    }
    return affected;
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) async {
    recorder.record(RecordedOperation('delete', collection, filter: Map<String, Object?>.from(filter)));
    _validateFilter(filter);
    final store = collections[collection];
    if (store == null) return 0;
    final before = store.length;
    store.removeWhere((document) => matches(document, filter));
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
    recorder.record(RecordedOperation(
      'find',
      collection,
      filter: Map<String, Object?>.from(filter),
      sort: sort == null ? null : Map<String, Object?>.from(sort),
      limit: limit,
      skip: skip,
    ));
    _validateFilter(filter);
    if (sort != null) _validateSort(sort);
    if (limit != null && limit < 0) _fail('find $collection: negative limit $limit');
    if (skip != null && skip < 0) _fail('find $collection: negative skip $skip');

    var rows = [
      for (final document in collections[collection] ?? <Map<String, Object?>>[])
        if (matches(document, filter)) Map<String, Object?>.from(document),
    ];

    if (sort != null && sort.isNotEmpty) {
      rows.sort((left, right) {
        for (final entry in sort.entries) {
          final direction = entry.value == -1 ? -1 : 1;
          final comparison = compareValues(readPath(left, entry.key), readPath(right, entry.key));
          if (comparison != 0) return direction < 0 ? -comparison : comparison;
        }
        return 0;
      });
    }

    if (skip != null) rows = rows.skip(skip).toList();
    if (limit != null) rows = rows.take(limit).toList();
    return rows;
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
    recorder.record(RecordedOperation(
      'find-options',
      collection,
      filter: Map<String, Object?>.from(filter),
      sort: sort == null ? null : Map<String, Object?>.from(sort),
      limit: limit,
      skip: skip,
      extra: [options.getHints()],
    ));
    return findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) async {
    recorder.record(RecordedOperation('count', collection, filter: Map<String, Object?>.from(filter)));
    _validateFilter(filter);
    return (collections[collection] ?? <Map<String, Object?>>[])
        .where((document) => matches(document, filter))
        .length;
  }

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) async* {
    recorder.record(RecordedOperation(
      'tail',
      collection,
      filter: Map<String, Object?>.from(filter),
      extra: [awaitData, maxAwaitTimeMS],
    ));
    _validateFilter(filter);

    final seen = <Object?>{};
    while (true) {
      final rows = [
        for (final document in collections[collection] ?? <Map<String, Object?>>[])
          if (!seen.contains(document['_id']) && matches(document, filter))
            Map<String, Object?>.from(document),
      ];
      for (final row in rows) {
        seen.add(row['_id']);
        yield row;
      }
      if (!awaitData) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  // ===========================================================================
  // SQL surface: recorded, but never used by a document dialect
  // ===========================================================================

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    recorder.record(RecordedOperation('sql-query', '', extra: [sql, parameters]));
    if (_sqlCommandRecording && sql.startsWith('db.')) {
      return QueryResult.empty;
    }
    _fail('document app issued a SQL query: $sql (parameters: $parameters)');
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    recorder.record(RecordedOperation('sql-execute', '', extra: [sql, parameters]));
    if (_sqlCommandRecording && sql.startsWith('db.')) {
      return 1;
    }
    _fail('document app issued a SQL statement: $sql (parameters: $parameters)');
  }

  /// Allows `db.*` diagnostic statements through [execute]/[query] without
  /// flagging them as SQL leaks. Real SQL is still rejected.
  void setSqlCommandRecording(bool enabled) => _sqlCommandRecording = enabled;

  @override
  Future<int?> getLastInsertId() async => null;

  // ===========================================================================
  // Transactions
  // ===========================================================================

  @override
  Future<void> beginTransaction() async {
    _begins++;
    recorder.record(const RecordedOperation('begin', ''));
    if (_inTransaction) _fail('beginTransaction called while a transaction is active');
    _inTransaction = true;
    _transactionSnapshot = _snapshot();
  }

  @override
  Future<void> commitTransaction() async {
    _commits++;
    recorder.record(const RecordedOperation('commit', ''));
    if (!_inTransaction) _fail('commitTransaction called without an active transaction');
    _inTransaction = false;
    _transactionSnapshot = null;
    _savepoints.clear();
  }

  @override
  Future<void> rollbackTransaction() async {
    _rollbacks++;
    recorder.record(const RecordedOperation('rollback', ''));
    if (!_inTransaction) _fail('rollbackTransaction called without an active transaction');
    final snapshot = _transactionSnapshot;
    if (snapshot != null) _restore(snapshot);
    _inTransaction = false;
    _transactionSnapshot = null;
    _savepoints.clear();
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    _readOnly = readOnly;
    recorder.record(RecordedOperation('read-only', '', extra: [readOnly]));
  }

  @override
  Future<void> createSavepoint(String name) async {
    recorder.record(RecordedOperation('savepoint', '', extra: [name]));
    if (!_inTransaction) _fail('createSavepoint($name) outside a transaction');
    _savepoints[name] = _snapshot();
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    recorder.record(RecordedOperation('rollback-to-savepoint', '', extra: [name]));
    final snapshot = _savepoints[name];
    if (snapshot == null) _fail('rollbackToSavepoint($name): unknown savepoint');
    _restore(snapshot);
  }

  @override
  Future<void> releaseSavepoint(String name) async {
    recorder.record(RecordedOperation('release-savepoint', '', extra: [name]));
    if (_savepoints.remove(name) == null) _fail('releaseSavepoint($name): unknown savepoint');
  }

  @override
  Future<void> close() async => _closeCount++;

  // ===========================================================================
  // Validation
  // ===========================================================================

  Never _fail(String message) {
    recorder.violation(message);
    throw StateError('RecordingDocumentClient violation: $message');
  }

  void _validateDocumentPayload(String collection, Map<String, Object?> document) {
    for (final key in document.keys) {
      if (key.startsWith(r'$')) {
        _fail('insert into $collection: top-level key "$key" looks like an operator, not a field');
      }
      if (key.contains(' ') || key.toLowerCase().contains('select ') || key.toLowerCase().contains(' where ')) {
        _fail('insert into $collection: key "$key" looks like SQL, not a document field');
      }
    }
  }

  void _validateFilter(Map<String, Object?> filter) {
    for (final entry in filter.entries) {
      final key = entry.key;
      if (key == r'$and' || key == r'$or' || key == r'$nor') {
        final clauses = entry.value;
        if (clauses is! List) _fail('filter: $key expects a list, got ${clauses.runtimeType}');
        for (final clause in clauses) {
          if (clause is! Map) _fail('filter: $key clause is not a map: $clause');
          _validateFilter(Map<String, Object?>.from(clause));
        }
        continue;
      }
      if (key.startsWith(r'$')) _fail('filter: unsupported top-level operator "$key"');
      if (key.contains(' ') || key.contains('=') || key.toLowerCase().contains('select ')) {
        _fail('filter: key "$key" looks like SQL, not a document field');
      }
      final condition = entry.value;
      if (condition is Map) {
        for (final operator in condition.keys) {
          if (!_queryOperators.contains(operator)) {
            _fail('filter: unknown query operator "$operator" on field "$key"');
          }
        }
      }
    }
  }

  void _validateUpdate(Map<String, Object?> update) {
    if (update.isEmpty) _fail('update: empty update document');
    for (final entry in update.entries) {
      if (!_updateOperators.contains(entry.key)) {
        _fail('update: unknown update operator "${entry.key}"');
      }
      if (entry.value is! Map) {
        _fail('update: operator "${entry.key}" expects a document, got ${entry.value.runtimeType}');
      }
    }
  }

  void _validateSort(Map<String, Object?> sort) {
    for (final entry in sort.entries) {
      final direction = entry.value;
      if (direction != 1 && direction != -1) {
        _fail('sort: field "${entry.key}" must be 1 or -1, got $direction');
      }
    }
  }

  // ===========================================================================
  // In-memory matching / sorting / updating
  // ===========================================================================

  Map<String, List<Map<String, Object?>>> _snapshot() => {
    for (final entry in collections.entries)
      entry.key: [for (final document in entry.value) Map<String, Object?>.from(document)],
  };

  void _restore(Map<String, List<Map<String, Object?>>> snapshot) {
    collections
      ..clear()
      ..addAll(snapshot);
  }

  Object? readPath(Map<String, Object?> document, String path) {
    Object? current = document;
    for (final segment in path.split('.')) {
      if (current is Map) {
        current = current[segment];
      } else if (current is List) {
        final index = int.tryParse(segment);
        if (index == null || index < 0 || index >= current.length) return null;
        current = current[index];
      } else {
        return null;
      }
    }
    return current;
  }

  void writePath(Map<String, Object?> document, String path, Object? value) {
    final segments = path.split('.');
    Map<String, Object?> target = document;
    for (var i = 0; i < segments.length - 1; i++) {
      final next = target[segments[i]];
      if (next is Map<String, Object?>) {
        target = next;
      } else {
        final created = <String, Object?>{};
        target[segments[i]] = created;
        target = created;
      }
    }
    target[segments.last] = value;
  }

  bool matches(Map<String, Object?> document, Map<String, Object?> filter) {
    for (final entry in filter.entries) {
      final key = entry.key;
      final condition = entry.value;

      if (key == r'$and') {
        if (!(condition as List).every((clause) => matches(document, Map<String, Object?>.from(clause as Map)))) return false;
        continue;
      }
      if (key == r'$or') {
        if (!(condition as List).any((clause) => matches(document, Map<String, Object?>.from(clause as Map)))) return false;
        continue;
      }
      if (key == r'$nor') {
        if ((condition as List).any((clause) => matches(document, Map<String, Object?>.from(clause as Map)))) return false;
        continue;
      }

      final actual = readPath(document, key);
      if (!_matchesCondition(actual, condition)) return false;
    }
    return true;
  }

  bool _matchesCondition(Object? actual, Object? condition) {
    if (condition is Map) {
      final regex = condition[r'$regex'];
      if (regex != null) {
        if (actual is! String) return false;
        final options = condition[r'$options']?.toString() ?? '';
        return RegExp(regex.toString(), caseSensitive: !options.contains('i'), multiLine: options.contains('m')).hasMatch(actual);
      }
      for (final entry in condition.entries) {
        if (!_matchesOperator(actual, entry.key, entry.value)) return false;
      }
      return true;
    }

    if (actual is List) return actual.contains(condition);
    // MongoDB equality also matches a missing field when comparing to null.
    return actual == condition;
  }

  bool _matchesOperator(Object? actual, String operator, Object? expected) {
    switch (operator) {
      case r'$eq':
        return actual is List ? actual.contains(expected) : actual == expected;
      case r'$ne':
        return actual is List ? !actual.contains(expected) : actual != expected;
      case r'$gt':
        return compareValues(actual, expected) > 0;
      case r'$gte':
        return compareValues(actual, expected) >= 0;
      case r'$lt':
        return compareValues(actual, expected) < 0;
      case r'$lte':
        return compareValues(actual, expected) <= 0;
      case r'$in':
        final values = expected as List;
        if (actual is List) return actual.any(values.contains);
        return values.contains(actual);
      case r'$nin':
        final values = expected as List;
        if (actual is List) return !actual.any(values.contains);
        return !values.contains(actual);
      case r'$exists':
        return (actual != null) == (expected as bool);
      case r'$not':
        return !_matchesCondition(actual, expected);
      case r'$all':
        return actual is List && (expected as List).every(actual.contains);
      case r'$elemMatch':
        if (actual is! List) return false;
        return actual.any((item) => item is Map && matches(Map<String, Object?>.from(item), Map<String, Object?>.from(expected as Map)));
      case r'$size':
        return actual is List && actual.length == expected;
      case r'$type':
        return switch (expected) {
          'string' => actual is String,
          'int' || 'number' => actual is num,
          'bool' => actual is bool,
          'array' => actual is List,
          'object' => actual is Map,
          'null' => actual == null,
          _ => true,
        };
      case r'$mod':
        final parts = expected as List;
        return actual is num && actual % (parts[0] as num) == parts[1];
      default:
        return actual == expected;
    }
  }

  int compareValues(Object? left, Object? right) {
    if (left == right) return 0;
    if (left == null) return -1;
    if (right == null) return 1;
    if (left is num && right is num) return left.compareTo(right);
    if (left is DateTime && right is DateTime) return left.compareTo(right);
    if (left is bool && right is bool) return left == right ? 0 : (left ? 1 : -1);
    return left.toString().compareTo(right.toString());
  }

  void _applyUpdate(Map<String, Object?> document, Map<String, Object?> update) {
    for (final entry in update.entries) {
      final fields = Map<String, Object?>.from(entry.value as Map);
      switch (entry.key) {
        case r'$set':
          fields.forEach((field, value) => writePath(document, field, value));
        case r'$setOnInsert':
          break; // this recorder never upserts
        case r'$unset':
          for (final field in fields.keys) {
            writePath(document, field, null);
          }
        case r'$inc':
          fields.forEach((field, value) {
            final current = readPath(document, field);
            writePath(document, field, ((current as num?) ?? 0) + (value as num));
          });
        case r'$mul':
          fields.forEach((field, value) {
            final current = readPath(document, field);
            writePath(document, field, ((current as num?) ?? 0) * (value as num));
          });
        case r'$min':
          fields.forEach((field, value) {
            if (compareValues(readPath(document, field), value) > 0) writePath(document, field, value);
          });
        case r'$max':
          fields.forEach((field, value) {
            if (compareValues(readPath(document, field), value) < 0) writePath(document, field, value);
          });
        case r'$rename':
          fields.forEach((field, value) {
            final current = readPath(document, field);
            writePath(document, field, null);
            writePath(document, value.toString(), current);
          });
        case r'$currentDate':
          fields.forEach((field, _) => writePath(document, field, DateTime.now().toUtc()));
        case r'$push':
          fields.forEach((field, value) {
            final current = readPath(document, field);
            final list = current is List ? List<Object?>.from(current) : <Object?>[];
            if (value is Map && value.containsKey(r'$each')) {
              list.addAll((value[r'$each'] as List).cast<Object?>());
            } else {
              list.add(value);
            }
            writePath(document, field, list);
          });
        case r'$addToSet':
          fields.forEach((field, value) {
            final current = readPath(document, field);
            final list = current is List ? List<Object?>.from(current) : <Object?>[];
            final candidates = value is Map && value.containsKey(r'$each') ? (value[r'$each'] as List) : [value];
            for (final candidate in candidates) {
              if (!list.contains(candidate)) list.add(candidate);
            }
            writePath(document, field, list);
          });
        case r'$pull':
          fields.forEach((field, value) {
            final current = readPath(document, field);
            if (current is! List) return;
            writePath(document, field, [for (final item in current) if (item != value) item]);
          });
        case r'$pullAll':
          fields.forEach((field, value) {
            final current = readPath(document, field);
            if (current is! List) return;
            final removed = (value as List).toSet();
            writePath(document, field, [for (final item in current) if (!removed.contains(item)) item]);
          });
        case r'$pop':
          fields.forEach((field, value) {
            final current = readPath(document, field);
            if (current is! List || current.isEmpty) return;
            final list = List<Object?>.from(current);
            (value == -1) ? list.removeAt(0) : list.removeLast();
            writePath(document, field, list);
          });
        case r'$bit':
          // Not modelled: recorded by the update document, applied as a no-op.
          break;
      }
    }
  }
}

/// Lazy [QueryCursor] over an in-memory document iterator.
///
/// Rows are produced on demand as [nextRow] is called; the cursor is closed
/// when exhausted and by the stream wrapper on cancellation or error.
final class _RecordingDocumentCursor extends AbstractRowCursor {
  final Iterator<Map<String, Object?>> _rows;

  _RecordingDocumentCursor(this._rows);

  @override
  Future<Map<String, Object?>?> nextRow() async {
    if (isClosed()) return null;
    if (!_rows.moveNext()) {
      await close();
      return null;
    }
    return _rows.current;
  }
}