// sample_projects/data_app_custom_driver/lib/support/workshop_database_client.dart

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:sqlite3/sqlite3.dart';

/// A hand-written [DatabaseClient] that a developer could ship with their own
/// driver package.
///
/// It is deliberately *not* the reference `SqliteDatabaseClient`:
///
/// - It owns a **prepared-statement cache**, so repeated SQL reuses the same
///   compiled statement instead of re-parsing it.
/// - It models transactions as a **frame stack**: a `begin` while a
///   transaction is already open creates a savepoint (`workshop_sp_N`) and the
///   matching commit/rollback releases it. That makes nested and `REQUIRES_NEW`
///   style propagation safe on one connection.
/// - It **enforces read-only mode itself** (statement classification), instead
///   of toggling a `PRAGMA`.
/// - It exposes **streaming cursors** ([supportsStreaming] / [openCursor]).
/// - It **normalizes bind parameters** (bool → 0/1, DateTime → ISO-8601,
///   enum → name, collections → JSON) so callers can bind Dart values.
/// - It registers a `REGEXP` SQL function so the `Matches` derived operator
///   can be exercised against an app-defined dialect.
/// - It implements the **document capability** on top of a JSON table, so
///   [DocumentCapableClient] is real rather than a set of throwing stubs.
final class WorkshopDatabaseClient extends DatabaseClient {
  static const String driverName = 'workshop-sqlite';
  static const String documentTable = 'workshop_documents';

  final Database _handle;
  final String _origin;
  final Map<String, PreparedStatement> _statements = {};
  final List<_TransactionFrame> _frames = [];

  bool _closed = false;
  bool _readOnly = false;
  Isolation _isolation = Isolation.defaultIsolation;
  int? _lastInsertId;

  int _queryCount = 0;
  int _executeCount = 0;
  int _cacheHits = 0;

  /// The most recent statements prepared by any client, newest last. Bounded
  /// so a long-running app cannot grow it without limit; used by the parity
  /// suite to explain a driver-level failure.
  static final List<String> _recentStatements = [];

  /// Returns the last prepared statement, or `null` when none ran yet.
  static String? get lastStatement => _recentStatements.isEmpty ? null : _recentStatements.last;

  static void _record(String sql) {
    _recentStatements.add(sql);
    if (_recentStatements.length > 40) _recentStatements.removeAt(0);
  }

  WorkshopDatabaseClient._(this._handle, this._origin) {
    _handle.execute('PRAGMA foreign_keys = ON');
    _installFunctions();
  }

  /// Opens (or creates) the database file at [path].
  factory WorkshopDatabaseClient.attach(String path) =>
      WorkshopDatabaseClient._(sqlite3.open(path), path);

  /// Opens a private in-memory database.
  factory WorkshopDatabaseClient.ephemeral() =>
      WorkshopDatabaseClient._(sqlite3.openInMemory(), ':memory:');

  /// The origin the client was opened from (a path or `:memory:`).
  String getOrigin() => _origin;

  /// The raw SQLite handle, for driver-specific diagnostics.
  Database getHandle() => _handle;

  /// Number of compiled statements currently cached.
  int getStatementCacheSize() => _statements.length;

  /// How many statements were served from the cache.
  int getCacheHits() => _cacheHits;

  /// How many row-returning statements ran.
  int getQueryCount() => _queryCount;

  /// How many mutation statements ran.
  int getExecuteCount() => _executeCount;

  /// Current nesting depth of the transaction frame stack.
  int getTransactionDepth() => _frames.length;

  /// The isolation level requested for the current session.
  Isolation getIsolation() => _isolation;

  /// Reports whether a table (or view) named [name] exists.
  Future<bool> tableExists(String name) async {
    final result = await query(
      "SELECT name FROM sqlite_master WHERE type IN ('table','view') AND name = ?",
      parameters: [name],
    );
    return result.isNotEmpty();
  }

  /// Returns the column names of [table], in declaration order.
  Future<List<String>> tableColumns(String table) async {
    final result = await query('PRAGMA table_info(${_quote(table)})');
    return [for (final row in result.getRows()) row['name'] as String];
  }

  /// Returns the index names declared on [table].
  Future<List<String>> tableIndexes(String table) async {
    final result = await query('PRAGMA index_list(${_quote(table)})');
    return [for (final row in result.getRows()) row['name'] as String];
  }

  @override
  bool supportsSql() => true;

  @override
  bool supportsStreaming() => true;

  QueryResult _queryResult(PreparedStatement statement, List<Object?> parameters, {int? maxRows}) {
    final result = statement.select(parameters);
    final columns = result.columnNames;
    final rows = <Map<String, Object?>>[];
    for (final row in result) {
      if (maxRows != null && rows.length >= maxRows) break;
      rows.add({for (final column in columns) column: row[column]});
    }
    _lastInsertId = _handle.lastInsertRowId;
    return QueryResult(
      rows: rows,
      affectedRows: _handle.updatedRows,
      totalRows: rows.length,
    );
  }

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    _ensureOpen();
    _ensureWritable(sql);
    _queryCount++;
    return _queryResult(_statementFor(sql), _bind(parameters));
  }

  @override
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) async {
    _ensureOpen();
    final started = DateTime.now();
    _queryCount++;
    _ensureWritable(sql);
    final result = _queryResult(
      _statementFor(sql),
      _bind(parameters),
      maxRows: options.getMaxRows(),
    );
    _checkTimeout(started, options);
    return result;
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    _ensureOpen();
    _ensureWritable(sql);
    _executeCount++;
    final statement = _statementFor(sql);
    statement.execute(_bind(parameters));
    final changed = _handle.updatedRows;
    _lastInsertId = _handle.lastInsertRowId;
    return changed;
  }

  @override
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) async {
    final started = DateTime.now();
    final changed = await execute(sql, parameters: parameters);
    _checkTimeout(started, options);
    return changed;
  }

  @override
  Future<int?> getLastInsertId() async => _lastInsertId;

  @override
  Future<void> beginTransaction() async {
    _ensureOpen();
    if (_frames.isEmpty) {
      _raw(_readOnly ? 'BEGIN' : 'BEGIN IMMEDIATE');
      _frames.add(_TransactionFrame.root());
    } else {
      final name = 'workshop_sp_${_frames.length}';
      _raw('SAVEPOINT $name');
      _frames.add(_TransactionFrame.savepoint(name));
    }
  }

  @override
  Future<void> commitTransaction() async {
    _ensureOpen();
    if (_frames.isEmpty) return;
    final frame = _frames.removeLast();
    if (frame.isRoot) {
      _raw('COMMIT');
    } else {
      _raw('RELEASE SAVEPOINT ${frame.name}');
    }
  }

  @override
  Future<void> rollbackTransaction() async {
    _ensureOpen();
    if (_frames.isEmpty) return;
    final frame = _frames.removeLast();
    if (frame.isRoot) {
      _raw('ROLLBACK');
    } else {
      _raw('ROLLBACK TO SAVEPOINT ${frame.name}');
      _raw('RELEASE SAVEPOINT ${frame.name}');
    }
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    _readOnly = readOnly;
  }

  @override
  bool supportsIsolationLevels() => true;

  @override
  Future<void> setIsolationLevel(Isolation isolation) async {
    _isolation = isolation;
    // SQLite only distinguishes read-uncommitted from the rest; everything
    // stronger is serializable, which is its default.
    _raw('PRAGMA read_uncommitted = ${isolation == Isolation.readUncommitted ? 1 : 0}');
  }

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async {
    _ensureOpen();
    _raw('SAVEPOINT ${_quote(name)}');
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    _ensureOpen();
    _raw('ROLLBACK TO SAVEPOINT ${_quote(name)}');
  }

  @override
  Future<void> releaseSavepoint(String name) async {
    _ensureOpen();
    _raw('RELEASE SAVEPOINT ${_quote(name)}');
  }

  @override
  Future<void> resetTransactionState() async {
    _readOnly = false;
    _isolation = Isolation.defaultIsolation;
    _raw('PRAGMA read_uncommitted = 0');
  }

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    _ensureOpen();
    if (requireStreaming && !supportsStreaming()) {
      throw UnsupportedOperationException('$runtimeType does not support streaming result sets');
    }
    final statement = _handle.prepare(sql);
    final result = statement.select(_bind(parameters));
    return _WorkshopQueryCursor(statement, result);
  }

  @override
  bool supportsDocuments() => true;

  /// Ensures the backing document table exists.
  Future<void> ensureDocumentStore() async {
    await execute(
      'CREATE TABLE IF NOT EXISTS $documentTable ('
      'collection TEXT NOT NULL, '
      'document TEXT NOT NULL)',
    );
  }

  @override
  Future<Map<String, Object?>> insertDocument(String collection, Map<String, Object?> document) async {
    await ensureDocumentStore();
    await execute(
      'INSERT INTO $documentTable (collection, document) VALUES (?, ?)',
      parameters: [collection, jsonEncode(_encodable(document))],
    );
    return document;
  }

  @override
  Future<int> updateDocuments(
    String collection,
    Map<String, Object?> filter,
    Map<String, Object?> update,
  ) async {
    await ensureDocumentStore();
    final matches = await findDocuments(collection, filter);
    for (final document in matches) {
      final merged = {...document, ...update};
      await execute(
        'UPDATE $documentTable SET document = ? WHERE collection = ? AND document = ?',
        parameters: [jsonEncode(_encodable(merged)), collection, jsonEncode(_encodable(document))],
      );
    }
    return matches.length;
  }

  @override
  Future<int> deleteDocuments(String collection, Map<String, Object?> filter) async {
    await ensureDocumentStore();
    final matches = await findDocuments(collection, filter);
    for (final document in matches) {
      await execute(
        'DELETE FROM $documentTable WHERE collection = ? AND document = ?',
        parameters: [collection, jsonEncode(_encodable(document))],
      );
    }
    return matches.length;
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    await ensureDocumentStore();
    final result = await query(
      'SELECT document FROM $documentTable WHERE collection = ?',
      parameters: [collection],
    );
    var documents = [
      for (final row in result.getRows()) jsonDecode(row['document'] as String) as Map<String, Object?>,
    ];
    documents = documents.where((document) => _matches(document, filter)).toList();
    if (sort != null && sort.isNotEmpty) {
      documents.sort((a, b) {
        for (final entry in sort.entries) {
          final left = a[entry.key];
          final right = b[entry.key];
          if (left is Comparable && right != null && left.runtimeType == right.runtimeType) {
            final result = left.compareTo(right);
            if (result != 0) return entry.value == -1 ? -result : result;
          }
        }
        return 0;
      });
    }
    if (skip != null) documents = documents.skip(skip).toList();
    if (limit != null) documents = documents.take(limit).toList();
    return documents;
  }

  @override
  Future<int> countDocuments(String collection, Map<String, Object?> filter) async =>
      (await findDocuments(collection, filter)).length;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    while (_frames.isNotEmpty) {
      await rollbackTransaction();
    }
    for (final statement in _statements.values) {
      statement.dispose();
    }
    _statements.clear();
    _handle.dispose();
  }

  // ---------------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------------

  void _installFunctions() {
    _handle.createFunction(
      functionName: 'REGEXP',
      argumentCount: const AllowedArgumentCount(2),
      deterministic: true,
      function: (SqliteArguments arguments) {
        final pattern = arguments[0] as String?;
        final value = arguments[1] as String?;
        if (pattern == null || value == null) return 0;
        try {
          return RegExp(pattern).hasMatch(value) ? 1 : 0;
        } on FormatException {
          return 0;
        }
      },
    );
  }

  PreparedStatement _statementFor(String sql) {
    _record(sql);
    final cached = _statements[sql];
    if (cached != null) {
      _cacheHits++;
      return cached;
    }
    final statement = _handle.prepare(sql);
    _statements[sql] = statement;
    return statement;
  }

  void _raw(String sql) {
    _handle.execute(sql);
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('WorkshopDatabaseClient has already been closed');
    }
  }

  void _ensureWritable(String sql) {
    if (!_readOnly) return;
    final head = sql.trimLeft().split(RegExp(r'\s+')).first.toUpperCase();
    const reads = {'SELECT', 'PRAGMA', 'EXPLAIN', 'WITH', 'VALUES'};
    if (!reads.contains(head)) {
      throw StateError('Cannot execute a write statement while the client is read-only: $head');
    }
  }

  void _checkTimeout(DateTime started, StatementOptions options) {
    final timeout = options.getQueryTimeout();
    if (timeout == null) return;
    final elapsed = DateTime.now().difference(started);
    if (elapsed > timeout) {
      throw TimeoutException('Statement exceeded $timeout', timeout);
    }
  }

  /// Normalizes Dart values into types the SQLite bind API accepts.
  List<Object?> _bind(List<Object?> parameters) => [for (final parameter in parameters) _bindValue(parameter)];

  Object? _bindValue(Object? value) {
    if (value == null) return null;
    if (value is bool) return value ? 1 : 0;
    if (value is int || value is double || value is String || value is Uint8List) return value;
    if (value is DateTime) return value.toIso8601String();
    if (value is Enum) return value.name;
    if (value is List || value is Map || value is Set) return jsonEncode(_encodable(value));
    return value.toString();
  }

  Object? _encodable(Object? value) {
    if (value == null) return null;
    if (value is Map) {
      return {for (final entry in value.entries) entry.key.toString(): _encodable(entry.value)};
    }
    if (value is Iterable) return [for (final item in value) _encodable(item)];
    if (value is DateTime) return value.toIso8601String();
    if (value is Enum) return value.name;
    return value;
  }

  bool _matches(Map<String, Object?> document, Map<String, Object?> filter) {
    for (final entry in filter.entries) {
      final candidate = document[entry.key];
      final expected = entry.value;
      if (expected is Map && expected.containsKey(r'$in')) {
        final options = expected[r'$in'] as Iterable;
        if (!options.contains(candidate)) return false;
      } else if (expected is Map && expected.containsKey(r'$gt')) {
        final bound = expected[r'$gt'];
        if (!(candidate is Comparable && bound is Comparable && candidate.compareTo(bound as dynamic) > 0)) {
          return false;
        }
      } else if (candidate != expected) {
        return false;
      }
    }
    return true;
  }

  String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';
}

final class _TransactionFrame {
  final String? name;

  const _TransactionFrame.root() : name = null;

  const _TransactionFrame.savepoint(this.name);

  bool get isRoot => name == null;
}

/// Streaming cursor over a live SQLite result set.
final class _WorkshopQueryCursor extends AbstractRowCursor {
  final PreparedStatement _statement;
  final Iterator<Row> _rows;
  final List<String> _columns;
  bool _exhausted = false;

  _WorkshopQueryCursor(this._statement, ResultSet result)
      : _rows = result.iterator,
        _columns = result.columnNames;

  @override
  Future<Map<String, Object?>?> nextRow() async {
    if (isClosed() || _exhausted) return null;
    if (!_rows.moveNext()) {
      _exhausted = true;
      return null;
    }
    final row = _rows.current;
    return {for (final column in _columns) column: row[column]};
  }

  @override
  Future<void> close() async {
    if (isClosed()) return;
    markClosed();
    _statement.dispose();
  }
}
