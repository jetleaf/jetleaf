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

import '../definition/transaction_definition.dart';
import './transaction_context.dart';

/// {@template jetleaf_transaction_status_type}
/// Runtime status handle for one participant in a transaction.
///
/// A `TransactionStatus` is what `PlatformTransactionManager.getTransaction`
/// returns to describe the participant it just prepared: whether a new
/// physical transaction was started, whether a savepoint was created for a
/// nested scope, whether the shared transaction is rollback-only, and which
/// [TransactionContext] the participant is bound to.
///
/// You do not construct a status. The transaction manager creates one per
/// `getTransaction` call, hands it to the callback being executed through
/// `TransactionTemplate`, and consumes it again in `commit` or `rollback`. A
/// participant that only joined an existing transaction still receives its
/// own status, but shares the context of the outer one.
///
/// ### Contract and invariants
/// - A status is used once: after `commit` or `rollback` the manager calls
///   [markCompleted], and a second completion attempt is rejected.
/// - [isNewTransaction] is the discriminator the manager uses. Only a status
///   that started the physical transaction can commit or roll it back; a
///   savepoint status releases or rolls back to its savepoint instead, and a
///   participating status can at most mark the shared transaction
///   rollback-only.
/// - [isRollbackOnly] and [setRollbackOnly] act on the shared
///   [TransactionContext], not on this status alone, so one inner participant
///   can doom the whole physical transaction.
/// - [getContext] is `null` for non-transactional boundaries; the
///   rollback-only and savepoint operations are then no-ops or report
///   `false`.
///
/// ### Notes
/// This is an interface. `DefaultTransactionStatus` is the implementation in
/// this package, and other managers may supply their own.
///
/// ### See Also
/// - `DefaultTransactionStatus`
/// - [TransactionContext]
/// - [TransactionDefinition]
/// {@endtemplate}
abstract interface class TransactionStatus {
  /// {@template jetleaf_transaction_status_class_handle}
  /// Reflective type handle for [TransactionStatus].
  ///
  /// [Class] is Jetleaf's runtime type descriptor: framework code uses it to
  /// identify a type, look up its metadata and resolve pod registrations
  /// without a Dart mirror. Passing `null` as the domain selects the current
  /// protection domain, and [PackageNames.DATA] scopes the handle to this
  /// package.
  ///
  /// ### Notes
  /// The handle is a static constant shared by every user of the interface.
  /// It is created once and never changes.
  /// {@endtemplate}
  static final Class<TransactionStatus> CLASS = Class<TransactionStatus>(null, PackageNames.DATA);

  /// {@template jetleaf_transaction_status_get_definition}
  /// Returns the [TransactionDefinition] that governs this participant.
  ///
  /// The definition carries propagation, isolation, timeout, read-only and
  /// rollback rules. A participant that joined an existing transaction may
  /// have a different definition from the physical transaction it runs in:
  /// compare with `getContext()?.getDefinition()` when you need the effective
  /// one. Timeout, for example, is measured against the context's definition,
  /// not necessarily this one.
  ///
  /// ### Returns
  /// The definition passed to `getTransaction`, or a default definition when
  /// the caller passed `null`.
  /// {@endtemplate}
  TransactionDefinition getDefinition();

  /// {@template jetleaf_transaction_status_is_new_transaction}
  /// Returns whether this participant started the physical transaction.
  ///
  /// `true` only for the status that actually began a new transaction, which
  /// is the one allowed to commit or roll back the resource. Participants that
  /// joined an existing transaction, nested savepoint scopes and unbound
  /// statuses return `false`; the manager then works on the savepoint or only
  /// marks the shared transaction rollback-only.
  ///
  /// ### Returns
  /// `true` for a freshly started transaction, otherwise `false`.
  /// {@endtemplate}
  bool isNewTransaction();

  /// {@template jetleaf_transaction_status_is_nested_transaction}
  /// Returns whether this participant created a savepoint inside an existing
  /// transaction.
  ///
  /// Set when a nested propagation boundary turns an existing transaction
  /// into a savepoint scope. It is reported separately from [hasSavepoint];
  /// do not infer one from the other.
  ///
  /// ### Returns
  /// `true` for a savepoint scope, otherwise `false`.
  /// {@endtemplate}
  bool isNestedTransaction();

  /// {@template jetleaf_transaction_status_has_savepoint}
  /// Returns whether this participant operates on a savepoint.
  ///
  /// The manager checks it after [isNewTransaction] to choose between
  /// physical commit/rollback and savepoint release/rollback. For the default
  /// implementation it is exactly `getSavepointName() != null`.
  ///
  /// ### Returns
  /// `true` when a savepoint name is available, otherwise `false`.
  /// {@endtemplate}
  bool hasSavepoint();

  /// {@template jetleaf_transaction_status_get_savepoint_name}
  /// Returns the name of the savepoint owned by this participant, or `null`.
  ///
  /// Names are produced by the transaction context and passed to the
  /// resource's savepoint operations when the scope is released or rolled
  /// back. `null` means there is no savepoint to act on.
  ///
  /// ### Returns
  /// The savepoint name, or `null` when [hasSavepoint] is `false`.
  /// {@endtemplate}
  String? getSavepointName();

  /// {@template jetleaf_transaction_status_is_rollback_only}
  /// Returns whether the shared transaction is marked rollback-only.
  ///
  /// The flag lives on the [TransactionContext], so every participant bound to
  /// the same physical transaction observes the same value. When it is `true`
  /// the manager rolls back instead of committing, and the outer boundary can
  /// surface an unexpected-rollback error.
  ///
  /// ### Returns
  /// `true` if any participant requested a rollback, otherwise `false`. Also
  /// `false` when there is no context.
  /// {@endtemplate}
  bool isRollbackOnly();

  /// {@template jetleaf_transaction_status_set_rollback_only}
  /// Marks the shared transaction rollback-only.
  ///
  /// An inner participant calls this when it wants the outer transaction to
  /// roll back even though the inner scope's work succeeded. It is a request,
  /// not an immediate rollback: the physical transaction is rolled back when
  /// the outermost boundary completes.
  ///
  /// ### Behavior
  /// The call is delegated to the context. A status without a context (an
  /// unbound status) silently does nothing.
  /// {@endtemplate}
  void setRollbackOnly();

  /// {@template jetleaf_transaction_status_is_completed}
  /// Returns whether commit or rollback already processed this status.
  ///
  /// The manager sets it in a `finally` block as part of completion, so it is
  /// `true` even when the commit or rollback itself failed. Completing a
  /// status twice is rejected by the manager with an `IllegalStateException`.
  ///
  /// ### Returns
  /// `true` after the first completion attempt, otherwise `false`.
  /// {@endtemplate}
  bool isCompleted();

  /// {@template jetleaf_transaction_status_mark_completed}
  /// Records that this status has been completed.
  ///
  /// Called by the transaction manager at the end of commit and rollback. It
  /// only flips a flag; it does not touch the resource, the context or any
  /// synchronization callback.
  /// {@endtemplate}
  void markCompleted();

  /// {@template jetleaf_transaction_status_is_read_only}
  /// Returns whether the transaction is read-only.
  ///
  /// Read-only is a hint from the [TransactionDefinition] that the resource
  /// may use to optimize or to reject writes. It is decided when the
  /// transaction starts and is not changed afterwards.
  ///
  /// ### Notes
  /// The value comes from this participant's definition. The physical
  /// transaction applied the read-only hint of the definition it was started
  /// with, so the two can differ for a participating status.
  ///
  /// ### Returns
  /// `true` when the definition marks the transaction read-only.
  /// {@endtemplate}
  bool isReadOnly();

  /// {@template jetleaf_transaction_status_get_suspended_resources}
  /// Returns the resources suspended while this transaction ran, if any.
  ///
  /// When a propagation needs to pause an outer transaction (`requiresNew`,
  /// `notSupported`), the manager suspends its context and stores it here; the
  /// same object is resumed when this transaction completes. The type is
  /// [Object] because a manager for another backend may suspend something
  /// other than a [TransactionContext].
  ///
  /// ### Returns
  /// The suspended value, or `null` when nothing was suspended.
  /// {@endtemplate}
  Object? getSuspendedResources();

  /// {@template jetleaf_transaction_status_get_context}
  /// Returns the [TransactionContext] shared by the participants of the
  /// physical transaction, or `null` when running non-transactionally.
  ///
  /// `null` appears for the unbound statuses used by `Propagation.supports`
  /// and `Propagation.notSupported` when no transaction was active, and for
  /// `Propagation.never`. Rollback-only, savepoint and synchronization
  /// operations are meaningful only when a context exists.
  ///
  /// ### Returns
  /// The bound context, or `null`.
  /// {@endtemplate}
  TransactionContext? getContext();
}
