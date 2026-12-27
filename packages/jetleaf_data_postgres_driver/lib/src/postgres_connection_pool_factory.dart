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

/// {@template jetleaf_postgres_connection_pool_factory}
/// [ConnectionPoolFactory] that builds [DefaultConnectionPool]s for PostgreSQL.
///
/// It is the pooling counterpart of `PostgresConnectionFactory`: instead of
/// opening a connection per lease, the created pool reuses a bounded set of
/// physical connections. The factory can hold a [PostgresConnectionConfig] so
/// that callers which do not pass a [PoolConfiguration] still get the sizing
/// and timeouts declared in the driver configuration.
///
/// ### Contract and invariants
/// - [create] always returns a new, independent pool that the caller owns and
///   must close.
/// - An explicit [PoolConfiguration] wins over the one derived from the held
///   configuration.
///
/// ### See Also
/// - [ConnectionPoolFactory]
/// - `PostgresConnectionFactory`
/// {@endtemplate}
final class PostgresConnectionPoolFactory implements ConnectionPoolFactory {
  /// {@template jetleaf_postgres_connection_pool_factory_class}
  /// Reflective [Class] handle for [PostgresConnectionPoolFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA] like the rest of the data family.
  ///
  /// ### See Also
  /// - [PostgresConnectionPoolFactory]
  /// {@endtemplate}
  static final Class<PostgresConnectionPoolFactory> CLASS = Class<PostgresConnectionPoolFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_connection_pool_factory_config_field}
  /// Optional configuration supplying default pool settings. Read through
  /// [getConfig].
  /// {@endtemplate}
  final PostgresConnectionConfig? _config;

  /// {@template jetleaf_postgres_connection_pool_factory_constructor}
  /// Creates a pool factory, optionally bound to [config].
  ///
  /// ### Parameters
  /// - [config]: when supplied, its pool settings are the defaults of every
  ///   [create] call that does not pass a configuration; `null` keeps the
  ///   framework defaults.
  /// {@endtemplate}
  const PostgresConnectionPoolFactory([this._config]);

  /// {@template jetleaf_postgres_connection_pool_factory_get_config}
  /// Returns the configuration used for pool defaults.
  ///
  /// ### Returns
  /// The value passed to the constructor, or `null`.
  /// {@endtemplate}
  PostgresConnectionConfig? getConfig() => _config;

  @override
  ConnectionPool create({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  }) => DefaultConnectionPool(
    clientFactory: clientFactory,
    configuration: configuration ?? _config?.toPoolConfiguration() ?? const PoolConfiguration(),
  );
}
