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

import '../realtime/realtime_database_client.dart';
import '../transport/realtime_transport.dart';

/// {@template jetleaf_realtime_connection_factory}
/// A [ConnectionFactory] that leases [RealtimeDatabaseClient]s over one shared
/// [RealtimeTransport].
///
/// The Realtime Database connection is a streaming HTTP/WebSocket channel, not
/// a pooled socket, so the factory hands out independent client views over the
/// same transport. Closing a lease releases the view; [close] closes the
/// transport.
///
/// [getMaxConnections] is advisory: leases are not queued, it only reports the
/// configured ceiling.
///
/// ### Contract and invariants
/// - Every lease returned by [getConnection] must be closed by the caller.
/// - After [close], [getConnection] throws [IllegalStateException].
/// - [close] is idempotent and closes the transport.
///
/// ### Example
/// ```dart
/// final factory = RealtimeConnectionFactory(transport);
/// final connection = await factory.getConnection();
/// await connection.set('presence/ada', {'online': true});
/// await connection.close();
/// await factory.close();
/// ```
///
/// ### See Also
/// - [RealtimeDatabaseClient]
/// - [RealtimeTransport]
/// {@endtemplate}
final class RealtimeConnectionFactory implements ConnectionFactory {
  /// {@template jetleaf_realtime_connection_factory_class}
  /// Reflective [Class] handle for [RealtimeConnectionFactory].
  ///
  /// It identifies the factory type in the runtime registry without mirrors
  /// and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<RealtimeConnectionFactory> CLASS = Class<RealtimeConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_realtime_connection_factory_transport}
  /// The transport shared by every lease.
  ///
  /// It is closed once by [close], never by a lease.
  /// {@endtemplate}
  final RealtimeTransport _transport;

  /// {@template jetleaf_realtime_connection_factory_max_connections}
  /// The advisory maximum number of concurrent leases, or `null` when
  /// unbounded.
  /// {@endtemplate}
  final int? _maxConnections;

  /// {@template jetleaf_realtime_connection_factory_closed}
  /// Whether [close] has run.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_realtime_connection_factory_constructor}
  /// Creates a factory over [transport].
  ///
  /// ### Parameters
  /// - [transport]: the shared Realtime Database transport.
  /// - [maxConnections]: the advisory lease ceiling; `null` means unbounded.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [maxConnections] is not positive.
  /// {@endtemplate}
  RealtimeConnectionFactory(this._transport, {int? maxConnections = 1}) : _maxConnections = maxConnections {
    if (maxConnections != null && maxConnections <= 0) {
      throw IllegalArgumentException('maxConnections must be positive, got $maxConnections');
    }
  }

  @override
  Future<PooledConnection> getConnection() async {
    if (_closed) {
      throw IllegalStateException('This RealtimeConnectionFactory has been closed');
    }
    return PooledConnection(RealtimeDatabaseClient(_transport, ownsTransport: false));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _transport.close();
  }

  @override
  int? getMaxConnections() => _maxConnections;
}
