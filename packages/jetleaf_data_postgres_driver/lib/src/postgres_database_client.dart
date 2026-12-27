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

import './postgres_connection_config.dart';
import './postgres_session.dart';

/// {@template jetleaf_postgres_database_client}
/// [DatabaseClient] for PostgreSQL, backed by a single [PostgresSession].
///
/// It is the driver-level adapter between Jetleaf Data and the `postgres`
/// package. Statements, transactions, savepoints, isolation levels and the
/// read-only flag are all expressed as SQL sent through the session, so the
/// same code path works for a real connection and for a fake in tests.
///
/// ### Capabilities
/// - **SQL**: [query], [execute] and generated-key tracking.
/// - **Transactions**: a frame stack where the outermost frame is `BEGIN` and
///   each nested frame is a savepoint, so nested and `REQUIRES_NEW`-style
///   propagation is safe on one connection.
/// - **Isolation and read-only**: applied to `BEGIN`, or with
///   `SET TRANSACTION` when changed inside a transaction.
/// - **Savepoints**: explicit `SAVEPOINT`, `ROLLBACK TO` and `RELEASE`.
///
/// Document operations are not supported: [supportsDocuments] is `false` and
/// the inherited document methods throw.
///
/// ### Contract and invariants
/// - The session is opened lazily, on the first operation, through the
///   configured [PostgresSessionOpener].
/// - Raw driver errors are translated through [DatabaseExceptionTranslator]
///   before they leave the client.
/// - [close] is idempotent and rolls back a transaction left open.
///
/// ### Example
/// ```dart
/// final client = PostgresDatabaseClient(const PostgresConnectionConfig());
/// try {
///   final rows = await client.query(r'SELECT $1::int AS id', parameters: [7]);
///   print(rows.getFirst());
/// } finally {
///   await client.close();
/// }
/// ```
///
/// ### See Also
/// - [PostgresConnectionConfig]
/// - [PostgresSession]
/// {@endtemplate}
final class PostgresDatabaseClient extends DatabaseClient {
  /// {@template jetleaf_postgres_database_client_class}
  /// Reflective [Class] handle for [PostgresDatabaseClient].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA] like the rest of the data family.
  ///
  /// ### See Also
  /// - [PostgresDatabaseClient]
  /// {@endtemplate}
  static final Class<PostgresDatabaseClient> CLASS = Class<PostgresDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_database_client_config_field}
  /// Endpoint description handed to the opener. Read through [getConfig].
  /// {@endtemplate}
  final PostgresConnectionConfig _config;

  /// {@template jetleaf_postgres_database_client_opener_field}
  /// Factory that opens the underlying session on first use.
  /// {@endtemplate}
  final PostgresSessionOpener _opener;

  /// {@template jetleaf_postgres_database_client_translator_field}
  /// Translator applied to raw driver errors.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_postgres_database_client_session_field}
  /// The open session, or `null` until the first operation.
  /// {@endtemplate}
  PostgresSession? _session;

  /// {@template jetleaf_postgres_database_client_opening_field}
  /// In-flight session open, shared by concurrent first operations.
  /// {@endtemplate}
  Future<PostgresSession>? _opening;

  /// {@template jetleaf_postgres_database_client_closed_field}
  /// Whether [close] already ran.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_postgres_database_client_transaction_depth_field}
  /// Number of active transaction frames: `0` outside a transaction, `1` for
  /// the root `BEGIN`, and one more per nested savepoint.
  /// {@endtemplate}
  int _transactionDepth = 0;

  /// {@template jetleaf_postgres_database_client_read_only_field}
  /// Read-only hint applied to the next `BEGIN` or the active transaction.
  /// {@endtemplate}
  bool _readOnly = false;

  /// {@template jetleaf_postgres_database_client_isolation_field}
  /// Isolation level applied to the next `BEGIN` or the active transaction.
  /// {@endtemplate}
  Isolation _isolation = Isolation.defaultIsolation;

  /// {@template jetleaf_postgres_database_client_last_insert_id_field}
  /// Generated key observed from the most recent single-column integer row.
  /// {@endtemplate}
  int? _lastInsertId;

  /// {@template jetleaf_postgres_database_client_constructor}
  /// Creates a client for [config].
  ///
  /// The connection is not opened here: the first statement (or transaction
  /// command) calls [opener], so constructing a client is cheap and cannot
  /// fail on the network.
  ///
  /// ### Parameters
  /// - [config]: endpoint, credentials, TLS policy and timeouts.
  /// - [opener]: opens the session. Defaults to the real PostgreSQL opener;
  ///   supply a fake to test without a server.
  /// - [translator]: maps raw driver errors onto the Jetleaf exception model.
  ///   Defaults to [DefaultDatabaseExceptionTranslator].
  ///
  /// ### See Also
  /// - [getConfig]
  /// {@endtemplate}
  PostgresDatabaseClient(
    this._config, {
    PostgresSessionOpener? opener,
    DatabaseExceptionTranslator? translator,
  })  : _opener = opener ?? openPostgresSession,
        _translator = translator ?? const DefaultDatabaseExceptionTranslator();

  /// {@template jetleaf_postgres_database_client_get_config}
  /// Returns the configuration this client connects with.
  ///
  /// ### Returns
  /// The value passed to the constructor; never `null`.
  /// {@endtemplate}
  PostgresConnectionConfig getConfig() => _config;

  /// {@template jetleaf_postgres_database_client_get_transaction_depth}
  /// Returns the number of active transaction frames.
  ///
  /// `0` means no transaction, `1` the root transaction, and larger values
  /// the number of nested savepoint frames.
  ///
  /// ### Returns
  /// The current frame depth.
  /// {@endtemplate}
  int getTransactionDepth() => _transactionDepth;

  /// {@template jetleaf_postgres_database_client_is_read_only}
  /// Returns whether the read-only hint is set.
  ///
  /// It is the value applied to the next `BEGIN`, or already applied to the
  /// active transaction.
  ///
  /// ### Returns
  /// The current read-only flag.
  /// {@endtemplate}
  bool isReadOnly() => _readOnly;

  /// {@template jetleaf_postgres_database_client_get_isolation}
  /// Returns the isolation level requested for the next or active
  /// transaction.
  ///
  /// ### Returns
  /// The configured level, [Isolation.defaultIsolation] when none was set.
  /// {@endtemplate}
  Isolation getIsolation() => _isolation;

  /// {@template jetleaf_postgres_database_client_ensure_connected}
  /// Opens the underlying session if it is not open yet.
  ///
  /// The client otherwise connects lazily on the first statement. This method
  /// exists for callers that must surface a connection failure at checkout
  /// time, such as `PostgresConnectionFactory.getConnection`.
  ///
  /// ### Throws
  /// The translated `DataAccessException` when the connection cannot be
  /// opened, or [IllegalStateException] when the client is closed.
  /// {@endtemplate}
  Future<void> ensureConnected() async {
    _ensureOpen();
    try {
      await _sessionOrOpen();
    } on IllegalStateException {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(_translator.translate(error), stackTrace);
    }
  }

  @override
  bool supportsSql() => true;

  @override
  bool supportsDocuments() => false;

  @override
  bool supportsIsolationLevels() => true;

  @override
  bool supportsSavepoints() => true;

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    final result = await _execute(sql, parameters);
    _recordGeneratedKey(result);
    return QueryResult(
      rows: result.getRows(),
      affectedRows: result.getAffectedRows(),
      totalRows: result.getRows().length,
    );
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    final result = await _execute(sql, parameters);
    _recordGeneratedKey(result);
    return result.getAffectedRows();
  }

  @override
  Future<int?> getLastInsertId() async => _lastInsertId;

  @override
  Future<void> beginTransaction() async {
    _ensureOpen();
    if (_transactionDepth == 0) {
      final buffer = StringBuffer('BEGIN');
      final isolation = _isolationClause(_isolation);
      if (isolation != null) buffer.write(' ISOLATION LEVEL $isolation');
      if (_readOnly) buffer.write(' READ ONLY');
      await _execute(buffer.toString());
    } else {
      await _execute('SAVEPOINT ${_savepointName(_transactionDepth)}');
    }
    _transactionDepth++;
  }

  @override
  Future<void> commitTransaction() async {
    if (_transactionDepth == 0) return;
    final depth = _transactionDepth;
    if (depth == 1) {
      await _execute('COMMIT');
    } else {
      await _execute('RELEASE SAVEPOINT ${_savepointName(depth - 1)}');
    }
    _transactionDepth = depth - 1;
  }

  @override
  Future<void> rollbackTransaction() async {
    if (_transactionDepth == 0) return;
    final depth = _transactionDepth;
    if (depth == 1) {
      await _execute('ROLLBACK');
    } else {
      final name = _savepointName(depth - 1);
      await _execute('ROLLBACK TO SAVEPOINT $name');
      await _execute('RELEASE SAVEPOINT $name');
    }
    _transactionDepth = depth - 1;
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    _readOnly = readOnly;
    if (_transactionDepth > 0) {
      await _execute(readOnly ? 'SET TRANSACTION READ ONLY' : 'SET TRANSACTION READ WRITE');
    }
  }

  @override
  Future<void> setIsolationLevel(Isolation isolation) async {
    _isolation = isolation;
    final clause = _isolationClause(isolation);
    if (_transactionDepth > 0 && clause != null) {
      await _execute('SET TRANSACTION ISOLATION LEVEL $clause');
    }
  }

  @override
  Future<void> createSavepoint(String name) async {
    await _execute('SAVEPOINT ${_validateSavepoint(name)}');
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    await _execute('ROLLBACK TO SAVEPOINT ${_validateSavepoint(name)}');
  }

  @override
  Future<void> releaseSavepoint(String name) async {
    await _execute('RELEASE SAVEPOINT ${_validateSavepoint(name)}');
  }

  @override
  Future<void> resetTransactionState() async {
    final hadTransaction = _transactionDepth > 0;
    _transactionDepth = 0;
    _readOnly = false;
    _isolation = Isolation.defaultIsolation;

    if (hadTransaction) {
      final session = _session;
      if (session != null) {
        await session.execute('ROLLBACK');
      }
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;

    final opening = _opening;
    _opening = null;
    final session = _session;
    _session = null;

    if (session == null) {
      if (opening != null) {
        try {
          await (await opening).close();
        } on Object {
          // The open already failed or the connection raced with close.
        }
      }
      return;
    }

    final depth = _transactionDepth;
    _transactionDepth = 0;
    try {
      if (depth > 0) {
        await session.execute('ROLLBACK');
      }
    } finally {
      await session.close();
    }
  }

  /// {@template jetleaf_postgres_database_client_ensure_open}
  /// Throws when the client has been closed.
  ///
  /// ### Throws
  /// [IllegalStateException] after [close].
  /// {@endtemplate}
  void _ensureOpen() {
    if (_closed) {
      throw IllegalStateException('PostgresDatabaseClient has already been closed');
    }
  }

  /// {@template jetleaf_postgres_database_client_session_or_open}
  /// Returns the open session, opening it once if needed.
  ///
  /// Concurrent first calls share a single open future so only one connection
  /// is created. If [close] wins the race, the freshly opened session is closed
  /// and the call fails instead of leaking a connection.
  /// {@endtemplate}
  Future<PostgresSession> _sessionOrOpen() async {
    _ensureOpen();
    final existing = _session;
    if (existing != null) return existing;

    final opening = _opening;
    if (opening != null) {
      final shared = await opening;
      _ensureOpen();
      return shared;
    }

    final future = _opener(_config);
    _opening = future;
    try {
      final session = await future;
      if (_closed) {
        await session.close();
        throw IllegalStateException('PostgresDatabaseClient was closed while connecting');
      }
      _session = session;
      return session;
    } finally {
      _opening = null;
    }
  }

  /// {@template jetleaf_postgres_database_client_execute}
  /// Runs [sql] and translates any driver error.
  ///
  /// Parameters are normalized by [_bindParameters] before they are bound.
  /// ### Throws
  /// The translated `DataAccessException` when the session throws.
  /// {@endtemplate}
  Future<PostgresStatementResult> _execute(String sql, [List<Object?> parameters = const []]) async {
    _ensureOpen();
    final bound = _bindParameters(parameters);
    try {
      final session = await _sessionOrOpen();
      return await session.execute(sql, parameters: bound);
    } on IllegalStateException {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _translator.translate(error, sql: sql, parameters: bound),
        stackTrace,
      );
    }
  }

  /// {@template jetleaf_postgres_database_client_bind_parameters}
  /// Prepares Dart values for the driver.
  ///
  /// Enums are sent as their `name`, because the driver has no codec for an
  /// arbitrary Dart enum. Every other value is passed through unchanged and
  /// must already be a type the `postgres` codec understands (`null`, `bool`,
  /// numbers, `String`, `DateTime`, `Uint8List`, or a driver `TypedValue`).
  /// {@endtemplate}
  List<Object?> _bindParameters(List<Object?> parameters) => [
    for (final parameter in parameters)
      if (parameter is Enum) parameter.name else parameter,
  ];

  /// {@template jetleaf_postgres_database_client_record_generated_key}
  /// Records a generated key from a single-row, single-column integer result.
  ///
  /// PostgreSQL has no connection-scoped "last insert id" like MySQL, so the
  /// driver takes the conventional `INSERT ... RETURNING id` shape: when a
  /// statement returns exactly one row with exactly one column holding an
  /// `int`, that value becomes [getLastInsertId]. Anything else leaves the
  /// previous value untouched.
  /// {@endtemplate}
  void _recordGeneratedKey(PostgresStatementResult result) {
    final rows = result.getRows();
    if (rows.length != 1 || rows.first.length != 1) return;
    final value = rows.first.values.first;
    if (value is int) _lastInsertId = value;
  }

  /// {@template jetleaf_postgres_database_client_savepoint_name}
  /// Builds the savepoint name used by the transaction frame at [depth].
  ///
  /// The name is deterministic (`jetleaf_sp_<depth>`), which makes the frame
  /// stack reconstructable from the SQL log in tests.
  /// {@endtemplate}
  String _savepointName(int depth) => 'jetleaf_sp_$depth';

  /// {@template jetleaf_postgres_database_client_validate_savepoint}
  /// Validates a caller-supplied savepoint identifier.
  ///
  /// ### Returns
  /// The name unchanged when it matches `[A-Za-z_][A-Za-z0-9_]*`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for anything that could break out of the
  /// `SAVEPOINT` statement.
  /// {@endtemplate}
  String _validateSavepoint(String name) {
    if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name)) {
      throw IllegalArgumentException('Invalid savepoint name "$name": expected an SQL identifier');
    }
    return name;
  }

  /// {@template jetleaf_postgres_database_client_isolation_clause}
  /// Maps an [Isolation] onto the SQL isolation clause, or `null`.
  ///
  /// [Isolation.defaultIsolation] maps to `null`, meaning "leave the server
  /// default in place" and no clause is written.
  /// {@endtemplate}
  String? _isolationClause(Isolation isolation) => switch (isolation) {
    Isolation.defaultIsolation => null,
    Isolation.readUncommitted => 'READ UNCOMMITTED',
    Isolation.readCommitted => 'READ COMMITTED',
    Isolation.repeatableRead => 'REPEATABLE READ',
    Isolation.serializable => 'SERIALIZABLE',
  };
}
