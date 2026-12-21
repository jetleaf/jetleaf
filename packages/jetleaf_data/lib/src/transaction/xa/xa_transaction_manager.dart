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
/// - [commit] performs prepare-then-commit; if any prepare fails every branch
///   is rolled back.
/// - [commitOnePhase] skips prepare for single-resource transactions.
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
  /// Must be called after [begin] and before the decision phase. Enlisting the
  /// same resource twice is ignored by the default implementation, which
  /// compares by identity.
  ///
  /// ### Throws
  /// [TransactionSystemException] when no transaction is active.
  /// {@endtemplate}
  void enlist(XaResource resource);

  /// {@template jetleaf_xa_transaction_manager_get_enlisted_resources}
  /// Returns the enlisted resources in enlistment order.
  ///
  /// ### Returns
  /// An unmodifiable view of the participants of the active transaction.
  /// {@endtemplate}
  List<XaResource> getEnlistedResources();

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
  /// Commits every branch directly, without a prepare phase.
  ///
  /// Intended for a transaction with a single participant. If one branch
  /// fails, later branches are not attempted and the outcome is uncertain.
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
/// 1. [begin] allocates an [Xid] and clears the participant list.
/// 2. [enlist] registers each [XaResource] once (by identity).
/// 3. [commit] calls `prepare` on every resource. A branch answering
///    [XaPrepareResult.readOnly] is skipped in phase two.
/// 4. If every prepare succeeds, each prepared branch is committed with
///    `onePhase` set only when it is the sole prepared branch.
/// 5. If a prepare throws, every enlisted branch is rolled back and a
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
///   transaction before the first is resolved. There is no propagation, no
///   suspension and no `Transaction` object.
/// - **No transaction interposition**: resources are expected to be started
///   and ended by the caller (or by a surrounding transaction algorithm); the
///   manager only drives prepare/commit/rollback.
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
  static final Class<DefaultXaTransactionManager> CLASS =
      Class<DefaultXaTransactionManager>(null, PackageNames.DATA);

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
    final xid = Xid.generate(formatId: _formatId, branchQualifier: _branchQualifier);
    _activeXid = xid;
    return xid;
  }

  @override
  Xid? getActiveXid() => _activeXid;

  @override
  void enlist(XaResource resource) {
    _ensureActive();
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
  Future<void> commit(Xid xid) async {
    _ensureActive(xid);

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
      for (var index = 0; index < prepared.length; index++) {
        final onePhase = prepared.length == 1;
        await prepared[index].commit(xid, onePhase: onePhase);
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

    try {
      for (final resource in _resources) {
        await resource.commit(xid, onePhase: true);
      }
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
    StackTrace? failureStack;
    for (final resource in _resources.reversed) {
      try {
        await resource.rollback(xid);
      } on Object catch (error, stack) {
        failure ??= error;
        failureStack ??= stack;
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
