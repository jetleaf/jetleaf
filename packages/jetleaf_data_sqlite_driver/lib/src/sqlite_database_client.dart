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

import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:sqlite3/sqlite3.dart';

import './sqlite_connection_config.dart';
import './sqlite_exception_translator.dart';

/// {@template jetleaf_sqlite_database_client}
/// [DatabaseClient] backed by a single `sqlite3` [Database] handle.
///
/// It adapts the synchronous `sqlite3` API to the asynchronous Jetleaf Data
/// client contract and adds the pieces the raw driver lacks:
///
/// - **Transaction frames** - [beginTransaction] starts `BEGIN`, a nested call
///   creates a savepoint, and commit/rollback unwind the matching frame. The
///   stack makes nested and `REQUIRES_NEW`-style work safe on one connection.
/// - **Read-only mode** - [setReadOnly] toggles `PRAGMA query_only` so writes
///   are rejected without closing the connection.
/// - **Isolation** - [setIsolationLevel] maps the Jetleaf level onto SQLite's
///   `PRAGMA read_uncommitted`, the only isolation switch SQLite exposes.
/// - **Savepoints** - explicit `SAVEPOINT` / `ROLLBACK TO` / `RELEASE` control.
/// - **Error translation** - every `SqliteException` is turned into a Jetleaf 
///   Data exception through [SqliteExceptionTranslator].
///
/// The client does not own the pool it runs in. A client handed out by
/// [`SqliteConnectionFactory`] may wrap a handle shared with other leases, so
/// [close] only disposes the handle when the client was created with
/// `ownsHandle: true`.
///
/// ### Usage Example
/// ```dart
/// final client = SqliteDatabaseClient.open(SqliteConnectionConfig.inMemory());
/// try {
///   await client.execute('CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)');
///   await client.execute('INSERT INTO users (name) VALUES (?)', parameters: ['Ada']);
///   final rows = await client.query('SELECT id, name FROM users');
///   print(rows.getRows());
/// } finally {
///   await client.close();
/// }
/// ```
///
/// ### Contract and invariants
/// - [supportsSql] is `true` and [supportsDocuments] is `false`.
/// - Operations after [close] throw [IllegalStateException].
/// - [close] is idempotent and disposes the handle at most once.
/// - Bound values are normalized to SQLite types: `bool` becomes `0`/`1`,
///   `DateTime` becomes ISO-8601 text and an `Enum` becomes its name.
///
/// ### See Also
/// - [SqliteConnectionConfig]
/// - [SqliteExceptionTranslator]
/// - `DatabaseClient`
/// {@endtemplate}
final class SqliteDatabaseClient extends DatabaseClient {
  /// {@template jetleaf_sqlite_database_client_class}
  /// Reflective [Class] handle for [SqliteDatabaseClient].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor; the container uses it
  /// to identify this client without mirrors. It carries no instance and is
  /// scoped to [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<SqliteDatabaseClient> CLASS = Class<SqliteDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_sqlite_database_client_handle}
  /// The underlying SQLite handle every operation runs on.
  ///
  /// It may be shared with other leases when the connection factory serves an
  /// in-memory database; [ownsHandle] decides whether [close] disposes it.
  /// {@endtemplate}
  final Database _handle;

  /// {@template jetleaf_sqlite_database_client_config}
  /// Configuration the handle was opened with.
  ///
  /// It drives the PRAGMAs applied at construction and the read-only flag.
  /// {@endtemplate}
  final SqliteConnectionConfig _config;

  /// {@template jetleaf_sqlite_database_client_owns_handle}
  /// Whether [close] is responsible for disposing [_handle].
  ///
  /// `false` when the handle belongs to a connection factory or another
  /// client, which prevents a double dispose.
  /// {@endtemplate}
  final bool _ownsHandle;

  /// {@template jetleaf_sqlite_database_client_frames}
  /// Active transaction frames, outermost first.
  ///
  /// A `null` entry is the root `BEGIN`; a non-null entry is the name of a
  /// savepoint created by a nested [beginTransaction].
  /// {@endtemplate}
  final List<String?> _frames = <String?>[];

  /// {@template jetleaf_sqlite_database_client_savepoint_sequence}
  /// Monotonic counter used to keep generated savepoint names unique.
  /// {@endtemplate}
  int _savepointSequence = 0;

  /// {@template jetleaf_sqlite_database_client_closed}
  /// Whether the client has been closed; guards every operation.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_sqlite_database_client_read_only}
  /// Current read-only state, mirrored from `PRAGMA query_only`.
  /// {@endtemplate}
  bool _readOnly;

  /// {@template jetleaf_sqlite_database_client_last_insert_id}
  /// Generated key of the most recent statement, or `null` before one runs.
  /// {@endtemplate}
  int? _lastInsertId;

  /// {@template jetleaf_sqlite_database_client_constructor}
  /// Wraps an already open [handle].
  ///
  /// The constructor applies the connection PRAGMAs from [config]; it does not
  /// open the database. Use [SqliteDatabaseClient.open] to open one from a
  /// configuration.
  ///
  /// ### Parameters
  /// - [handle]: an open SQLite handle.
  /// - [config]: the configuration that describes it. Defaults to an in-memory
  ///   configuration, which only affects the PRAGMAs.
  /// - [ownsHandle]: whether [close] disposes [handle]. Defaults to `true`;
  ///   pass `false` when a pool or factory owns it.
  ///
  /// ### Throws
  /// [DataAccessException] when a PRAGMA cannot be applied.
  /// {@endtemplate}
  SqliteDatabaseClient(
    Database handle, {
    SqliteConnectionConfig? config,
    bool ownsHandle = true,
  })  : _handle = handle,
        _config = config ?? SqliteConnectionConfig.inMemory(),
        _ownsHandle = ownsHandle,
        _readOnly = config?.isReadOnly() ?? false
  {
    _applyPragmas();
  }

  /// {@template jetleaf_sqlite_database_client_open}
  /// Opens a database described by [config].
  ///
  /// An in-memory configuration uses `sqlite3.openInMemory`; a file
  /// configuration uses `sqlite3.open` with `OpenMode.readOnly` when
  /// [SqliteConnectionConfig.isReadOnly] is set, otherwise
  /// `OpenMode.readWriteCreate` so a missing file is created.
  ///
  /// ### Parameters
  /// - [config]: how to open the database.
  ///
  /// ### Returns
  /// A client owning the newly opened handle.
  ///
  /// ### Throws
  /// [CannotGetDatabaseConnectionException] when the file cannot be opened,
  /// for example a read-only open of a missing file.
  /// {@endtemplate}
  factory SqliteDatabaseClient.open(SqliteConnectionConfig config) {
    final Database handle;
    try {
      handle = config.isInMemory()
        ? sqlite3.openInMemory()
        : sqlite3.open(
            config.getPath(),
            mode: config.isReadOnly() ? OpenMode.readOnly : OpenMode.readWriteCreate,
          );
    } on Object catch (error) {
      throw const SqliteExceptionTranslator().translate(error, sql: 'OPEN ${config.getPath()}');
    }

    try {
      return SqliteDatabaseClient(handle, config: config);
    } on Object {
      handle.dispose();
      rethrow;
    }
  }

  /// {@template jetleaf_sqlite_database_client_get_handle}
  /// Returns the underlying SQLite handle.
  ///
  /// Use it for driver-specific features that the client contract does not
  /// expose, such as registering custom SQL functions. The handle stays owned
  /// by this client (or by the pool that created it), so do not dispose it
  /// yourself.
  /// {@endtemplate}
  Database getHandle() => _handle;

  /// {@template jetleaf_sqlite_database_client_get_configuration}
  /// Returns the configuration this client was opened with.
  /// {@endtemplate}
  SqliteConnectionConfig getConfiguration() => _config;

  /// {@template jetleaf_sqlite_database_client_is_closed}
  /// Reports whether [close] has run.
  ///
  /// ### Returns
  /// `true` once the client is closed and rejects further operations.
  /// {@endtemplate}
  bool isClosed() => _closed;

  @override
  bool supportsSql() => true;

  @override
  bool supportsDocuments() => false;

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    _ensureOpen();
    final bound = _bind(parameters);

    final ResultSet result;
    try {
      result = _handle.select(sql, bound);
    } on Object catch (error) {
      throw _translate(error, sql, parameters);
    }

    final columns = result.columnNames;
    final rows = <Map<String, Object?>>[
      for (final row in result)
        <String, Object?>{for (final column in columns) column: row[column]},
    ];
    // Only a statement that changed rows can have produced a new rowid; a
    // plain SELECT leaves the previous value in place.
    if (_handle.updatedRows > 0) {
      _lastInsertId = _handle.lastInsertRowId;
    }
    return QueryResult.fromRows(rows);
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    _ensureOpen();
    final bound = _bind(parameters);

    try {
      _handle.execute(sql, bound);
    } on Object catch (error) {
      throw _translate(error, sql, parameters);
    }

    _lastInsertId = _handle.updatedRows > 0 ? _handle.lastInsertRowId : _lastInsertId;
    return _handle.updatedRows;
  }

  @override
  Future<int?> getLastInsertId() async => _lastInsertId;

  @override
  Future<void> beginTransaction() async {
    _ensureOpen();
    if (_frames.isEmpty) {
      _raw(_readOnly ? 'BEGIN' : 'BEGIN IMMEDIATE');
      _frames.add(null);
      return;
    }

    final name = 'jetleaf_savepoint_${_savepointSequence++}';
    _raw('SAVEPOINT ${_quote(name)}');
    _frames.add(name);
  }

  @override
  Future<void> commitTransaction() async {
    _ensureOpen();
    if (_frames.isEmpty) return;

    final frame = _frames.removeLast();
    if (frame == null) {
      _raw('COMMIT');
    } else {
      _raw('RELEASE SAVEPOINT ${_quote(frame)}');
    }
  }

  @override
  Future<void> rollbackTransaction() async {
    _ensureOpen();
    if (_frames.isEmpty) return;

    final frame = _frames.removeLast();
    if (frame == null) {
      _raw('ROLLBACK');
      return;
    }

    _raw('ROLLBACK TO SAVEPOINT ${_quote(frame)}');
    _raw('RELEASE SAVEPOINT ${_quote(frame)}');
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    _ensureOpen();
    _raw('PRAGMA query_only = ${readOnly ? 1 : 0}');
    _readOnly = readOnly;
  }

  @override
  bool supportsIsolationLevels() => true;

  @override
  Future<void> setIsolationLevel(Isolation isolation) async {
    _ensureOpen();
    // SQLite is always serializable except when read-uncommitted is requested.
    _raw('PRAGMA read_uncommitted = ${isolation == Isolation.readUncommitted ? 1 : 0}');
  }

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async {
    _ensureOpen();
    _requireTransaction();
    _raw('SAVEPOINT ${_quote(_validateSavepointName(name))}');
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    _ensureOpen();
    _requireTransaction();
    _raw('ROLLBACK TO SAVEPOINT ${_quote(_validateSavepointName(name))}');
  }

  @override
  Future<void> releaseSavepoint(String name) async {
    _ensureOpen();
    _requireTransaction();
    _raw('RELEASE SAVEPOINT ${_quote(_validateSavepointName(name))}');
  }

  @override
  Future<void> resetTransactionState() async {
    if (_closed) return;
    _readOnly = false;
    try {
      _handle.execute('PRAGMA query_only = 0');
      _handle.execute('PRAGMA read_uncommitted = 0');
    } on Object {
      // Best-effort session reset; the connection may already be broken.
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _frames.clear();

    try {
      if (!_handle.autocommit) {
        _handle.execute('ROLLBACK');
      }
    } on Object {
      // The handle may already be broken; disposal is what matters.
    }

    if (_ownsHandle) {
      _handle.dispose();
    }
  }

  /// {@template jetleaf_sqlite_database_client_apply_pragmas}
  /// Applies the connection PRAGMAs from [_config].
  ///
  /// Foreign keys, busy timeout and, for read-only configurations, `query_only`
  /// are set once when the handle is wrapped.
  ///
  /// ### Throws
  /// [DataAccessException] when SQLite rejects a PRAGMA.
  /// {@endtemplate}
  void _applyPragmas() {
    try {
      _handle.execute('PRAGMA foreign_keys = ${_config.isForeignKeysEnabled() ? 1 : 0}');
      _handle.execute('PRAGMA busy_timeout = ${_config.getBusyTimeout().inMilliseconds}');
      if (_config.isReadOnly()) {
        _handle.execute('PRAGMA query_only = 1');
      }
    } on Object catch (error) {
      throw _translate(error, null, null);
    }
  }

  /// {@template jetleaf_sqlite_database_client_raw}
  /// Executes a control statement (transaction, PRAGMA, savepoint) directly.
  ///
  /// It bypasses the public statement counters but still translates errors, so
  /// a failed `BEGIN` or `SAVEPOINT` surfaces as a Jetleaf exception.
  ///
  /// ### Parameters
  /// - [sql]: the control statement.
  ///
  /// ### Throws
  /// [DataAccessException] when SQLite rejects the statement.
  /// {@endtemplate}
  void _raw(String sql) {
    try {
      _handle.execute(sql);
    } on Object catch (error) {
      throw _translate(error, sql, null);
    }
  }

  /// {@template jetleaf_sqlite_database_client_ensure_open}
  /// Throws when the client has been closed.
  ///
  /// ### Throws
  /// [IllegalStateException] after [close].
  /// {@endtemplate}
  void _ensureOpen() {
    if (_closed) {
      throw IllegalStateException('SqliteDatabaseClient has been closed and cannot execute statements');
    }
  }

  /// {@template jetleaf_sqlite_database_client_require_transaction}
  /// Throws when a savepoint is used outside a transaction.
  ///
  /// SQLite itself allows a bare `SAVEPOINT`, which silently starts a
  /// transaction. The client is stricter so callers do not accidentally
  /// begin one.
  ///
  /// ### Throws
  /// [IllegalStateException] when no transaction is active.
  /// {@endtemplate}
  void _requireTransaction() {
    if (_frames.isEmpty) {
      throw IllegalStateException('A savepoint requires an active transaction');
    }
  }

  /// {@template jetleaf_sqlite_database_client_validate_savepoint_name}
  /// Validates a caller-supplied savepoint name.
  ///
  /// ### Parameters
  /// - [name]: the candidate identifier.
  ///
  /// ### Returns
  /// The trimmed name.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [name] is blank.
  /// {@endtemplate}
  String _validateSavepointName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw IllegalArgumentException('Savepoint name must not be empty');
    }
    return trimmed;
  }

  /// {@template jetleaf_sqlite_database_client_quote}
  /// Quotes an identifier with double quotes, doubling embedded quotes.
  ///
  /// ### Parameters
  /// - [identifier]: the raw identifier.
  ///
  /// ### Returns
  /// The quoted identifier, safe to splice into a control statement.
  /// {@endtemplate}
  String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';

  /// {@template jetleaf_sqlite_database_client_bind}
  /// Normalizes every parameter to a type SQLite accepts.
  ///
  /// ### Parameters
  /// - [parameters]: caller values.
  ///
  /// ### Returns
  /// The normalized list.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for a value with no SQLite representation.
  /// {@endtemplate}
  List<Object?> _bind(List<Object?> parameters) => [
        for (final parameter in parameters) _bindValue(parameter),
      ];

  /// {@template jetleaf_sqlite_database_client_bind_value}
  /// Normalizes one parameter.
  ///
  /// `bool` becomes `0`/`1`, `DateTime` becomes ISO-8601 text, an `Enum`
  /// becomes its name, and `null`, `int`, `double`, `String` and `Uint8List`
  /// pass through. Other values are rejected rather than stringified, so a
  /// mistake surfaces instead of being stored silently.
  ///
  /// ### Parameters
  /// - [value]: the caller value.
  ///
  /// ### Returns
  /// A value the driver can bind.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for unsupported types.
  /// {@endtemplate}
  Object? _bindValue(Object? value) {
    if (value == null) return null;
    if (value is bool) return value ? 1 : 0;
    if (value is DateTime) return value.toIso8601String();
    if (value is Enum) return value.name;
    if (value is int || value is double || value is String || value is Uint8List) {
      return value;
    }
    throw IllegalArgumentException(
      'SQLite cannot bind a value of type ${value.runtimeType}; '
      'supported types are null, int, double, String, bool, DateTime, Enum and Uint8List',
    );
  }

  /// {@template jetleaf_sqlite_database_client_translate}
  /// Translates a raw error through [SqliteExceptionTranslator].
  ///
  /// ### Parameters
  /// - [error]: the raw driver error.
  /// - [sql]: the failing statement, when known.
  /// - [parameters]: the bound values, when known.
  ///
  /// ### Returns
  /// A Jetleaf Data exception ready to be thrown.
  /// {@endtemplate}
  DataAccessException _translate(Object error, String? sql, List<Object?>? parameters) =>
      const SqliteExceptionTranslator().translate(error, sql: sql, parameters: parameters);
}
