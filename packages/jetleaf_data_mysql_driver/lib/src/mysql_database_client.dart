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

import 'dart:convert';
import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/driver.dart';
import 'package:jetleaf_data/jetleaf_data.dart' show DataAccessException, Isolation;
import 'package:meta/meta.dart';

import './mysql_connection_config.dart';
import './mysql_raw_connection.dart';

/// {@template jetleaf_mysql_database_client}
/// Jetleaf [DatabaseClient] backed by a MySQL or MariaDB connection.
///
/// It adapts the `mysql1` driver to the framework's client contract: `query`
/// materializes rows into a [QueryResult], `execute` returns the affected-row
/// count, and the transaction methods issue the matching MySQL statements. The
/// raw driver API sits behind [MySqlRawConnection], so everything above it -
/// row mapping, parameter normalization, transaction bookkeeping and error
/// translation - runs without a server in tests.
///
/// ### Capabilities
/// - SQL: [supportsSql] is `true`; document operations are not supported.
/// - Transactions: begin/commit/rollback, nested savepoints, read-only and
///   isolation levels.
/// - Lifecycle: [close] rolls back an unfinished transaction before closing the
///   connection.
///
/// ### Contract and invariants
/// - Every driver error is translated through [DatabaseExceptionTranslator]
///   into the Jetleaf Data exception hierarchy.
/// - Parameters are bound positionally with `?`; values are never spliced into
///   the statement by this class.
/// - The generated key is connection-scoped and updated by [query] and
///   [execute].
/// - After [close] every operation throws [IllegalStateException].
///
/// ### Usage Example
/// ```dart
/// final client = await MySqlDatabaseClient.connect(config);
/// try {
///   final result = await client.query(
///     'SELECT id, email FROM users WHERE active = ?',
///     parameters: [true],
///   );
///   for (final row in result.getRows()) {
///     print(row['email']);
///   }
/// } finally {
///   await client.close();
/// }
/// ```
///
/// ### See Also
/// - [MySqlConnectionConfig]
/// - [DatabaseClient]
/// - [DatabaseExceptionTranslator]
/// {@endtemplate}
final class MySqlDatabaseClient extends DatabaseClient {
  /// {@template jetleaf_mysql_database_client_class}
  /// Reflective [Class] handle for [MySqlDatabaseClient].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; the pod and reflection registries use it to identify
  /// the client without mirrors. The client never reads it.
  /// {@endtemplate}
  static final Class<MySqlDatabaseClient> CLASS = Class<MySqlDatabaseClient>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_mysql_database_client_connection}
  /// The raw connection statements are sent through.
  ///
  /// It is either the `mysql1` adapter or a fake, which is what makes the
  /// client testable. Set once in the constructor and closed by [close].
  /// {@endtemplate}
  final MySqlRawConnection _connection;

  /// {@template jetleaf_mysql_database_client_translator}
  /// Translator that turns raw driver errors into Jetleaf exceptions.
  ///
  /// Defaults to [DefaultDatabaseExceptionTranslator]; a driver-specific
  /// translator can be injected. It is consulted only on failure.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_mysql_database_client_frames}
  /// Open transaction frames, outermost first.
  ///
  /// The first frame is the real transaction; each nested begin pushes a
  /// savepoint frame. Commit and rollback pop the last frame, so nesting is
  /// balanced even when a rollback unwinds several levels.
  /// {@endtemplate}
  final List<_TransactionFrame> _frames = [];

  /// {@template jetleaf_mysql_database_client_closed}
  /// Whether [close] has run.
  ///
  /// Once set, every operation fails with [IllegalStateException] and [close]
  /// becomes a no-op.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_mysql_database_client_last_insert_id}
  /// The generated key of the most recent statement that produced one.
  ///
  /// Updated from a [MySqlRawResult.getInsertId] only when it is a positive
  /// value: MySQL reports `0` for statements that generate no key, and keeping
  /// the previous key matches `LAST_INSERT_ID()` semantics. Returned by
  /// [getLastInsertId]. Connection-scoped, so it is only meaningful right after
  /// the insert that produced it.
  /// {@endtemplate}
  int? _lastInsertId;

  /// {@template jetleaf_mysql_database_client_savepoint_sequence}
  /// Counter used to generate unique names for nested transaction frames.
  ///
  /// It increments on every nested begin so a rollback and retry never reuse
  /// a savepoint name that still exists on the server.
  /// {@endtemplate}
  int _savepointSequence = 0;

  /// {@template jetleaf_mysql_database_client_constructor}
  /// Creates a client over an existing raw [connection].
  ///
  /// Production code should use [connect], which opens and owns the `mysql1`
  /// connection. This constructor is exposed for tests that supply a fake raw
  /// connection.
  ///
  /// ### Parameters
  /// - [connection]: the statement channel; ownership moves to the client and
  ///   is released by [close].
  /// - [translator]: the error translator. Defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  @visibleForTesting
  MySqlDatabaseClient(
    MySqlRawConnection connection, {
    DatabaseExceptionTranslator translator = const DefaultDatabaseExceptionTranslator(),
  }) : _connection = connection,
       _translator = translator;

  /// {@template jetleaf_mysql_database_client_connect}
  /// Opens a client for [config].
  ///
  /// It connects through the `mysql1` adapter and wraps the result in a
  /// [MySqlDatabaseClient]. The caller owns the returned client and must close
  /// it.
  ///
  /// ### Parameters
  /// - [config]: server address, credentials, TLS, timeout and character set.
  /// - [translator]: the error translator. Defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  ///
  /// ### Returns
  /// A connected client.
  ///
  /// ### Throws
  /// [CannotGetDatabaseConnectionException] when the connection cannot be
  /// opened.
  /// {@endtemplate}
  static Future<MySqlDatabaseClient> connect(
    MySqlConnectionConfig config, {
    DatabaseExceptionTranslator translator = const DefaultDatabaseExceptionTranslator(),
  }) async {
    final connection = await MySql1RawConnection.open(config);
    return MySqlDatabaseClient(connection, translator: translator);
  }

  @override
  bool supportsSql() => true;

  @override
  bool supportsDocuments() => false;

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    final result = await _run(sql, parameters);
    return QueryResult(
      rows: List.unmodifiable(result.getRows()),
      affectedRows: result.getAffectedRows(),
      totalRows: result.getRows().length,
    );
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    final result = await _run(sql, parameters);
    return result.getAffectedRows();
  }

  @override
  Future<int?> getLastInsertId() async => _lastInsertId;

  @override
  Future<void> beginTransaction() async {
    if (_frames.isEmpty) {
      await _run('START TRANSACTION', const []);
      _frames.add(const _TransactionFrame.root());
    } else {
      final name = 'jetleaf_sp_${_savepointSequence++}';
      await _run('SAVEPOINT $name', const []);
      _frames.add(_TransactionFrame.savepoint(name));
    }
  }

  @override
  Future<void> commitTransaction() async {
    if (_frames.isEmpty) return;
    final frame = _frames.removeLast();
    if (frame.isRoot()) {
      await _run('COMMIT', const []);
    } else {
      await _run('RELEASE SAVEPOINT ${frame.getName()}', const []);
    }
  }

  @override
  Future<void> rollbackTransaction() async {
    if (_frames.isEmpty) return;
    final frame = _frames.removeLast();
    if (frame.isRoot()) {
      await _run('ROLLBACK', const []);
    } else {
      await _run('ROLLBACK TO SAVEPOINT ${frame.getName()}', const []);
      await _run('RELEASE SAVEPOINT ${frame.getName()}', const []);
    }
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    await _run(
      'SET SESSION TRANSACTION ${readOnly ? 'READ ONLY' : 'READ WRITE'}',
      const [],
    );
  }

  @override
  bool supportsIsolationLevels() => true;

  @override
  Future<void> setIsolationLevel(Isolation isolation) async {
    await _run(
      'SET SESSION TRANSACTION ISOLATION LEVEL ${_isolationClause(isolation)}',
      const [],
    );
  }

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async {
    _requireTransaction('create a savepoint');
    _validateSavepointName(name);
    await _run('SAVEPOINT $name', const []);
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    _requireTransaction('roll back to a savepoint');
    _validateSavepointName(name);
    await _run('ROLLBACK TO SAVEPOINT $name', const []);
  }

  @override
  Future<void> releaseSavepoint(String name) async {
    _requireTransaction('release a savepoint');
    _validateSavepointName(name);
    await _run('RELEASE SAVEPOINT $name', const []);
  }

  @override
  Future<void> resetTransactionState() async {
    if (_closed) return;
    await _run('SET SESSION TRANSACTION READ WRITE', const []);
    await _run(
      'SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ',
      const [],
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;

    Object? failure;
    StackTrace? failureTrace;
    while (_frames.isNotEmpty) {
      final frame = _frames.removeLast();
      try {
        if (frame.isRoot()) {
          await _connection.run('ROLLBACK', const []);
        } else {
          await _connection.run(
            'ROLLBACK TO SAVEPOINT ${frame.getName()}',
            const [],
          );
          await _connection.run(
            'RELEASE SAVEPOINT ${frame.getName()}',
            const [],
          );
        }
      } on Object catch (error, stackTrace) {
        failure ??= _translator.translate(error);
        failureTrace ??= stackTrace;
        break;
      }
    }
    _frames.clear();
    _closed = true;

    try {
      await _connection.close();
    } on Object catch (error, stackTrace) {
      failure ??= _translator.translate(error);
      failureTrace ??= stackTrace;
    }

    if (failure != null) {
      Error.throwWithStackTrace(failure, failureTrace!);
    }
  }

  /// {@template jetleaf_mysql_database_client_run}
  /// Normalizes the parameters, runs [sql] and records a generated key.
  ///
  /// It is the single path for statements issued by this client, so error
  /// translation and key tracking cannot be forgotten by one method.
  ///
  /// ### Parameters
  /// - [sql]: the statement text.
  /// - [parameters]: positional bind values.
  ///
  /// ### Returns
  /// The raw result snapshot.
  ///
  /// ### Throws
  /// [IllegalStateException] when the client is closed, or the translated
  /// [DataAccessException] when the driver fails.
  /// {@endtemplate}
  Future<MySqlRawResult> _run(String sql, List<Object?> parameters) async {
    if (_closed) {
      throw IllegalStateException('MySqlDatabaseClient has already been closed');
    }

    try {
      final result = await _connection.run(
        sql,
        _normalizeParameters(parameters),
      );
      final insertId = result.getInsertId();
      if (insertId != null && insertId > 0) _lastInsertId = insertId;
      return result;
    } on DataAccessException {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _translator.translate(error, sql: sql, parameters: parameters),
        stackTrace,
      );
    }
  }

  /// {@template jetleaf_mysql_database_client_require_transaction}
  /// Throws unless a transaction frame is open.
  ///
  /// ### Parameters
  /// - [action]: what the caller was trying to do, used in the message.
  ///
  /// ### Throws
  /// [IllegalStateException] when no transaction is active.
  /// {@endtemplate}
  void _requireTransaction(String action) {
    if (_frames.isEmpty) {
      throw IllegalStateException('Cannot $action without an active transaction');
    }
  }

  /// {@template jetleaf_mysql_database_client_validate_savepoint_name}
  /// Rejects savepoint names that are not plain SQL identifiers.
  ///
  /// The name is interpolated into the statement, so it is validated rather
  /// than quoted: only ASCII letters, digits and underscores are allowed, and
  /// it must not start with a digit.
  ///
  /// ### Parameters
  /// - [name]: the caller-supplied savepoint name.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [name] is not a valid identifier.
  /// {@endtemplate}
  void _validateSavepointName(String name) {
    if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name)) {
      throw IllegalArgumentException('Invalid savepoint name "$name": expected an ASCII identifier');
    }
  }

  /// {@template jetleaf_mysql_database_client_isolation_clause}
  /// Maps a Jetleaf [Isolation] to the MySQL SQL clause.
  ///
  /// [Isolation.defaultIsolation] maps to `REPEATABLE READ`, MySQL's documented
  /// default, because the session level has to be set to something.
  ///
  /// ### Parameters
  /// - [isolation]: the requested level.
  ///
  /// ### Returns
  /// The clause that follows `SET SESSION TRANSACTION ISOLATION LEVEL`.
  /// {@endtemplate}
  String _isolationClause(Isolation isolation) {
    switch (isolation) {
      case Isolation.readUncommitted:
        return 'READ UNCOMMITTED';
      case Isolation.readCommitted:
        return 'READ COMMITTED';
      case Isolation.repeatableRead:
        return 'REPEATABLE READ';
      case Isolation.serializable:
        return 'SERIALIZABLE';
      case Isolation.defaultIsolation:
        return 'REPEATABLE READ';
    }
  }

  /// {@template jetleaf_mysql_database_client_normalize_parameters}
  /// Converts Dart values into forms `mysql1` can bind.
  ///
  /// `mysql1` accepts `null`, numbers, strings, booleans, `BigInt`, `Duration`,
  /// `Uint8List`/`Blob` and UTC `DateTime`s. This method additionally:
  /// - converts a `DateTime` to UTC, preserving the instant;
  /// - replaces an enum with its name;
  /// - encodes maps and other iterables as JSON text, matching the JSON column
  ///   mapping of the MySQL dialect.
  ///
  /// Anything else is passed through so the driver can report it.
  ///
  /// ### Parameters
  /// - [parameters]: the caller's positional values.
  ///
  /// ### Returns
  /// A new list, in the same order; empty input returns a shared empty list.
  /// {@endtemplate}
  List<Object?> _normalizeParameters(List<Object?> parameters) {
    if (parameters.isEmpty) return const [];
    return [for (final parameter in parameters) _normalizeParameter(parameter)];
  }

  /// {@template jetleaf_mysql_database_client_normalize_parameter}
  /// Normalizes a single bind value.
  ///
  /// See [_normalizeParameters] for the conversions. `Uint8List` is checked
  /// before the generic iterable case so binary data stays binary.
  ///
  /// ### Parameters
  /// - [value]: one caller-supplied value.
  ///
  /// ### Returns
  /// The value to hand to the driver.
  /// {@endtemplate}
  Object? _normalizeParameter(Object? value) {
    if (value == null ||
        value is bool ||
        value is num ||
        value is String ||
        value is Uint8List ||
        value is BigInt ||
        value is Duration) {
      return value;
    }
    if (value is DateTime) return value.isUtc ? value : value.toUtc();
    if (value is Enum) return value.name;
    if (value is Map || value is Iterable) {
      return jsonEncode(_encodeJson(value));
    }
    return value;
  }

  /// {@template jetleaf_mysql_database_client_encode_json}
  /// Recursively converts [value] into something `jsonEncode` accepts.
  ///
  /// Dates become ISO-8601 strings, enums their names, map keys strings and
  /// iterables lists. Values without a JSON form fall back to `toString`.
  ///
  /// ### Parameters
  /// - [value]: the value to encode.
  ///
  /// ### Returns
  /// A JSON-encodable value.
  /// {@endtemplate}
  Object? _encodeJson(Object? value) {
    if (value == null || value is num || value is String || value is bool) {
      return value;
    }
    if (value is DateTime) return value.toIso8601String();
    if (value is Enum) return value.name;
    if (value is Map) {
      return {
        for (final entry in value.entries)
          entry.key.toString(): _encodeJson(entry.value),
      };
    }
    if (value is Iterable) return [for (final item in value) _encodeJson(item)];
    return value.toString();
  }
}

/// {@template jetleaf_mysql_transaction_frame}
/// One level of the client's transaction stack.
///
/// The root frame represents `START TRANSACTION`; every nested frame represents
/// a savepoint created by a nested begin. It is private because callers only
/// see the stack through the client's begin/commit/rollback methods.
/// {@endtemplate}
final class _TransactionFrame {
  /// {@template jetleaf_mysql_transaction_frame_name}
  /// Savepoint name for a nested frame, or `null` for the root.
  ///
  /// Read by the rollback and release paths to address the marker on the
  /// server.
  /// {@endtemplate}
  final String? _name;

  /// {@template jetleaf_mysql_transaction_frame_root_constructor}
  /// Creates the frame for the outermost transaction.
  /// {@endtemplate}
  const _TransactionFrame.root() : _name = null;

  /// {@template jetleaf_mysql_transaction_frame_savepoint_constructor}
  /// Creates a frame for the savepoint named [name].
  ///
  /// ### Parameters
  /// - [name]: the server-side savepoint identifier.
  /// {@endtemplate}
  const _TransactionFrame.savepoint(this._name);

  /// {@template jetleaf_mysql_transaction_frame_is_root}
  /// Reports whether this frame is the outermost transaction.
  ///
  /// ### Returns
  /// `true` when the frame has no savepoint name.
  /// {@endtemplate}
  bool isRoot() => _name == null;

  /// {@template jetleaf_mysql_transaction_frame_get_name}
  /// Returns the savepoint name.
  ///
  /// ### Returns
  /// The name for a nested frame; `null` for the root.
  /// {@endtemplate}
  String? getName() => _name;
}
