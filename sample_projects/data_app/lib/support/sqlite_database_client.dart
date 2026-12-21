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
