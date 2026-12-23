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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:meta/meta.dart';
import 'package:mysql1/mysql1.dart';

import './mysql_connection_config.dart';

/// {@template jetleaf_mysql_raw_result}
/// Driver-neutral snapshot of one `mysql1` statement result.
///
/// `mysql1` returns a [Result] whose private constructor cannot be built in
/// tests. This value type carries the three things the Jetleaf client needs -
/// the decoded rows, the affected-row count and the generated key - so a fake
/// connection can produce the same shape without touching the driver.
///
/// ### Contract and invariants
/// - [rows] is never `null`; a mutation has an empty list.
/// - [insertId] is `null` when the statement generated no key.
/// {@endtemplate}
@internal
final class MySqlRawResult {
  /// {@template jetleaf_mysql_raw_result_rows}
  /// The decoded result rows, each a column-name to value map.
  ///
  /// Empty for statements that return no result set. Read through [getRows].
  /// {@endtemplate}
  final List<Map<String, Object?>> _rows;

  /// {@template jetleaf_mysql_raw_result_affected_rows}
  /// The number of rows the statement changed.
  ///
  /// For a row-returning statement `mysql1` reports the returned count, which
  /// is why the client copies it into the Jetleaf query result instead of
  /// deriving it from [getRows]. Read through [getAffectedRows].
  /// {@endtemplate}
  final int _affectedRows;

  /// {@template jetleaf_mysql_raw_result_insert_id}
  /// The auto-generated key of the statement, or `null`.
  ///
  /// It is connection-scoped in MySQL: the value belongs to the most recent
  /// insert on the same connection. Read through [getInsertId].
  /// {@endtemplate}
  final int? _insertId;

  /// {@template jetleaf_mysql_raw_result_constructor}
  /// Creates a result snapshot.
  ///
  /// ### Parameters
  /// - [rows]: decoded rows, stored as given. Defaults to none.
  /// - [affectedRows]: changed-row count. Defaults to `0`.
  /// - [insertId]: generated key, if any. Defaults to `null`.
  /// {@endtemplate}
  const MySqlRawResult({
    List<Map<String, Object?>> rows = const [],
    int affectedRows = 0,
    int? insertId,
  }) : _rows = rows,
       _affectedRows = affectedRows,
       _insertId = insertId;

  /// {@template jetleaf_mysql_raw_result_get_rows}
  /// Returns the decoded rows.
  ///
  /// ### Returns
  /// The rows supplied at construction; never `null`, possibly empty.
  /// {@endtemplate}
  List<Map<String, Object?>> getRows() => _rows;

  /// {@template jetleaf_mysql_raw_result_get_affected_rows}
  /// Returns the number of rows the statement changed.
  ///
  /// ### Returns
  /// The affected-row count, or the returned-row count for a query.
  /// {@endtemplate}
  int getAffectedRows() => _affectedRows;

  /// {@template jetleaf_mysql_raw_result_get_insert_id}
  /// Returns the generated key of the statement.
  ///
  /// ### Returns
  /// The key, or `null` when the statement generated none.
  /// {@endtemplate}
  int? getInsertId() => _insertId;
}

/// {@template jetleaf_mysql_raw_connection}
/// Minimal seam over the `mysql1` connection used by [MySqlDatabaseClient].
///
/// The interface exists so the client's row mapping, parameter normalization
/// and transaction bookkeeping can be exercised with a fake connection in
/// tests, without a MySQL server or a real socket. The shipped implementation
/// is `MySql1RawConnection`; it is the only place that imports the concrete
/// `mysql1` connection API.
///
/// ### Contract and invariants
/// - [run] sends one statement with positional parameters and returns its
///   result snapshot.
/// - [close] releases the socket and is idempotent.
/// - Errors are the driver's own; the client translates them.
///
/// ### See Also
/// - [MySqlRawResult]
/// - `MySqlDatabaseClient`
/// {@endtemplate}
@internal
abstract interface class MySqlRawConnection {
  /// {@template jetleaf_mysql_raw_connection_run}
  /// Runs [sql] with positional [parameters].
  ///
  /// ### Parameters
  /// - [sql]: the statement text using `?` placeholders.
  /// - [parameters]: values bound in placeholder order.
  ///
  /// ### Returns
  /// The statement's rows, affected-row count and generated key.
  ///
  /// ### Throws
  /// The underlying driver error when the statement fails.
  /// {@endtemplate}
  Future<MySqlRawResult> run(String sql, List<Object?> parameters);

  /// {@template jetleaf_mysql_raw_connection_close}
  /// Closes the physical connection.
  ///
  /// After it completes the connection rejects further statements.
  /// {@endtemplate}
  Future<void> close();
}

/// {@template jetleaf_mysql1_raw_connection}
/// `mysql1`-backed [MySqlRawConnection].
///
/// It owns a [MySqlConnection] and converts each [Result] into a
/// [MySqlRawResult]: rows become column maps, and the affected count and
/// generated key are copied across. It is the only type in the package that
/// depends on the concrete `mysql1` connection, which keeps the rest of the
/// driver testable and free of socket concerns.
///
/// ### Contract and invariants
/// - [open] translates connection failures into
///   [CannotGetDatabaseConnectionException].
/// - [run] does not translate statement errors; the client does, so it can add
///   the statement text and parameters.
///
/// ### See Also
/// - [MySqlRawConnection]
/// - `MySqlDatabaseClient`
/// {@endtemplate}
@internal
final class MySql1RawConnection implements MySqlRawConnection {
  /// {@template jetleaf_mysql1_raw_connection_connection}
  /// The physical `mysql1` connection this adapter wraps.
  ///
  /// Created by [open] and closed by [close]; never replaced.
  /// {@endtemplate}
  final MySqlConnection _connection;

  /// {@template jetleaf_mysql1_raw_connection_constructor}
  /// Wraps an already connected [MySqlConnection].
  ///
  /// Prefer [open], which builds the settings from a
  /// `MySqlConnectionConfig` and translates connection errors.
  ///
  /// ### Parameters
  /// - [connection]: the open driver connection; ownership moves to this
  ///   adapter.
  /// {@endtemplate}
  MySql1RawConnection(this._connection);

  /// {@template jetleaf_mysql1_raw_connection_open}
  /// Opens a connection from [config].
  ///
  /// It copies the host, port, credentials, database, TLS flag, timeout and
  /// character set into a `mysql1` `ConnectionSettings` and awaits
  /// `MySqlConnection.connect`.
  ///
  /// ### Parameters
  /// - [config]: the connection settings.
  ///
  /// ### Returns
  /// An adapter over a freshly opened connection.
  ///
  /// ### Throws
  /// [CannotGetDatabaseConnectionException] when the driver cannot reach or
  /// authenticate against the server; the original error is kept as the cause.
  /// {@endtemplate}
  static Future<MySql1RawConnection> open(MySqlConnectionConfig config) async {
    final settings = ConnectionSettings(
      host: config.getHost(),
      port: config.getPort(),
      user: config.getUsername(),
      password: config.getPassword(),
      db: config.getDatabase(),
      useSSL: config.isSecure(),
      timeout: config.getTimeout(),
      characterSet: config.getCharacterSet(),
    );

    try {
      return MySql1RawConnection(await MySqlConnection.connect(settings));
    } on DataAccessException {
      rethrow;
    } on Object catch (error) {
      throw CannotGetDatabaseConnectionException(
        'Could not connect to MySQL at ${config.getHost()}:${config.getPort()}'
        '${config.getDatabase() == null ? '' : '/${config.getDatabase()}'}: $error',
        error,
      );
    }
  }

  @override
  Future<MySqlRawResult> run(String sql, List<Object?> parameters) async {
    final result = await _connection.query(sql, parameters);
    return MySqlRawResult(
      rows: [
        for (final row in result) Map<String, Object?>.from(row.toColumnMap()),
      ],
      affectedRows: result.affectedRows,
      insertId: result.insertId,
    );
  }

  @override
  Future<void> close() => _connection.close();
}
