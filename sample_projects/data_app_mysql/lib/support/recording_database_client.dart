// sample_projects/data_app_mysql/lib/support/recording_database_client.dart
//
// A deterministic, in-memory DatabaseClient used by the MySQL parity app.
//
// It is *not* a MySQL wire-protocol driver: there is no socket and no server.
// Instead it:
//   1. records every statement (SQL + bound parameters) issued through the
//      repository / transaction / migration stack,
//   2. interprets the small SQL subset the jetleaf_data MySQL dialect emits
//      against in-memory tables, so save/find/page/delete flows really run
//      end-to-end and return deterministic rows,
//   3. lets checks declare expected SQL patterns which are verified at the end
//      of a group, so dialect rendering mistakes are caught.

import 'dart:async';

import 'package:jetleaf_data/jetleaf_data.dart';

/// One statement observed by [RecordingDatabaseClient].
final class RecordedStatement {
  /// The SQL text exactly as the framework emitted it.
  final String sql;

  /// The positional bind values.
  final List<Object?> parameters;

  /// A coarse classification: `select`, `count`, `insert`, `update`, `delete`,
  /// `ddl`, `transaction`, `set` or `other`.
  final String kind;

  const RecordedStatement(this.sql, this.parameters, this.kind);

  @override
  String toString() => '$kind: $sql <- $parameters';
}

/// An expected SQL shape. It matches when [pattern] matches the statement text
/// and, when [parameters] is supplied, the bind values are deeply equal.
final class SqlExpectation {
  final String description;
  final RegExp pattern;
  final List<Object?>? parameters;
  int matches = 0;

  SqlExpectation(this.description, this.pattern, [this.parameters]);

  bool test(RecordedStatement statement) {
    if (!pattern.hasMatch(statement.sql)) return false;
    if (parameters != null && !_listEquals(parameters!, statement.parameters)) {
      return false;
    }
    matches++;
    return true;
  }

  @override
  String toString() => 'expected SQL: $description (${pattern.pattern})';
}

bool _listEquals(List<Object?> a, List<Object?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final left = a[i];
    final right = b[i];
    if (left is Map && right is Map) {
      if (!_mapEquals(left, right)) return false;
    } else if (left is List && right is List) {
      if (!_listEquals(left, right)) return false;
    } else if (left != right) {
      return false;
    }
  }
  return true;
}

bool _mapEquals(Map a, Map b) {
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key)) return false;
    final left = a[key];
    final right = b[key];
    if (left is Map && right is Map) {
      if (!_mapEquals(left, right)) return false;
    } else if (left != right) {
      return false;
    }
  }
  return true;
}

/// The in-memory relational recorder backing the parity app.
final class RecordingDatabaseClient extends DatabaseClient {
  /// Every statement, in order.
  final List<RecordedStatement> recorded = [];

  final List<SqlExpectation> _expectations = [];

  /// Tables whose primary key is a database-generated integer. The recorder
  /// assigns the next value when an INSERT omits (or nulls) the `id` column.
  final Set<String> autoIncrementTables = {};

  final Map<String, List<Map<String, Object?>>> _tables = {};
  final Map<String, int> _autoIncrement = {};
  final Map<String, List<String>> _declaredColumns = {};
  final Map<String, List<String>> _declaredIndexes = {};

  final List<_TransactionFrame> _transactionStack = [];
  final Map<String, _TransactionFrame> _savepoints = {};

  /// Read-only flags received, in order.
  final List<bool> readOnlyHistory = [];

  /// Isolation levels requested, in order.
  final List<Isolation> isolationHistory = [];

  int transactionBeginCount = 0;
  int transactionCommitCount = 0;
  int transactionRollbackCount = 0;
  int closeCount = 0;

  int? _lastInsertId;
  bool _closed = false;

  /// When true an unparseable statement throws instead of being recorded and
  /// ignored. Checks that intentionally use opaque native SQL disable it.
  bool strictSql = true;

  /// Non-fatal problems found while interpreting statements.
  final List<String> engineNotes = [];

  RecordingDatabaseClient();

  // ---------------------------------------------------------------------------
  // Fixtures & expectations
  // ---------------------------------------------------------------------------

  /// Seeds [rows] into [table], replacing anything stored there.
  void seed(String table, List<Map<String, Object?>> rows) {
    _tables[table] = [for (final row in rows) Map<String, Object?>.from(row)];
  }

  /// Appends a row to [table].
  void addRow(String table, Map<String, Object?> row) {
    _tables.putIfAbsent(table, () => []).add(Map<String, Object?>.from(row));
  }

  /// The current rows of [table].
  List<Map<String, Object?>> rowsOf(String table) => _tables[table] ?? const [];

  /// Clears everything: tables, recording, expectations and counters.
  void reset() {
    recorded.clear();
    _expectations.clear();
    _tables.clear();
    _autoIncrement.clear();
    autoIncrementTables.clear();
    _declaredColumns.clear();
    _declaredIndexes.clear();
    _transactionStack.clear();
    _savepoints.clear();
    readOnlyHistory.clear();
    isolationHistory.clear();
    transactionBeginCount = 0;
    transactionCommitCount = 0;
    transactionRollbackCount = 0;
    _lastInsertId = null;
    engineNotes.clear();
  }

  /// Clears only the recorded statements (keeping tables and fixtures).
  void clearRecording() => recorded.clear();

  /// Declares that some later statement must match [pattern].
  SqlExpectation expectSql(
    String description,
    Pattern pattern, {
    List<Object?>? parameters,
  }) {
    final expectation = SqlExpectation(
      description,
      pattern is RegExp ? pattern : RegExp(pattern.toString(), caseSensitive: false),
      parameters,
    );
    _expectations.add(expectation);
    return expectation;
  }

  /// Expectations that never matched.
  List<SqlExpectation> get unmatchedExpectations =>
      [for (final e in _expectations) if (e.matches == 0) e];

  /// The first recorded statement whose text contains [fragment].
  RecordedStatement? firstMatching(String fragment) {
    for (final statement in recorded) {
      if (statement.sql.toLowerCase().contains(fragment.toLowerCase())) {
        return statement;
      }
    }
    return null;
  }

  /// All recorded statements whose text contains [fragment].
  List<RecordedStatement> allMatching(String fragment) => [
        for (final statement in recorded)
          if (statement.sql.toLowerCase().contains(fragment.toLowerCase()))
            statement,
      ];

  /// Indexes declared for [table] through DDL or [declareIndexes].
  void declareIndexes(String table, List<String> names) =>
      _declaredIndexes[table] = [...names];

  /// Columns reported by `information_schema` for [table].
  void declareColumns(String table, List<String> columns) =>
      _declaredColumns[table] = [...columns];

  // ---------------------------------------------------------------------------
  // Capabilities
  // ---------------------------------------------------------------------------

  @override
  bool supportsSql() => true;

  @override
  bool supportsDocuments() => false;

  @override
  bool supportsIsolationLevels() => true;

  @override
  bool supportsSavepoints() => true;

  // ---------------------------------------------------------------------------
  // Statement entry points
  // ---------------------------------------------------------------------------

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    final statement = _record(sql, parameters);
    return _interpret(statement);
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    final statement = _record(sql, parameters);
    final result = await _interpret(statement);
    return result.getAffectedRows();
  }

  @override
  Future<int?> getLastInsertId() async => _lastInsertId;

  @override
  Future<void> beginTransaction() async {
    transactionBeginCount++;
    _transactionStack.add(_TransactionFrame(_snapshotTables()));
  }

  @override
  Future<void> commitTransaction() async {
    transactionCommitCount++;
    if (_transactionStack.isNotEmpty) _transactionStack.removeLast();
  }

  @override
  Future<void> rollbackTransaction() async {
    transactionRollbackCount++;
    if (_transactionStack.isNotEmpty) {
      final frame = _transactionStack.removeLast();
      _restoreTables(frame.snapshot);
    }
  }

  @override
  Future<void> setReadOnly(bool readOnly) async => readOnlyHistory.add(readOnly);

  @override
  Future<void> setIsolationLevel(Isolation isolation) async => isolationHistory.add(isolation);

  @override
  Future<void> createSavepoint(String name) async {
    _savepoints[name] = _TransactionFrame(_snapshotTables());
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    final frame = _savepoints[name];
    if (frame != null) _restoreTables(frame.snapshot);
  }

  @override
  Future<void> releaseSavepoint(String name) async => _savepoints.remove(name);

  @override
  Future<void> close() async {
    closeCount++;
    _closed = true;
  }

  // ---------------------------------------------------------------------------
  // Recording
  // ---------------------------------------------------------------------------

  RecordedStatement _record(String sql, List<Object?> parameters) {
    final statement = RecordedStatement(
      sql.trim(),
      List<Object?>.unmodifiable(parameters),
      _classify(sql),
    );
    recorded.add(statement);
    for (final expectation in _expectations) {
      expectation.test(statement);
    }
    return statement;
  }

  String _classify(String sql) {
    final head = sql.trimLeft().toUpperCase();
    if (head.startsWith('SELECT')) {
      return head.contains('COUNT(') ? 'count' : 'select';
    }
    if (head.startsWith('INSERT')) return 'insert';
    if (head.startsWith('UPDATE')) return 'update';
    if (head.startsWith('DELETE')) return 'delete';
    if (head.startsWith('CREATE') || head.startsWith('ALTER') || head.startsWith('DROP')) {
      return 'ddl';
    }
    if (head.startsWith('BEGIN') ||
        head.startsWith('START') ||
        head.startsWith('COMMIT') ||
        head.startsWith('ROLLBACK') ||
        head.startsWith('SAVEPOINT') ||
        head.startsWith('RELEASE')) {
      return 'transaction';
    }
    if (head.startsWith('SET')) return 'set';
    return 'other';
  }

  // ---------------------------------------------------------------------------
  // Interpretation
  // ---------------------------------------------------------------------------

  Future<QueryResult> _interpret(RecordedStatement statement) async {
    try {
      return await _interpretStatement(statement);
    } on StateError catch (error) {
      throw StateError('$error\n  while interpreting: ${statement.sql}\n  parameters: ${statement.parameters}');
    }
  }

  Future<QueryResult> _interpretStatement(RecordedStatement statement) async {
    final sql = statement.sql;
    final upper = sql.toUpperCase();

    // Transaction control routed through the SQL channel.
    if (upper.startsWith('BEGIN') || upper.startsWith('START TRANSACTION')) {
      await beginTransaction();
      return QueryResult.empty;
    }
    if (upper.startsWith('COMMIT')) {
      await commitTransaction();
      return QueryResult.empty;
    }
    if (upper.startsWith('ROLLBACK')) {
      await rollbackTransaction();
      return QueryResult.empty;
    }
    if (upper.startsWith('SET ')) {
      if (upper.contains('READ ONLY') || upper.contains('READ WRITE')) {
        readOnlyHistory.add(upper.contains('READ ONLY'));
      }
      return QueryResult.empty;
    }
    if (upper.startsWith('SAVEPOINT ')) {
      await createSavepoint(sql.substring('SAVEPOINT '.length).trim());
      return QueryResult.empty;
    }
    if (upper.startsWith('RELEASE SAVEPOINT ')) {
      await releaseSavepoint(sql.substring('RELEASE SAVEPOINT '.length).trim());
      return QueryResult.empty;
    }
    if (upper.startsWith('ROLLBACK TO SAVEPOINT ')) {
      await rollbackToSavepoint(sql.substring('ROLLBACK TO SAVEPOINT '.length).trim());
      return QueryResult.empty;
    }

    if (upper.startsWith('SELECT')) return _interpretSelect(statement);
    if (upper.startsWith('INSERT')) return _interpretInsert(statement);
    if (upper.startsWith('UPDATE')) return _interpretUpdate(statement);
    if (upper.startsWith('DELETE')) return _interpretDelete(statement);
    if (upper.startsWith('CREATE') || upper.startsWith('ALTER') || upper.startsWith('DROP')) {
      _interpretDdl(sql);
      return QueryResult.empty;
    }

    if (strictSql) {
      throw StateError('RecordingDatabaseClient cannot interpret: $sql');
    }
    engineNotes.add('ignored: $sql');
    return QueryResult.empty;
  }

  void _interpretDdl(String sql) {
    final create = RegExp(r'CREATE\s+TABLE(?:\s+IF\s+NOT\s+EXISTS)?\s+([^\s(]+)\s*\((.*)\)', dotAll: true, caseSensitive: false)
        .firstMatch(sql);
    if (create != null) {
      final table = _tableName(create.group(1)!);
      final body = create.group(2)!;
      final columns = <String>[];
      for (final line in _splitTopLevel(body, ',')) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        final upper = trimmed.toUpperCase();
        if (upper.startsWith('PRIMARY KEY') ||
            upper.startsWith('UNIQUE') ||
            upper.startsWith('CONSTRAINT') ||
            upper.startsWith('KEY ') ||
            upper.startsWith('INDEX ')) {
          continue;
        }
        final match = RegExp(r'^[`"\[]?([A-Za-z_][A-Za-z0-9_]*)[`"\]]?\s').firstMatch(trimmed);
        if (match != null) columns.add(match.group(1)!);
      }
      _declaredColumns[table] = columns;
    }

    final index = RegExp(r'CREATE\s+(?:UNIQUE\s+)?INDEX\s+([^\s]+)\s+ON\s+([^\s(]+)', caseSensitive: false)
        .firstMatch(sql);
    if (index != null) {
      final table = _tableName(index.group(2)!);
      _declaredIndexes.putIfAbsent(table, () => []).add(_identifier(index.group(1)!));
    }
  }

  QueryResult _interpretSelect(RecordedStatement statement) {
    final sql = statement.sql;
    final parameters = statement.parameters;

    // Health probe used by the pool.
    if (RegExp(r'^SELECT\s+1\b', caseSensitive: false).hasMatch(sql)) {
      return QueryResult.fromRows([
        {'1': 1},
      ]);
    }

    // information_schema introspection used by MySQL schema synchronisation.
    if (sql.toLowerCase().contains('information_schema.columns')) {
      final table = _tableFromInformationSchema(sql);
      final columns = _declaredColumns[table] ??
          (_tables[table]?.isNotEmpty == true ? _tables[table]!.first.keys.toList() : const <String>[]);
      return QueryResult.fromRows([
        for (final column in columns) {'column_name': column},
      ]);
    }
    if (sql.toLowerCase().contains('information_schema.statistics')) {
      final table = _tableFromInformationSchema(sql);
      return QueryResult.fromRows([
        for (final index in _declaredIndexes[table] ?? const <String>[]) {'index_name': index},
      ]);
    }

    final fromIndex = _indexOfTopLevel(sql, ' FROM ');
    if (fromIndex < 0) {
      // A bare expression select, e.g. SELECT 1.
      return QueryResult.fromRows([
        {'value': 1},
      ]);
    }

    final projectionText = sql.substring('SELECT'.length, fromIndex).trim();
    final tail = sql.substring(fromIndex + ' FROM '.length);

    final whereIndex = _indexOfTopLevel(tail, ' WHERE ');
    final orderIndex = _indexOfTopLevel(tail, ' ORDER BY ');
    final limitIndex = _indexOfTopLevel(tail, ' LIMIT ');
    final offsetIndex = _indexOfTopLevel(tail, ' OFFSET ');

    final bounds = [whereIndex, orderIndex, limitIndex, offsetIndex].where((i) => i >= 0).toList()..sort();
    final fromPart = bounds.isEmpty ? tail : tail.substring(0, bounds.first);
    final whereClause = whereIndex >= 0 ? _section(tail, whereIndex + ' WHERE '.length, bounds) : null;
    final orderClause = orderIndex >= 0 ? _section(tail, orderIndex + ' ORDER BY '.length, bounds) : null;
    final limitClause = limitIndex >= 0 ? _section(tail, limitIndex + ' LIMIT '.length, bounds) : null;
    final offsetClause = offsetIndex >= 0 ? _section(tail, offsetIndex + ' OFFSET '.length, bounds) : null;

    var rows = _resolveSource(fromPart);

    if (whereClause != null && whereClause.trim().isNotEmpty) {
      rows = [
        for (final row in rows)
          if (_evaluateWhere(whereClause, row, _ParameterCursor(parameters))) row,
      ];
    }

    final windowCursor = _ParameterCursor(parameters);

    if (orderClause != null && orderClause.trim().isNotEmpty) {
      rows = _orderRows(rows, orderClause);
    }

    if (offsetClause != null) {
      final offset = _readInt(offsetClause, windowCursor);
      if (offset > 0) rows = rows.skip(offset).toList();
    }
    if (limitClause != null) {
      final limit = _readInt(limitClause, windowCursor);
      if (limit >= 0) rows = rows.take(limit).toList();
    }

    return QueryResult.fromRows(_project(projectionText, rows));
  }

  /// Resolves the FROM section: a single table (with optional alias) or a
  /// two-table join joined on one equality.
  List<Map<String, Object?>> _resolveSource(String fromPart) {
    final source = fromPart.trim();
    final joinMatch = RegExp(
      r'^(.*?)\s+(?:AS\s+)?((?:`[^`]+`|[A-Za-z_][A-Za-z0-9_]*))?\s+(?:LEFT\s+|INNER\s+|RIGHT\s+)?JOIN\s+(.*)$',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(source);

    if (joinMatch == null) {
      final table = _tableOfSource(source);
      return [
        for (final row in _tables[table] ?? const <Map<String, Object?>>[])
          Map<String, Object?>.from(row),
      ];
    }

    final leftSource = joinMatch.group(1)!.trim();
    final rightSource = joinMatch.group(3)!.trim();
    final onIndex = _indexOfTopLevel(rightSource, ' ON ');
    final rightTableSource = onIndex >= 0 ? rightSource.substring(0, onIndex) : rightSource;
    final onClause = onIndex >= 0 ? rightSource.substring(onIndex + 4) : null;

    final leftTable = _tableOfSource(leftSource);
    final rightTable = _tableOfSource(rightTableSource);
    final leftAlias = _aliasOfSource(leftSource);
    final rightAlias = _aliasOfSource(rightTableSource);

    final leftRows = _tables[leftTable] ?? const <Map<String, Object?>>[];
    final rightRows = _tables[rightTable] ?? const <Map<String, Object?>>[];

    Map<String, Object?> merge(Map<String, Object?> left, [Map<String, Object?>? right]) {
      final merged = <String, Object?>{};
      for (final entry in left.entries) {
        merged[entry.key] = entry.value;
        if (leftAlias != null) merged['$leftAlias.${entry.key}'] = entry.value;
      }
      if (right != null) {
        for (final entry in right.entries) {
          merged.putIfAbsent(entry.key, () => entry.value);
          if (rightAlias != null) merged['$rightAlias.${entry.key}'] = entry.value;
        }
      }
      return merged;
    }

    final merged = <Map<String, Object?>>[];
    for (final left in leftRows) {
      var matched = false;
      for (final right in rightRows) {
        final candidate = merge(left, right);
        if (onClause == null || _evaluateWhere(onClause, candidate, _ParameterCursor(const []))) {
          merged.add(candidate);
          matched = true;
        }
      }
      if (!matched) merged.add(merge(left));
    }
    return merged;
  }

  List<Map<String, Object?>> _project(String projection, List<Map<String, Object?>> rows) {
    final items = _splitTopLevel(projection, ',');
    final distinct = RegExp(r'^DISTINCT\s+', caseSensitive: false).hasMatch(projection);

    bool isCount = items.length == 1 && RegExp(r'^COUNT\s*\(', caseSensitive: false).hasMatch(items.single.trim());
    if (isCount) {
      final value = rows.length;
      return [
        {'COUNT(*)': value},
      ];
    }

    final result = <Map<String, Object?>>[];
    for (final row in rows) {
      final projected = <String, Object?>{};
      for (final rawItem in items) {
        var item = rawItem.trim();
        if (item.isEmpty) continue;
        String? alias;
        final asMatch = RegExp(r'\s+AS\s+([A-Za-z_][A-Za-z0-9_]*)$', caseSensitive: false).firstMatch(item);
        if (asMatch != null) {
          alias = asMatch.group(1);
          item = item.substring(0, asMatch.start).trim();
        }

        if (item == '*' || item.endsWith('.*')) {
          projected.addAll(row);
          continue;
        }

        final key = alias ?? _columnName(item);
        final value = _evaluateScalar(item, row, _ParameterCursor(const []));
        projected[key] = value;
      }
      result.add(projected);
    }

    if (distinct) {
      final seen = <String>{};
      final unique = <Map<String, Object?>>[];
      for (final row in result) {
        final key = row.entries.map((e) => '${e.key}=${e.value}').join('&');
        if (seen.add(key)) unique.add(row);
      }
      return unique;
    }
    return result;
  }

  QueryResult _interpretInsert(RecordedStatement statement) {
    final match = RegExp(
      r'^INSERT\s+(?:IGNORE\s+)?INTO\s+([^\s(]+)\s*\((.*?)\)\s*VALUES\s*\((.*?)\)',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(statement.sql);

    if (match == null) {
      if (strictSql) throw StateError('Cannot parse INSERT: ${statement.sql}');
      return QueryResult.affected(1);
    }

    final table = _tableName(match.group(1)!);
    final columns = _splitTopLevel(match.group(2)!, ',').map((c) => _identifier(c)).toList();
    final valueTexts = _splitTopLevel(match.group(3)!, ',');
    final cursor = _ParameterCursor(statement.parameters);

    final row = <String, Object?>{};
    for (var i = 0; i < columns.length; i++) {
      final text = i < valueTexts.length ? valueTexts[i] : 'NULL';
      row[columns[i]] = _evaluateScalar(text, const {}, cursor);
    }

    // Auto-increment emulation: the framework omits a database-generated id
    // column from the INSERT, and hydrates it from lastInsertId afterwards.
    if (autoIncrementTables.contains(table)) {
      if (!row.containsKey('id') || row['id'] == null) {
        final next = (_autoIncrement[table] ?? 0) + 1;
        _autoIncrement[table] = next;
        row['id'] = next;
      }
    }

    final id = row['id'];
    _lastInsertId = id is num ? id.toInt() : null;

    final store = _tables.putIfAbsent(table, () => []);
    store.add(row);
    return QueryResult.affected(1);
  }

  QueryResult _interpretUpdate(RecordedStatement statement) {
    final sql = statement.sql;
    if (!sql.toUpperCase().startsWith('UPDATE ')) {
      if (strictSql) throw StateError('Cannot parse UPDATE: $sql');
      return QueryResult.affected(1);
    }

    final setIndex = _indexOfTopLevel(sql, ' SET ');
    if (setIndex < 0) {
      if (strictSql) throw StateError('Cannot parse UPDATE (no SET): $sql');
      return QueryResult.affected(1);
    }

    final table = _tableOfSource(sql.substring('UPDATE '.length, setIndex));
    final rest = sql.substring(setIndex + ' SET '.length);
    final whereIndex = _indexOfTopLevel(rest, ' WHERE ');
    final assignmentsText = whereIndex < 0 ? rest : rest.substring(0, whereIndex);
    final whereClause = whereIndex < 0 ? null : rest.substring(whereIndex + ' WHERE '.length);

    final cursor = _ParameterCursor(statement.parameters);
    final assignments = <String, Object?>{};
    for (final assignment in _splitTopLevel(assignmentsText, ',')) {
      final equalsIndex = assignment.indexOf('=');
      if (equalsIndex < 0) continue;
      final column = _plain(assignment.substring(0, equalsIndex));
      final valueText = assignment.substring(equalsIndex + 1);
      assignments[column] = _evaluateScalar(valueText, const {}, cursor);
    }

    final whereParameters = statement.parameters.sublist(cursor.consumed.length);
    final store = _tables[table] ?? <Map<String, Object?>>[];
    var affected = 0;
    for (final row in store) {
      if (whereClause == null ||
          _evaluateWhere(whereClause, row, _ParameterCursor(whereParameters))) {
        row.addAll(assignments);
        affected++;
      }
    }
    return QueryResult.affected(affected);
  }

  QueryResult _interpretDelete(RecordedStatement statement) {
    final sql = statement.sql;
    if (!sql.toUpperCase().startsWith('DELETE FROM ')) {
      if (strictSql) throw StateError('Cannot parse DELETE: $sql');
      return QueryResult.affected(1);
    }

    final rest = sql.substring('DELETE FROM '.length);
    final whereIndex = _indexOfTopLevel(rest, ' WHERE ');
    final table = _tableOfSource(whereIndex < 0 ? rest : rest.substring(0, whereIndex));
    final whereClause = whereIndex < 0 ? null : rest.substring(whereIndex + ' WHERE '.length);

    final store = _tables[table];
    if (store == null) return QueryResult.affected(0);

    final kept = <Map<String, Object?>>[];
    var removed = 0;
    for (final row in store) {
      if (whereClause == null ||
          _evaluateWhere(whereClause, row, _ParameterCursor(statement.parameters))) {
        removed++;
      } else {
        kept.add(row);
      }
    }
    _tables[table] = kept;
    return QueryResult.affected(removed);
  }

  // ---------------------------------------------------------------------------
  // WHERE evaluation
  // ---------------------------------------------------------------------------

  bool _evaluateWhere(String expression, Map<String, Object?> row, _ParameterCursor cursor) {
    final parser = _ExpressionParser(expression, row, cursor);
    return parser.parseBool();
  }

  Object? _evaluateScalar(String expression, Map<String, Object?> row, _ParameterCursor cursor) {
    final parser = _ExpressionParser(expression, row, cursor);
    return parser.parseValue();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _tableOfSource(String source) {
    var text = source.trim();
    // The table reference is the first whitespace-separated token; anything
    // after it is an alias.
    final parts = text.split(RegExp(r'\s+'));
    if (parts.isNotEmpty) text = parts.first;
    return _tableName(text);
  }

  String? _aliasOfSource(String source) {
    final parts = source.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return null;
    var candidate = parts.last;
    if (candidate.toUpperCase() == 'JOIN') return null;
    if (candidate.toUpperCase() == 'AS') return null;
    candidate = _identifier(candidate);
    if (candidate.isEmpty) return null;
    return candidate;
  }

  String _tableName(String raw) {
    var text = raw.trim();
    final dot = text.lastIndexOf('.');
    if (dot >= 0) text = text.substring(dot + 1);
    return _identifier(text);
  }

  String _tableFromInformationSchema(String sql) {
    final match = RegExp(r"table_name\s*=\s*'([^']*)'", caseSensitive: false).firstMatch(sql);
    return match?.group(1) ?? '';
  }

  String _identifier(String raw) {
    var text = raw.trim();
    while (text.length >= 2 &&
        ((text.startsWith('`') && text.endsWith('`')) ||
            (text.startsWith('"') && text.endsWith('"')) ||
            (text.startsWith('[') && text.endsWith(']')))) {
      text = text.substring(1, text.length - 1);
    }
    return text.replaceAll('``', '`').replaceAll('""', '"').trim();
  }

  /// The bare name at the end of a possibly qualified, quoted reference.
  String _plain(String raw) {
    var text = raw.trim();
    final dot = text.lastIndexOf('.');
    if (dot >= 0) text = text.substring(dot + 1);
    return text.replaceAll(RegExp(r'[`"\[\]]'), '').trim();
  }

  String _columnName(String expression) {
    final text = expression.trim();
    final dot = text.lastIndexOf('.');
    return _identifier(dot >= 0 ? text.substring(dot + 1) : text);
  }

  int _readInt(String text, _ParameterCursor cursor) {
    final trimmed = text.trim();
    if (trimmed == '?') return (cursor.next() as num).toInt();
    return int.parse(trimmed.split(RegExp(r'\s')).first);
  }

  List<Map<String, Object?>> _orderRows(List<Map<String, Object?>> rows, String orderClause) {
    final items = _splitTopLevel(orderClause, ',');
    final sorted = List<Map<String, Object?>>.of(rows);
    sorted.sort((left, right) {
      for (final item in items) {
        final parts = item.trim().split(RegExp(r'\s+'));
        final column = _columnName(parts.first);
        final descending = parts.length > 1 && parts[1].toUpperCase() == 'DESC';
        final comparison = _compare(left[column], right[column]);
        if (comparison != 0) return descending ? -comparison : comparison;
      }
      return 0;
    });
    return sorted;
  }

  int _compare(Object? left, Object? right) {
    if (left == null && right == null) return 0;
    if (left == null) return -1;
    if (right == null) return 1;
    if (left is bool) left = left ? 1 : 0;
    if (right is bool) right = right ? 1 : 0;
    if (left is num && right is num) return left.compareTo(right);
    if (left is DateTime && right is DateTime) return left.compareTo(right);
    return left.toString().compareTo(right.toString());
  }

  int _indexOfTopLevel(String text, String needle) {
    final upperText = text.toUpperCase();
    final upperNeedle = needle.toUpperCase();
    var depth = 0;
    var inQuote = false;
    String? quoteChar;
    for (var i = 0; i <= text.length - needle.length; i++) {
      final char = text[i];
      if (inQuote) {
        if (char == quoteChar) {
          if (i + 1 < text.length && text[i + 1] == quoteChar) {
            i++;
          } else {
            inQuote = false;
            quoteChar = null;
          }
        }
        continue;
      }
      if (char == "'" || char == '`' || char == '"') {
        inQuote = true;
        quoteChar = char;
        continue;
      }
      if (char == '(') depth++;
      if (char == ')') depth--;
      if (depth == 0 && upperText.startsWith(upperNeedle, i)) return i;
    }
    return -1;
  }

  String _section(String text, int start, List<int> bounds) {
    final after = bounds.where((b) => b >= start).toList()..sort();
    final end = after.isEmpty ? text.length : after.first;
    return text.substring(start, end);
  }

  List<String> _splitTopLevel(String text, String separator) {
    final parts = <String>[];
    var depth = 0;
    var inQuote = false;
    String? quoteChar;
    var start = 0;
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (inQuote) {
        if (char == quoteChar) {
          if (i + 1 < text.length && text[i + 1] == quoteChar) {
            i++;
          } else {
            inQuote = false;
            quoteChar = null;
          }
        }
        continue;
      }
      if (char == "'" || char == '`' || char == '"') {
        inQuote = true;
        quoteChar = char;
        continue;
      }
      if (char == '(') depth++;
      if (char == ')') depth--;
      if (depth == 0 && char == separator) {
        parts.add(text.substring(start, i));
        start = i + 1;
      }
    }
    parts.add(text.substring(start));
    return parts;
  }

  Map<String, List<Map<String, Object?>>> _snapshotTables() => {
        for (final entry in _tables.entries)
          entry.key: [for (final row in entry.value) Map<String, Object?>.from(row)],
      };

  void _restoreTables(Map<String, List<Map<String, Object?>>> snapshot) {
    _tables
      ..clear()
      ..addAll(snapshot);
  }

  @override
  String toString() => 'RecordingDatabaseClient(${recorded.length} statements, closed: $_closed)';
}

final class _TransactionFrame {
  final Map<String, List<Map<String, Object?>>> snapshot;
  const _TransactionFrame(this.snapshot);
}

final class _ParameterCursor {
  final List<Object?> _values;
  final List<Object?> _consumed = [];
  int _index = 0;

  _ParameterCursor(this._values);

  List<Object?> get consumed => List.unmodifiable(_consumed);

  Object? next() {
    if (_index >= _values.length) {
      throw StateError('Ran out of bound parameters (asked for #${_index + 1}, have $_values)');
    }
    final value = _values[_index++];
    _consumed.add(value);
    return value;
  }
}

// -----------------------------------------------------------------------------
// A tiny boolean/value expression parser for WHERE and SET clauses.
// -----------------------------------------------------------------------------

final class _Token {
  final String kind; // ident, number, string, param, op, lparen, rparen, comma, keyword
  final String text;
  const _Token(this.kind, this.text);

  @override
  String toString() => '$kind($text)';
}

final class _ExpressionParser {
  final List<_Token> _tokens;
  final Map<String, Object?> _row;
  final _ParameterCursor _cursor;
  int _index = 0;

  _ExpressionParser(String expression, this._row, this._cursor) : _tokens = _tokenize(expression);

  // -- tokenizer --------------------------------------------------------------

  static List<_Token> _tokenize(String expression) {
    final normalized = expression.replaceAll('`', '').replaceAll('"', '');
    final pattern = RegExp(
      r"\s*(?:(\?)|('(?:[^']|'')*')|(\d+(?:\.\d+)?)|(<>|!=|<=|>=|=|<|>)|([A-Za-z_][A-Za-z0-9_$.]*)|(,)|(\()|(\)))",
    );
    final tokens = <_Token>[];
    var index = 0;
    while (index < normalized.length) {
      final match = pattern.matchAsPrefix(normalized, index);
      if (match == null) {
        // Skip anything we do not understand (e.g. a stray operator).
        index++;
        continue;
      }
      index = match.end;
      if (match.group(1) != null) {
        tokens.add(const _Token('param', '?'));
      } else if (match.group(2) != null) {
        final raw = match.group(2)!;
        tokens.add(_Token('string', raw.substring(1, raw.length - 1).replaceAll("''", "'")));
      } else if (match.group(3) != null) {
        tokens.add(_Token('number', match.group(3)!));
      } else if (match.group(4) != null) {
        tokens.add(_Token('op', match.group(4)!));
      } else if (match.group(5) != null) {
        final word = match.group(5)!;
        final upper = word.toUpperCase();
        if (const {'AND', 'OR', 'NOT', 'IN', 'IS', 'NULL', 'LIKE', 'BETWEEN', 'TRUE', 'FALSE'}.contains(upper)) {
          tokens.add(_Token('keyword', upper));
        } else {
          tokens.add(_Token('ident', word));
        }
      } else if (match.group(6) != null) {
        tokens.add(const _Token('comma', ','));
      } else if (match.group(7) != null) {
        tokens.add(const _Token('lparen', '('));
      } else if (match.group(8) != null) {
        tokens.add(const _Token('rparen', ')'));
      }
    }
    return tokens;
  }

  // -- parser -----------------------------------------------------------------

  bool parseBool() {
    final value = _parseOr();
    return _truthy(value);
  }

  Object? parseValue() {
    final value = _parseOr();
    // A trailing cursor advance is harmless; the caller consumes values.
    return value;
  }

  Object? _parseOr() {
    var left = _parseAnd();
    while (_matchKeyword('OR')) {
      final right = _parseAnd();
      left = _truthy(left) || _truthy(right);
    }
    return left;
  }

  Object? _parseAnd() {
    var left = _parseNot();
    while (_matchKeyword('AND')) {
      final right = _parseNot();
      left = _truthy(left) && _truthy(right);
    }
    return left;
  }

  Object? _parseNot() {
    if (_matchKeyword('NOT')) {
      return !_truthy(_parseNot());
    }
    return _parsePredicate();
  }

  Object? _parsePredicate() {
    if (_check('lparen')) {
      final start = _index;
      _index++;
      final inner = _parseOr();
      if (_match('rparen')) {
        return inner;
      }
      // Not a grouped predicate after all; rewind and treat as a value list.
      _index = start;
    }

    final left = _parseOperand();

    if (_matchKeyword('IS')) {
      final negated = _matchKeyword('NOT');
      if (_matchKeyword('NULL')) {
        final isNull = left == null;
        return negated ? !isNull : isNull;
      }
      return left == null;
    }

    final negatedIn = _checkKeyword('NOT') && _peekKeyword(1, 'IN');
    if (negatedIn) _index++;

    if (_matchKeyword('IN')) {
      _expect('lparen');
      final values = <Object?>[];
      if (!_check('rparen')) {
        values.add(_parseOperand());
        while (_match('comma')) {
          values.add(_parseOperand());
        }
      }
      _expect('rparen');
      final contains = values.any((value) => _compare(left, value) == 0);
      return negatedIn ? !contains : contains;
    }

    if (_matchKeyword('LIKE')) {
      final pattern = _parseOperand();
      return _like(left, pattern);
    }

    if (_matchKeyword('BETWEEN')) {
      final low = _parseOperand();
      _expectKeyword('AND');
      final high = _parseOperand();
      final aboveLow = _compare(left, low) >= 0;
      final belowHigh = _compare(left, high) <= 0;
      return aboveLow && belowHigh;
    }

    if (_check('op')) {
      final operator = _next().text;
      final right = _parseOperand();
      final comparison = _compare(left, right);
      return switch (operator) {
        '=' => comparison == 0,
        '<>' || '!=' => comparison != 0,
        '<' => comparison < 0,
        '<=' => comparison <= 0,
        '>' => comparison > 0,
        '>=' => comparison >= 0,
        _ => false,
      };
    }

    // A bare column used as a boolean, or a function call.
    return left;
  }

  Object? _parseOperand() {
    if (_check('ident') && _peek(1)?.kind == 'lparen') {
      final name = _next().text.toUpperCase();
      _expect('lparen');
      final args = <Object?>[];
      if (!_check('rparen')) {
        args.add(_parseOr());
        while (_match('comma')) {
          args.add(_parseOr());
        }
      }
      _expect('rparen');
      return _callFunction(name, args);
    }

    return _parseAtom();
  }

  Object? _parseAtom() {
    if (_check('param')) {
      _index++;
      return _cursor.next();
    }
    if (_check('number')) {
      final text = _next().text;
      return text.contains('.') ? double.parse(text) : int.parse(text);
    }
    if (_check('string')) return _next().text;
    if (_check('lparen')) {
      _index++;
      final value = _parseOr();
      _expect('rparen');
      return value;
    }
    if (_checkKeyword('TRUE')) {
      _index++;
      return true;
    }
    if (_checkKeyword('FALSE')) {
      _index++;
      return false;
    }
    if (_checkKeyword('NULL')) {
      _index++;
      return null;
    }
    if (_check('ident')) {
      final name = _next().text;
      return _lookup(name);
    }
    // Unknown token: consume and return null.
    if (_index < _tokens.length) _index++;
    return null;
  }

  Object? _lookup(String name) {
    if (_row.containsKey(name)) return _row[name];
    final column = name.contains('.') ? name.substring(name.lastIndexOf('.') + 1) : name;
    if (_row.containsKey(column)) return _row[column];
    for (final entry in _row.entries) {
      if (entry.key.toLowerCase() == column.toLowerCase()) return entry.value;
    }
    return null;
  }

  Object? _callFunction(String name, List<Object?> args) {
    switch (name) {
      case 'LOWER':
        return args.isEmpty || args.first == null ? null : args.first.toString().toLowerCase();
      case 'UPPER':
        return args.isEmpty || args.first == null ? null : args.first.toString().toUpperCase();
      case 'LENGTH':
      case 'CHAR_LENGTH':
        return args.isEmpty || args.first == null ? null : args.first.toString().length;
      case 'COALESCE':
        for (final arg in args) {
          if (arg != null) return arg;
        }
        return null;
      case 'ABS':
        final value = args.isEmpty ? null : args.first;
        return value is num ? value.abs() : value;
      default:
        return args.isEmpty ? null : args.first;
    }
  }

  bool _like(Object? value, Object? pattern) {
    if (value == null || pattern == null) return false;
    final regex = pattern
        .toString()
        .replaceAllMapped(RegExp(r'[.*+?^${}()|\[\]\\]'), (m) => '\\${m.group(0)}')
        .replaceAll('%', '.*')
        .replaceAll('_', '.');
    return RegExp('^$regex\$', caseSensitive: false, dotAll: true).hasMatch(value.toString());
  }

  bool _truthy(Object? value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is num) return value != 0;
    return value.toString().isNotEmpty;
  }

  int _compare(Object? left, Object? right) {
    if (left == null && right == null) return 0;
    if (left == null) return -1;
    if (right == null) return 1;
    if (left is bool) left = left ? 1 : 0;
    if (right is bool) right = right ? 1 : 0;
    if (left is num && right is num) return left.compareTo(right);
    if (left is DateTime && right is DateTime) return left.compareTo(right);
    return left.toString().compareTo(right.toString());
  }

  bool _check(String kind) => _index < _tokens.length && _tokens[_index].kind == kind;

  bool _checkKeyword(String keyword) =>
      _index < _tokens.length && _tokens[_index].kind == 'keyword' && _tokens[_index].text == keyword;

  bool _peekKeyword(int offset, String keyword) {
    final position = _index + offset;
    return position < _tokens.length &&
        _tokens[position].kind == 'keyword' &&
        _tokens[position].text == keyword;
  }

  _Token? _peek(int offset) {
    final position = _index + offset;
    return position < _tokens.length ? _tokens[position] : null;
  }

  _Token _next() => _tokens[_index++];

  bool _match(String kind) {
    if (_check(kind)) {
      _index++;
      return true;
    }
    return false;
  }

  bool _matchKeyword(String keyword) {
    if (_checkKeyword(keyword)) {
      _index++;
      return true;
    }
    return false;
  }

  void _expect(String kind) {
    if (_check(kind)) {
      _index++;
      return;
    }
    throw StateError('Expected $kind at token $_index in $_tokens');
  }

  void _expectKeyword(String keyword) {
    if (_matchKeyword(keyword)) return;
    throw StateError('Expected $keyword at token $_index in $_tokens');
  }
}
