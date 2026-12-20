// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import './connection_pool.dart';
import '../client/database_client.dart';
import './default_connection_pool.dart';

/// {@template jetleaf_connection_pool_factory}
/// Creates [ConnectionPool]s from a client factory.
///
/// The factory is a pod, so applications can replace the pool implementation
/// while keeping the standard configuration path.
/// {@endtemplate}
abstract interface class ConnectionPoolFactory {
  /// Reflective [Class] handle for [ConnectionPoolFactory].
  static final Class<ConnectionPoolFactory> CLASS = Class<ConnectionPoolFactory>(null, PackageNames.DATA);

  /// Creates a pool for [clientFactory].
  ConnectionPool create({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  });
}

/// {@template jetleaf_default_connection_pool_factory}
/// Default [ConnectionPoolFactory] producing [DefaultConnectionPool].
/// {@endtemplate}
final class DefaultConnectionPoolFactory implements ConnectionPoolFactory {
  /// Reflective [Class] handle for [DefaultConnectionPoolFactory].
  static final Class<DefaultConnectionPoolFactory> CLASS = Class<DefaultConnectionPoolFactory>(null, PackageNames.DATA);

  /// {@macro jetleaf_default_connection_pool_factory}
  const DefaultConnectionPoolFactory();

  @override
  ConnectionPool create({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  }) => DefaultConnectionPool(clientFactory: clientFactory, configuration: configuration);
}
