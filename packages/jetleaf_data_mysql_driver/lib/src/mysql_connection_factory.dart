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
import 'package:jetleaf_data/jetleaf_data.dart' show CannotGetDatabaseConnectionException;

import './mysql_connection_config.dart';
import './mysql_database_client.dart';

/// {@template jetleaf_mysql_connection_factory}
/// [ConnectionFactory] that opens MySQL connections on demand.
///
/// Each [getConnection] call opens a fresh [MySqlDatabaseClient] and returns it
/// inside a [PooledConnection] lease. Closing the lease closes the physical
/// client, so the factory itself keeps no idle connections; wrap it in a
/// `ConnectionPool` when reuse or a connection ceiling is needed.
///
/// The factory tracks the clients it handed out so [close] can release the ones
/// whose leases are still open. It is bounded only by the caller's discipline,
/// which is why [getMaxConnections] reports `null`.
///
/// ### Contract and invariants
/// - Every lease must be closed; that is what closes its physical client.
/// - [close] is idempotent; afterwards [getConnection] throws
///   [CannotGetDatabaseConnectionException].
/// - Closing a lease after the factory closed is safe because the client's
///   close is idempotent.
///
/// ### Usage Example
/// ```dart
/// final factory = MySqlConnectionFactory(config);
/// final connection = await factory.getConnection();
/// try {
///   await connection.query('SELECT 1');
/// } finally {
///   await connection.close();
/// }
/// await factory.close();
/// ```
///
/// ### See Also
/// - [ConnectionFactory]
/// - [PooledConnection]
/// - `MySqlConnectionPoolFactory`
/// {@endtemplate}
final class MySqlConnectionFactory implements ConnectionFactory {
  /// {@template jetleaf_mysql_connection_factory_class}
  /// Reflective [Class] handle for [MySqlConnectionFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; registries use it to identify the factory without
  /// mirrors.
  /// {@endtemplate}
  static final Class<MySqlConnectionFactory> CLASS = Class<MySqlConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_mysql_connection_factory_config}
  /// Settings copied into every connection this factory opens.
  ///
  /// Read by [getConnection]; the factory never mutates it.
  /// {@endtemplate}
  final MySqlConnectionConfig _config;

  /// {@template jetleaf_mysql_connection_factory_translator}
  /// Error translator handed to each client.
  ///
  /// Defaults to [DefaultDatabaseExceptionTranslator]; a driver-specific one
  /// can be injected.
  /// {@endtemplate}
  final DatabaseExceptionTranslator _translator;

  /// {@template jetleaf_mysql_connection_factory_open_clients}
  /// Clients whose leases have not been closed yet.
  ///
  /// [getConnection] adds a client before handing out its lease, the lease's
  /// close callback removes it, and [close] drains whatever remains. It is the
  /// factory's only mutable state.
  /// {@endtemplate}
  final Set<MySqlDatabaseClient> _openClients = {};

  /// {@template jetleaf_mysql_connection_factory_closed}
  /// Whether [close] has run.
  ///
  /// Checked by [getConnection]; once set the factory never opens another
  /// connection.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_mysql_connection_factory_constructor}
  /// Creates a factory for [config].
  ///
  /// It opens nothing until [getConnection] is called.
  ///
  /// ### Parameters
  /// - [config]: the connection settings for every client.
  /// - [translator]: the error translator. Defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  MySqlConnectionFactory(
    this._config, {
    DatabaseExceptionTranslator translator = const DefaultDatabaseExceptionTranslator(),
  }) : _translator = translator;

  @override
  Future<PooledConnection> getConnection() async {
    if (_closed) {
      throw CannotGetDatabaseConnectionException('MySqlConnectionFactory has been closed');
    }

    final client = await MySqlDatabaseClient.connect(
      _config,
      translator: _translator,
    );
    _openClients.add(client);

    return PooledConnection(
      client,
      onClose: (connection, wasInTransaction) async {
        _openClients.remove(client);
        await client.close();
      },
    );
  }

  @override
  int? getMaxConnections() => null;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;

    final clients = List<MySqlDatabaseClient>.of(_openClients);
    _openClients.clear();
    for (final client in clients) {
      await client.close();
    }
  }
}
