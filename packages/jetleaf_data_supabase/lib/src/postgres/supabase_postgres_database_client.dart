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
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:meta/meta.dart';
import 'package:postgres/postgres.dart';

import './supabase_postgres_exception_translator.dart';

/// {@template jetleaf_supabase_postgres_database_client}
/// Contract for a [DatabaseClient] that speaks the Postgres wire protocol to
/// Supabase.
///
/// It represents one driver [Session] - a [Connection] for a direct
/// connection or a [TxSession] inside a transaction - and translates driver
/// results and errors into the Jetleaf Data model. Use it when you need real
/// SQL: joins, transactions, `LISTEN`/`NOTIFY`, `COPY`, extensions or Row Level
/// Security evaluated for the connected role.
///
/// [DefaultSupabasePostgresDatabaseClient] is the implementation
/// auto-configuration's client factory registers. Applications replace it by
/// supplying their own [SupabasePostgresDatabaseClientFactory] pod.
///
/// ### Capabilities
/// - SQL: [query] and [execute] over positional `$1` placeholders.
/// - Transactions: [beginTransaction], [commitTransaction],
///   [rollbackTransaction], isolation levels and savepoints (Postgres
///   supports both).
/// - Documents: not supported; [supportsDocuments] stays `false`.
///
/// ### Contract and invariants
/// - The client does not open the session; whoever created it owns its
///   lifecycle unless the implementation was told it owns the session.
/// - Every driver error is translated through a [DatabaseExceptionTranslator];
///   a raw `postgres` exception never escapes.
/// - After [close] every operation fails with [IllegalStateException].
///
/// ### Notes
/// Parameters are forwarded unchanged. When the server cannot infer a
/// placeholder's type, cast it in the statement (`$1::int`) or bind a
/// `TypedValue` from `package:postgres/postgres.dart`.
///
/// ### Example
/// ```dart
/// final connection = await Connection.open(
///   Endpoint(host: 'db.ref.supabase.co', database: 'postgres', username: 'postgres', password: 'secret'),
///   settings: const ConnectionSettings(sslMode: SslMode.require),
/// );
/// final client = SupabasePostgresDatabaseClient(connection, ownsSession: true);
/// final result = await client.query(r'SELECT $1::int AS answer', parameters: [42]);
/// print(result.getSingle());
/// await client.close();
/// ```
///
/// ### See Also
/// - [DefaultSupabasePostgresDatabaseClient]
/// - [SupabasePostgresDatabaseClientFactory]
/// - `SupabasePostgresConnectionFactory`
/// - `SupabasePostgresDialectContributor`
/// {@endtemplate}
abstract class SupabasePostgresDatabaseClient extends DatabaseClient {
  /// {@template jetleaf_supabase_postgres_database_client_class}
  /// Reflective [Class] handle for [SupabasePostgresDatabaseClient].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the contract to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgresDatabaseClient]
  /// {@endtemplate}
  static final Class<SupabasePostgresDatabaseClient> CLASS = Class<SupabasePostgresDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgres_database_client_constructor}
  /// Creates the default client over an already opened [session].
  ///
  /// This factory keeps the original constructor usable while the contract is
  /// abstract: it redirects to [DefaultSupabasePostgresDatabaseClient]. A
  /// custom implementation extends this contract with
  /// [SupabasePostgresDatabaseClient.protected].
  ///
  /// ### Parameters
  /// - [session]: the driver session to run statements on.
  /// - [translator]: error translator; defaults to
  ///   [SupabasePostgresExceptionTranslator].
  /// - [ownsSession]: whether [close] should close [session]. Defaults to
  ///   `false`, the pooling-friendly choice.
  ///
  /// ### Returns
  /// A [DefaultSupabasePostgresDatabaseClient].
  /// {@endtemplate}
  factory SupabasePostgresDatabaseClient(
    Session session, {
    DatabaseExceptionTranslator translator,
    bool ownsSession,
  }) = DefaultSupabasePostgresDatabaseClient;

  /// {@template jetleaf_supabase_postgres_database_client_protected_constructor}
  /// Constructor for implementations of the contract.
  ///
  /// Subclasses call it from their own constructor. It is protected because
  /// code outside the hierarchy should use the factory or a registered client
  /// factory.
  /// {@endtemplate}
  @protected
  const SupabasePostgresDatabaseClient.protected();

  /// {@template jetleaf_supabase_postgres_database_client_get_session}
  /// Returns the driver session behind this client.
  ///
  /// Useful for driver-specific work such as `LISTEN`, replication or reading
  /// [Connection.transactionStatus]. The returned object is owned by the
  /// client; do not close it independently.
  ///
  /// ### Returns
  /// The [Session] passed to the constructor.
  /// {@endtemplate}
  Session getSession();
}

/// {@template jetleaf_default_supabase_postgres_database_client}
/// Default [SupabasePostgresDatabaseClient] over a `postgres` [Session].
///
/// It wraps the session, translates driver results and errors, and tracks the
/// transaction state needed by the Jetleaf transaction contract. It is the
/// client [DefaultSupabasePostgresDatabaseClientFactory] creates for every
/// connection lease.
///
/// ### Contract and invariants
/// - The client does not open the session; whoever created it owns its
///   lifecycle unless [DefaultSupabasePostgresDatabaseClient.new] was called
///   with `ownsSession: true`.
/// - Every driver error is translated through a [DatabaseExceptionTranslator];
///   a raw `postgres` exception never escapes.
/// - After [close] every operation fails with [IllegalStateException].
///
/// ### See Also
/// - [SupabasePostgresDatabaseClient]
/// - [SupabasePostgresConnectionFactory]
/// {@endtemplate}
final class DefaultSupabasePostgresDatabaseClient extends SupabasePostgresDatabaseClient {
  /// {@template jetleaf_default_supabase_postgres_database_client_class}
  /// Reflective [Class] handle for [DefaultSupabasePostgresDatabaseClient].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the implementation to the container
  /// and reflection utilities.
  ///
  /// ### See Also
  /// - [DefaultSupabasePostgresDatabaseClient]
  /// {@endtemplate}
  static final Class<DefaultSupabasePostgresDatabaseClient> CLASS = Class<DefaultSupabasePostgresDatabaseClient>(null, PackageNames.DATA);

  /// {@template jetleaf_default_supabase_postgres_database_client_session}
  /// The driver session every statement runs on.
  ///
  /// It is either a [Connection] (possibly borrowed from the factory) or a
  /// [TxSession]. The client never replaces it, so a lease keeps using the
  /// same physical connection until it is closed.
  /// {@endtemplate}
  final Session _session;

  /// {@template jetleaf_default_supabase_postgres_database_client_translator}
  /// Translates raw driver errors into Jetleaf Data exceptions.
  ///
  /// Defaults to [SupabasePostgresExceptionTranslator]; a caller may inject
  /// another translator when an application has driver-specific error codes.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_default_supabase_postgres_database_client_owns_session}
  /// Whether [close] should close [_session].
  ///
  /// A client created by `SupabasePostgresConnectionFactory` leaves this
  /// `false`, because the lease's close callback returns the connection to the
  /// factory. A client created around a connection the caller opened sets it to
  /// `true`.
  /// {@endtemplate}
  final bool _ownsSession;

  /// {@template jetleaf_default_supabase_postgres_database_client_closed}
  /// Whether [close] has already released this client.
  ///
  /// Checked by every operation so a stale reference fails fast instead of
  /// writing through a connection another borrower may own.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_default_supabase_postgres_database_client_in_transaction}
  /// Whether a transaction opened through this client is still active.
  ///
  /// Toggled by the begin/commit/rollback methods and read by
  /// [setReadOnly], [setIsolationLevel] and [resetTransactionState] to decide
  /// between transaction-scoped and session-scoped SQL.
  /// {@endtemplate}
  bool _inTransaction = false;

  /// {@template jetleaf_default_supabase_postgres_database_client_read_only}
  /// Read-only hint applied to the next or current transaction.
  ///
  /// It is remembered across statements because Postgres only accepts
  /// `SET TRANSACTION` before the first query of a transaction.
  /// {@endtemplate}
  bool _readOnly = false;

  /// {@template jetleaf_default_supabase_postgres_database_client_isolation}
  /// Isolation level applied to the next or current transaction.
  ///
  /// [Isolation.defaultIsolation] means "leave the server default".
  /// {@endtemplate}
  Isolation _isolation = Isolation.defaultIsolation;

  /// {@template jetleaf_default_supabase_postgres_database_client_last_insert_id}
  /// Generated key captured from the most recent statement, if any.
  ///
  /// It is set when a statement returns exactly one row whose first column is
  /// an integer, which is the shape of `INSERT ... RETURNING id`. Otherwise it
  /// stays `null`, which the contract explicitly allows.
  /// {@endtemplate}
  int? _lastInsertId;

  /// {@template jetleaf_default_supabase_postgres_database_client_constructor}
  /// Creates a client over an already opened [session].
  ///
  /// ### Parameters
  /// - [session]: the driver session to run statements on.
  /// - [translator]: error translator; defaults to
  ///   [SupabasePostgresExceptionTranslator].
  /// - [ownsSession]: whether [close] should close [session]. Defaults to
  ///   `false`, the pooling-friendly choice.
  /// {@endtemplate}
  DefaultSupabasePostgresDatabaseClient(
    Session session, {
    DatabaseExceptionTranslator translator = const SupabasePostgresExceptionTranslator(),
    bool ownsSession = false,
  }) : _session = session,
       _translator = translator,
       _ownsSession = ownsSession,
       super.protected();

  @override
  Session getSession() => _session;

  @override
  Future<int?> getLastInsertId() async => _lastInsertId;

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    _ensureOpen();
    final result = await _execute(sql, parameters: parameters);
    final rows = _rows(result);
    _captureInsertId(rows, sql);
    return QueryResult(
      rows: rows,
      affectedRows: result.affectedRows,
      totalRows: rows.length,
    );
  }

  @override
  Future<int> execute(String sql, {List<Object?> parameters = const []}) async {
    _ensureOpen();
    final result = await _execute(
      sql,
      parameters: parameters,
      ignoreRows: true,
    );
    _captureInsertId(_rows(result), sql);
    return result.affectedRows;
  }

  @override
  Future<void> beginTransaction() async {
    _ensureOpen();
    if (_inTransaction) {
      throw IllegalStateException('A transaction is already active on this client');
    }

    final buffer = StringBuffer('BEGIN');
    if (_isolation != Isolation.defaultIsolation) {
      buffer.write(' ISOLATION LEVEL ${_isolationSql(_isolation)}');
    }
    if (_readOnly) {
      buffer.write(' READ ONLY');
    }

    await _execute(buffer.toString());
    _inTransaction = true;
  }

  @override
  Future<void> commitTransaction() async {
    _ensureOpen();
    if (!_inTransaction) {
      throw IllegalStateException('No transaction is active on this client');
    }
    await _execute('COMMIT');
    _inTransaction = false;
  }

  @override
  Future<void> rollbackTransaction() async {
    if (_closed || !_inTransaction) return;
    await _execute('ROLLBACK');
    _inTransaction = false;
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    _ensureOpen();
    _readOnly = readOnly;
    if (_inTransaction) {
      await _execute('SET TRANSACTION ${readOnly ? 'READ ONLY' : 'READ WRITE'}');
    } else {
      await _execute('SET default_transaction_read_only = ${readOnly ? 'on' : 'off'}');
    }
  }

  @override
  bool supportsIsolationLevels() => true;

  @override
  Future<void> setIsolationLevel(Isolation isolation) async {
    _ensureOpen();
    _isolation = isolation;
    if (isolation == Isolation.defaultIsolation) return;
    if (_inTransaction) {
      await _execute('SET TRANSACTION ISOLATION LEVEL ${_isolationSql(isolation)}');
    }
  }

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async {
    _ensureOpen();
    await _execute('SAVEPOINT ${_savepointName(name)}');
  }

  @override
  Future<void> rollbackToSavepoint(String name) async {
    _ensureOpen();
    await _execute('ROLLBACK TO SAVEPOINT ${_savepointName(name)}');
  }

  @override
  Future<void> releaseSavepoint(String name) async {
    _ensureOpen();
    await _execute('RELEASE SAVEPOINT ${_savepointName(name)}');
  }

  @override
  Future<void> resetTransactionState() async {
    if (_inTransaction) {
      await rollbackTransaction();
    }
    if (_readOnly && _session.isOpen) {
      await _execute('SET default_transaction_read_only = off');
    }
    _readOnly = false;
    _isolation = Isolation.defaultIsolation;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;

    if (!_ownsSession) return;

    try {
      final session = _session;
      if (session is TxSession) {
        await session.rollback();
      } else if (session is SessionExecutor) {
        await (session as SessionExecutor).close();
      }
    } on Object catch (error) {
      throw _translator.translate(error);
    }
  }

  /// Runs [sql] through the session and translates any driver failure.
  Future<Result> _execute(
    String sql, {
    List<Object?> parameters = const [],
    bool ignoreRows = false,
  }) async {
    try {
      return await _session.execute(
        sql,
        parameters: parameters.isEmpty ? null : parameters,
        ignoreRows: ignoreRows,
      );
    } on Object catch (error) {
      throw _translator.translate(error, sql: sql, parameters: parameters);
    }
  }

  /// Converts driver rows into column-name maps.
  List<Map<String, Object?>> _rows(Result result) => [
    for (final row in result) Map<String, Object?>.from(row.toColumnMap()),
  ];

  /// Captures a generated key from an `INSERT ... RETURNING` result.
  void _captureInsertId(List<Map<String, Object?>> rows, String sql) {
    if (!sql.toUpperCase().contains('RETURNING')) return;
    if (rows.length != 1) return;
    final row = rows.single;
    if (row.isEmpty) return;
    final value = row.values.first;
    if (value is int) _lastInsertId = value;
  }

  /// Rejects use after [close].
  void _ensureOpen() {
    if (_closed) {
      throw IllegalStateException('This SupabasePostgresDatabaseClient has already been closed');
    }
  }

  /// Renders a Jetleaf [Isolation] as the Postgres SQL fragment.
  String _isolationSql(Isolation isolation) => switch (isolation) {
    Isolation.readUncommitted => 'READ UNCOMMITTED',
    Isolation.readCommitted => 'READ COMMITTED',
    Isolation.repeatableRead => 'REPEATABLE READ',
    Isolation.serializable => 'SERIALIZABLE',
    Isolation.defaultIsolation => throw IllegalStateException('The default isolation has no SQL fragment; it means "leave the server default"'),
  };

  /// Validates and returns a savepoint identifier.
  String _savepointName(String name) {
    if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name)) {
      throw IllegalArgumentException('Invalid savepoint name "$name"');
    }
    return name;
  }
}
