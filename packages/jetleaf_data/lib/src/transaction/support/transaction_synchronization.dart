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

/// {@template jetleaf_transaction_outcome}
/// Final outcome reported to completion callbacks.
///
/// Passed to [TransactionSynchronization.afterCompletion] once the
/// transaction has finished, so a callback can branch on what actually
/// happened instead of guessing from an exception. It is a coarse
/// classification: it does not carry the original error, only the result.
///
/// ### See Also
/// - [TransactionSynchronization]
/// {@endtemplate}
enum TransactionOutcome {
  /// {@template jetleaf_transaction_outcome_committed}
  /// The transaction committed successfully.
  ///
  /// Reported when the driver acknowledged the commit and no participant had
  /// marked the transaction rollback-only.
  /// {@endtemplate}
  committed,

  /// {@template jetleaf_transaction_outcome_rolled_back}
  /// The transaction rolled back.
  ///
  /// Reported when the body failed, a participant marked the transaction
  /// rollback-only, or the commit was turned into a rollback.
  /// {@endtemplate}
  rolledBack,

  /// {@template jetleaf_transaction_outcome_unknown}
  /// The outcome could not be determined (for example a commit failure).
  ///
  /// Reported when the commit attempt itself failed, so the transaction may
  /// have committed or rolled back on the server. Callbacks should treat the
  /// state as uncertain rather than assume either outcome.
  /// {@endtemplate}
  unknown,
}

/// {@template jetleaf_transaction_synchronization}
/// Callback contract for participating in transaction completion.
///
/// Implement this when your code needs to react to the lifecycle of the
/// surrounding transaction rather than to a single statement: flushing a cache
/// after commit, emitting an event only when the transaction succeeded, or
/// cleaning up resources in every case. All hooks are asynchronous and have
/// no-op defaults, so an implementation overrides only the ones it needs.
///
/// Register implementations through `TransactionSynchronizationManager`
/// (or `context.registerSynchronization`) inside a transactional scope. The
/// callbacks are invoked in registration order by the transaction machinery.
///
/// ### Ordering
/// For a successful transaction: [beforeCommit], [afterCommit], then
/// [afterCompletion] with [TransactionOutcome.committed]. On failure:
/// [beforeCompletion], then [afterCompletion] with
/// [TransactionOutcome.rolledBack] (or [TransactionOutcome.unknown] when the
/// outcome cannot be determined). [suspend] and [resume] fire when an outer
/// transaction is paused and restored.
///
/// ### Contract and invariants
/// - [afterCommit] runs only after a successful commit; it cannot roll the
///   transaction back.
/// - [afterCompletion] always runs, whatever the outcome.
/// - A hook that throws propagates to the caller of the transaction and may
///   mask the original result.
///
/// ### See Also
/// - [AbstractTransactionSynchronization]
/// - [TransactionOutcome]
/// {@endtemplate}
abstract interface class TransactionSynchronization {
  /// {@template jetleaf_transaction_synchronization_class_handle}
  /// Reflective [Class] handle for [TransactionSynchronization].
  ///
  /// A [Class] descriptor is JetLeaf's runtime type token, pairing the type
  /// with its package ([PackageNames.DATA]) for reflection. It is declared on
  /// the contract so implementations share one identity.
  /// {@endtemplate}
  static final Class<TransactionSynchronization> CLASS = Class<TransactionSynchronization>(null, PackageNames.DATA);

  /// {@template jetleaf_transaction_synchronization_suspend}
  /// Invoked before the current transaction is suspended.
  ///
  /// Suspension happens when an inner scope needs a different transaction
  /// (for example `Propagation.requiresNew` or `Propagation.notSupported`).
  /// Override it to detach resources that must not leak into the inner scope.
  ///
  /// The default implementation does nothing.
  /// {@endtemplate}
  Future<void> suspend() async {}

  /// {@template jetleaf_transaction_synchronization_resume}
  /// Invoked after the current transaction is resumed.
  ///
  /// The counterpart of [suspend]: it runs when the outer transaction becomes
  /// current again after the inner scope finished. Reattach anything you
  /// detached in [suspend].
  ///
  /// The default implementation does nothing.
  /// {@endtemplate}
  Future<void> resume() async {}

  /// {@template jetleaf_transaction_synchronization_before_commit}
  /// Invoked before a commit, with the read-only flag.
  ///
  /// Use it for work that must happen inside the transaction just before it
  /// ends, such as flushing pending writes. Throwing here aborts the commit and
  /// triggers a rollback.
  ///
  /// ### Parameters
  /// - [readOnly]: `true` when the transaction was declared read-only, so
  ///   callbacks can skip write-side work.
  ///
  /// The default implementation does nothing.
  /// {@endtemplate}
  Future<void> beforeCommit(bool readOnly) async {}

  /// {@template jetleaf_transaction_synchronization_before_completion}
  /// Invoked before commit or rollback.
  ///
  /// Runs on both paths, after [beforeCommit] on success, making it the place
  /// for cleanup that must happen while the transaction is still active.
  ///
  /// The default implementation does nothing.
  /// {@endtemplate}
  Future<void> beforeCompletion() async {}

  /// {@template jetleaf_transaction_synchronization_after_commit}
  /// Invoked after a successful commit.
  ///
  /// The transaction is already durable here, so this hook is the right place
  /// for side effects that must only happen on success (publishing events,
  /// invalidating caches). It cannot change the transaction outcome, and a
  /// throw propagates to the caller.
  ///
  /// The default implementation does nothing.
  /// {@endtemplate}
  Future<void> afterCommit() async {}

  /// {@template jetleaf_transaction_synchronization_after_completion}
  /// Invoked after commit or rollback, with the final [outcome].
  ///
  /// Always runs, so use it for unconditional cleanup such as closing files or
  /// releasing locks. The [outcome] tells you which path was taken, including
  /// [TransactionOutcome.unknown] when the result is uncertain.
  ///
  /// ### Parameters
  /// - [outcome]: the final classification of the transaction.
  ///
  /// The default implementation does nothing.
  /// {@endtemplate}
  Future<void> afterCompletion(TransactionOutcome outcome) async {}
}

/// {@template jetleaf_abstract_transaction_synchronization}
/// Convenience base class implementing every synchronization hook as a no-op.
///
/// Extend it when you care about only one or two callbacks: override those and
/// inherit no-op versions of the rest, instead of writing all six methods.
/// It also keeps your class compiling when a new hook is added to
/// [TransactionSynchronization].
///
/// ### Example
/// ```dart
/// final class AuditSynchronization extends AbstractTransactionSynchronization {
///   @override
///   Future<void> afterCompletion(TransactionOutcome outcome) async {
///     print('transaction finished: $outcome');
///   }
/// }
/// ```
///
/// ### See Also
/// - [TransactionSynchronization]
/// {@endtemplate}
abstract class AbstractTransactionSynchronization implements TransactionSynchronization {
  /// {@template jetleaf_abstract_transaction_synchronization_constructor}
  /// Creates a no-op synchronization base.
  ///
  /// The constructor is `const` and takes no arguments, so a subclass can be a
  /// compile-time constant when it holds no mutable state. All hooks are
  /// inherited from this class as no-ops until a subclass overrides them.
  /// {@endtemplate}
  const AbstractTransactionSynchronization();

  @override
  Future<void> suspend() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> beforeCommit(bool readOnly) async {}

  @override
  Future<void> beforeCompletion() async {}

  @override
  Future<void> afterCommit() async {}

  @override
  Future<void> afterCompletion(TransactionOutcome outcome) async {}
}
