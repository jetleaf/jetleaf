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

/// {@template jetleaf_xid}
/// Identifier of one XA branch: a global transaction id plus a branch
/// qualifier.
///
/// It mirrors the X/Open `Xid` structure: [getFormatId] identifies the id
/// format, [getGlobalTransactionId] is shared by every branch of the same
/// distributed transaction and [getBranchQualifier] distinguishes the
/// resources enlisted in it. Instances are immutable and compare by value.
///
/// ### Example
/// ```dart
/// final xid = Xid.generate(branchQualifier: 'orders-db');
/// ```
///
/// ### See Also
/// - [XaResource]
/// - [XaTransactionManager]
/// {@endtemplate}
final class Xid with EqualsAndHashCode {
  /// {@template jetleaf_xid_class}
  /// Reflective [Class] handle for [Xid].
  /// {@endtemplate}
  static final Class<Xid> CLASS = Class<Xid>(null, PackageNames.DATA);

  /// {@template jetleaf_xid_sequence_field}
  /// Process-wide counter used by [Xid.generate].
  ///
  /// It makes two generated ids in the same process distinct even within one
  /// microsecond. It is not persisted and restarts with the process.
  /// {@endtemplate}
  static int _sequence = 0;

  /// {@template jetleaf_xid_format_id_field}
  /// The id format, `-1` when opaque.
  ///
  /// Returned by [getFormatId] and compared as part of equality.
  /// {@endtemplate}
  final int _formatId;

  /// {@template jetleaf_xid_global_transaction_id_field}
  /// Bytes shared by every branch of the distributed transaction.
  ///
  /// Stored as an unmodifiable copy of the constructor argument and returned by
  /// [getGlobalTransactionId].
  /// {@endtemplate}
  final List<int> _globalTransactionId;

  /// {@template jetleaf_xid_branch_qualifier_field}
  /// Bytes distinguishing this branch from the others.
  ///
  /// Stored as an unmodifiable copy of the constructor argument and returned by
  /// [getBranchQualifier].
  /// {@endtemplate}
  final List<int> _branchQualifier;

  /// {@template jetleaf_xid_constructor}
  /// Creates an identifier from raw components.
  ///
  /// ### Parameters
  /// - [formatId]: the id format, `-1` by default (opaque).
  /// - [globalTransactionId]: bytes shared by all branches.
  /// - [branchQualifier]: bytes identifying the branch. Defaults to empty.
  ///
  /// Both byte lists are copied into unmodifiable views.
  /// {@endtemplate}
  Xid({
    int formatId = -1,
    required List<int> globalTransactionId,
    List<int> branchQualifier = const [],
  })  : _formatId = formatId,
        _globalTransactionId = List<int>.unmodifiable(globalTransactionId),
        _branchQualifier = List<int>.unmodifiable(branchQualifier);

  /// {@template jetleaf_xid_generate}
  /// Creates a unique identifier using a timestamp and a process counter.
  ///
  /// The global id is derived from the current microsecond timestamp and a
  /// monotonically increasing counter, so two calls in one process never
  /// collide. It is not globally unique across processes without a coordinator;
  /// that is the transaction manager's job.
  ///
  /// ### Parameters
  /// - [formatId]: the id format. Defaults to `-1`.
  /// - [branchQualifier]: human-readable branch tag encoded as UTF-16 code
  ///   units. Defaults to empty.
  /// {@endtemplate}
  factory Xid.generate({int formatId = -1, String branchQualifier = ''}) {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final sequence = _sequence++;
    final global = '$stamp-$sequence'.codeUnits;
    return Xid(
      formatId: formatId,
      globalTransactionId: global,
      branchQualifier: branchQualifier.codeUnits,
    );
  }

  /// {@template jetleaf_xid_get_format_id}
  /// Returns the id format.
  ///
  /// ### Returns
  /// The format id, `-1` when it was not specified.
  /// {@endtemplate}
  int getFormatId() => _formatId;

  /// {@template jetleaf_xid_get_global_transaction_id}
  /// Returns the global transaction id bytes.
  ///
  /// ### Returns
  /// The unmodifiable byte list shared by every branch.
  /// {@endtemplate}
  List<int> getGlobalTransactionId() => _globalTransactionId;

  /// {@template jetleaf_xid_get_branch_qualifier}
  /// Returns the branch qualifier bytes.
  ///
  /// ### Returns
  /// The unmodifiable byte list identifying this branch.
  /// {@endtemplate}
  List<int> getBranchQualifier() => _branchQualifier;

  @override
  List<Object?> equalizedProperties() => [_formatId, _globalTransactionId, _branchQualifier];
}

/// {@template jetleaf_xa_resource_state}
/// Lifecycle state of an [XaResource] branch.
///
/// A branch moves from [idle] through [active] and [ended] to [prepared], and
/// finally to [committed] or [rolledBack]. [failed] records a step that threw
/// instead of finishing. The enum is descriptive: the resource implementation
/// decides when each state applies.
///
/// ### Values
/// - [idle]: no branch started.
/// - [active]: started, work in progress.
/// - [ended]: work finished, ready to prepare.
/// - [prepared]: prepared and waiting for the commit/rollback decision.
/// - [committed]: committed.
/// - [rolledBack]: rolled back.
/// - [failed]: a prepare/commit/rollback step failed.
///
/// ### See Also
/// - [XaResource]
/// {@endtemplate}
enum XaResourceState {
  /// No branch started.
  idle,

  /// Branch started; work in progress.
  active,

  /// Work finished; ready for prepare.
  ended,

  /// Prepared; awaiting the final decision.
  prepared,

  /// Committed.
  committed,

  /// Rolled back.
  rolledBack,

  /// A coordination step failed.
  failed;

  /// {@template jetleaf_xa_resource_state_is_terminal}
  /// Returns `true` for [committed] and [rolledBack].
  ///
  /// A terminal branch has been resolved and needs no further coordination.
  /// [failed] is not terminal, because an operator may still resolve it.
  ///
  /// ### Returns
  /// `true` when the branch reached a final outcome.
  /// {@endtemplate}
  bool isTerminal() => this == committed || this == rolledBack;

  /// {@template jetleaf_xa_resource_state_is_prepared}
  /// Returns `true` when the branch is [prepared] or already [committed].
  ///
  /// Both states mean the prepare phase succeeded, so [XaResource.commit] may
  /// be called.
  ///
  /// ### Returns
  /// `true` for [prepared] and [committed].
  /// {@endtemplate}
  bool isPrepared() => this == prepared || this == committed;
}

/// {@template jetleaf_xa_prepare_result}
/// Outcome of preparing an [XaResource] branch.
///
/// The transaction manager reads it to decide whether a branch participates in
/// phase two: a [readOnly] branch did no work and is skipped, while a
/// [prepared] branch must be committed or rolled back.
///
/// ### Values
/// - [prepared]: the branch is ready and must be committed or rolled back.
/// - [readOnly]: the branch did no work and needs no commit (XA_RDONLY).
///
/// ### See Also
/// - [XaResource.prepare]
/// {@endtemplate}
enum XaPrepareResult {
  /// The branch is prepared and needs a commit.
  prepared,

  /// The branch is read-only and needs no commit.
  readOnly;

  /// {@template jetleaf_xa_prepare_result_is_read_only}
  /// Returns `true` for [readOnly].
  ///
  /// The manager uses it to skip the commit phase for branches that did no
  /// work.
  ///
  /// ### Returns
  /// `true` when the branch needs no commit.
  /// {@endtemplate}
  bool isReadOnly() => this == readOnly;
}

/// {@template jetleaf_xa_resource}
/// One participant in a distributed (XA) transaction.
///
/// A resource is typically a database connection to one system. It follows the
/// XA state machine: [start] a branch, do the work, [end] it, then the
/// transaction manager calls [prepare], and finally [commit] or [rollback].
/// [recover] lists branches left prepared after a crash.
///
/// ### Contract and invariants
/// - [prepare] returns [XaPrepareResult.prepared] when the branch must be
///   committed, or [XaPrepareResult.readOnly] when it did no work.
/// - After a successful [prepare], [commit] and [rollback] are the only valid
///   terminal operations.
/// - [commit] with `onePhase: true` skips the separate prepare phase.
/// - Implementations must be resilient to repeated [rollback] calls.
///
/// ### See Also
/// - [XaTransactionManager]
/// - [InMemoryXaResource]
/// {@endtemplate}
abstract interface class XaResource {
  /// {@template jetleaf_xa_resource_class}
  /// Reflective [Class] handle for [XaResource].
  /// {@endtemplate}
  static final Class<XaResource> CLASS = Class<XaResource>(null, PackageNames.DATA);

  /// {@template jetleaf_xa_resource_start}
  /// Starts a branch for [xid].
  ///
  /// Called before any work is done on the resource. The branch becomes
  /// [XaResourceState.active] until [end] is called.
  /// {@endtemplate}
  Future<void> start(Xid xid);

  /// {@template jetleaf_xa_resource_end}
  /// Ends the work on the branch for [xid], making it ready to prepare.
  ///
  /// After this call the resource may be asked to [prepare], then [commit] or
  /// [rollback].
  /// {@endtemplate}
  Future<void> end(Xid xid);

  /// {@template jetleaf_xa_resource_prepare}
  /// Prepares the branch for commit.
  ///
  /// The resource must have ended the branch first. A resource that did no
  /// work may answer [XaPrepareResult.readOnly] and be skipped in phase two.
  ///
  /// ### Returns
  /// [XaPrepareResult.prepared] or [XaPrepareResult.readOnly].
  /// {@endtemplate}
  Future<XaPrepareResult> prepare(Xid xid);

  /// {@template jetleaf_xa_resource_commit}
  /// Commits the branch.
  ///
  /// Normally called after a successful [prepare]. A commit failure can leave
  /// the branch in an uncertain state; the caller should treat it as a
  /// heuristic hazard rather than assume a rollback happened.
  ///
  /// ### Parameters
  /// - [xid]: the branch.
  /// - [onePhase]: when `true`, commit without a prior prepare.
  /// {@endtemplate}
  Future<void> commit(Xid xid, {bool onePhase = false});

  /// {@template jetleaf_xa_resource_rollback}
  /// Rolls the branch back.
  ///
  /// Implementations must tolerate repeated calls, because recovery and
  /// cleanup paths may retry a rollback.
  /// {@endtemplate}
  Future<void> rollback(Xid xid);

  /// {@template jetleaf_xa_resource_recover}
  /// Returns branches that are prepared but not yet resolved.
  ///
  /// Used after a crash to find in-doubt branches. The list may be empty.
  /// {@endtemplate}
  Future<List<Xid>> recover();
}
