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
import 'package:meta/meta.dart';
import 'package:postgres/postgres.dart';

import './postgres_connection_config.dart';

/// {@template jetleaf_postgres_statement_result}
/// Engine-neutral outcome of one statement run on a [PostgresSession].
///
/// The `postgres` client returns a `Result` tied to its own row and schema
/// types. This value object flattens that into the two things a Jetleaf driver
/// actually consumes - the rows as column-name maps and the affected-row count -
/// so the `PostgresDatabaseClient` never depends on the raw result type and can
/// be exercised through a fake session.
///
/// Instances are immutable value objects: rows are stored in an unmodifiable
/// list and equality is structural.
///
/// ### See Also
/// - [PostgresSession]
/// {@endtemplate}
@internal
final class PostgresStatementResult with EqualsAndHashCode {
  /// {@template jetleaf_postgres_statement_result_class}
  /// Reflective [Class] handle for [PostgresStatementResult].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA] like the rest of the data family.
  ///
  /// ### See Also
  /// - [PostgresStatementResult]
  /// {@endtemplate}
  static final Class<PostgresStatementResult> CLASS = Class<PostgresStatementResult>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_statement_result_rows_field}
  /// Materialized rows, each a column-name to value map. Read through
  /// [getRows].
  /// {@endtemplate}
  final List<Map<String, Object?>> _rows;
  
  /// {@template jetleaf_postgres_statement_result_affected_rows_field}
  /// Number of rows the statement changed. Read through [getAffectedRows].
  /// {@endtemplate}
  final int _affectedRows;

  /// {@template jetleaf_postgres_statement_result_constructor}
  /// Creates a result from already materialized [rows] and an
  /// [affectedRows] count.
  ///
  /// ### Parameters
  /// - [rows]: the returned rows; copied into an unmodifiable list.
  /// - [affectedRows]: the driver-reported count, `0` for a statement that
  ///   changed nothing.
  /// {@endtemplate}
  PostgresStatementResult({
    required List<Map<String, Object?>> rows,
    required int affectedRows,
  })  : _rows = List.unmodifiable(rows),
        _affectedRows = affectedRows;

  /// {@template jetleaf_postgres_statement_result_get_rows}
  /// Returns the materialized rows.
  ///
  /// The list is unmodifiable and never `null`; a mutation statement yields an
  /// empty list.
  ///
  /// ### Returns
  /// The rows in server order.
  /// {@endtemplate}
  List<Map<String, Object?>> getRows() => _rows;

  /// {@template jetleaf_postgres_statement_result_get_affected_rows}
  /// Returns the number of rows the statement changed.
  ///
  /// ### Returns
  /// The driver-reported count.
  /// {@endtemplate}
  int getAffectedRows() => _affectedRows;

  @override
  List<Object?> equalizedProperties() => [_rows, _affectedRows];
}

/// {@template jetleaf_postgres_session}
/// Minimal seam over the `postgres` client used by `PostgresDatabaseClient`.
///
/// It exposes only what the driver needs - run a statement with bound
/// parameters, and close - so the raw package can be swapped for a fake in
/// tests and the transaction state machine can be asserted from the SQL it
/// sends. A real session is a [PostgresConnectionSession] over a `Session`.
///
/// ### Contract and invariants
/// - [execute] binds [parameters] positionally; the statement uses the
///   `$1`, `$2`, ... placeholders of PostgreSQL.
/// - Errors are thrown raw; `PostgresDatabaseClient` translates them.
/// - [close] is idempotent.
///
/// ### See Also
/// - [PostgresConnectionSession]
/// - [PostgresStatementResult]
/// {@endtemplate}
@internal
abstract interface class PostgresSession {
  /// {@template jetleaf_postgres_session_execute}
  /// Runs [sql] with [parameters] bound positionally.
  ///
  /// ### Parameters
  /// - [sql]: the statement text, using PostgreSQL placeholders.
  /// - [parameters]: bind values in placeholder order.
  ///
  /// ### Returns
  /// The rows and affected-row count of the statement.
  /// {@endtemplate}
  Future<PostgresStatementResult> execute(String sql, {List<Object?> parameters = const []});

  /// {@template jetleaf_postgres_session_close}
  /// Releases the underlying connection.
  ///
  /// It is idempotent and completes even when the connection is already gone.
  /// {@endtemplate}
  Future<void> close();
}

/// {@template jetleaf_postgres_session_opener}
/// Opens a [PostgresSession] for a given [PostgresConnectionConfig].
///
/// It is a function type so a client or factory can be constructed with a
/// fake opener in tests, without importing the raw driver.
/// {@endtemplate}
typedef PostgresSessionOpener = Future<PostgresSession> Function(PostgresConnectionConfig config);

/// {@template jetleaf_postgres_connection_session}
/// [PostgresSession] backed by a real `postgres` [Session].
///
/// It is the only place that touches the raw package for statement execution:
/// [execute] forwards to [Session.execute] and converts its `Result` into a
/// [PostgresStatementResult] by mapping every row through
/// `ResultRow.toColumnMap`.
///
/// ### See Also
/// - [PostgresSession]
/// - [openPostgresSession]
/// {@endtemplate}
@internal
final class PostgresConnectionSession implements PostgresSession {
  /// {@template jetleaf_postgres_connection_session_session_field}
  /// The raw connection this adapter forwards to. Read through [getSession].
  /// {@endtemplate}
  final Connection _session;

  /// {@template jetleaf_postgres_connection_session_constructor}
  /// Wraps [session].
  ///
  /// ### Parameters
  /// - [session]: the raw client connection; ownership moves to this adapter.
  /// {@endtemplate}
  PostgresConnectionSession(this._session);

  /// {@template jetleaf_postgres_connection_session_get_session}
  /// Returns the wrapped raw connection.
  ///
  /// Use it only for driver-specific diagnostics; the Jetleaf API should go
  /// through [execute].
  ///
  /// ### Returns
  /// The connection passed to the constructor.
  /// {@endtemplate}
  Connection getSession() => _session;

  @override
  Future<PostgresStatementResult> execute(String sql, {List<Object?> parameters = const []}) async {
    final result = await _session.execute(sql, parameters: parameters);
    return PostgresStatementResult(
      rows: [
        for (final row in result) Map<String, Object?>.from(row.toColumnMap()),
      ],
      affectedRows: result.affectedRows,
    );
  }

  @override
  Future<void> close() => _session.close();
}

/// {@template jetleaf_open_postgres_session}
/// Opens a real PostgreSQL connection and wraps it in a [PostgresSession].
///
/// It builds the driver `Endpoint` from the host, port, database and
/// credentials of [config], and the `ConnectionSettings` from its application
/// name, connect timeout and TLS policy. It is the default opener of
/// `PostgresDatabaseClient` and `PostgresConnectionFactory`.
///
/// ### Parameters
/// - [config]: the endpoint to connect to.
///
/// ### Returns
/// A session over an open connection.
///
/// ### Throws
/// The raw driver error when connecting fails; callers building a client
/// translate it at the statement boundary.
///
/// ### See Also
/// - [PostgresSessionOpener]
/// {@endtemplate}
@internal
Future<PostgresSession> openPostgresSession(PostgresConnectionConfig config) async {
  final connection = await Connection.open(
    Endpoint(
      host: config.getHost(),
      port: config.getPort(),
      database: config.getDatabase(),
      username: config.getUsername(),
      password: config.getPassword(),
    ),
    settings: ConnectionSettings(
      applicationName: config.getApplicationName(),
      connectTimeout: config.getConnectTimeout(),
      sslMode: _toDriverSslMode(config.getSslMode()),
    ),
  );
  return PostgresConnectionSession(connection);
}

/// {@template jetleaf_to_driver_ssl_mode}
/// Maps a [PostgresSslMode] onto the `postgres` package `SslMode`.
///
/// The two enums describe the same three policies but live in different
/// layers; keeping the translation here means the configuration type never
/// imports the raw driver.
/// {@endtemplate}
SslMode _toDriverSslMode(PostgresSslMode mode) => switch (mode) {
  PostgresSslMode.disable => SslMode.disable,
  PostgresSslMode.require => SslMode.require,
  PostgresSslMode.verifyFull => SslMode.verifyFull,
};
