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

import './sqlite_connection_config.dart';
import './sqlite_database_client.dart';

/// {@template jetleaf_sqlite_connection_factory}
/// [ConnectionFactory] that hands out leases over SQLite connections.
///
/// The factory behaves differently for the two kinds of database:
///
/// - **In-memory** (default) - SQLite creates a *separate* database for every
///   `openInMemory` call, so the factory opens one shared
///   [SqliteDatabaseClient] and leases it repeatedly. Closing a lease resets
///   its session state but never disposes the shared handle; [close] does that
///   once. Set [SqliteConnectionConfig.shouldReuseInMemoryConnection] to opt
///   out, at the cost of leases that cannot see each other's data.
/// - **File-backed** - every lease gets its own [SqliteDatabaseClient] and
///   closing the lease disposes it, so up to
///   [SqliteConnectionConfig.getMaxConnections] can run at once.
///
/// Leases are tracked so that [close] can force-close the ones still checked
/// out before releasing the shared handle.
///
/// ### Usage Example
/// ```dart
/// final factory = SqliteConnectionFactory(SqliteConnectionConfig.inMemory());
/// final connection = await factory.getConnection();
/// try {
///   await connection.execute('CREATE TABLE t (id INTEGER PRIMARY KEY)');
/// } finally {
///   await connection.close();
/// }
/// await factory.close();
/// ```
///
/// ### Contract and invariants
/// - [getConnection] after [close] throws
///   [CannotGetDatabaseConnectionException].
/// - A lease never disposes a handle the factory still owns.
/// - [close] is idempotent.
///
/// ### See Also
/// - [SqliteConnectionConfig]
/// - [SqliteConnectionPoolFactory]
/// - `ConnectionFactory`
/// {@endtemplate}
final class SqliteConnectionFactory implements ConnectionFactory {
  /// {@template jetleaf_sqlite_connection_factory_class}
  /// Reflective [Class] handle for [SqliteConnectionFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped to
  /// [PackageNames.DATA]; the container uses it to identify this factory
  /// without mirrors.
  /// {@endtemplate}
  static final Class<SqliteConnectionFactory> CLASS = Class<SqliteConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_sqlite_connection_factory_config}
  /// Configuration shared by every connection this factory opens.
  /// {@endtemplate}
  final SqliteConnectionConfig _config;

  /// {@template jetleaf_sqlite_connection_factory_shared}
  /// The single handle used for a shared in-memory database.
  ///
  /// It is created lazily on the first checkout and disposed by [close]. For a
  /// file-backed configuration it stays `null`.
  /// {@endtemplate}
  SqliteDatabaseClient? _shared;

  /// {@template jetleaf_sqlite_connection_factory_leases}
  /// Leases still checked out, so [close] can force-close them.
  /// {@endtemplate}
  final Set<PooledConnection> _leases = <PooledConnection>{};

  /// {@template jetleaf_sqlite_connection_factory_closed}
  /// Whether [close] has run; guards [getConnection].
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_sqlite_connection_factory_constructor}
  /// Creates a factory for [config].
  ///
  /// ### Parameters
  /// - [config]: how to open connections and how many to allow. Defaults to an
  ///   in-memory configuration with one shared connection.
  /// {@endtemplate}
  SqliteConnectionFactory([SqliteConnectionConfig? config])
      : _config = config ?? SqliteConnectionConfig.inMemory();

  /// {@template jetleaf_sqlite_connection_factory_get_configuration}
  /// Returns the configuration this factory opens connections with.
  /// {@endtemplate}
  SqliteConnectionConfig getConfiguration() => _config;

  /// {@template jetleaf_sqlite_connection_factory_shares_single_connection}
  /// Reports whether every lease will share one in-memory handle.
  ///
  /// ### Returns
  /// `true` when the database is in-memory and reuse is enabled.
  /// {@endtemplate}
  bool sharesSingleConnection() => _config.isInMemory() && _config.shouldReuseInMemoryConnection();

  @override
  Future<PooledConnection> getConnection() async {
    if (_closed) {
      throw CannotGetDatabaseConnectionException('SqliteConnectionFactory has been closed');
    }

    if (sharesSingleConnection()) {
      final shared = _shared ??= SqliteDatabaseClient.open(_config);
      return _track(
        PooledConnection(
          shared,
          onClose: (lease, _) => _untrack(lease),
        ),
      );
    }

    final client = SqliteDatabaseClient.open(_config);
    return _track(
      PooledConnection(
        client,
        onClose: (lease, _) async {
          _untrack(lease);
          await client.close();
        },
      ),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;

    for (final lease in _leases.toList()) {
      try {
        await lease.close();
      } on Object {
        // Force-close is best effort; the shared handle is released below.
      }
    }
    _leases.clear();

    final shared = _shared;
    _shared = null;
    if (shared != null) {
      await shared.close();
    }
  }

  @override
  int? getMaxConnections() => sharesSingleConnection() ? 1 : _config.getMaxConnections();

  /// {@template jetleaf_sqlite_connection_factory_track}
  /// Records a lease so [close] can force-close it later.
  ///
  /// ### Parameters
  /// - [lease]: the lease just created.
  ///
  /// ### Returns
  /// The same lease, for a fluent one-liner in [getConnection].
  /// {@endtemplate}
  PooledConnection _track(PooledConnection lease) {
    _leases.add(lease);
    return lease;
  }

  /// {@template jetleaf_sqlite_connection_factory_untrack}
  /// Forgets a lease that has been returned.
  ///
  /// ### Parameters
  /// - [lease]: the lease being closed.
  /// {@endtemplate}
  void _untrack(PooledConnection lease) => _leases.remove(lease);
}
