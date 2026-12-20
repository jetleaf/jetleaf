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
/// It separates "how a pool is built" from "which pool is used": the data
/// auto-configuration registers one implementation as a pod, so an application
/// can swap the pool implementation while keeping the standard configuration
/// path. The factory itself holds no connections; each [create] call returns an
/// independent pool that the caller owns and must close.
///
/// ### See Also
/// - [ConnectionPool]
/// - [DefaultConnectionPoolFactory]
/// {@endtemplate}
abstract interface class ConnectionPoolFactory {
  /// {@template jetleaf_connection_pool_factory_class}
  /// Reflective [Class] handle for [ConnectionPoolFactory].
  ///
  /// A [Class] is a materialized type descriptor used by the pod and
  /// reflection registries to look the type up by name at runtime. This handle
  /// has no instance and belongs to the data package.
  /// {@endtemplate}
  static final Class<ConnectionPoolFactory> CLASS = Class<ConnectionPoolFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_connection_pool_factory_create}
  /// Creates a pool for [clientFactory].
  ///
  /// The factory does not connect eagerly: the pool opens physical connections
  /// on first checkout and keeps them until they are evicted or closed.
  ///
  /// ### Parameters
  /// - [clientFactory]: opens one physical [DatabaseClient]. It is called
  ///   whenever the pool needs a new connection, so it must not return a
  ///   shared client.
  /// - [configuration]: sizing, timeouts and validation settings. When
  ///   omitted, the pool uses the defaults of [PoolConfiguration].
  ///
  /// ### Returns
  /// A new, open pool. The caller owns it and is responsible for closing it.
  ///
  /// ### See Also
  /// - [ConnectionPool]
  /// - [PoolConfiguration]
  /// {@endtemplate}
  ConnectionPool create({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  });
}

/// {@template jetleaf_default_connection_pool_factory}
/// Default [ConnectionPoolFactory] producing [DefaultConnectionPool].
///
/// It is stateless and `const`, and the data auto-configuration registers it
/// as a pod, so application code normally injects a `ConnectionPoolFactory`
/// rather than constructing this type. Every [create] call returns an
/// independent pool, never a shared one.
///
/// ### See Also
/// - [ConnectionPoolFactory]
/// - [DefaultConnectionPool]
/// {@endtemplate}
final class DefaultConnectionPoolFactory implements ConnectionPoolFactory {
  /// {@template jetleaf_default_connection_pool_factory_class}
  /// Reflective [Class] handle for [DefaultConnectionPoolFactory].
  ///
  /// A [Class] is a materialized type descriptor used by the pod and
  /// reflection registries to look the type up by name at runtime. This handle
  /// has no instance and belongs to the data package.
  /// {@endtemplate}
  static final Class<DefaultConnectionPoolFactory> CLASS = Class<DefaultConnectionPoolFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_default_connection_pool_factory_constructor}
  /// Creates the stateless default factory.
  ///
  /// The constructor takes no arguments and allocates nothing, so the factory
  /// is usable as a `const` value shared by the pod container.
  /// {@endtemplate}
  const DefaultConnectionPoolFactory();

  @override
  ConnectionPool create({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  }) => DefaultConnectionPool(clientFactory: clientFactory, configuration: configuration);
}
