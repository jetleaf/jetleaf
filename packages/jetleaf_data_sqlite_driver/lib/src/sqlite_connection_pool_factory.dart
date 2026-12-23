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

/// {@template jetleaf_sqlite_connection_pool_factory}
/// [ConnectionPoolFactory] that builds SQLite-tuned connection pools.
///
/// It is a thin policy layer over `DefaultConnectionPool`: the pooling
/// algorithm lives in the framework, while this factory supplies the defaults
/// that make sense for SQLite. From [SqliteConnectionConfig] it takes the
/// maximum connection count and the warm idle target; it always uses
/// `SELECT 1` as the validation query, which SQLite accepts without a table.
///
/// A shared in-memory database is effectively one connection, so the ceiling
/// is clamped to one in that case; otherwise a pool of `:memory:` handles
/// would be a pool of unrelated databases.
///
/// ### Usage Example
/// ```dart
/// final config = SqliteConnectionConfig.file('/tmp/app.sqlite', maxConnections: 8);
/// final pools = SqliteConnectionPoolFactory(config);
/// final pool = pools.create(
///   clientFactory: () async => SqliteDatabaseClient.open(config),
/// );
/// final connection = await pool.getConnection();
/// await connection.close();
/// await pool.close();
/// ```
///
/// ### See Also
/// - [SqliteConnectionFactory]
/// - [SqliteConnectionConfig]
/// - `ConnectionPoolFactory`
/// {@endtemplate}
final class SqliteConnectionPoolFactory implements ConnectionPoolFactory {
  /// {@template jetleaf_sqlite_connection_pool_factory_class}
  /// Reflective [Class] handle for [SqliteConnectionPoolFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped to
  /// [PackageNames.DATA]; the container uses it to identify this factory
  /// without mirrors.
  /// {@endtemplate}
  static final Class<SqliteConnectionPoolFactory> CLASS = Class<SqliteConnectionPoolFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_sqlite_connection_pool_factory_config}
  /// Configuration that supplies the pool sizing defaults.
  /// {@endtemplate}
  final SqliteConnectionConfig _config;

  /// {@template jetleaf_sqlite_connection_pool_factory_constructor}
  /// Creates a pool factory for [config].
  ///
  /// ### Parameters
  /// - [config]: sizing source. Defaults to an in-memory configuration.
  /// {@endtemplate}
  SqliteConnectionPoolFactory([SqliteConnectionConfig? config])
      : _config = config ?? SqliteConnectionConfig.inMemory();

  /// {@template jetleaf_sqlite_connection_pool_factory_get_configuration}
  /// Returns the configuration that supplies the sizing defaults.
  /// {@endtemplate}
  SqliteConnectionConfig getConfiguration() => _config;

  @override
  ConnectionPool create({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  }) => DefaultConnectionPool(
    clientFactory: clientFactory,
    configuration: configuration ?? _defaultConfiguration(),
  );

  /// {@template jetleaf_sqlite_connection_pool_factory_default_configuration}
  /// Builds the `PoolConfiguration` used when the caller supplies none.
  ///
  /// ### Returns
  /// A configuration with the effective max connections, the configured warm
  /// idle target and `SELECT 1` as the validation query.
  /// {@endtemplate}
  PoolConfiguration _defaultConfiguration() => PoolConfiguration(
    maxConnections: _effectiveMaxConnections(),
    minIdle: _config.getMinIdle(),
    validationQuery: 'SELECT 1',
  );

  /// {@template jetleaf_sqlite_connection_pool_factory_effective_max_connections}
  /// Returns the pool ceiling that actually applies.
  ///
  /// ### Returns
  /// `1` for a shared in-memory database, otherwise
  /// [SqliteConnectionConfig.getMaxConnections].
  /// {@endtemplate}
  int _effectiveMaxConnections() => _config.isInMemory() && _config.shouldReuseInMemoryConnection()
    ? 1
    : _config.getMaxConnections();
}
