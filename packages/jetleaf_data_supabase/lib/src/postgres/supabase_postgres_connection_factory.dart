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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:postgres/postgres.dart';

import '../config/supabase_config.dart';
import './supabase_postgres_database_client.dart';
import './supabase_postgres_database_client_factory.dart';
import './supabase_postgres_exception_translator.dart';

/// {@template jetleaf_supabase_postgres_connection_opener}
/// Opens one physical Postgres [Connection].
///
/// The factory calls it whenever it needs a new connection, so an
/// implementation must return an independent connection rather than a shared
/// one. Applications replace it for authentication schemes the `postgres`
/// package cannot express, such as rotating IAM tokens.
///
/// ### Returns
/// A future completing with an open [Connection].
///
/// ### See Also
/// - `SupabasePostgresConnectionFactory`
/// {@endtemplate}
typedef SupabasePostgresConnectionOpener = Future<Connection> Function();

/// {@template jetleaf_supabase_postgres_connection_factory}
/// [ConnectionFactory] that leases Postgres connections to Supabase.
///
/// It keeps a small idle set of [Connection]s, opens new ones up to
/// [SupabaseConfig.maxConnections] and queues callers when the ceiling is
/// reached, honouring [SupabaseConfig.connectionTimeout]. Each lease is a
/// [PooledConnection] over a [SupabasePostgresDatabaseClient]; closing the
/// lease returns the connection to the factory instead of destroying it.
///
/// ### Endpoint conventions
/// - Direct connection: `db.<ref>.supabase.co:5432`, user `postgres`, TLS
///   required.
/// - Session pooler: `<region>.pooler.supabase.com:5432`, user
///   `postgres.<ref>`.
/// - Transaction pooler: same host on `6543`; it does not keep session state
///   between statements, so prepared statements and `LISTEN` do not work.
///
/// ### Contract and invariants
/// - A lease must be closed by its caller; the factory reclaims the
///   connection only then.
/// - A connection that is closed or no longer open is discarded rather than
///   reused.
/// - After [close], [getConnection] throws [IllegalStateException] and queued
///   callers fail with [DataAccessResourceFailureException].
///
/// ### Example
/// ```dart
/// final factory = SupabasePostgresConnectionFactory(config);
/// final lease = await factory.getConnection();
/// try {
///   final rows = await lease.query('SELECT 1 AS one');
///   print(rows.getSingle());
/// } finally {
///   await lease.close();
/// }
/// await factory.close();
/// ```
///
/// ### See Also
/// - [SupabasePostgresDatabaseClient]
/// - [ConnectionFactory]
/// {@endtemplate}
final class SupabasePostgresConnectionFactory implements ConnectionFactory {
  /// {@template jetleaf_supabase_postgres_connection_factory_class}
  /// Reflective [Class] handle for [SupabasePostgresConnectionFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the factory to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgresConnectionFactory]
  /// {@endtemplate}
  static final Class<SupabasePostgresConnectionFactory> CLASS = Class<SupabasePostgresConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgres_connection_factory_config}
  /// Settings used to open connections and bound the pool.
  ///
  /// [SupabaseConfig.validateForPostgres] runs in the constructor, so an
  /// instance always has a host, database and user.
  /// {@endtemplate}
  final SupabaseConfig _config;

  /// {@template jetleaf_supabase_postgres_connection_factory_translator}
  /// Translates driver failures raised while opening or closing connections.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_supabase_postgres_connection_factory_opener}
  /// Opens one physical connection; see [SupabasePostgresConnectionOpener].
  /// {@endtemplate}
  final SupabasePostgresConnectionOpener _opener;

  /// {@template jetleaf_supabase_postgres_connection_factory_client_factory}
  /// Creates the client that wraps each leased connection.
  ///
  /// Injected so an application can replace the default
  /// [DefaultSupabasePostgresDatabaseClient] without replacing the pool.
  /// {@endtemplate}
  final SupabasePostgresDatabaseClientFactory _clientFactory;

  /// {@template jetleaf_supabase_postgres_connection_factory_idle}
  /// Connections currently available for reuse.
  ///
  /// Checkout takes from the end (most recently used first) and release
  /// appends, so a warm connection stays warm.
  /// {@endtemplate}
  final List<Connection> _idle = [];

  /// {@template jetleaf_supabase_postgres_connection_factory_waiters}
  /// Callers queued because the pool is at its connection ceiling.
  ///
  /// The queue is FIFO; a released connection completes the oldest live
  /// waiter. Timed-out waiters are removed so they are never completed later.
  /// {@endtemplate}
  final List<_ConnectionWaiter> _waiters = [];

  /// {@template jetleaf_supabase_postgres_connection_factory_open_count}
  /// Number of connections currently open, idle plus leased.
  /// {@endtemplate}
  int _openConnections = 0;

  /// {@template jetleaf_supabase_postgres_connection_factory_closed}
  /// Whether [close] has run.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_supabase_postgres_connection_factory_constructor}
  /// Creates a factory for [config].
  ///
  /// ### Parameters
  /// - [config]: validated Postgres settings.
  /// - [translator]: error translator; defaults to
  ///   [SupabasePostgresExceptionTranslator].
  /// - [opener]: optional replacement for the default `Connection.open`
  ///   call; see [SupabasePostgresConnectionOpener].
  /// - [clientFactory]: creates the client for each lease; defaults to
  ///   [DefaultSupabasePostgresDatabaseClientFactory].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [config] lacks a host, database or user,
  /// or has an invalid port.
  /// {@endtemplate}
  SupabasePostgresConnectionFactory(
    SupabaseConfig config, {
    DatabaseExceptionTranslator translator = const SupabasePostgresExceptionTranslator(),
    SupabasePostgresConnectionOpener? opener,
    SupabasePostgresDatabaseClientFactory clientFactory = const DefaultSupabasePostgresDatabaseClientFactory(),
  }) : _config = config,
       _translator = translator,
       _opener = opener ?? (() => _openDefault(config)),
       _clientFactory = clientFactory
  {
    config.validateForPostgres();
  }

  /// {@template jetleaf_supabase_postgres_connection_factory_get_config}
  /// Returns the settings this factory was built with.
  ///
  /// The configuration is immutable, so the returned value equals the one
  /// passed to the constructor.
  ///
  /// ### Returns
  /// The shared [SupabaseConfig].
  /// {@endtemplate}
  SupabaseConfig getConfig() => _config;

  /// {@template jetleaf_supabase_postgres_connection_factory_is_closed}
  /// Reports whether [close] has already run.
  ///
  /// ### Returns
  /// `true` after [close], `false` before.
  /// {@endtemplate}
  bool isClosed() => _closed;

  @override
  Future<PooledConnection> getConnection() async {
    if (_closed) {
      throw IllegalStateException('This SupabasePostgresConnectionFactory has already been closed');
    }

    final connection = await _acquire();
    return PooledConnection(
      _clientFactory.create(connection, translator: _translator),
      onClose: (lease, wasInTransaction) => _release(connection, discard: wasInTransaction),
    );
  }

  @override
  int? getMaxConnections() => _config.maxConnections;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;

    while (_waiters.isNotEmpty) {
      final waiter = _waiters.removeAt(0);
      if (!waiter.completer.isCompleted) {
        waiter.completer.completeError(
          DataAccessResourceFailureException('The Supabase Postgres connection factory was closed while a connection was awaited'),
        );
      }
    }

    final idle = [..._idle];
    _idle.clear();
    _openConnections -= idle.length;

    Object? firstError;
    for (final connection in idle) {
      try {
        await connection.close();
      } on Object catch (error) {
        firstError ??= error;
      }
    }

    if (firstError != null) {
      throw _translator.translate(firstError);
    }
  }

  /// Returns a usable connection, opening one or waiting for a lease.
  Future<Connection> _acquire() async {
    while (_idle.isNotEmpty) {
      final connection = _idle.removeLast();
      if (connection.isOpen) return connection;
      if (_openConnections > 0) _openConnections--;
      await _discard(connection);
    }

    if (_openConnections < _config.maxConnections) {
      _openConnections++;
      try {
        return await _opener();
      } on Object catch (error) {
        _openConnections--;
        if (error is RuntimeException) rethrow;
        throw _translator.translate(error);
      }
    }

    final waiter = _ConnectionWaiter();
    _waiters.add(waiter);
    try {
      return await waiter.completer.future.timeout(_config.connectionTimeout);
    } on TimeoutException catch (error) {
      _waiters.remove(waiter);
      throw DataAccessResourceFailureException(
        'Timed out after ${_config.connectionTimeout.inMilliseconds}ms waiting for a Supabase Postgres connection',
        error,
      );
    }
  }

  /// Returns [connection] to a waiter, to the idle set, or to the server.
  ///
  /// A lease that closed with an unfinished transaction is discarded: the
  /// rollback may have left the session in an error state, and handing it to
  /// the next borrower would turn one failure into two.
  void _release(Connection connection, {bool discard = false}) {
    if (_closed || discard || !connection.isOpen) {
      if (_openConnections > 0) _openConnections--;
      unawaited(_discard(connection));
      return;
    }

    while (_waiters.isNotEmpty) {
      final waiter = _waiters.removeAt(0);
      if (!waiter.completer.isCompleted) {
        waiter.completer.complete(connection);
        return;
      }
    }

    _idle.add(connection);
  }

  /// Closes [connection], ignoring a failure because it is already unusable.
  Future<void> _discard(Connection connection) async {
    try {
      await connection.close();
    } on Object {
      // The connection is being discarded; a close failure adds no information.
    }
  }

  /// Opens a connection with the configured endpoint and TLS settings.
  static Future<Connection> _openDefault(SupabaseConfig config) {
    return Connection.open(
      Endpoint(
        host: config.host.trim(),
        port: config.port,
        database: config.database.trim(),
        username: config.username.trim(),
        password: config.password.isEmpty ? null : config.password,
      ),
      settings: ConnectionSettings(
        sslMode: config.ssl ? SslMode.require : SslMode.disable,
        applicationName: 'jetleaf_data_supabase',
        connectTimeout: config.connectionTimeout,
      ),
    );
  }
}

/// {@template jetleaf_supabase_connection_waiter}
/// One queued checkout: a completer that receives the next free connection.
///
/// It is created, queued and completed inside
/// `SupabasePostgresConnectionFactory`; the completer is completed with an
/// error if the factory closes first.
/// {@endtemplate}
final class _ConnectionWaiter {
  /// {@template jetleaf_supabase_connection_waiter_completer}
  /// Delivers the leased connection, or the failure that ended the wait.
  /// {@endtemplate}
  final Completer<Connection> completer = Completer<Connection>();
}
