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

import './abstract_connection_pool.dart';

/// {@template jetleaf_default_connection_pool}
/// Default [AbstractConnectionPool] implementation registered by the
/// framework. It adds no behavior; the algorithm lives in the abstract base.
///
/// ### Lifecycle & Contention Semantics
/// 1. Reuses validated idle connections in LIFO order.
/// 2. Opens new physical connections lazily up to [getMaxConnections].
/// 3. Queues callers in FIFO order when at capacity, timing out after
///    `PoolConfiguration.getConnectionTimeout()` with a
///    `CannotGetDatabaseConnectionException`.
/// 4. Evicts idle connections past the idle timeout and retires physical
///    connections past their maximum lifetime.
/// 5. Reports leases held past `leak-detection-threshold`.
/// 6. Implements `DisposablePod` so the pool drains and closes cleanly when
///    the `ApplicationContext` shuts down.
///
/// ### See Also
/// - [AbstractConnectionPool]
/// - `ConnectionPool`
/// {@endtemplate}
final class DefaultConnectionPool extends AbstractConnectionPool {
  /// {@template jetleaf_default_connection_pool_class}
  /// Reflective [Class] handle for [DefaultConnectionPool].
  ///
  /// A [Class] is a materialized type descriptor used by the pod and
  /// reflection registries to look the type up by name at runtime. This handle
  /// has no instance and belongs to the data package.
  /// {@endtemplate}
  static final Class<DefaultConnectionPool> CLASS = Class<DefaultConnectionPool>(null, PackageNames.DATA);

  /// {@template jetleaf_default_connection_pool_constructor}
  /// Creates the default pool.
  ///
  /// ### Parameters
  /// - [clientFactory]: opens one physical `DatabaseClient` per call. The pool
  ///   invokes it lazily and never for more connections than the configured
  ///   maximum.
  /// - [configuration]: sizing, timeouts and validation. Defaults to
  ///   `const PoolConfiguration()` when omitted.
  /// {@endtemplate}
  DefaultConnectionPool({
    required super.clientFactory,
    super.configuration,
  });
}
