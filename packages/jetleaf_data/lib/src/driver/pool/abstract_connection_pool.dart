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
/// Subclasses supply the client factory through the constructor and inherit
/// the whole lifecycle; they do not implement pooling themselves. The base
/// class tracks three kinds of connection - leased, idle and being opened -
/// and all bookkeeping is synchronous around the asynchronous open calls, so
/// the capacity ceiling is never exceeded under concurrency.
///
/// ### Contract and invariants
/// - Leased, idle and pending connections together never exceed
///   [getMaxConnections].
/// - A lease returns its connection to the pool when closed; the underlying
///   client is closed only when it is retired or the pool shuts down.
/// - After [close] or [closeGracefully] the pool is terminal: waiters fail and
///   checkouts throw.
///
/// ### See Also
/// - [ConfigurableConnectionPool]
/// - [PoolConfiguration]
/// {@endtemplate}
abstract class AbstractConnectionPool with EqualsAndHashCode implements ConfigurableConnectionPool, DisposablePod {
  /// {@template jetleaf_abstract_connection_pool_class}
  /// Reflective [Class] handle for [AbstractConnectionPool].
  ///
  /// A [Class] is a materialized type descriptor used by the pod and
  /// reflection registries to look the type up by name at runtime. This handle
  /// has no instance and belongs to the data package.
  /// {@endtemplate}
  static final Class<AbstractConnectionPool> CLASS = Class<AbstractConnectionPool>(null, PackageNames.DATA);

  /// {@template jetleaf_abstract_connection_pool_client_factory}
  /// Opens one physical [DatabaseClient] per call.
  ///
  /// The pool invokes it only after reserving capacity, so it must return a
  /// new, independent client rather than a shared one. The pool closes the
  /// clients it opened when they are retired or the pool shuts down.
  /// {@endtemplate}
  final Future<DatabaseClient> Function() _clientFactory;
  /// {@template jetleaf_abstract_connection_pool_configuration}
  /// Active pool policy, read on every checkout and eviction.
  ///
  /// It is mutable on purpose: [setConfiguration] and the individual setters
  /// replace it in place so a running pool can be retuned. Use
  /// [getConfiguration] to obtain the current value.
  /// {@endtemplate}
  PoolConfiguration _configuration;

  /// {@template jetleaf_abstract_connection_pool_idle}
  /// Idle, fully opened connections available for reuse.
  ///
  /// Entries are taken from the end (LIFO) on checkout and appended when a
  /// lease is released, which keeps recently used connections hot. Expired or
  /// failed entries are destroyed instead of being reused.
  /// {@endtemplate}
  final List<_PoolEntry> _idle = [];
  /// {@template jetleaf_abstract_connection_pool_active}
  /// Leases currently checked out, keyed by the [PooledConnection] handed to
  /// callers.
  ///
  /// Each value records when the lease started and the stack trace at that
  /// moment, which is what leak detection reports. An entry is removed when
  /// the lease is closed.
  /// {@endtemplate}
  final Map<PooledConnection, _Lease> _active = {};
  /// {@template jetleaf_abstract_connection_pool_waiters}
  /// Callers queued because the pool was at capacity.
  ///
  /// The queue is FIFO: a released connection is handed to the oldest live
  /// waiter. Waiters that time out mark themselves cancelled and are skipped,
  /// so the list may briefly hold dead entries.
  /// {@endtemplate}
  final List<_Waiter> _waiters = [];

  /// {@template jetleaf_abstract_connection_pool_pending}
  /// Connections currently being opened (reserved capacity).
  ///
  /// It is incremented before an asynchronous open and decremented after, so
  /// concurrent checkouts count in-flight work against the ceiling even
  /// before a client exists.
  /// {@endtemplate}
  int _pending = 0;
  /// {@template jetleaf_abstract_connection_pool_closed}
  /// Whether the pool has been shut down.
  ///
  /// Set once by [_shutdown] and never cleared, so it is the terminal state
  /// checked by [_checkClosed] before every checkout.
  /// {@endtemplate}
  bool _closed = false;
  /// {@template jetleaf_abstract_connection_pool_drained}
  /// Completer used by graceful shutdown to wait until all active leases are
  /// returned.
  ///
  /// It is non-null only during a graceful shutdown with active leases, and
  /// is completed by [_signalDrained] when the last lease closes. `null`
  /// elsewhere, so ordinary checkouts pay nothing for it.
  /// {@endtemplate}
  Completer<void>? _drained;

  /// {@template jetleaf_abstract_connection_pool_logger}
  /// Logger for leak warnings and failures while opening idle connections.
  ///
  /// It is bound to the `connectionPool` category, so pool messages can be
  /// filtered independently of the rest of the data package.
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog('connectionPool');

  /// {@template jetleaf_abstract_connection_pool_constructor}
  /// Creates a pool around [clientFactory].
  ///
  /// ### Parameters
  /// - [clientFactory]: opens one physical [DatabaseClient] per call. It is
  ///   invoked lazily, only when the pool needs a connection, and never for
  ///   more connections than [getMaxConnections].
  /// - [configuration]: initial policy. Defaults to `const PoolConfiguration()`
  ///   when omitted, which means 10 connections, a 30 second checkout timeout
  ///   and checkout validation enabled.
  ///
  /// The constructor allocates no connections; the pool is empty until the
  /// first checkout.
  /// {@endtemplate}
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

  /// {@template jetleaf_abstract_connection_pool_capacity_in_use}
  /// Connections counted against capacity: leased, idle, and being opened.
  ///
  /// It is the figure compared with [getMaxConnections] before opening a new
  /// connection. Counting pending opens is what makes the ceiling safe under
  /// concurrent checkouts, since a connection in flight is invisible in
  /// [getIdleCount] and [getActiveCount] but still consumes capacity.
  ///
  /// ### Returns
  /// `active + idle + pending`.
  /// {@endtemplate}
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

  /// {@template jetleaf_abstract_connection_pool_open_entry}
  /// Opens one physical connection and wraps it in a [_PoolEntry].
  ///
  /// It delegates the actual connect to [_clientFactory] and stamps the entry
  /// with its creation time. Callers reserve capacity before invoking it; this
  /// method does not check the ceiling itself.
  ///
  /// ### Returns
  /// A fresh entry around a newly connected client.
  ///
  /// ### Throws
  /// Whatever the client factory throws. Callers undo their capacity
  /// reservation in `finally` blocks, so a failed open never leaks capacity.
  /// {@endtemplate}
  Future<_PoolEntry> _openEntry() async => _PoolEntry(await _clientFactory());

  /// {@template jetleaf_abstract_connection_pool_lease_from_entry}
  /// Turns an entry into a [PooledConnection] and records it as active.
  ///
  /// The lease is registered with its start time and the current stack trace
  /// before it is returned. Its close callback removes it from [_active],
  /// gives the physical connection back to the pool (or a waiter) and signals
  /// a pending graceful shutdown.
  ///
  /// ### Parameters
  /// - [entry]: an open, owned entry. Ownership moves to the lease.
  ///
  /// ### Returns
  /// The lease handed to the caller.
  ///
  /// ### See Also
  /// - [_releaseEntry]
  /// - [PooledConnection]
  /// {@endtemplate}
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

  /// {@template jetleaf_abstract_connection_pool_await_release}
  /// Queues the caller until a connection is released, or fails on timeout.
  ///
  /// A [_Waiter] is appended to the FIFO queue and a timer is started from
  /// [PoolConfiguration.getConnectionTimeout]. On expiry the waiter is
  /// cancelled, removed and completed with
  /// [CannotGetDatabaseConnectionException]; the timer is cancelled whenever
  /// the future completes, for any reason.
  ///
  /// ### Returns
  /// A future that completes with the next released lease.
  ///
  /// ### Throws
  /// [CannotGetDatabaseConnectionException] when the timeout elapses or the
  /// pool closes while the caller waits.
  /// {@endtemplate}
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

  /// {@template jetleaf_abstract_connection_pool_release_entry}
  /// Returns an entry to the pool after its lease closes.
  ///
  /// The oldest live waiter receives it first, so queued callers are served in
  /// arrival order. With no waiter, a closed pool destroys it; otherwise it is
  /// stamped with its return time and parked in [_idle] for LIFO reuse.
  ///
  /// ### Parameters
  /// - [entry]: the physical connection that just became free.
  ///
  /// ### Behavior
  /// Cancelled or already completed waiters are skipped. When the pool is
  /// closed the entry is closed instead of being reused.
  /// {@endtemplate}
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

  /// {@template jetleaf_abstract_connection_pool_validate_entry}
  /// Probes an entry and reports whether it is still usable.
  ///
  /// A retired entry fails without a probe. Otherwise the client's `isValid`
  /// runs with [PoolConfiguration.getValidationQuery]. Any error counts as a
  /// failure, so validation never propagates an exception.
  ///
  /// ### Parameters
  /// - [entry]: the entry to probe.
  ///
  /// ### Returns
  /// `true` only when the client reports itself valid.
  /// {@endtemplate}
  Future<bool> _validateEntry(_PoolEntry entry) async {
    if (entry.retired) return false;
    try {
      return await entry.client.isValid(_configuration.getValidationQuery());
    } on Object {
      return false;
    }
  }

  /// {@template jetleaf_abstract_connection_pool_evict_idle}
  /// Removes and destroys idle entries that have expired.
  ///
  /// Expiry covers retirement, the maximum lifetime and the idle timeout, as
  /// decided by [_PoolEntry.isExpired]. It runs before checkouts and during
  /// validation so stale connections do not linger. An entry is only destroyed
  /// after it has been removed, which keeps the idle list consistent even if a
  /// close fails.
  /// {@endtemplate}
  Future<void> _evictIdle() async {
    if (_idle.isEmpty) return;

    final expired = _idle.where((entry) => entry.isExpired(_configuration)).toList(growable: false);
    for (final entry in expired) {
      if (_idle.remove(entry)) {
        await _destroyEntry(entry);
      }
    }
  }

  /// {@template jetleaf_abstract_connection_pool_ensure_min_idle}
  /// Tops the idle list up to [PoolConfiguration.getMinIdle].
  ///
  /// It opens connections while the pool is open, the idle count is below the
  /// target and capacity remains. Each open reserves capacity first. The first
  /// failure is logged as a warning and stops the loop, leaving the pool with
  /// fewer warm connections instead of propagating the error.
  ///
  /// ### Behavior
  /// Best effort: it never throws and never exceeds [getMaxConnections].
  /// {@endtemplate}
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

  /// {@template jetleaf_abstract_connection_pool_destroy_entry}
  /// Retires an entry and closes its physical client.
  ///
  /// The entry is marked retired first, so a concurrent validation rejects it.
  /// Close errors are swallowed: the connection is being discarded anyway and
  /// shutdown must not fail because one client is broken.
  ///
  /// ### Parameters
  /// - [entry]: the entry to discard. It must no longer be idle or leased.
  /// {@endtemplate}
  Future<void> _destroyEntry(_PoolEntry entry) async {
    entry.retired = true;
    try {
      await entry.client.close();
    } on Object {
      // Best-effort close.
    }
  }

  /// {@template jetleaf_abstract_connection_pool_check_closed}
  /// Throws if the pool has been closed.
  ///
  /// It guards the start of [getConnection] so callers get a clear error
  /// instead of a pool that silently opens new connections after shutdown.
  ///
  /// ### Throws
  /// [CannotGetDatabaseConnectionException] when the pool is closed.
  /// {@endtemplate}
  void _checkClosed() {
    if (_closed) {
      throw CannotGetDatabaseConnectionException('Connection pool has been closed');
    }
  }

  /// {@template jetleaf_abstract_connection_pool_get_leaked_connections}
  /// Returns active leases that exceeded the leak-detection threshold.
  ///
  /// It is a diagnostic view: a lease is reported when `now - leasedAt` is
  /// strictly greater than [PoolConfiguration.getLeakDetectionThreshold].
  /// With a zero (or negative) threshold detection is disabled and the result
  /// is empty. Nothing is closed or removed.
  ///
  /// ### Returns
  /// A non-growable list of the leaked leases.
  ///
  /// ### See Also
  /// - [_detectLeaks]
  /// {@endtemplate}
  List<PooledConnection> getLeakedConnections() {
    final threshold = _configuration.getLeakDetectionThreshold();
    if (threshold <= Duration.zero) return const [];

    final now = DateTime.now();
    return _active.entries
      .where((entry) => now.difference(entry.value.leasedAt) > threshold)
      .map((entry) => entry.key)
      .toList(growable: false);
  }

  /// {@template jetleaf_abstract_connection_pool_detect_leaks}
  /// Logs a warning for each lease reported by [getLeakedConnections].
  ///
  /// The message includes the lease age, the threshold and the stack trace
  /// captured when the connection was leased, which points at the code that
  /// forgot to close it. It runs on every checkout, so leaks surface while the
  /// pool is under pressure. Nothing is reclaimed automatically.
  /// {@endtemplate}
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

  /// {@template jetleaf_abstract_connection_pool_signal_drained}
  /// Completes the graceful-shutdown wait when the last active lease closes.
  ///
  /// It is invoked after a lease is returned. It only acts when a drain
  /// completer exists (a graceful shutdown is in progress) and no active
  /// leases remain, so an ordinary release does nothing.
  /// {@endtemplate}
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

  @override
  Future<void> close() => _shutdown();

  /// {@template jetleaf_abstract_connection_pool_close_gracefully}
  /// Closes the pool after giving active leases [drainTimeout] to be returned.
  ///
  /// Leases still held when the timeout elapses are force-closed. Unlike
  /// [close], it lets in-flight work finish cleanly when callers are well
  /// behaved, which is the right default for application shutdown.
  ///
  /// ### Parameters
  /// - [drainTimeout]: maximum wait for active leases; defaults to 5 seconds.
  ///
  /// ### Returns
  /// A future that completes when the pool is closed. It never fails on
  /// timeout.
  /// {@endtemplate}
  Future<void> closeGracefully([Duration drainTimeout = const Duration(seconds: 5)]) =>
      _shutdown(drainTimeout: drainTimeout);

  /// {@template jetleaf_abstract_connection_pool_shutdown}
  /// Implements both close paths.
  ///
  /// It is idempotent: the first call marks the pool closed, fails every
  /// waiter, destroys idle entries, optionally waits for active leases (up to
  /// [drainTimeout]) and force-closes whatever remains. Subsequent calls
  /// return immediately.
  ///
  /// ### Parameters
  /// - [drainTimeout]: when non-null, wait up to this long for active leases;
  ///   when `null`, force-close them immediately.
  ///
  /// ### Behavior
  /// Errors from individual connections are ignored so shutdown always
  /// completes.
  /// {@endtemplate}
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

/// {@template jetleaf_abstract_connection_pool_entry}
/// One physical connection owned by the pool, plus the timestamps used to
/// expire it.
///
/// An entry moves between three states: being opened, idle, and leased. It is
/// created by [_openEntry] and destroyed by [_destroyEntry]; a lease never
/// closes it directly, it only returns it.
/// {@endtemplate}
final class _PoolEntry {
  /// {@template jetleaf_abstract_connection_pool_entry_client}
  /// The physical connection this entry wraps.
  ///
  /// It is closed when the entry is destroyed, never when an individual lease
  /// closes.
  /// {@endtemplate}
  final DatabaseClient client;
  /// {@template jetleaf_abstract_connection_pool_entry_created_at}
  /// When the physical connection was opened.
  ///
  /// Compared with [PoolConfiguration.getMaxLifetime] to retire old
  /// connections regardless of use.
  /// {@endtemplate}
  final DateTime createdAt;
  /// {@template jetleaf_abstract_connection_pool_entry_last_returned}
  /// When the connection was last returned to the idle list.
  ///
  /// Reset on every release and compared with
  /// [PoolConfiguration.getIdleTimeout] to evict connections that sat unused
  /// too long.
  /// {@endtemplate}
  DateTime lastReturned;
  /// {@template jetleaf_abstract_connection_pool_entry_retired}
  /// Whether the entry has been discarded.
  ///
  /// [_destroyEntry] sets it before closing the client, so a concurrent
  /// validation rejects the connection instead of handing it out.
  /// {@endtemplate}
  bool retired = false;

  /// {@template jetleaf_abstract_connection_pool_entry_constructor}
  /// Wraps an open [client], stamping both timestamps with the current time.
  ///
  /// ### Parameters
  /// - [client]: the physical connection; ownership moves to the entry.
  /// {@endtemplate}
  _PoolEntry(this.client)
      : createdAt = DateTime.now(),
        lastReturned = DateTime.now();

  /// {@template jetleaf_abstract_connection_pool_entry_is_expired}
  /// Reports whether this entry should no longer be reused.
  ///
  /// An entry expires when it is retired, when it is older than
  /// [PoolConfiguration.getMaxLifetime], or when it has been idle longer than
  /// [PoolConfiguration.getIdleTimeout]. Non-positive limits are ignored, so
  /// `Duration.zero` means "no limit".
  ///
  /// ### Parameters
  /// - [configuration]: the policy to evaluate against.
  ///
  /// ### Returns
  /// `true` when the entry must be destroyed instead of reused.
  /// {@endtemplate}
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

/// {@template jetleaf_abstract_connection_pool_lease}
/// Bookkeeping for one checked-out connection.
///
/// The [connection] is both the key in the active map and the object handed to
/// the caller; the timestamps and stack trace exist only for leak detection.
/// {@endtemplate}
final class _Lease {
  /// {@template jetleaf_abstract_connection_pool_lease_connection}
  /// The [PooledConnection] handed to the caller.
  ///
  /// It is the same object used as the key in the active map, so closing it
  /// identifies its own bookkeeping.
  /// {@endtemplate}
  final PooledConnection connection;
  /// {@template jetleaf_abstract_connection_pool_lease_leased_at}
  /// When the connection was leased.
  ///
  /// The age is compared with [PoolConfiguration.getLeakDetectionThreshold].
  /// {@endtemplate}
  final DateTime leasedAt;
  /// {@template jetleaf_abstract_connection_pool_lease_stack_trace}
  /// The stack trace captured at lease time.
  ///
  /// It is printed with leak warnings so the checkout site that forgot to
  /// close the connection can be found.
  /// {@endtemplate}
  final StackTrace stackTrace;

  /// {@template jetleaf_abstract_connection_pool_lease_constructor}
  /// Records a lease.
  ///
  /// ### Parameters
  /// - [connection]: the lease handed out.
  /// - [leasedAt]: its start time.
  /// - [stackTrace]: the stack trace of the checkout.
  /// {@endtemplate}
  const _Lease(this.connection, this.leasedAt, this.stackTrace);
}

/// {@template jetleaf_abstract_connection_pool_waiter}
/// A caller parked until a connection is released.
///
/// It bundles the future the caller awaits with the cancellation flag the
/// timeout and release paths use to decide whether the waiter is still alive.
/// {@endtemplate}
final class _Waiter {
  /// {@template jetleaf_abstract_connection_pool_waiter_completer}
  /// The future of the waiting caller.
  ///
  /// It is completed with a released lease, or with an error when the
  /// checkout times out or the pool closes.
  /// {@endtemplate}
  final Completer<PooledConnection> completer = Completer<PooledConnection>();
  /// {@template jetleaf_abstract_connection_pool_waiter_is_cancelled}
  /// Whether the waiter has given up, usually because of a timeout.
  ///
  /// A released connection skips cancelled waiters, so they never receive a
  /// lease after their caller has stopped waiting.
  /// {@endtemplate}
  bool isCancelled = false;

  /// {@template jetleaf_abstract_connection_pool_waiter_cancel}
  /// Marks the waiter as cancelled.
  ///
  /// It does not complete or remove the waiter; the timeout handler does that
  /// alongside the call. It only flips the flag checked on release.
  /// {@endtemplate}
  void cancel() => isCancelled = true;
}
