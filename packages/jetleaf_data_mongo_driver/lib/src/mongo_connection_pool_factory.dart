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

import './mongo_connection_config.dart';

/// {@template jetleaf_mongo_driver_connection_pool_factory}
/// [ConnectionPoolFactory] that builds MongoDB-aware connection pools.
///
/// It creates a [DefaultConnectionPool] from the supplied client factory. When
/// no explicit [PoolConfiguration] is passed, it derives one from the optional
/// [MongoConnectionConfig]: the configured pool size becomes
/// `maxConnections` and the connect timeout becomes `connectionTimeout`. This
/// keeps a single configuration value authoritative for both the driver and
/// the pool around it.
///
/// The factory itself holds no connections. Every [create] call returns an
/// independent pool that the caller owns and must close.
///
/// ### See Also
/// - [ConnectionPoolFactory]
/// - [DefaultConnectionPool]
/// - [MongoConnectionConfig]
/// {@endtemplate}
final class MongoConnectionPoolFactory implements ConnectionPoolFactory {
  /// {@template jetleaf_mongo_driver_connection_pool_factory_class}
  /// Reflective [Class] handle for [MongoConnectionPoolFactory].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, carrying
  /// [PackageNames.DATA] so the container and reflection utilities can find
  /// the type by name.
  /// {@endtemplate}
  static final Class<MongoConnectionPoolFactory> CLASS = Class<MongoConnectionPoolFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_driver_connection_pool_factory_config}
  /// Optional MongoDB settings used to seed a pool configuration.
  ///
  /// When `null`, [create] falls back to `const PoolConfiguration()` unless
  /// the caller supplies one.
  /// {@endtemplate}
  final MongoConnectionConfig? _config;

  /// {@template jetleaf_mongo_driver_connection_pool_factory_constructor}
  /// Creates a pool factory.
  ///
  /// ### Parameters
  /// - [config]: optional MongoDB settings. Its pool size and connect timeout
  ///   become the defaults of every pool created without an explicit
  ///   `PoolConfiguration`.
  /// {@endtemplate}
  const MongoConnectionPoolFactory({MongoConnectionConfig? config}) : _config = config;

  @override
  ConnectionPool create({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  }) {
    final config = _config;
    final effective = configuration ?? (config == null
      ? const PoolConfiguration()
      : PoolConfiguration(
          maxConnections: config.getPoolSize(),
          connectionTimeout: config.getConnectTimeout(),
        ));

    return DefaultConnectionPool(
      clientFactory: clientFactory,
      configuration: effective,
    );
  }
}
