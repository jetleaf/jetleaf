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

import 'dart:collection';

import 'package:meta/meta.dart';

import '../transaction/holder/zone_transaction_holder.dart';
import '../transaction/status/transaction_context.dart';
import '../transaction/support/transaction_synchronization.dart';
import '../transaction/support/transaction_synchronization_manager.dart';

/// {@template jetleaf_transactional_cache_read}
/// Result of resolving a key against a [TransactionalCacheState].
///
/// It has three outcomes rather than two: a key may be *absent* from the
/// transaction's pending operations, in which case the caller should fall back
/// to the shared cache, or it may be explicitly *hit* or *missed* because a
/// buffered write or invalidation decided it. Distinguishing absent from miss
/// is what lets a transaction read committed entries without hiding them.
///
/// ### See Also
/// - [TransactionalCacheState]
/// {@endtemplate}
@internal
final class TransactionalCacheRead {
  /// Whether a pending operation decided the outcome.
  final bool _decided;

  /// Whether the decided outcome carries a value.
  final bool _hit;

  /// The buffered value for a hit.
  final Object? _value;

  const TransactionalCacheRead._(this._decided, this._hit, this._value);

  /// {@template jetleaf_transactional_cache_read_absent}
  /// Outcome for a key the transaction did not touch.
  ///
  /// The caller should consult the shared cache.
  /// {@endtemplate}
  const TransactionalCacheRead.absent() : this._(false, false, null);

  /// {@template jetleaf_transactional_cache_read_hit}
  /// Outcome for a key with a buffered value.
  ///
  /// The value was produced inside the transaction and must not be published
  /// before it commits.
  /// {@endtemplate}
  const TransactionalCacheRead.hit(Object? value) : this._(true, true, value);

  /// {@template jetleaf_transactional_cache_read_miss}
  /// Outcome for a key invalidated inside the transaction.
  ///
  /// Even a value present in the shared cache must be treated as a miss,
  /// because the uncommitted write may have changed it.
  /// {@endtemplate}
  const TransactionalCacheRead.miss() : this._(true, false, null);

  /// {@template jetleaf_transactional_cache_read_is_decided}
  /// Returns whether a pending operation decided the outcome.
  /// {@endtemplate}
  bool isDecided() => _decided;

  /// {@template jetleaf_transactional_cache_read_is_hit}
  /// Returns whether the outcome carries a buffered value.
  /// {@endtemplate}
  bool isHit() => _hit;

  /// {@template jetleaf_transactional_cache_read_is_miss}
  /// Returns whether the outcome is an explicit invalidation.
  /// {@endtemplate}
  bool isMiss() => _decided && !_hit;

  /// {@template jetleaf_transactional_cache_read_get_value}
  /// Returns the buffered value for a hit, or `null` otherwise.
  /// {@endtemplate}
  Object? getValue() => _value;
}

/// {@template jetleaf_transactional_cache_operation}
/// One buffered cache action recorded inside a transaction.
///
/// An operation is either a *put* (a value read from the database that should
/// be published after commit) or an *eviction* (a predicate that invalidates
/// entries). Both carry an [_apply] closure that performs the real change on
/// the shared cache once the transaction commits.
///
/// ### See Also
/// - [TransactionalCacheState]
/// {@endtemplate}
@internal
final class TransactionalCacheOperation {
  /// The buffered value for a put.
  final Object? _value;

  /// Whether this operation writes a value instead of invalidating entries.
  final bool _isPut;

  /// Predicate deciding which keys an eviction affects.
  final bool Function(Object key) _matches;

  /// Applies the operation to the shared cache.
  final void Function() _apply;

  /// {@template jetleaf_transactional_cache_operation_put}
  /// Creates a buffered put.
  ///
  /// ### Parameters
  /// - [key]: the entry key.
  /// - [value]: the value observed inside the transaction.
  /// - [apply]: publishes the entry after commit.
  /// {@endtemplate}
  TransactionalCacheOperation.put(Object key, Object? value, void Function() apply)
      : _value = value,
        _isPut = true,
        _matches = ((candidate) => candidate == key),
        _apply = apply;

  /// {@template jetleaf_transactional_cache_operation_evict}
  /// Creates a buffered eviction.
  ///
  /// ### Parameters
  /// - [matches]: selects the keys to invalidate, both while resolving reads
  ///   inside the transaction and when applying after commit.
  /// - [apply]: performs the invalidation after commit.
  /// {@endtemplate}
  TransactionalCacheOperation.evict(bool Function(Object key) matches, void Function() apply)
      : _value = null,
        _isPut = false,
        _matches = matches,
        _apply = apply;

  /// {@template jetleaf_transactional_cache_operation_is_put}
  /// Returns `true` for a buffered put.
  /// {@endtemplate}
  bool isPut() => _isPut;

  /// {@template jetleaf_transactional_cache_operation_get_value}
  /// Returns the buffered value of a put.
  /// {@endtemplate}
  Object? getValue() => _value;

  /// {@template jetleaf_transactional_cache_operation_matches}
  /// Returns whether this operation decides [key].
  ///
  /// A put matches only its exact key; an eviction matches every key its
  /// predicate accepts.
  /// {@endtemplate}
  bool matches(Object key) => _matches(key);

  /// {@template jetleaf_transactional_cache_operation_apply}
  /// Applies the operation to the shared cache.
  /// {@endtemplate}
  void apply() => _apply();
}

/// {@template jetleaf_transactional_cache_state}
/// Pending cache work of one transaction.
///
/// The state records operations in order instead of collapsing them into a
/// map, because order decides read-your-writes: a put followed by an eviction
/// must read as a miss, while an eviction followed by a put must read as the
/// new value. On commit the operations are replayed in the same order against
/// the shared cache; on rollback they are discarded.
///
/// Savepoint marks let a rollback to a savepoint drop only the operations
/// recorded after it.
///
/// ### See Also
/// - [TransactionalCacheSupport]
/// - [TransactionalCacheOperation]
/// {@endtemplate}
@internal
final class TransactionalCacheState {
  /// Buffered operations, oldest first.
  final List<TransactionalCacheOperation> _operations = <TransactionalCacheOperation>[];

  /// Savepoint snapshots, oldest first.
  final List<_SavepointMark> _savepoints = <_SavepointMark>[];

  /// {@template jetleaf_transactional_cache_state_put}
  /// Records a buffered put at the end of the operation log.
  /// {@endtemplate}
  void put(Object key, Object? value, void Function() apply) =>
      _operations.add(TransactionalCacheOperation.put(key, value, apply));

  /// {@template jetleaf_transactional_cache_state_evict}
  /// Records a buffered eviction at the end of the operation log.
  /// {@endtemplate}
  void evict(bool Function(Object key) matches, void Function() apply) =>
      _operations.add(TransactionalCacheOperation.evict(matches, apply));

  /// {@template jetleaf_transactional_cache_state_resolve}
  /// Resolves [key] against the buffered operations, newest first.
  ///
  /// ### Returns
  /// A hit with the newest buffered value, a miss when the newest matching
  /// operation is an eviction, or absent when no operation touches the key.
  /// {@endtemplate}
  TransactionalCacheRead resolve(Object key) {
    for (var index = _operations.length - 1; index >= 0; index--) {
      final operation = _operations[index];
      if (!operation.matches(key)) {
        continue;
      }
      return operation.isPut()
          ? TransactionalCacheRead.hit(operation.getValue())
          : const TransactionalCacheRead.miss();
    }
    return const TransactionalCacheRead.absent();
  }

  /// {@template jetleaf_transactional_cache_state_mark_savepoint}
  /// Records the current operation count under [name].
  /// {@endtemplate}
  void markSavepoint(String name) => _savepoints.add(_SavepointMark(name, _operations.length));

  /// {@template jetleaf_transactional_cache_state_rollback_to_savepoint}
  /// Drops operations recorded after [name].
  ///
  /// The savepoint itself stays usable, mirroring SQL semantics where a
  /// rollback to a savepoint does not remove it. Savepoints created after it
  /// are discarded. Unknown names are ignored.
  /// {@endtemplate}
  void rollbackToSavepoint(String name) {
    final index = _savepoints.lastIndexWhere((mark) => mark.name == name);
    if (index == -1) {
      return;
    }

    final mark = _savepoints[index];
    if (_operations.length > mark.length) {
      _operations.removeRange(mark.length, _operations.length);
    }
    if (_savepoints.length > index + 1) {
      _savepoints.removeRange(index + 1, _savepoints.length);
    }
  }

  /// {@template jetleaf_transactional_cache_state_release_savepoint}
  /// Forgets [name] and every savepoint created after it.
  /// {@endtemplate}
  void releaseSavepoint(String name) {
    final index = _savepoints.lastIndexWhere((mark) => mark.name == name);
    if (index != -1) {
      _savepoints.removeRange(index, _savepoints.length);
    }
  }

  /// {@template jetleaf_transactional_cache_state_flush}
  /// Replays the buffered operations and clears the state.
  ///
  /// ### Parameters
  /// - [evictionsOnly]: when `true`, puts are dropped and only invalidations
  ///   are applied. Used when the transaction outcome is unknown: a read taken
  ///   from an uncertain transaction must never be published, but invalidation
  ///   is safe and protects against a commit that happened server-side.
  /// {@endtemplate}
  void flush({bool evictionsOnly = false}) {
    final operations = List<TransactionalCacheOperation>.of(_operations);
    _operations.clear();
    _savepoints.clear();

    for (final operation in operations) {
      if (evictionsOnly && operation.isPut()) {
        continue;
      }
      operation.apply();
    }
  }
}

/// {@template jetleaf_transactional_cache_support}
/// Connects a cache to the transaction bound to the current zone.
///
/// It decides whether an operation runs immediately or is buffered until the
/// transaction completes, and keeps one [TransactionalCacheState] per
/// [TransactionContext]. The first touch of a context registers a
/// [TransactionSynchronization] with the framework: commit replays the buffered
/// operations, rollback discards them, and an unknown outcome replays only the
/// invalidations.
///
/// A client that is not inside a Jetleaf transaction can still defer work with
/// the local transaction API ([beginLocal], [commitLocal], [rollbackLocal]).
/// That path is used by `CachingDatabaseClient` when it controls the
/// transaction itself.
///
/// ### Contract and invariants
/// - States are keyed by context identity, so concurrent transactions in
///   different zones never share buffered work.
/// - Registration happens once per context; later operations reuse the state.
/// - When a context exists but synchronization is not active, the cache cannot
///   defer safely. [currentState] returns `null` and
///   [shouldBypassPublishing] reports `true`: callers must not publish reads
///   into the shared cache in that window.
///
/// ### See Also
/// - [TransactionalCacheState]
/// - [TransactionSynchronization]
/// {@endtemplate}
@internal
final class TransactionalCacheSupport {
  /// Human-readable owner name, used in diagnostics.
  final String _name;

  /// Whether transaction awareness is enabled.
  final bool _enabled;

  /// Buffered state per active transaction context.
  final Map<TransactionContext, TransactionalCacheState> _contextStates =
      HashMap<TransactionContext, TransactionalCacheState>.identity();

  /// Buffered state per locally-managed transaction token.
  final Map<Object, TransactionalCacheState> _localStates =
      HashMap<Object, TransactionalCacheState>.identity();

  /// Token of the innermost locally-managed transaction.
  Object? _localToken;

  /// Nesting depth of local transaction boundaries.
  int _localDepth = 0;

  /// {@template jetleaf_transactional_cache_support_constructor}
  /// Creates the support.
  ///
  /// ### Parameters
  /// - [name]: owner name for diagnostics.
  /// - [enabled]: `false` disables all deferral, so [currentState] is always
  ///   `null` and callers behave as a plain cache.
  /// {@endtemplate}
  TransactionalCacheSupport({required String name, bool enabled = true})
      : _name = name,
        _enabled = enabled;

  /// {@template jetleaf_transactional_cache_support_get_name}
  /// Returns the owner name passed to the constructor.
  /// {@endtemplate}
  String getName() => _name;

  /// {@template jetleaf_transactional_cache_support_is_enabled}
  /// Returns whether transaction awareness is enabled.
  /// {@endtemplate}
  bool isEnabled() => _enabled;

  /// {@template jetleaf_transactional_cache_support_is_transaction_active}
  /// Returns whether a Jetleaf transaction is bound to the current zone.
  ///
  /// It only inspects the zone; it does not create any state.
  /// {@endtemplate}
  bool isTransactionActive() => _enabled && ZoneTransactionHolder.getCurrent() != null;

  /// {@template jetleaf_transactional_cache_support_get_current_state}
  /// Returns the buffered state of the current transaction, creating it when
  /// needed, or `null` when no transaction is active.
  ///
  /// For a zone-bound [TransactionContext] the first call registers the
  /// completion synchronization. Outside one, a local transaction started
  /// with [beginLocal] provides the state.
  /// {@endtemplate}
  TransactionalCacheState? get currentState {
    if (!_enabled) {
      return null;
    }

    final context = ZoneTransactionHolder.getCurrent();
    if (context != null) {
      if (!TransactionSynchronizationManager.isSynchronizationActive()) {
        return null;
      }

      return _contextStates.putIfAbsent(context, () {
        TransactionSynchronizationManager.registerSynchronization(
          _TransactionalCacheSynchronization(this, context),
        );
        return TransactionalCacheState();
      });
    }

    final token = _localToken;
    if (token == null) {
      return null;
    }
    return _localStates.putIfAbsent(token, TransactionalCacheState.new);
  }

  /// {@template jetleaf_transactional_cache_support_should_bypass_publishing}
  /// Returns `true` when work runs inside a transaction that cannot defer.
  ///
  /// This happens when a context is bound but synchronization is not active.
  /// In that window a read may observe uncommitted data, so callers must not
  /// publish it into the shared cache; invalidations may still run
  /// immediately.
  /// {@endtemplate}
  bool shouldBypassPublishing() => isTransactionActive() && currentState == null;

  /// {@template jetleaf_transactional_cache_support_begin_local}
  /// Opens a locally-managed transaction boundary.
  ///
  /// Nested calls increase a depth counter; only the outermost
  /// [commitLocal] or [rollbackLocal] finishes the buffered work.
  /// {@endtemplate}
  void beginLocal() {
    if (!_enabled) {
      return;
    }
    _localDepth++;
    _localToken ??= Object();
  }

  /// {@template jetleaf_transactional_cache_support_commit_local}
  /// Closes one local boundary, replaying the buffered work when the outermost
  /// one ends.
  /// {@endtemplate}
  void commitLocal() {
    if (!_enabled || _localDepth <= 0) {
      return;
    }

    _localDepth--;
    if (_localDepth > 0) {
      return;
    }

    final token = _localToken;
    _localToken = null;
    if (token != null) {
      _localStates.remove(token)?.flush();
    }
  }

  /// {@template jetleaf_transactional_cache_support_rollback_local}
  /// Closes every local boundary and discards the buffered work.
  /// {@endtemplate}
  void rollbackLocal() {
    if (!_enabled) {
      return;
    }

    _localDepth = 0;
    final token = _localToken;
    _localToken = null;
    if (token != null) {
      _localStates.remove(token);
    }
  }

  /// {@template jetleaf_transactional_cache_support_mark_savepoint}
  /// Records a savepoint on the current buffered state, if any.
  /// {@endtemplate}
  void markSavepoint(String name) => currentState?.markSavepoint(name);

  /// {@template jetleaf_transactional_cache_support_rollback_to_savepoint}
  /// Drops buffered work recorded after [name], if a state exists.
  /// {@endtemplate}
  void rollbackToSavepoint(String name) => currentState?.rollbackToSavepoint(name);

  /// {@template jetleaf_transactional_cache_support_release_savepoint}
  /// Forgets [name] and later savepoints, if a state exists.
  /// {@endtemplate}
  void releaseSavepoint(String name) => currentState?.releaseSavepoint(name);

  /// Replays the buffered work of [context] after a commit.
  void _flushContext(TransactionContext context) => _contextStates.remove(context)?.flush();

  /// Finishes [context] when the after-commit hook did not run.
  void _completeContext(TransactionContext context, TransactionOutcome outcome) {
    final state = _contextStates.remove(context);
    if (state == null) {
      return;
    }

    if (outcome == TransactionOutcome.unknown) {
      state.flush(evictionsOnly: true);
    }
  }
}

/// {@template jetleaf_transactional_cache_synchronization}
/// Publishes or discards buffered cache work with the transaction outcome.
///
/// Registered once per [TransactionContext] by [TransactionalCacheSupport].
/// Commit flushes the operations after the database commit succeeded; an
/// unknown outcome applies only invalidations; rollback discards everything.
///
/// ### See Also
/// - [TransactionalCacheSupport]
/// {@endtemplate}
final class _TransactionalCacheSynchronization extends AbstractTransactionSynchronization {
  /// The support that owns the buffered state.
  final TransactionalCacheSupport _support;

  /// The transaction this synchronization belongs to.
  final TransactionContext _context;

  const _TransactionalCacheSynchronization(this._support, this._context);

  @override
  Future<void> afterCommit() async => _support._flushContext(_context);

  @override
  Future<void> afterCompletion(TransactionOutcome outcome) async =>
      _support._completeContext(_context, outcome);
}

/// {@template jetleaf_savepoint_mark}
/// Operation-log length captured when a savepoint was created.
///
/// ### See Also
/// - [TransactionalCacheState]
/// {@endtemplate}
final class _SavepointMark {
  /// Savepoint name.
  final String name;

  /// Number of operations recorded at creation time.
  final int length;

  const _SavepointMark(this.name, this.length);
}
