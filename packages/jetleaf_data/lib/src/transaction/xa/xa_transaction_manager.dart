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

import '../../exception/transaction_exception.dart';
import './xa_resource.dart';

/// {@template jetleaf_xa_transaction_manager}
/// Coordinates a two-phase commit across enlisted [XaResource] branches.
///
/// The manager owns the distributed transaction identifier, the list of
/// enlisted resources and the commit/rollback protocol. It is intentionally
/// smaller than a full JTA `TransactionManager`: it exposes the XA
/// coordination primitives, not `@Transactional` propagation or a
/// `Transaction` object.
///
/// ### Contract and invariants
/// - [begin] starts a new distributed transaction and returns its [Xid].
/// - Resources are [enlist]ed before the decision phase.
/// - The manager owns the XA interposition: it calls [start] before branch work
///   and [end] before prepare. Callers never have to start or end a branch
///   themselves, and [commit], [commitOnePhase] and [rollback] end an active
///   branch automatically if the caller did not.
/// - [commit] performs prepare-then-commit; if any prepare fails every branch
///   is rolled back.
/// - [commitOnePhase] skips prepare and is only valid for a single branch.
/// - [suspend] ends the branches and detaches the transaction; [resume] starts
///   them again.
/// - [rollback] resolves every branch negatively.
///
/// ### See Also
/// - [DefaultXaTransactionManager]
/// - [XaResource]
/// {@endtemplate}
abstract interface class XaTransactionManager {
  /// {@template jetleaf_xa_transaction_manager_class}
  /// Reflective [Class] handle for [XaTransactionManager].
  /// {@endtemplate}
  static final Class<XaTransactionManager> CLASS = Class<XaTransactionManager>(null, PackageNames.DATA);

  /// {@template jetleaf_xa_transaction_manager_begin}
  /// Starts a distributed transaction.
  ///
  /// ### Returns
  /// The new [Xid].
  ///
  /// ### Throws
  /// [TransactionSystemException] when a transaction is already active.
  /// {@endtemplate}
  Xid begin();

  /// {@template jetleaf_xa_transaction_manager_get_active_xid}
  /// Returns the current [Xid], or `null` when none is active.
  ///
  /// The id remains reported after the transaction resolves, so pair it with
  /// the manager's own state when you need to know whether it is still usable.
  ///
  /// ### Returns
  /// The active id, or `null`.
  /// {@endtemplate}
  Xid? getActiveXid();

  /// {@template jetleaf_xa_transaction_manager_enlist}
  /// Enlists [resource] as a participant.
  ///
  /// Must be called after [begin] and before [start] or any decision method.
  /// Enlisting the same resource twice is ignored by the default
  /// implementation, which compares by identity.
  ///
  /// ### Throws
  /// [TransactionSystemException] when no transaction is active, the
  /// transaction is suspended, or the branch has already started or ended.
  /// {@endtemplate}
  void enlist(XaResource resource);

  /// {@template jetleaf_xa_transaction_manager_get_enlisted_resources}
  /// Returns the enlisted resources in enlistment order.
  ///
  /// ### Returns
  /// An unmodifiable view of the participants of the active transaction.
  /// {@endtemplate}
  List<XaResource> getEnlistedResources();

  /// {@template jetleaf_xa_transaction_manager_start}
  /// Starts every enlisted branch for [xid].
  ///
  /// Interposes the XA `start` call around the work: after it, each resource
  /// is associated with the branch and statements may run on it. The manager
  /// calls it for you from [commit], [commitOnePhase] and [rollback], so you
  /// only call it directly when you want to mark the start of the work
  /// explicitly - for example before running a long block of statements.
  ///
  /// ### Throws
  /// [TransactionSystemException] when no matching transaction is active, the
  /// branch was already started or ended, or a resource refuses to start.
  /// When a resource fails, the branches that did start are rolled back before
  /// the error is raised.
  /// {@endtemplate}
  Future<void> start(Xid xid);

  /// {@template jetleaf_xa_transaction_manager_end}
  /// Ends the work on every enlisted branch for [xid].
  ///
  /// Interposes the XA `end` call: after it the branches are ready for
  /// [commit] or [rollback] and must not run more statements. It is idempotent
  /// only in the sense that the manager refuses a second call; a completed end
  /// is remembered.
  ///
  /// ### Throws
  /// [TransactionSystemException] when no matching transaction is active, the
  /// branch was not started or was already ended, or a resource refuses to end.
  /// A failed end rolls every branch back and resolves the transaction.
  /// {@endtemplate}
  Future<void> end(Xid xid);

  /// {@template jetleaf_xa_transaction_manager_suspend}
  /// Ends the active branches and detaches the transaction.
  ///
  /// The returned [Xid] can be passed to [resume] to continue the same
  /// distributed transaction. In XA terms this is `end` followed by a detached
  /// association; the manager has no separate suspend flag on the resource
  /// contract, so a resource observes an ordinary end and start pair.
  ///
  /// ### Returns
  /// The suspended [Xid], or `null` when nothing was active.
  ///
  /// ### Throws
  /// [TransactionSystemException] when ending a branch fails.
  /// {@endtemplate}
  Future<Xid?> suspend();

  /// {@template jetleaf_xa_transaction_manager_resume}
  /// Re-associates the branches of a suspended transaction.
  ///
  /// Starts every enlisted branch again so work can continue after [suspend].
  ///
  /// ### Throws
  /// [TransactionSystemException] when [xid] is not the suspended transaction
  /// or a resource refuses to start.
  /// {@endtemplate}
  Future<void> resume(Xid xid);

  /// {@template jetleaf_xa_transaction_manager_commit}
  /// Runs two-phase commit for [xid].
  ///
  /// Phase one prepares every branch; phase two commits every prepared branch.
  ///
  /// ### Throws
  /// [TransactionSystemException] when the id is not active or a phase fails.
  /// {@endtemplate}
  Future<void> commit(Xid xid);

  /// {@template jetleaf_xa_transaction_manager_commit_one_phase}
  /// Commits a single branch directly, without a prepare phase.
  ///
  /// One-phase commit is only valid when at most one resource is enlisted:
  /// with several branches there is no way to recover if the first commit
  /// succeeds and a later one fails. The manager rejects that case instead of
  /// guessing.
  ///
  /// ### Throws
  /// [TransactionSystemException] when more than one resource is enlisted or
  /// the commit fails. A failed one-phase commit has an uncertain outcome.
  /// {@endtemplate}
  Future<void> commitOnePhase(Xid xid);

  /// {@template jetleaf_xa_transaction_manager_rollback}
  /// Rolls every branch back.
  ///
  /// Branches are rolled back in reverse enlistment order so they unwind in
  /// the opposite order of the work they did.
  /// {@endtemplate}
  Future<void> rollback(Xid xid);

  /// {@template jetleaf_xa_transaction_manager_recover}
  /// Collects prepared branches reported by the enlisted resources.
  ///
  /// Each resource's [XaResource.recover] is merged into one list. It is used
  /// after a crash to find in-doubt branches; the manager does not resolve them
  /// itself.
  ///
  /// ### Returns
  /// Every recovered [Xid], possibly empty.
  /// {@endtemplate}
  Future<List<Xid>> recover();
}

/// {@template jetleaf_default_xa_transaction_manager}
/// Default [XaTransactionManager] implementing in-process two-phase commit.
///
/// ### Protocol
/// 1. [begin] allocates an [Xid] and clears the participant list and branch state.
/// 2. [enlist] registers each [XaResource] once (by identity), before the
///    branch starts.
/// 3. [start] associates every branch, work runs, and [end] dissociates them.
///    [commit], [commitOnePhase] and [rollback] perform a missing start/end
///    themselves, so a plain begin/enlist/commit sequence is valid.
/// 4. [commit] with one enlisted resource uses the one-phase optimization and
///    calls `commit(onePhase: true)` directly.
/// 5. With several resources, [commit] calls `prepare` on every resource. A
///    branch answering [XaPrepareResult.readOnly] is skipped in phase two.
/// 6. If every prepare succeeds, each prepared branch is committed with
///    `onePhase` set to `false`.
/// 7. If a prepare throws, every enlisted branch is rolled back and a
///    [TransactionSystemException] is raised.
///
/// ### Documented limitations (not JTA parity)
/// - **No durable log**: the prepare/commit decision is held in memory. A
///   process crash between prepare and commit leaves branches in-doubt; this
///   manager cannot recover them.
/// - **No heuristic resolution**: if a commit fails after some branches
///   committed, the manager cannot undo them and does not retry. It reports the
///   failure and leaves the outcome for an operator.
/// - **One transaction per manager**: [begin] refuses to start a second
///   transaction before the first is resolved. There is no propagation and no
///   `Transaction` object; [suspend] and [resume] detach and reattach the single
///   active transaction.
/// - **No suspend flag on resources**: [XaResource] exposes plain [XaResource.start]
///   and [XaResource.end], so suspension is modelled as end-then-start rather
///   than the XA `TMSUSPEND`/`TMJOIN` flags.
/// - **No timeout or asynchronous recovery**: there is no `reaper` and no
///   background recovery scan.
///
/// ### Example
/// ```dart
/// final manager = DefaultXaTransactionManager();
/// final xid = manager.begin();
/// manager.enlist(InMemoryXaResource());
/// manager.enlist(InMemoryXaResource());
/// await manager.commit(xid);
/// ```
///
/// ### See Also
/// - [XaTransactionManager]
/// - [InMemoryXaResource]
/// {@endtemplate}
final class DefaultXaTransactionManager implements XaTransactionManager {
  /// {@template jetleaf_default_xa_transaction_manager_class}
  /// Reflective [Class] handle for [DefaultXaTransactionManager].
  /// {@endtemplate}
  static final Class<DefaultXaTransactionManager> CLASS = Class<DefaultXaTransactionManager>(null, PackageNames.DATA);

  /// {@template jetleaf_default_xa_transaction_manager_resources_field}
  /// Enlisted branches in enlistment order.
  ///
  /// Cleared by [begin], appended once per distinct resource by [enlist], and
  /// exposed read-only through [getEnlistedResources]. Phase one and two both
  /// iterate it.
  /// {@endtemplate}
  final List<XaResource> _resources = <XaResource>[];

  /// {@template jetleaf_default_xa_transaction_manager_format_id_field}
  /// Id format forwarded to [Xid.generate].
  ///
  /// Fixed at construction.
  /// {@endtemplate}
  final int _formatId;

  /// {@template jetleaf_default_xa_transaction_manager_branch_qualifier_field}
  /// Branch tag forwarded to [Xid.generate].
  ///
  /// Fixed at construction and encoded as UTF-16 code units by [Xid].
  /// {@endtemplate}
  final String _branchQualifier;

  /// {@template jetleaf_default_xa_transaction_manager_active_xid_field}
  /// The current distributed transaction id, or `null` before [begin].
  ///
  /// Kept after the transaction resolves so [getActiveXid] can still report
  /// it; [_resolved] distinguishes a live transaction from a finished one.
  /// {@endtemplate}
  Xid? _activeXid;

  /// {@template jetleaf_default_xa_transaction_manager_resolved_field}
  /// Whether the active transaction has reached a final outcome.
  ///
  /// Set after commit, rollback or a failed phase. [begin] refuses to start a
  /// new transaction while it is `false` and an id is active.
  /// {@endtemplate}
  bool _resolved = false;

  /// {@template jetleaf_default_xa_transaction_manager_started_field}
  /// Whether [start] associated the enlisted branches.
  ///
  /// Reset by [begin], set by [start] and cleared by [suspend] so [resume] can
  /// start the branches again. [commit], [commitOnePhase] and [rollback] read
  /// it to decide whether they still have to start or end the branches.
  /// {@endtemplate}
  bool _started = false;

  /// {@template jetleaf_default_xa_transaction_manager_ended_field}
  /// Whether [end] dissociated the enlisted branches.
  ///
  /// Set by [end] and cleared by [begin] and [suspend]. A branch must be ended
  /// before prepare, so the decision methods end it when needed.
  /// {@endtemplate}
  bool _ended = false;

  /// {@template jetleaf_default_xa_transaction_manager_suspended_field}
  /// Whether the active transaction is suspended.
  ///
  /// Set by [suspend], cleared by [resume]. While it is `true`, enlisting,
  /// starting, ending and committing are rejected because the branches are
  /// detached from the transaction.
  /// {@endtemplate}
  bool _suspended = false;

  /// {@template jetleaf_default_xa_transaction_manager_constructor}
  /// Creates the manager.
  ///
  /// The arguments only configure the ids produced by [begin]; they do not
  /// start a transaction.
  ///
  /// ### Parameters
  /// - [formatId]: id format forwarded to [Xid.generate]. Defaults to `-1`.
  /// - [branchQualifier]: branch tag forwarded to [Xid.generate]. Defaults to
  ///   the empty string.
  /// {@endtemplate}
  DefaultXaTransactionManager({int formatId = -1, String branchQualifier = ''})
      : _formatId = formatId,
        _branchQualifier = branchQualifier;

  @override
  Xid begin() {
    if (_activeXid != null && !_resolved) {
      throw TransactionSystemException('A distributed transaction is already active: ${_activeXid!.getGlobalTransactionId()}');
    }

    _resources.clear();
    _resolved = false;
    _started = false;
    _ended = false;
    _suspended = false;
    final xid = Xid.generate(formatId: _formatId, branchQualifier: _branchQualifier);
    _activeXid = xid;
    return xid;
  }

  @override
  Xid? getActiveXid() => _activeXid;

  @override
  void enlist(XaResource resource) {
    _ensureActive();
    if (_suspended) {
      throw TransactionSystemException('Cannot enlist a resource while the distributed transaction is suspended');
    }
    if (_started || _ended) {
      throw TransactionSystemException('Cannot enlist a resource after the branch has started or ended');
    }
    if (!_resources.any((existing) => identical(existing, resource))) {
      _resources.add(resource);
    }
  }

  @override
  List<XaResource> getEnlistedResources() => List<XaResource>.unmodifiable(_resources);

  /// {@template jetleaf_default_xa_transaction_manager_ensure_active}
  /// Throws unless a transaction is active and, when [xid] is given, matches it.
  ///
  /// A transaction is active when an id exists and has not been resolved. The
  /// optional [xid] guards against using a stale id from an earlier
  /// transaction.
  ///
  /// ### Throws
  /// [TransactionSystemException] when there is no active transaction or
  /// [xid] is not the active one.
  /// {@endtemplate}
  void _ensureActive([Xid? xid]) {
    final active = _activeXid;
    if (active == null || _resolved) {
      throw TransactionSystemException('No active distributed transaction');
    }
    if (xid != null && active != xid) {
      throw TransactionSystemException('The Xid does not belong to the active distributed transaction');
    }
  }

  @override
  Future<void> start(Xid xid) async {
    _ensureActive(xid);
    _ensureNotSuspended('start');
    if (_ended) {
      throw TransactionSystemException('The XA branch has already ended');
    }
    if (_started) {
      throw TransactionSystemException('The XA branch has already started');
    }

    final started = <XaResource>[];
    try {
      for (final resource in _resources) {
        await resource.start(xid);
        started.add(resource);
      }
    } on Object catch (error) {
      for (final resource in started.reversed) {
        try {
          await resource.end(xid);
        } on Object {
          // Best effort before the rollback below.
        }
      }
      await _rollbackAll(xid);
      _resolved = true;
      throw TransactionSystemException('XA start failed; all branches were rolled back', error);
    }

    _started = true;
  }

  @override
  Future<void> end(Xid xid) async {
    _ensureActive(xid);
    _ensureNotSuspended('end');
    if (!_started) {
      throw TransactionSystemException('The XA branch has not been started');
    }
    if (_ended) {
      throw TransactionSystemException('The XA branch has already ended');
    }

    try {
      for (final resource in _resources) {
        await resource.end(xid);
      }
    } on Object catch (error) {
      await _rollbackAll(xid);
      _resolved = true;
      throw TransactionSystemException('XA end failed; all branches were rolled back', error);
    }

    _ended = true;
  }

  @override
  Future<Xid?> suspend() async {
    final active = _activeXid;
    if (active == null || _resolved) return null;
    if (_suspended) {
      throw TransactionSystemException('The distributed transaction is already suspended');
    }

    if (_started && !_ended) {
      try {
        for (final resource in _resources) {
          await resource.end(active);
        }
      } on Object catch (error) {
        await _rollbackAll(active);
        _resolved = true;
        throw TransactionSystemException('XA suspend failed while ending a branch; all branches were rolled back', error);
      }
      _ended = true;
    }

    _suspended = true;
    _started = false;
    _ended = false;
    return active;
  }

  @override
  Future<void> resume(Xid xid) async {
    _ensureActive(xid);
    if (!_suspended) {
      throw TransactionSystemException('The distributed transaction is not suspended');
    }

    final started = <XaResource>[];
    try {
      for (final resource in _resources) {
        await resource.start(xid);
        started.add(resource);
      }
    } on Object catch (error) {
      for (final resource in started.reversed) {
        try {
          await resource.end(xid);
        } on Object {
          // Best effort before the rollback below.
        }
      }
      await _rollbackAll(xid);
      _resolved = true;
      throw TransactionSystemException('XA resume failed; all branches were rolled back', error);
    }

    _suspended = false;
    _started = true;
    _ended = false;
  }

  /// {@template jetleaf_default_xa_transaction_manager_ensure_not_suspended}
  /// Throws when the transaction is suspended and [operation] needs it attached.
  ///
  /// Suspension detaches every branch from the transaction, so starting,
  /// ending, enlisting or committing while it is in force would talk to a
  /// resource that is not associated with [Xid]. [resume] must run first.
  ///
  /// ### Parameters
  /// - [operation]: the operation name used in the error message.
  ///
  /// ### Throws
  /// [TransactionSystemException] when [_suspended] is `true`.
  /// {@endtemplate}
  void _ensureNotSuspended(String operation) {
    if (_suspended) {
      throw TransactionSystemException('Cannot $operation a suspended distributed transaction; resume it first');
    }
  }

  /// {@template jetleaf_default_xa_transaction_manager_ensure_ended}
  /// Makes sure the branch is started and ended before a decision.
  ///
  /// [commit] and [commitOnePhase] call it so callers do not have to interpose
  /// `start`/`end` themselves. It starts the branch when it was never started
  /// and ends it when it is still active. [rollback] does the same but tolerates
  /// an end failure, because it still has to attempt the rollback.
  ///
  /// ### Parameters
  /// - [xid]: the transaction to prepare.
  ///
  /// ### Throws
  /// [TransactionSystemException] when the transaction is suspended or a
  /// start/end step fails.
  /// {@endtemplate}
  Future<void> _ensureEnded(Xid xid) async {
    _ensureActive(xid);
    _ensureNotSuspended('resolve');
    if (!_started) {
      await start(xid);
    }
    if (!_ended) {
      await end(xid);
    }
  }

  @override
  Future<void> commit(Xid xid) async {
    _ensureActive(xid);
    await _ensureEnded(xid);

    if (_resources.isEmpty) {
      _resolved = true;
      return;
    }

    // One participant: skip prepare entirely, the XA one-phase optimization.
    if (_resources.length == 1) {
      try {
        await _resources.single.commit(xid, onePhase: true);
      } on Object catch (error) {
        _resolved = true;
        throw TransactionSystemException('XA one-phase commit failed; outcome is uncertain', error);
      }
      _resolved = true;
      return;
    }

    final prepared = <XaResource>[];
    try {
      for (final resource in _resources) {
        final result = await resource.prepare(xid);
        if (!result.isReadOnly()) {
          prepared.add(resource);
        }
      }
    } on Object catch (error) {
      await _rollbackAll(xid);
      _resolved = true;
      throw TransactionSystemException('XA prepare failed; all branches were rolled back', error);
    }

    try {
      for (final resource in prepared) {
        await resource.commit(xid, onePhase: false);
      }
    } on Object catch (error) {
      _resolved = true;
      throw TransactionSystemException(
        'XA commit failed after prepare; some branches may be committed (heuristic hazard)',
        error,
      );
    }

    _resolved = true;
  }

  @override
  Future<void> commitOnePhase(Xid xid) async {
    _ensureActive(xid);
    await _ensureEnded(xid);

    if (_resources.length > 1) {
      throw TransactionSystemException(
        'XA one-phase commit requires at most one enlisted resource, found ${_resources.length}; use commit instead',
      );
    }
    if (_resources.isEmpty) {
      _resolved = true;
      return;
    }

    try {
      await _resources.single.commit(xid, onePhase: true);
    } on Object catch (error) {
      _resolved = true;
      throw TransactionSystemException('XA one-phase commit failed; outcome is uncertain', error);
    }

    _resolved = true;
  }

  @override
  Future<void> rollback(Xid xid) async {
    _ensureActive(xid);

    Object? failure;
    if (_suspended) {
      try {
        await resume(xid);
      } on Object catch (error) {
        failure ??= error;
      }
    }

    if (failure == null && _started && !_ended) {
      try {
        await end(xid);
      } on Object catch (error) {
        failure ??= error;
      }
    }

    // A failed resume or end already rolled every branch back and resolved the
    // transaction; do not issue a second rollback.
    if (failure != null && _resolved) {
      throw TransactionSystemException('XA rollback failed for at least one branch', failure);
    }

    for (final resource in _resources.reversed) {
      try {
        await resource.rollback(xid);
      } on Object catch (error) {
        failure ??= error;
      }
    }

    _resolved = true;
    if (failure != null) {
      throw TransactionSystemException('XA rollback failed for at least one branch', failure);
    }
  }

  /// {@template jetleaf_default_xa_transaction_manager_rollback_all}
  /// Rolls every enlisted branch back, best effort, in reverse order.
  ///
  /// Used after a prepare failure: each rollback error is swallowed so the
  /// original prepare error stays the one reported to the caller.
  /// {@endtemplate}
  Future<void> _rollbackAll(Xid xid) async {
    for (final resource in _resources.reversed) {
      try {
        await resource.rollback(xid);
      } on Object {
        // Best effort: the original prepare failure is the meaningful error.
      }
    }
  }

  @override
  Future<List<Xid>> recover() async {
    final recovered = <Xid>[];
    for (final resource in _resources) {
      recovered.addAll(await resource.recover());
    }
    return recovered;
  }
}