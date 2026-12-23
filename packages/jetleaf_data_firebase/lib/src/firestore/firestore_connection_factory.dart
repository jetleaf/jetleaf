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

import '../transport/firestore_transport.dart';
import './firestore_database_client.dart';

/// {@template jetleaf_firestore_connection_factory}
/// A [ConnectionFactory] that leases [FirestoreDatabaseClient]s over one
/// shared [FirestoreTransport].
///
/// Firestore connections are not pooled in the JDBC sense: the transport is a
/// long-lived HTTP client and a `DatabaseClient` is a thin view over it. The
/// factory therefore hands each caller a [PooledConnection] wrapping a fresh
/// client, and closing the lease releases the client without closing the
/// shared transport. [close] is what closes the transport, so the factory -
/// not the lease - owns its lifecycle.
///
/// [getMaxConnections] is advisory: the factory does not queue callers, it only
/// reports the number of concurrent leases the application configured. Use it
/// to size batches, not to expect back-pressure.
///
/// ### Contract and invariants
/// - Every lease returned by [getConnection] must be closed by the caller.
/// - After [close], [getConnection] throws [IllegalStateException].
/// - [close] is idempotent and closes the transport.
///
/// ### Example
/// ```dart
/// final factory = FirestoreConnectionFactory(transport, maxConnections: 4);
/// final connection = await factory.getConnection();
/// try {
///   await connection.insertDocument('users', {'name': 'Ada'});
/// } finally {
///   await connection.close();
/// }
/// await factory.close();
/// ```
///
/// ### See Also
/// - [FirestoreDatabaseClient]
/// - [FirestoreTransport]
/// {@endtemplate}
final class FirestoreConnectionFactory implements ConnectionFactory {
  /// {@template jetleaf_firestore_connection_factory_class}
  /// Reflective [Class] handle for [FirestoreConnectionFactory].
  ///
  /// It identifies the factory type in the runtime registry without mirrors
  /// and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<FirestoreConnectionFactory> CLASS = Class<FirestoreConnectionFactory>(null, PackageNames.DATA);

  /// {@template jetleaf_firestore_connection_factory_transport}
  /// The transport shared by every lease this factory hands out.
  ///
  /// It is never closed by a lease; [close] closes it once.
  /// {@endtemplate}
  final FirestoreTransport _transport;

  /// {@template jetleaf_firestore_connection_factory_max_connections}
  /// The advisory maximum number of concurrent leases, or `null` when
  /// unbounded.
  ///
  /// It is reported by [getMaxConnections] and is not enforced with a queue.
  /// {@endtemplate}
  final int? _maxConnections;

  /// {@template jetleaf_firestore_connection_factory_closed}
  /// Whether [close] has run, making it idempotent and rejecting new leases.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_firestore_connection_factory_constructor}
  /// Creates a factory over [transport].
  ///
  /// ### Parameters
  /// - [transport]: the shared Firestore transport.
  /// - [maxConnections]: the advisory lease ceiling; `null` means unbounded.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [maxConnections] is not positive.
  /// {@endtemplate}
  FirestoreConnectionFactory(this._transport, {int? maxConnections = 1}) : _maxConnections = maxConnections {
    if (maxConnections != null && maxConnections <= 0) {
      throw IllegalArgumentException('maxConnections must be positive, got $maxConnections');
    }
  }

  @override
  Future<PooledConnection> getConnection() async {
    if (_closed) {
      throw IllegalStateException('This FirestoreConnectionFactory has been closed');
    }
    return PooledConnection(FirestoreDatabaseClient(_transport, ownsTransport: false));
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
