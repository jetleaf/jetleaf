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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_core/pod.dart';

import '../../exception/resource_exception.dart';
import './connection_pool.dart';
import '../client/database_client.dart';
import '../client/pooled_connection.dart';

/// {@template jetleaf_abstract_connection_pool}
/// Shared bounded-pool algorithm: capacity reservation, FIFO waiter queueing
/// with cancellation, idle/lifetime eviction, validation, leak reporting,
/// minimum-idle maintenance, and graceful shutdown.
///
/// Subclasses supply the client factory through the constructor, following the
/// `AbstractPodFactory` pattern.
/// {@endtemplate}
abstract class AbstractConnectionPool with EqualsAndHashCode implements ConfigurableConnectionPool, DisposablePod {
  /// Reflective [Class] handle for [AbstractConnectionPool].
  static final Class<AbstractConnectionPool> CLASS = Class<AbstractConnectionPool>(null, PackageNames.DATA);

  final Future<DatabaseClient> Function() _clientFactory;
  PoolConfiguration _configuration;

  final List<_PoolEntry> _idle = [];
  final Map<PooledConnection, _Lease> _active = {};
  final List<_Waiter> _waiters = [];

  /// Connections currently being opened (reserved capacity).
  int _pending = 0;
  bool _closed = false;
  Completer<void>? _drained;

  final Log _logger = LogFactory.getLog('connectionPool');

  /// {@macro jetleaf_abstract_connection_pool}
  AbstractConnectionPool({
    required Future<DatabaseClient> Function() clientFactory,
    PoolConfiguration? configuration,
  })  : _clientFactory = clientFactory,
        _configuration = configuration ?? const PoolConfiguration();

  @override
  String getPackageName() => PackageNames.DATA;

  @override
  PoolConfiguration getConfiguration() => _configuration;

  @override
  void setConfiguration(PoolConfiguration configuration) => _configuration = configuration;

  @override
  void setMaxConnections(int maxConnections) => _configuration = _configuration.copyWith(maxConnections: maxConnections);

  @override
  void setConnectionTimeout(Duration timeout) => _configuration = _configuration.copyWith(connectionTimeout: timeout);

  @override
  void setValidateOnCheckout(bool validateOnCheckout) => _configuration = _configuration.copyWith(validateOnCheckout: validateOnCheckout);

  @override
  int getMaxConnections() => _configuration.getMaxConnections();

  @override
  int getActiveCount() => _active.length;

  @override
  int getIdleCount() => _idle.length;

  @override
  int getLiveCount() => _active.length + _idle.length;

  @override
  bool isClosed() => _closed;

  /// Connections counted against capacity: leased, idle, and being opened.
  int get _capacityInUse => _active.length + _idle.length + _pending;

  @override
  Future<PooledConnection> getConnection() async {
    _checkClosed();
    _detectLeaks();
    await _evictIdle();

    // 1. Reuse a validated idle connection.
    while (_idle.isNotEmpty) {
      final entry = _idle.removeLast();
      _pending++;
      try {
        if (!entry.isExpired(_configuration) && (!_configuration.shouldValidateOnCheckout() || await _validateEntry(entry))) {
          return _lease(entry);
        }
      } finally {
        _pending--;
      }
      await _destroyEntry(entry);
    }

    // 2. Open a new physical connection, reserving capacity synchronously.
    if (_capacityInUse < getMaxConnections()) {
      _pending++;
      try {
        return _lease(await _openEntry());
      } finally {
        _pending--;
      }
    }

    // 3. Wait for a lease to be released.
    return _awaitRelease();
  }

  Future<_PoolEntry> _openEntry() async => _PoolEntry(await _clientFactory());

  PooledConnection _lease(_PoolEntry entry) {
    late PooledConnection connection;
    connection = PooledConnection(
      entry.client,
      onClose: (lease, _) async {
        _active.remove(lease);
        await _releaseEntry(entry);
        _signalDrained();
      },
    );

    _active[connection] = _Lease(connection, DateTime.now(), StackTrace.current);
    return connection;
  }

  Future<PooledConnection> _awaitRelease() {
    final waiter = _Waiter();
    _waiters.add(waiter);

    final timeout = _configuration.getConnectionTimeout();
    final timer = Timer(timeout, () {
      waiter.cancel();
      _waiters.remove(waiter);
      if (!waiter.completer.isCompleted) {
        waiter.completer.completeError(
          CannotGetDatabaseConnectionException('Timed out after ${timeout.inSeconds}s waiting for a database connection'),
        );
      }
    });

    return waiter.completer.future.whenComplete(timer.cancel);
  }

  Future<void> _releaseEntry(_PoolEntry entry) async {
    while (_waiters.isNotEmpty) {
      final waiter = _waiters.removeAt(0);
      if (waiter.isCancelled || waiter.completer.isCompleted) continue;

      waiter.completer.complete(_lease(entry));
      return;
    }

    if (_closed) {
      await _destroyEntry(entry);
      return;
    }

    entry.lastReturned = DateTime.now();
    _idle.add(entry);
  }

  Future<bool> _validateEntry(_PoolEntry entry) async {
    if (entry.retired) return false;
    try {
      return await entry.client.isValid(_configuration.getValidationQuery());
    } on Object {
      return false;
    }
  }

  Future<void> _evictIdle() async {
    if (_idle.isEmpty) return;

    final expired = _idle.where((entry) => entry.isExpired(_configuration)).toList(growable: false);
    for (final entry in expired) {
      if (_idle.remove(entry)) {
        await _destroyEntry(entry);
      }
    }
  }

  Future<void> _ensureMinIdle() async {
    while (!_closed && _idle.length < _configuration.getMinIdle() && _capacityInUse < getMaxConnections()) {
      _pending++;
      try {
        _idle.add(await _openEntry());
      } on Object catch (error) {
        _logger.warn('Could not open an idle connection: $error');
        break;
      } finally {
        _pending--;
      }
    }
  }

  Future<void> _destroyEntry(_PoolEntry entry) async {
    entry.retired = true;
    try {
      await entry.client.close();
    } on Object {
      // Best-effort close.
    }
  }

  void _checkClosed() {
    if (_closed) {
      throw CannotGetDatabaseConnectionException('Connection pool has been closed');
    }
  }

  /// Returns active leases that exceeded the leak-detection threshold.
  List<PooledConnection> getLeakedConnections() {
    final threshold = _configuration.getLeakDetectionThreshold();
    if (threshold <= Duration.zero) return const [];

    final now = DateTime.now();
    return _active.entries
      .where((entry) => now.difference(entry.value.leasedAt) > threshold)
      .map((entry) => entry.key)
      .toList(growable: false);
  }

  void _detectLeaks() {
    for (final connection in getLeakedConnections()) {
      final lease = _active[connection];
      if (lease == null) continue;
      _logger.warn(
        'Possible connection leak: $connection has been leased for '
        '${DateTime.now().difference(lease.leasedAt)} '
        '(threshold ${_configuration.getLeakDetectionThreshold()}). Lease origin:\n${lease.stackTrace}',
      );
    }
  }

  void _signalDrained() {
    final drained = _drained;
    if (drained != null && _active.isEmpty && !drained.isCompleted) {
      drained.complete();
    }
  }

  @override
  Future<bool> validate() async {
    if (_closed) return false;
    await _evictIdle();

    var healthy = true;
    for (final entry in List<_PoolEntry>.of(_idle)) {
      if (await _validateEntry(entry)) continue;
      healthy = false;
      if (_idle.remove(entry)) {
        await _destroyEntry(entry);
      }
    }

    await _ensureMinIdle();
    return healthy;
  }

  /// Closes the pool immediately, force-closing active leases.
  @override
  Future<void> close() => _shutdown();

  /// Closes the pool after giving active leases [drainTimeout] to be returned.
  ///
  /// Leases still held when the timeout elapses are force-closed.
  Future<void> closeGracefully([Duration drainTimeout = const Duration(seconds: 5)]) =>
      _shutdown(drainTimeout: drainTimeout);

  Future<void> _shutdown({Duration? drainTimeout}) async {
    if (_closed) return;
    _closed = true;

    for (final waiter in _waiters) {
      if (!waiter.completer.isCompleted) {
        waiter.completer.completeError(CannotGetDatabaseConnectionException('Connection pool has been closed'));
      }
    }
    _waiters.clear();

    for (final entry in List<_PoolEntry>.of(_idle)) {
      await _destroyEntry(entry);
    }
    _idle.clear();

    if (drainTimeout != null && _active.isNotEmpty) {
      _drained = Completer<void>();
      await _drained!.future.timeout(drainTimeout, onTimeout: () {});
    }

    for (final connection in _active.keys.toList()) {
      try {
        await connection.close();
      } on Object {
        // Ignore broken lease during shutdown.
      }
    }
    _active.clear();
    _drained = null;
  }

  @override
  Future<void> onDestroy() => close();

  @override
  List<Object?> equalizedProperties() => [_configuration, _closed, runtimeType];
}

final class _PoolEntry {
  final DatabaseClient client;
  final DateTime createdAt;
  DateTime lastReturned;
  bool retired = false;

  _PoolEntry(this.client)
      : createdAt = DateTime.now(),
        lastReturned = DateTime.now();

  bool isExpired(PoolConfiguration configuration) {
    if (retired) return true;

    final now = DateTime.now();
    final maxLifetime = configuration.getMaxLifetime();
    if (maxLifetime > Duration.zero && now.difference(createdAt) > maxLifetime) {
      return true;
    }

    final idleTimeout = configuration.getIdleTimeout();
    if (idleTimeout > Duration.zero && now.difference(lastReturned) > idleTimeout) {
      return true;
    }

    return false;
  }
}

final class _Lease {
  final PooledConnection connection;
  final DateTime leasedAt;
  final StackTrace stackTrace;

  const _Lease(this.connection, this.leasedAt, this.stackTrace);
}

final class _Waiter {
  final Completer<PooledConnection> completer = Completer<PooledConnection>();
  bool isCancelled = false;

  void cancel() => isCancelled = true;
}
