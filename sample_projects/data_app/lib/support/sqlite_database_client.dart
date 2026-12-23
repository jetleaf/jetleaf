// sample_projects/data_app/lib/support/sqlite_database_client.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:sqlite3/sqlite3.dart';

final class SqliteDatabaseClient extends DatabaseClient {
  final Database _database;

  /// Wraps an open database.
  SqliteDatabaseClient(this._database);

  /// Opens (or creates) the database file at [path].
  factory SqliteDatabaseClient.open(String path) => SqliteDatabaseClient(sqlite3.open(path));

  /// Opens an in-memory database.
  factory SqliteDatabaseClient.memory() => SqliteDatabaseClient(sqlite3.openInMemory());

  /// The underlying SQLite handle.
  Database getDatabase() => _database;

  @override
  bool supportsSql() => true;

  @override
  bool supportsStreaming() => true;

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    final statement = _database.prepare(sql);
    return _SqliteRowCursor(statement, statement.selectCursor(parameters));
  }

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    final result = _database.select(sql, parameters);
    return QueryResult(rows: [
      for (final row in result)
        {for (final column in result.columnNames) column: row[column]},
    ]);
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    _database.execute(sql, parameters);
    return _database.updatedRows;
  }

  @override
  Future<void> beginTransaction() async => _database.execute('BEGIN');

  @override
  Future<void> commitTransaction() async => _database.execute('COMMIT');

  @override
  Future<void> rollbackTransaction() async => _database.execute('ROLLBACK');

  @override
  Future<void> setReadOnly(bool readOnly) async =>
      _database.execute('PRAGMA query_only = ${readOnly ? 'ON' : 'OFF'}');

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async => _database.execute('SAVEPOINT $name');

  @override
  Future<void> rollbackToSavepoint(String name) async =>
      _database.execute('ROLLBACK TO SAVEPOINT $name');

  @override
  Future<void> releaseSavepoint(String name) async => _database.execute('RELEASE SAVEPOINT $name');

  @override
  Future<int?> getLastInsertId() async => _database.lastInsertRowId;

  @override
  Future<void> close() async => _database.dispose();
}

/// Lazy [QueryCursor] over a SQLite prepared statement.
///
/// It steps the sqlite cursor one row per [nextRow] call instead of buffering
/// the whole result, and disposes the statement when the cursor is closed by
/// exhaustion, an error or a cancelled subscription.
final class _SqliteRowCursor extends AbstractRowCursor {
  final PreparedStatement _statement;
  final IteratingCursor _cursor;

  _SqliteRowCursor(this._statement, this._cursor);

  @override
  Future<Map<String, Object?>?> nextRow() async {
    if (isClosed()) return null;
    if (!_cursor.moveNext()) {
      await close();
      return null;
    }
    final row = _cursor.current;
    return {
      for (final column in _cursor.columnNames) column: row[column],
    };
  }

  @override
  Future<void> close() async {
    if (isClosed()) return;
    markClosed();
    _statement.dispose();
  }
}