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

import './mysql_connection_config.dart';
import './mysql_database_client.dart';

/// {@template jetleaf_mysql_connection_pool_factory}
/// [ConnectionPoolFactory] for MySQL data sources.
///
/// It builds the framework's [DefaultConnectionPool], either around a caller's
/// client factory through [create] or around a [MySqlConnectionConfig] through
/// [createFor]. The latter wires a [MySqlDatabaseClient] per connection and
/// takes the pool policy from the configuration, which is the convenient path
/// for an application that has one MySQL data source.
///
/// The factory holds only a default [PoolConfiguration]; each [create] and
/// [createFor] call returns an independent pool that the caller owns and must
/// close.
///
/// ### Usage Example
/// ```dart
/// const factory = MySqlConnectionPoolFactory();
/// final pool = factory.createFor(config);
/// final connection = await pool.getConnection();
/// try {
///   await connection.query('SELECT 1');
/// } finally {
///   await connection.close();
/// }
/// await pool.close();
/// ```
///
/// ### See Also
/// - [ConnectionPoolFactory]
/// - [ConnectionPool]
/// - [PoolConfiguration]
/// {@endtemplate}
final class MySqlConnectionPoolFactory implements ConnectionPoolFactory {
  /// {@template jetleaf_mysql_connection_pool_factory_class}
  /// Reflective [Class] handle for [MySqlConnectionPoolFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; registries use it to identify the factory without
  /// mirrors.
  /// {@endtemplate}
  static final Class<MySqlConnectionPoolFactory> CLASS =
      Class<MySqlConnectionPoolFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_mysql_connection_pool_factory_default_configuration}
  /// Policy used by [create] when the caller omits one.
  ///
  /// Defaults to `const PoolConfiguration()` and can be replaced per factory
  /// instance through the constructor.
  /// {@endtemplate}
  final PoolConfiguration _defaultConfiguration;

  /// {@template jetleaf_mysql_connection_pool_factory_constructor}
  /// Creates a pool factory.
  ///
  /// ### Parameters
  /// - [configuration]: the policy used when a create call omits one.
  ///   Defaults to `const PoolConfiguration()`.
  /// {@endtemplate}
  const MySqlConnectionPoolFactory({
    PoolConfiguration configuration = const PoolConfiguration(),
  }) : _defaultConfiguration = configuration;

  @override
  ConnectionPool create({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  }) => DefaultConnectionPool(
    clientFactory: clientFactory,
    configuration: configuration ?? _defaultConfiguration,
  );

  /// {@template jetleaf_mysql_connection_pool_factory_create_for}
  /// Creates a pool for a MySQL data source described by [config].
  ///
  /// Each physical connection is a fresh [MySqlDatabaseClient] opened from
  /// [config], and the pool policy comes from [configuration] or, when omitted,
  /// from [MySqlConnectionConfig.getPoolConfiguration].
  ///
  /// ### Parameters
  /// - [config]: the connection settings.
  /// - [configuration]: an explicit pool policy, overriding the one embedded in
  ///   [config].
  /// - [translator]: the error translator handed to each client. Defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  ///
  /// ### Returns
  /// A new, open [ConnectionPool]; the caller owns it.
  /// {@endtemplate}
  ConnectionPool createFor(
    MySqlConnectionConfig config, {
    PoolConfiguration? configuration,
    DatabaseExceptionTranslator translator = const DefaultDatabaseExceptionTranslator(),
  }) => DefaultConnectionPool(
    clientFactory: () => MySqlDatabaseClient.connect(config, translator: translator),
    configuration: configuration ?? config.getPoolConfiguration(),
  );
}
