import 'package:jetleaf_data/jetleaf_data.dart';

/// A recording [DatabaseClient] used to observe generated repository calls.
final class RecordingDatabaseClient extends DatabaseClient {
  /// Every SQL statement executed, in order.
  final List<String> statements = [];

  /// Parameters passed with each statement, in order.
  final List<List<Object?>> parameters = [];

  /// Canned rows keyed by a table name that must appear in the statement.
  ///
  /// The first matching key wins; an unmatched statement returns no rows.
  final Map<String, List<Map<String, Object?>>> rowsByTable;

  /// Creates a client answering statements from [rowsByTable].
  RecordingDatabaseClient({this.rowsByTable = const {}});

  List<Map<String, Object?>> _rowsFor(String sql) {
    // Aggregate queries expect a numeric first column; canned entity rows
    // would make the executor's count cast fail.
    if (sql.toUpperCase().contains('COUNT(')) {
      return const [
        {'COUNT(*)': 1},
      ];
    }
    for (final entry in rowsByTable.entries) {
      if (sql.contains(entry.key)) return entry.value;
    }
    return const [];
  }

  @override
  bool supportsSql() => true;

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    statements.add(sql);
    this.parameters.add(parameters);
    return QueryResult(rows: _rowsFor(sql));
  }

  @override
  Future<int> execute(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    statements.add(sql);
    this.parameters.add(parameters);
    return 1;
  }
}
