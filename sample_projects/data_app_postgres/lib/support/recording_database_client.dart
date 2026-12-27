// sample_projects/data_app_postgres/lib/support/recording_database_client.dart

import 'package:jetleaf_data/jetleaf_data.dart';

/// One statement sent to [RecordingDatabaseClient].
final class RecordedStatement {
  /// The SQL text exactly as the dialect rendered it.
  final String sql;

  /// The bound parameters, in placeholder order.
  final List<Object?> parameters;

  /// `query` or `execute`.
  final String channel;

  const RecordedStatement(this.channel, this.sql, this.parameters);

  @override
  String toString() => '$channel($sql, $parameters)';
}

/// A deterministic, in-memory [DatabaseClient] for PostgreSQL-dialect parity.
///
/// It is **not** a PostgreSQL driver and never opens a socket. Instead it:
///
/// 1. records every statement and parameter list,
/// 2. answers schema introspection (`information_schema.columns`, `pg_indexes`),
/// 3. keeps tiny in-memory tables and understands the subset of SQL the
///    jetleaf_data SQL renderer emits: `SELECT` with `WHERE`/`ORDER BY`/
///    `LIMIT`/`OFFSET`, `COUNT(*)`, `SELECT 1` existence probes,
///    `INSERT ... RETURNING`, `UPDATE` and `DELETE`,
/// 4. records transaction lifecycle calls (begin/commit/rollback/savepoints,
///    read-only flags).
///
/// The SQL subset is intentionally small: it exists so repository, query,
/// paging, persistence, callback and transaction flows can run end-to-end
/// without a live server. Anything it does not understand is still recorded and
/// answered with no rows (queries) or one affected row (mutations).
final class RecordingDatabaseClient extends DatabaseClient {
  /// Rows per logical table. Keys are column names as the mapper expects them.
  final Map<String, List<Map<String, Object?>>> tables;

  /// Declared columns per table; introspection falls back to the seeded keys.
  final Map<String, List<String>> columns;

  /// Declared indexes per table, served by `pg_indexes` introspection.
  final Map<String, List<String>> indexes;

  /// Every `query`/`execute` statement, in order.
  final List<RecordedStatement> recorded = [];

  /// Lifecycle events: `begin`, `commit`, `rollback`, `savepoint:name`, ...
  final List<String> events = [];

  /// Every read-only flag the transaction manager set, in order.
  final List<bool> readOnlyHistory = [];

  /// Statements whose SQL text matched a validation pattern registered by a
  /// parity check, keyed by pattern source.
  final Map<String, int> matchedPatterns = {};

  int _insertSequence = 0;
  int _savepointSequence = 0;
  Map<String, List<Map<String, Object?>>>? _snapshot;

  /// Captures the current tables so [restore] can return to this state.
  void takeSnapshot() => _snapshot = {
        for (final entry in tables.entries)
          entry.key: [for (final row in entry.value) Map<String, Object?>.from(row)],
      };

  /// Restores the tables captured by [takeSnapshot] and clears the event log.
  void restore() {
    final snapshot = _snapshot;
    if (snapshot != null) {
      tables
        ..clear()
        ..addAll({
          for (final entry in snapshot.entries)
            entry.key: [for (final row in entry.value) Map<String, Object?>.from(row)],
        });
    }
    events.clear();
    readOnlyHistory.clear();
  }

  RecordingDatabaseClient({
    Map<String, List<Map<String, Object?>>>? tables,
    Map<String, List<String>>? columns,
    Map<String, List<String>>? indexes,
  })  : tables = tables ?? {},
        columns = columns ?? {},
        indexes = indexes ?? {};

  /// Adds [rows] to [table], creating it when absent.
  void seed(String table, List<Map<String, Object?>> rows) =>
      tables.putIfAbsent(table, () => []).addAll(rows);

  /// All recorded statements whose SQL contains [fragment] (case-insensitive).
  List<RecordedStatement> statementsContaining(String fragment) => recorded
      .where((statement) => statement.sql.toLowerCase().contains(fragment.toLowerCase()))
      .toList();

  /// The last recorded statement whose SQL contains [fragment].
  RecordedStatement? lastContaining(String fragment) {
    final matches = statementsContaining(fragment);
    return matches.isEmpty ? null : matches.last;
  }

  /// The SQL of the last statement whose SQL contains [fragment].
  String? lastSqlContaining(String fragment) => lastContaining(fragment)?.sql;

  /// Whether any recorded statement matched [pattern].
  bool saw(RegExp pattern) {
    final hit = recorded.any((statement) => pattern.hasMatch(statement.sql));
    if (hit) matchedPatterns[pattern.pattern] = (matchedPatterns[pattern.pattern] ?? 0) + 1;
    return hit;
  }

  /// Every recorded statement rendered one per line, for debugging.
  String dump() => recorded.map((statement) => '${statement.channel}: ${statement.sql} ${statement.parameters}').join('\n');

  // ---------------------------------------------------------------------------
  // SQL text helpers
  // ---------------------------------------------------------------------------

  static String _compact(String sql) => sql.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _unquote(String identifier) => identifier.replaceAll('"', '').trim();

  /// Extracts the table after `FROM`, `INTO` or `UPDATE`.
  static String? _tableOf(String sql) {
    final normalized = _compact(sql);
    final match = RegExp(r'(?:from|into|update)\s+("?[A-Za-z_][A-Za-z0-9_]*"?)', caseSensitive: false)
        .firstMatch(normalized);
    return match == null ? null : _unquote(match.group(1)!);
  }

  /// Reads the literal following `key = 'value'` (schema introspection).
  static String? _literalAfter(String sql, String key) {
    final match = RegExp("$key\\s*=\\s*'([^']*)'", caseSensitive: false).firstMatch(sql);
    return match?.group(1);
  }

  /// The top-level `WHERE` body, cut before `ORDER BY`/`LIMIT`/`OFFSET`.
  static String? _whereOf(String sql) {
    final upper = sql.toUpperCase();
    final whereIndex = _indexOfKeyword(sql, upper, 'WHERE');
    if (whereIndex < 0) return null;
    var end = sql.length;
    for (final keyword in ['ORDER BY', 'LIMIT', 'OFFSET', 'RETURNING', 'FOR UPDATE', 'FOR SHARE', 'FOR NO KEY UPDATE', 'FOR KEY SHARE']) {
      final index = _indexOfKeyword(sql, upper, keyword, start: whereIndex + 5);
      if (index >= 0 && index < end) end = index;
    }
    return sql.substring(whereIndex + 5, end).trim();
  }

  static int _indexOfKeyword(String sql, String upper, String keyword, {int start = 0}) {
    var index = upper.indexOf(keyword, start);
    while (index >= 0) {
      final before = index == 0 || !RegExp(r'[A-Za-z0-9_]').hasMatch(upper[index - 1]);
      final afterIndex = index + keyword.length;
      final after = afterIndex >= upper.length || !RegExp(r'[A-Za-z0-9_]').hasMatch(upper[afterIndex]);
      if (before && after) return index;
      index = upper.indexOf(keyword, index + 1);
    }
    return -1;
  }

  // ---------------------------------------------------------------------------
  // SQL execution
  // ---------------------------------------------------------------------------

  @override
  bool supportsSql() => true;

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    recorded.add(RecordedStatement('query', sql, List.unmodifiable(parameters)));
    final normalized = _compact(sql);

    if (normalized.toLowerCase().contains('information_schema.columns')) {
      final table = _literalAfter(normalized, 'table_name');
      final names = columns[table] ?? (tables[table] ?? const []).expand((row) => row.keys).toSet().toList();
      return QueryResult.fromRows([
        for (final name in names) {'column_name': name},
      ]);
    }

    if (normalized.toLowerCase().contains('pg_indexes')) {
      final table = _literalAfter(normalized, 'tablename');
      return QueryResult.fromRows([
        for (final name in indexes[table] ?? const <String>[]) {'index_name': name},
      ]);
    }

    if (RegExp(r'^select\s+count\s*\(', caseSensitive: false).hasMatch(normalized)) {
      return QueryResult.fromRows([
        {'COUNT(*)': _selectRows(normalized, parameters).length},
      ]);
    }

    if (RegExp(r'^select\s+1\b', caseSensitive: false).hasMatch(normalized)) {
      return QueryResult.fromRows(_selectRows(normalized, parameters).isEmpty ? const [] : const [{'1': 1}]);
    }

    if (RegExp(r'^insert\b', caseSensitive: false).hasMatch(normalized)) {
      return QueryResult.fromRows(_insert(normalized, parameters));
    }

    if (RegExp(r'^select\b', caseSensitive: false).hasMatch(normalized)) {
      return QueryResult.fromRows(_selectRows(normalized, parameters));
    }

    return QueryResult.fromRows(const []);
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    recorded.add(RecordedStatement('execute', sql, List.unmodifiable(parameters)));
    final normalized = _compact(sql);
    final lower = normalized.toLowerCase();

    if (lower.startsWith('create table')) {
      final match = RegExp(r'create table (?:if not exists )?"?([A-Za-z_][A-Za-z0-9_]*)"?', caseSensitive: false)
          .firstMatch(normalized);
      if (match != null) {
        final table = match.group(1)!;
        tables.putIfAbsent(table, () => []);
        columns[table] ??= _columnsFromDdl(normalized);
      }
      return 0;
    }

    if (lower.startsWith('alter table')) {
      final table = _tableOf(normalized);
      final match = RegExp(r'add column (?:if not exists )?"?([A-Za-z_][A-Za-z0-9_]*)"?', caseSensitive: false)
          .firstMatch(normalized);
      if (table != null && match != null) {
        columns.putIfAbsent(table, () => []).add(match.group(1)!);
      }
      return 0;
    }

    if (lower.startsWith('create index') || lower.startsWith('create unique index')) {
      final match = RegExp(r'on\s+"?([A-Za-z_][A-Za-z0-9_]*)"?', caseSensitive: false).firstMatch(normalized);
      final nameMatch = RegExp(r'index (?:if not exists )?"?([A-Za-z_][A-Za-z0-9_]*)"?', caseSensitive: false)
          .firstMatch(normalized);
      if (match != null && nameMatch != null) {
        indexes.putIfAbsent(match.group(1)!, () => []).add(nameMatch.group(1)!);
      }
      return 0;
    }

    if (lower.startsWith('insert')) {
      return _insert(normalized, parameters).isEmpty ? 0 : 1;
    }

    if (lower.startsWith('update')) {
      return _update(normalized, parameters);
    }

    if (lower.startsWith('delete')) {
      return _delete(normalized, parameters);
    }

    if (lower.startsWith('drop table')) {
      final table = _tableOf(normalized);
      if (table != null) {
        tables.remove(table);
        columns.remove(table);
        indexes.remove(table);
      }
      return 0;
    }

    return 1;
  }

  List<String> _columnsFromDdl(String ddl) {
    final body = ddl.substring(ddl.indexOf('(') + 1, ddl.lastIndexOf(')'));
    final names = <String>[];
    for (final part in _splitTopLevel(body, ',')) {
      final trimmed = part.trim();
      if (RegExp(r'^(primary|unique|constraint|foreign|check)\b', caseSensitive: false).hasMatch(trimmed)) {
        continue;
      }
      final match = RegExp(r'^"?([A-Za-z_][A-Za-z0-9_]*)"?').firstMatch(trimmed);
      if (match != null) names.add(match.group(1)!);
    }
    return names;
  }

  // ---------------------------------------------------------------------------
  // SELECT
  // ---------------------------------------------------------------------------

  List<Map<String, Object?>> _selectRows(String sql, List<Object?> parameters) {
    _lastParameters = parameters;
    final table = _tableOf(sql);
    final rows = table == null ? <Map<String, Object?>>[] : List<Map<String, Object?>>.of(tables[table] ?? const []);
    final where = _whereOf(sql);
    var selected = where == null ? rows : rows.where((row) => _matches(row, _bind(where, parameters))).toList();

    final orderSegment = _segmentAfter(sql, 'ORDER BY', stopAt: const ['LIMIT', 'OFFSET']);
    if (orderSegment != null && orderSegment.isNotEmpty) {
      final terms = _splitTopLevel(orderSegment, ',');
      selected.sort((left, right) {
        for (final term in terms) {
          final match = RegExp(r'^(?:"?\w+"?\.)?"?([A-Za-z_][A-Za-z0-9_]*)"?(?:\s+(ASC|DESC))?', caseSensitive: false)
              .firstMatch(term.trim());
          if (match == null) continue;
          final column = match.group(1)!;
          final descending = (match.group(2) ?? 'ASC').toUpperCase() == 'DESC';
          final comparison = _compare(_value(left, column), _value(right, column));
          if (comparison != 0) return descending ? -comparison : comparison;
        }
        return 0;
      });
    }

    final limitMatch = RegExp(r'LIMIT\s+(-?\d+)', caseSensitive: false).firstMatch(sql);
    final offsetMatch = RegExp(r'OFFSET\s+(\d+)', caseSensitive: false).firstMatch(sql);
    final offset = int.tryParse(offsetMatch?.group(1) ?? '') ?? 0;
    final limit = int.tryParse(limitMatch?.group(1) ?? '');
    if (offset > 0) {
      selected = selected.skip(offset).toList();
    }
    if (limit != null && limit >= 0) {
      selected = selected.take(limit).toList();
    }
    return selected.map(Map<String, Object?>.from).toList();
  }

  static String? _segmentAfter(String sql, String keyword, {List<String> stopAt = const []}) {
    final upper = sql.toUpperCase();
    final index = _indexOfKeyword(sql, upper, keyword);
    if (index < 0) return null;
    var end = sql.length;
    for (final stop in stopAt) {
      final stopIndex = _indexOfKeyword(sql, upper, stop, start: index + keyword.length);
      if (stopIndex >= 0 && stopIndex < end) end = stopIndex;
    }
    return sql.substring(index + keyword.length, end).trim();
  }

  // ---------------------------------------------------------------------------
  // INSERT / UPDATE / DELETE
  // ---------------------------------------------------------------------------

  List<Map<String, Object?>> _insert(String sql, List<Object?> parameters) {
    final table = _tableOf(sql);
    if (table == null) return const [];
    final columnsMatch = RegExp(r'\(([^)]*)\)\s*values', caseSensitive: false).firstMatch(sql);
    if (columnsMatch == null) return const [];
    final columnNames = _splitTopLevel(columnsMatch.group(1)!, ',').map((name) => _unquote(name)).toList();
    final placeholders = RegExp(r'\$\d+|\?').allMatches(sql.substring(sql.toUpperCase().indexOf('VALUES')));
    final row = <String, Object?>{};
    var parameterCursor = 0;
    for (var i = 0; i < columnNames.length; i++) {
      final placeholder = i < placeholders.length ? placeholders.elementAt(i).group(0)! : null;
      if (placeholder == null) continue;
      if (placeholder == '?') {
        row[columnNames[i]] = parameters[parameterCursor++];
      } else {
        final position = int.parse(placeholder.substring(1)) - 1;
        row[columnNames[i]] = position < parameters.length ? parameters[position] : null;
      }
    }
    // Auto-increment identifiers are omitted from the insert; mint one.
    for (final idColumn in const ['id']) {
      if (!row.containsKey(idColumn)) {
        row[idColumn] = ++_insertSequence;
      }
    }
    tables.putIfAbsent(table, () => []).add(row);

    final returning = RegExp(r'returning\s+(.+)$', caseSensitive: false).firstMatch(sql);
    if (returning == null) return const [];
    final returned = <String, Object?>{};
    for (final raw in _splitTopLevel(returning.group(1)!, ',')) {
      final column = _unquote(raw);
      returned[column] = row[column];
    }
    return [returned];
  }

  int _update(String sql, List<Object?> parameters) {
    _lastParameters = parameters;
    final table = _tableOf(sql);
    if (table == null) return 0;
    final setSegment = _segmentAfter(sql, 'SET', stopAt: const ['WHERE']);
    final where = _whereOf(sql);
    final rows = tables[table] ?? <Map<String, Object?>>[];
    final assignments = <String, Object?>{};
    if (setSegment != null) {
      for (final part in _splitTopLevel(setSegment, ',')) {
        final match = RegExp(r'^(?:"?\w+"?\.)?"?([A-Za-z_][A-Za-z0-9_]*)"?\s*=\s*(.+)$', caseSensitive: false)
            .firstMatch(part.trim());
        if (match == null) continue;
        assignments[match.group(1)!] = _resolveOperand(match.group(2)!.trim(), parameters, 0);
      }
    }
    var affected = 0;
    for (final row in rows) {
      if (where != null && !_matches(row, _bind(where, parameters))) continue;
      row.addAll(assignments);
      affected++;
    }
    return affected;
  }

  int _delete(String sql, List<Object?> parameters) {
    _lastParameters = parameters;
    final table = _tableOf(sql);
    if (table == null) return 0;
    final where = _whereOf(sql);
    final rows = tables[table];
    if (rows == null) return 0;
    final before = rows.length;
    rows.removeWhere((row) => where == null || _matches(row, _bind(where, parameters)));
    return before - rows.length;
  }

  // ---------------------------------------------------------------------------
  // A deliberately small WHERE evaluator
  // ---------------------------------------------------------------------------

  /// Rewrites bare `?` placeholders into `$n` so one resolver handles both.
  static String _bind(String where, List<Object?> parameters) {
    var cursor = 0;
    return where.replaceAllMapped(RegExp(r'\?'), (_) => '\$${++cursor}');
  }

  static Object? _resolveOperand(String operand, List<Object?> parameters, int questionIndex) {
    final text = operand.trim();
    final placeholder = RegExp(r'^\$(\d+)$').firstMatch(text);
    if (placeholder != null) {
      final position = int.parse(placeholder.group(1)!) - 1;
      return position < parameters.length ? parameters[position] : null;
    }
    if (text == '?') return questionIndex < parameters.length ? parameters[questionIndex] : null;
    final upper = text.toUpperCase();
    if (upper == 'TRUE') return true;
    if (upper == 'FALSE') return false;
    if (upper == 'NULL') return null;
    final singleQuoted = RegExp(r"^'(.*)'$", dotAll: true).firstMatch(text);
    if (singleQuoted != null) return singleQuoted.group(1)!.replaceAll("''", "'");
    return num.tryParse(text) ?? text;
  }

  bool _matches(Map<String, Object?> row, String where) {
    var expression = where.trim();
    while (expression.startsWith('(') && _matchingParen(expression, 0) == expression.length - 1) {
      expression = expression.substring(1, expression.length - 1).trim();
    }
    if (expression.isEmpty) return true;

    final orParts = _splitTopLevel(expression, ' OR ', caseInsensitive: true);
    if (orParts.length > 1) return orParts.any((part) => _matches(row, part));

    final andParts = _splitTopLevel(expression, ' AND ', caseInsensitive: true, respectBetween: true);
    if (andParts.length > 1) return andParts.every((part) => _matches(row, part));

    final normalized = expression.trim();

    if (RegExp(r'^1\s*=\s*0$').hasMatch(normalized)) return false;
    if (RegExp(r'^1\s*=\s*1$').hasMatch(normalized)) return true;

    // IS NULL / IS NOT NULL / IS TRUE / IS FALSE
    final isMatch = RegExp(r'^(?:"?\w+"?\.)?"?([A-Za-z_][A-Za-z0-9_]*)"?\s+IS\s+(NOT\s+)?(NULL|TRUE|FALSE)$',
            caseSensitive: false)
        .firstMatch(normalized);
    if (isMatch != null) {
      final value = _value(row, isMatch.group(1)!);
      final negated = isMatch.group(2) != null;
      final expected = isMatch.group(3)!.toUpperCase();
      final bool result;
      if (expected == 'NULL') {
        result = value == null;
      } else if (expected == 'TRUE') {
        result = _truthy(value);
      } else {
        result = !_truthy(value) && value != null;
      }
      return negated ? !result : result;
    }

    // LOWER(col) = LOWER($n)
    final lowerMatch = RegExp(r'^LOWER\((?:"?\w+"?\.)?"?([A-Za-z_][A-Za-z0-9_]*)"?\)\s*=\s*LOWER\((.+)\)$',
            caseSensitive: false)
        .firstMatch(normalized);
    if (lowerMatch != null) {
      final left = _value(row, lowerMatch.group(1)!)?.toString().toLowerCase();
      final right = _resolveOperand(lowerMatch.group(2)!, const [], 0)?.toString().toLowerCase();
      return left == right;
    }

    // BETWEEN $n AND $m
    final betweenMatch = RegExp(
            r'^(?:"?\w+"?\.)?"?([A-Za-z_][A-Za-z0-9_]*)"?\s+BETWEEN\s+(\S+)\s+AND\s+(\S+)$',
            caseSensitive: false)
        .firstMatch(normalized);
    if (betweenMatch != null) {
      final value = _value(row, betweenMatch.group(1)!);
      final low = _resolveOperand(betweenMatch.group(2)!, _lastParameters, 0);
      final high = _resolveOperand(betweenMatch.group(3)!, _lastParameters, 0);
      return _compare(value, low) >= 0 && _compare(value, high) <= 0;
    }

    // IN (...)
    final inMatch = RegExp(r'^(?:"?\w+"?\.)?"?([A-Za-z_][A-Za-z0-9_]*)"?\s+(NOT\s+)?IN\s*\((.*)\)$', caseSensitive: false)
        .firstMatch(normalized);
    if (inMatch != null) {
      final value = _value(row, inMatch.group(1)!);
      final operands = _splitTopLevel(inMatch.group(3)!, ',')
          .map((operand) => _resolveOperand(operand, _lastParameters, 0))
          .toList();
      final contained = operands.any((operand) => _equalValues(operand, value));
      return inMatch.group(2) != null ? !contained : contained;
    }

    // LIKE / ILIKE
    final likeMatch = RegExp(r'^(?:"?\w+"?\.)?"?([A-Za-z_][A-Za-z0-9_]*)"?\s+(I?LIKE)\s+(.+)$', caseSensitive: false)
        .firstMatch(normalized);
    if (likeMatch != null) {
      final value = _value(row, likeMatch.group(1)!)?.toString();
      final pattern = _resolveOperand(likeMatch.group(3)!, _lastParameters, 0)?.toString();
      if (value == null || pattern == null) return false;
      final regex = RegExp(
        '^${RegExp.escape(pattern).replaceAll('%', '.*').replaceAll('_', '.')}\$',
        caseSensitive: likeMatch.group(2)!.toUpperCase() == 'LIKE',
        dotAll: true,
      );
      return regex.hasMatch(value);
    }

    // Simple binary comparison
    final comparison = RegExp(
            r'^(?:"?\w+"?\.)?"?([A-Za-z_][A-Za-z0-9_]*)"?\s*(=|<>|!=|>=|<=|>|<)\s*(.+)$',
            caseSensitive: false)
        .firstMatch(normalized);
    if (comparison != null) {
      final value = _value(row, comparison.group(1)!);
      final other = _resolveOperand(comparison.group(2) == null ? '' : comparison.group(3)!, _lastParameters, 0);
      final order = _compare(value, other);
      return switch (comparison.group(2)!) {
        '=' => _equalValues(value, other),
        '<>' || '!=' => !_equalValues(value, other),
        '>' => order > 0,
        '>=' => order >= 0,
        '<' => order < 0,
        '<=' => order <= 0,
        _ => true,
      };
    }

    // Unknown predicate: do not drop rows the mapper may still need.
    return true;
  }

  /// Parameters of the statement currently being evaluated, used by the
  /// recursive predicate parser. Set by [_selectRows]/[_update]/[_delete].
  List<Object?> _lastParameters = const [];

  Object? _value(Map<String, Object?> row, String column) {
    if (row.containsKey(column)) return row[column];
    for (final entry in row.entries) {
      if (entry.key.toLowerCase() == column.toLowerCase()) return entry.value;
    }
    return null;
  }

  static bool _truthy(Object? value) => value == true || value == 1 || value == 'true' || value == '1';

  /// Compares two SQL values, treating a bool and its 0/1 column form as equal.
  static bool _equalValues(Object? left, Object? right) {
    if (left == right) return true;
    if (left is bool && right is num) return (left ? 1 : 0) == right;
    if (right is bool && left is num) return (right ? 1 : 0) == left;
    return false;
  }

  static int _compare(Object? left, Object? right) {
    if (left == null && right == null) return 0;
    if (left == null) return -1;
    if (right == null) return 1;
    if (left is num && right is num) return left.compareTo(right);
    if (left is DateTime && right is DateTime) return left.compareTo(right);
    return left.toString().compareTo(right.toString());
  }

  static int _matchingParen(String text, int open) {
    var depth = 0;
    for (var i = open; i < text.length; i++) {
      if (text[i] == '(') depth++;
      if (text[i] == ')') {
        depth--;
        if (depth == 0) return i;
      }
    }
    return -1;
  }

  /// Splits [text] on a top-level separator, ignoring quotes and parentheses.
  static List<String> _splitTopLevel(
    String text,
    String separator, {
    bool caseInsensitive = false,
    bool respectBetween = false,
  }) {
    final parts = <String>[];
    var depth = 0;
    var start = 0;
    final haystack = caseInsensitive ? text.toUpperCase() : text;
    final needle = caseInsensitive ? separator.toUpperCase() : separator;
    var i = 0;
    while (i < haystack.length) {
      final char = text[i];
      if (char == "'" ) {
        i = _skipQuoted(text, i, "'");
        continue;
      }
      if (char == '"') {
        i = _skipQuoted(text, i, '"');
        continue;
      }
      if (char == '(') depth++;
      if (char == ')') depth--;
      if (depth == 0 && haystack.startsWith(needle, i)) {
        if (respectBetween && needle.trim().toUpperCase() == 'AND') {
          final segment = haystack.substring(start, i);
          if (RegExp(r'\bBETWEEN\b').hasMatch(segment)) {
            // This AND belongs to BETWEEN: consume it and keep going.
            i += needle.length;
            continue;
          }
        }
        parts.add(text.substring(start, i));
        i += needle.length;
        start = i;
        continue;
      }
      i++;
    }
    parts.add(text.substring(start));
    return parts.where((part) => part.trim().isNotEmpty).toList();
  }

  static int _skipQuoted(String text, int index, String quote) {
    var i = index + 1;
    while (i < text.length) {
      if (text[i] == quote) {
        if (quote == "'" && i + 1 < text.length && text[i + 1] == "'") {
          i += 2;
          continue;
        }
        return i + 1;
      }
      i++;
    }
    return i;
  }

  // ---------------------------------------------------------------------------
  // Transactions
  // ---------------------------------------------------------------------------

  @override
  Future<void> beginTransaction() async => events.add('begin');

  @override
  Future<void> commitTransaction() async => events.add('commit');

  @override
  Future<void> rollbackTransaction() async => events.add('rollback');

  @override
  Future<void> setReadOnly(bool readOnly) async {
    readOnlyHistory.add(readOnly);
    events.add('readOnly:$readOnly');
  }

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async => events.add('savepoint:$name');

  @override
  Future<void> rollbackToSavepoint(String name) async => events.add('rollbackTo:$name');

  @override
  Future<void> releaseSavepoint(String name) async => events.add('release:$name');

  @override
  Future<int?> getLastInsertId() async => ++_insertSequence;

  @override
  Future<void> close() async => events.add('close');

  /// A stable savepoint name for checks that need one.
  String nextSavepointName() => 'sp_${++_savepointSequence}';
}