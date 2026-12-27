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

import '../client/pooled_connection.dart';

/// {@template jetleaf_connection_factory}
/// Contract for acquiring [PooledConnection] instances on demand.
///
/// It is the narrowest seam between Jetleaf Data and a physical database:
/// callers ask for a connection, use it, close it, and eventually close the
/// factory. `ConnectionPool` is a richer factory that adds sizing,
/// introspection and validation, so code written against this interface works
/// against a pool as well.
///
/// Implementations are shared and long-lived. They own the physical
/// connections and their lifecycle; a caller only owns the lease it receives.
///
/// ### Contract and invariants
/// - Every connection returned by [getConnection] must be closed by the
///   caller. The factory reclaims the underlying connection only when the
///   lease is closed.
/// - When the pool is exhausted, callers wait up to the configured timeout and
///   then fail with a connection-acquisition error.
/// - After [close], [getConnection] is expected to fail.
///
/// ### See Also
/// - `ConnectionPool`
/// - [PooledConnection]
/// {@endtemplate}
abstract interface class ConnectionFactory {
  /// {@template jetleaf_connection_factory_class}
  /// Reflective [Class] handle for [ConnectionFactory].
  ///
  /// A [Class] is a materialized type descriptor: it carries the runtime type,
  /// an optional instance and the package name. The pod and reflection
  /// registries index types by such handles so a type can be looked up by name
  /// at runtime. This handle has no instance and belongs to the data package.
  /// {@endtemplate}
  static final Class<ConnectionFactory> CLASS = Class<ConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_connection_factory_get_connection}
  /// Acquires a [PooledConnection], waiting up to the configured timeout when
  /// the underlying pool is at capacity.
  ///
  /// The returned lease forwards database operations to a physical client;
  /// closing it returns the connection to the pool instead of physically
  /// closing it. A factory reuses a validated idle connection when one is
  /// available, opens a new one while capacity remains, and otherwise queues
  /// the caller.
  ///
  /// ### Returns
  /// An open lease. It is never idle: it is either a reused, validated
  /// connection or a freshly opened one.
  ///
  /// ### Throws
  /// A connection-acquisition exception when the factory has been closed or
  /// the wait exceeds the configured connection timeout.
  ///
  /// ### Example
  /// ```dart
  /// final connection = await factory.getConnection();
  /// try {
  ///   final result = await connection.query('SELECT 1');
  /// } finally {
  ///   await connection.close();
  /// }
  /// ```
  ///
  /// ### See Also
  /// - [PooledConnection]
  /// - [close]
  /// {@endtemplate}
  Future<PooledConnection> getConnection();

  /// {@template jetleaf_connection_factory_close}
  /// Closes this factory and releases all underlying connections.
  ///
  /// Closing is terminal: idle connections are destroyed, callers waiting for
  /// a lease fail, and leases still checked out are force-closed. Call it from
  /// the owning pod's destroy hook, not after every query.
  ///
  /// ### Returns
  /// A future that completes once the connections have been released.
  ///
  /// ### See Also
  /// - [getConnection]
  /// {@endtemplate}
  Future<void> close();

  /// {@template jetleaf_connection_factory_get_max_connections}
  /// Returns the maximum number of connections this factory will open, or
  /// `null` if unbounded.
  ///
  /// The value is a ceiling, not a reservation: connections are opened lazily
  /// as demand grows. Callers use it to size batches or decide whether waiting
  /// for a connection is worthwhile. `ConnectionPool` narrows the return type
  /// to a non-null `int` because a pool is always bounded.
  ///
  /// ### Returns
  /// The configured cap, or `null` when the implementation imposes none.
  /// {@endtemplate}
  int? getMaxConnections();
}