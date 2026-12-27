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
import './postgres_database_client.dart';
import './postgres_session.dart';

/// {@template jetleaf_postgres_connection_factory}
/// [ConnectionFactory] that leases fresh PostgreSQL connections.
///
/// Every [getConnection] call opens a new [PostgresDatabaseClient] and wraps it
/// in a [PooledConnection], so the caller gets the usual lease semantics -
/// operations are checked against the lease being open, and closing it returns
/// the connection - even though no pool sits underneath. Use
/// `PostgresConnectionPoolFactory` when connections should be reused.
///
/// ### Contract and invariants
/// - Each lease owns its own physical connection; closing the lease closes it.
/// - [getConnection] connects eagerly, so a connection failure is reported at
///   checkout instead of on the first statement.
/// - After [close], [getConnection] throws [IllegalStateException].
///
/// ### See Also
/// - [ConnectionFactory]
/// - `PostgresConnectionPoolFactory`
/// {@endtemplate}
final class PostgresConnectionFactory implements ConnectionFactory {
  /// {@template jetleaf_postgres_connection_factory_class}
  /// Reflective [Class] handle for [PostgresConnectionFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA] like the rest of the data family.
  ///
  /// ### See Also
  /// - [PostgresConnectionFactory]
  /// {@endtemplate}
  static final Class<PostgresConnectionFactory> CLASS = Class<PostgresConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_connection_factory_config_field}
  /// Endpoint and pool settings. Read through [getConfig].
  /// {@endtemplate}
  final PostgresConnectionConfig _config;

  /// {@template jetleaf_postgres_connection_factory_opener_field}
  /// Opens the session of each new client.
  /// {@endtemplate}
  final PostgresSessionOpener _opener;
  
  /// {@template jetleaf_postgres_connection_factory_closed_field}
  /// Whether the factory has been closed.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_postgres_connection_factory_constructor}
  /// Creates a factory for [config].
  ///
  /// ### Parameters
  /// - [config]: endpoint, credentials and timeouts.
  /// - [opener]: opens the underlying session. Defaults to the real
  ///   PostgreSQL opener; supply a fake to test without a server.
  ///
  /// ### See Also
  /// - [getConnection]
  /// {@endtemplate}
  PostgresConnectionFactory(this._config, {PostgresSessionOpener? opener})
      : _opener = opener ?? openPostgresSession;

  /// {@template jetleaf_postgres_connection_factory_get_config}
  /// Returns the configuration used for every connection.
  ///
  /// ### Returns
  /// The value passed to the constructor; never `null`.
  /// {@endtemplate}
  PostgresConnectionConfig getConfig() => _config;

  @override
  Future<PooledConnection> getConnection() async {
    if (_closed) {
      throw IllegalStateException('PostgresConnectionFactory has been closed');
    }
    final client = PostgresDatabaseClient(_config, opener: _opener);
    await client.ensureConnected();
    return PooledConnection(
      client,
      onClose: (lease, _) => lease.getDelegate().close(),
    );
  }

  @override
  Future<void> close() async {
    _closed = true;
  }

  @override
  int? getMaxConnections() => _config.getMaxConnections();
}
