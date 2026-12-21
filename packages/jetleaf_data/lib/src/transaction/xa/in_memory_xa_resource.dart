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

import './xa_resource.dart';

/// {@template jetleaf_in_memory_xa_resource}
/// Test [XaResource] that records every coordination call in memory.
///
/// It models a well-behaved participant: [start]/[end] move a branch through
/// [XaResourceState.active] to [XaResourceState.ended], [prepare] moves it to
/// [XaResourceState.prepared] and [commit]/[rollback] finish it. Failure
/// injection ([failPrepare], [failCommit], [failRollback]) lets tests exercise
/// the transaction manager's error paths without a real database.
///
/// ### Example
/// ```dart
/// final resource = InMemoryXaResource(failPrepare: true);
/// final manager = DefaultXaTransactionManager();
/// final xid = manager.begin();
/// manager.enlist(resource);
/// await expectLater(manager.commit(xid), throwsA(isA<TransactionSystemException>()));
/// ```
///
/// ### See Also
/// - [XaResource]
/// - [DefaultXaTransactionManager]
/// {@endtemplate}
final class InMemoryXaResource implements XaResource {
  /// {@template jetleaf_in_memory_xa_resource_class}
  /// Reflective [Class] handle for [InMemoryXaResource].
  /// {@endtemplate}
  static final Class<InMemoryXaResource> CLASS = Class<InMemoryXaResource>(null, PackageNames.DATA);

  /// {@template jetleaf_in_memory_xa_resource_log_field}
  /// Ordered record of every coordination call, exposed by [getLog].
  ///
  /// Entries look like `start:<gid>` or `commit:<gid>:onePhase=true`, so a test
  /// can assert both the order and the arguments of the calls.
  /// {@endtemplate}
  final List<String> _log = <String>[];

  /// {@template jetleaf_in_memory_xa_resource_states_field}
  /// Last recorded [XaResourceState] per branch, read by [getState].
  ///
  /// A missing entry means the branch has not been touched and is reported as
  /// [XaResourceState.idle].
  /// {@endtemplate}
  final Map<Xid, XaResourceState> _states = <Xid, XaResourceState>{};

  /// {@template jetleaf_in_memory_xa_resource_read_only_field}
  /// Whether [prepare] answers [XaPrepareResult.readOnly].
  ///
  /// Fixed at construction and exposed through [isReadOnly].
  /// {@endtemplate}
  final bool _readOnly;

  /// {@template jetleaf_in_memory_xa_resource_fail_prepare}
  /// When `true`, [prepare] throws a [StateError].
  ///
  /// Mutable so a test can turn the failure on or off between phases. The
  /// branch is recorded as [XaResourceState.failed] before the throw.
  /// {@endtemplate}
  bool failPrepare;

  /// {@template jetleaf_in_memory_xa_resource_fail_commit}
  /// When `true`, [commit] throws a [StateError].
  ///
  /// Mutable so a test can inject a commit failure after a successful prepare.
  /// The branch is recorded as [XaResourceState.failed] before the throw.
  /// {@endtemplate}
  bool failCommit;

  /// {@template jetleaf_in_memory_xa_resource_fail_rollback}
  /// When `true`, [rollback] throws a [StateError].
  ///
  /// Mutable so a test can exercise the manager's rollback-failure path. The
  /// branch is recorded as [XaResourceState.failed] before the throw.
  /// {@endtemplate}
  bool failRollback;

  /// {@template jetleaf_in_memory_xa_resource_constructor}
  /// Creates the in-memory resource.
  ///
  /// ### Parameters
  /// - [readOnly]: when `true`, [prepare] answers
  ///   [XaPrepareResult.readOnly].
  /// - [failPrepare], [failCommit], [failRollback]: initial failure injection.
  /// {@endtemplate}
  InMemoryXaResource({
    bool readOnly = false,
    this.failPrepare = false,
    this.failCommit = false,
    this.failRollback = false,
  }) : _readOnly = readOnly;

  /// {@template jetleaf_in_memory_xa_resource_is_read_only}
  /// Returns whether this resource reports itself read-only at prepare.
  ///
  /// ### Returns
  /// The `readOnly` value given to the constructor.
  /// {@endtemplate}
  bool isReadOnly() => _readOnly;

  @override
  Future<void> start(Xid xid) async {
    _states[xid] = XaResourceState.active;
    _log.add('start:${xid.getGlobalTransactionId()}');
  }

  @override
  Future<void> end(Xid xid) async {
    _states[xid] = XaResourceState.ended;
    _log.add('end:${xid.getGlobalTransactionId()}');
  }

  @override
  Future<XaPrepareResult> prepare(Xid xid) async {
    if (failPrepare) {
      _states[xid] = XaResourceState.failed;
      _log.add('prepare-failed:${xid.getGlobalTransactionId()}');
      throw IllegalStateException('InMemoryXaResource: prepare failed');
    }

    _states[xid] = XaResourceState.prepared;
    _log.add('prepare:${xid.getGlobalTransactionId()}');
    return _readOnly ? XaPrepareResult.readOnly : XaPrepareResult.prepared;
  }

  @override
  Future<void> commit(Xid xid, {bool onePhase = false}) async {
    if (failCommit) {
      _states[xid] = XaResourceState.failed;
      _log.add('commit-failed:${xid.getGlobalTransactionId()}');
      throw IllegalStateException('InMemoryXaResource: commit failed');
    }

    _states[xid] = XaResourceState.committed;
    _log.add('commit:${xid.getGlobalTransactionId()}:onePhase=$onePhase');
  }

  @override
  Future<void> rollback(Xid xid) async {
    if (failRollback) {
      _states[xid] = XaResourceState.failed;
      _log.add('rollback-failed:${xid.getGlobalTransactionId()}');
      throw IllegalStateException('InMemoryXaResource: rollback failed');
    }

    _states[xid] = XaResourceState.rolledBack;
    _log.add('rollback:${xid.getGlobalTransactionId()}');
  }

  @override
  Future<List<Xid>> recover() async => _states.entries
      .where((entry) => entry.value == XaResourceState.prepared)
      .map((entry) => entry.key)
      .toList(growable: false);

  /// {@template jetleaf_in_memory_xa_resource_get_log}
  /// Returns the recorded operations in order.
  ///
  /// ### Returns
  /// An unmodifiable snapshot of the log entries.
  /// {@endtemplate}
  List<String> getLog() => List<String>.unmodifiable(_log);

  /// {@template jetleaf_in_memory_xa_resource_get_state}
  /// Returns the state recorded for [xid], or [XaResourceState.idle].
  ///
  /// ### Parameters
  /// - [xid]: the branch to inspect.
  ///
  /// ### Returns
  /// The last state written for the branch, or [XaResourceState.idle] when it
  /// was never touched.
  /// {@endtemplate}
  XaResourceState getState(Xid xid) => _states[xid] ?? XaResourceState.idle;

  /// {@template jetleaf_in_memory_xa_resource_is_committed}
  /// Returns `true` when [xid] committed.
  ///
  /// ### Parameters
  /// - [xid]: the branch to test.
  ///
  /// ### Returns
  /// `true` when [getState] is [XaResourceState.committed].
  /// {@endtemplate}
  bool isCommitted(Xid xid) => getState(xid) == XaResourceState.committed;

  /// {@template jetleaf_in_memory_xa_resource_is_rolled_back}
  /// Returns `true` when [xid] rolled back.
  ///
  /// ### Parameters
  /// - [xid]: the branch to test.
  ///
  /// ### Returns
  /// `true` when [getState] is [XaResourceState.rolledBack].
  /// {@endtemplate}
  bool isRolledBack(Xid xid) => getState(xid) == XaResourceState.rolledBack;

  /// {@template jetleaf_in_memory_xa_resource_get_operation_count}
  /// Returns the number of recorded operations.
  ///
  /// ### Returns
  /// The current log length, useful to assert how many calls a phase made.
  /// {@endtemplate}
  int getOperationCount() => _log.length;
}
