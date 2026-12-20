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
import 'transaction_context.dart';
import 'transaction_status.dart';

/// {@template jetleaf_default_transaction_status_type}
/// Standard [TransactionStatus] implementation produced by the transaction
/// manager.
///
/// One instance describes one participant prepared by `getTransaction`: the
/// definition that governs it, the shared [TransactionContext] it is bound to
/// (if any), whether it started a new physical transaction or a savepoint, the
/// savepoint name, and any resources suspended for it. The manager reads these
/// flags to decide between committing, rolling back, releasing a savepoint or
/// merely marking the shared transaction rollback-only.
///
/// The object is a short-lived handle. Its only mutable state is the completed
/// flag set by `markCompleted`; everything else is fixed at construction.
/// Equality and `toString` come from [EqualsAndHashCode] over
/// `equalizedProperties`, which includes the completed flag.
///
/// ### Contract and invariants
/// - `newTransaction` and `savepoint` are independent: the constructor does
///   not check that a savepoint implies a nested transaction.
/// - `isRollbackOnly` and `setRollbackOnly` forward to the context; with a
///   `null` context they report `false` and do nothing.
/// - `isCompleted` flips to `true` once and is never reset.
///
/// ### See Also
/// - [TransactionStatus]
/// - [TransactionContext]
/// - [TransactionDefinition]
/// {@endtemplate}
final class DefaultTransactionStatus with EqualsAndHashCode implements TransactionStatus {
  /// {@template jetleaf_default_transaction_status_class_handle}
  /// Reflective type handle for [DefaultTransactionStatus].
  ///
  /// [Class] is Jetleaf's runtime type descriptor, used by framework code to
  /// identify the type when looking up metadata and resolving pod
  /// registrations without a Dart mirror. `null` as the domain selects the
  /// current protection domain and [PackageNames.DATA] scopes the handle to
  /// this package.
  ///
  /// ### Notes
  /// The handle is a static constant created once and shared by all users of
  /// the class.
  /// {@endtemplate}
  static final Class<DefaultTransactionStatus> CLASS = Class<DefaultTransactionStatus>(null, PackageNames.DATA);

  /// {@template jetleaf_default_transaction_status_definition_field}
  /// The definition that governs this participant.
  ///
  /// Stored as given to the constructor and returned by `getDefinition`. It is
  /// not copied or validated, and it may differ from the definition of the
  /// context's physical transaction when this participant only joined one.
  /// Never `null`.
  /// {@endtemplate}
  final TransactionDefinition _definition;
  /// {@template jetleaf_default_transaction_status_context_field}
  /// The shared context of the physical transaction, or `null` when unbound.
  ///
  /// Set by the main constructor from its `context` argument, and always
  /// `null` for [DefaultTransactionStatus.unbound]. Returned by `getContext`
  /// and used by `isRollbackOnly` and `setRollbackOnly`.
  /// {@endtemplate}
  final TransactionContext? _context;
  /// {@template jetleaf_default_transaction_status_new_transaction_field}
  /// Whether this participant started the physical transaction.
  ///
  /// Returned by `isNewTransaction`. It is `false` for participating, nested
  /// and unbound statuses.
  /// {@endtemplate}
  final bool _newTransaction;
  /// {@template jetleaf_default_transaction_status_nested_transaction_field}
  /// Whether this participant created a savepoint inside an existing
  /// transaction.
  ///
  /// Returned by `isNestedTransaction`. Defaults to `false` in the
  /// constructor.
  /// {@endtemplate}
  final bool _nestedTransaction;
  /// {@template jetleaf_default_transaction_status_savepoint_field}
  /// The savepoint name owned by this participant, or `null`.
  ///
  /// Returned by `getSavepointName` and drives `hasSavepoint`. Defaults to
  /// `null`.
  /// {@endtemplate}
  final String? _savepoint;
  /// {@template jetleaf_default_transaction_status_suspended_resources_field}
  /// Resources suspended for this transaction, or `null`.
  ///
  /// Returned by `getSuspendedResources` and resumed by the manager after
  /// completion. The type is [Object] because the suspended value is not
  /// necessarily a [TransactionContext].
  /// {@endtemplate}
  final Object? _suspendedResources;
  /// {@template jetleaf_default_transaction_status_completed_field}
  /// Whether commit or rollback already processed this status.
  ///
  /// Starts as `false`, is set by `markCompleted` and read by `isCompleted`.
  /// It is the only field that changes after construction and it participates
  /// in equality.
  /// {@endtemplate}
  bool _completed = false;

  /// {@template jetleaf_default_transaction_status_constructor}
  /// Creates a status for one transaction participant.
  ///
  /// Called by the transaction manager when it prepares a new transaction, a
  /// participating one or a savepoint scope.
  ///
  /// ### Parameters
  /// - [definition]: the definition governing this participant. Required.
  /// - [context]: the shared context, or `null` when unbound. Required, but
  ///   may be `null`.
  /// - [newTransaction]: `true` only when this participant started the
  ///   physical transaction.
  /// - [nestedTransaction]: whether this participant created a savepoint
  ///   inside an existing transaction. Defaults to `false`.
  /// - [savepoint]: the savepoint name, if any. Defaults to `null`.
  /// - [suspendedResources]: resources suspended for this transaction.
  ///   Defaults to `null`.
  ///
  /// ### Behavior
  /// The arguments are stored as-is, with no consistency check, and the
  /// completed flag starts as `false`.
  /// {@endtemplate}
  DefaultTransactionStatus({
    required TransactionDefinition definition,
    required TransactionContext? context,
    required bool newTransaction,
    bool nestedTransaction = false,
    String? savepoint,
    Object? suspendedResources,
  })  : _definition = definition,
        _context = context,
        _newTransaction = newTransaction,
        _nestedTransaction = nestedTransaction,
        _savepoint = savepoint,
        _suspendedResources = suspendedResources;

  /// {@template jetleaf_default_transaction_status_unbound_constructor}
  /// Creates an unbound status for non-transactional execution boundaries.
  ///
  /// Used when no transaction is active for `Propagation.supports`,
  /// `Propagation.notSupported` or `Propagation.never`: there is no context,
  /// no new or nested transaction and no savepoint, so the status can only
  /// report the definition and any suspended resources.
  ///
  /// ### Parameters
  /// - [definition]: the definition governing this participant, positional
  ///   and required.
  /// - [suspendedResources]: resources suspended for it, if any.
  ///
  /// ### Returns
  /// A status whose `getContext` is `null`, whose `isNewTransaction` and
  /// `isNestedTransaction` are `false` and whose `hasSavepoint` is `false`.
  ///
  /// ### Notes
  /// `isRollbackOnly` always reports `false` and `setRollbackOnly` does
  /// nothing on an unbound status, because both delegate to the missing
  /// context.
  /// {@endtemplate}
  DefaultTransactionStatus.unbound(this._definition, {Object? suspendedResources})
      : _context = null,
        _newTransaction = false,
        _nestedTransaction = false,
        _savepoint = null,
        _suspendedResources = suspendedResources;

  @override
  TransactionDefinition getDefinition() => _definition;

  @override
  bool isNewTransaction() => _newTransaction;

  @override
  bool isNestedTransaction() => _nestedTransaction;

  @override
  bool hasSavepoint() => _savepoint != null;

  @override
  String? getSavepointName() => _savepoint;

  @override
  bool isRollbackOnly() => _context?.isRollbackOnly() ?? false;

  @override
  void setRollbackOnly() => _context?.setRollbackOnly(true);

  @override
  bool isCompleted() => _completed;

  @override
  void markCompleted() => _completed = true;

  @override
  bool isReadOnly() => _definition.isReadOnly();

  @override
  TransactionContext? getContext() => _context;

  @override
  Object? getSuspendedResources() => _suspendedResources;

  @override
  List<Object?> equalizedProperties() => [
        _definition,
        _context,
        _newTransaction,
        _nestedTransaction,
        _savepoint,
        _suspendedResources,
        _completed,
      ];
}
