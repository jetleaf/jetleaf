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

import '../../annotation/transactional.dart';

/// {@template jetleaf_transaction_definition}
/// Immutable description of how one logical transaction should execute.
///
/// A transaction definition groups the attributes a transaction manager needs
/// before it touches a connection: the [Propagation] rule, the [Isolation]
/// level, a timeout, a read-only hint, the throwable types that force or forbid
/// a rollback, and an optional name. It carries no runtime state - the manager
/// reads it to decide whether to join an existing transaction, start a new one
/// or run without one, and the resulting `TransactionStatus` keeps the
/// definition accessible through `TransactionContext.getDefinition` for the
/// lifetime of the transaction.
///
/// The attribute groups are:
/// - **Propagation** - whether a transaction must, may or must not exist, see
///   [getPropagation].
/// - **Isolation** - the SQL isolation level for a new transaction, see
///   [getIsolation].
/// - **Timeout** - the maximum duration before the transaction is rolled back,
///   see [getTimeoutSeconds].
/// - **Read-only** - a hint that the transaction performs no writes, see
///   [isReadOnly].
/// - **Rollback rules** - which throwables force or forbid a rollback, see
///   [getRollbackFor] and [getNoRollbackFor].
/// - **Name** - an optional label used in logs and error messages, see
///   [getName].
///
/// ### Contract and invariants
/// - Implementations are immutable descriptions; one definition may be shared
///   by several transactions.
/// - [getRollbackFor] and [getNoRollbackFor] never return `null`; an empty list
///   means no rule of that kind.
/// - Exclusions from [getNoRollbackFor] take precedence over inclusions from
///   [getRollbackFor] when deciding whether to roll back.
///
/// ### Implementations
/// - [DefaultTransactionDefinition] - the immutable value object built from a
///   `Transactional` annotation and used as the manager's fallback.
///
/// ### See Also
/// - [Propagation]
/// - [Isolation]
/// - [DefaultTransactionDefinition]
/// - [PlatformTransactionManager]
/// - [TransactionStatus]
/// {@endtemplate}
abstract interface class TransactionDefinition {
  /// {@template jetleaf_transaction_definition_class}
  /// Reflective [Class] handle for [TransactionDefinition].
  ///
  /// The handle describes the interface itself: it carries the interface type
  /// and the [PackageNames.DATA] namespace rather than a loaded declaration.
  /// Framework code uses such `CLASS` constants to refer to a type when
  /// registering or comparing types in the container, without needing the type
  /// to be instantiable.
  ///
  /// ### Notes
  /// The declaration payload is `null`; use the `Class` resolution API when a
  /// full declaration is needed.
  ///
  /// ### See Also
  /// - [DefaultTransactionDefinition.CLASS]
  /// {@endtemplate}
  static final Class<TransactionDefinition> CLASS = Class<TransactionDefinition>(null, PackageNames.DATA);

  /// {@template jetleaf_transaction_definition_get_propagation}
  /// Returns the [Propagation] rule that governs how this transaction relates
  /// to an already-running one.
  ///
  /// This is the first attribute a transaction manager reads. It decides
  /// whether the call joins the ambient transaction, starts a new one,
  /// suspends the current one, runs without a transaction, or fails when the
  /// presence of a transaction does not match the requirement (for example
  /// [Propagation.mandatory] without an active transaction).
  ///
  /// ### Returns
  /// The requested propagation, never `null`. [DefaultTransactionDefinition]
  /// defaults to [Propagation.required].
  ///
  /// ### See Also
  /// - [Propagation]
  /// - [getIsolation]
  /// {@endtemplate}
  Propagation getPropagation();

  /// {@template jetleaf_transaction_definition_get_isolation}
  /// Returns the [Isolation] level requested for the transaction.
  ///
  /// The level is applied to the underlying resource only when a new physical
  /// transaction is started, and only if the resource reports support for
  /// isolation levels. [Isolation.defaultIsolation] means "leave the driver's
  /// default untouched". A participant that joins an existing transaction may
  /// request the same level or [Isolation.defaultIsolation]; requesting a
  /// different level is rejected by the manager.
  ///
  /// ### Returns
  /// The requested isolation, never `null`. [DefaultTransactionDefinition]
  /// defaults to [Isolation.defaultIsolation].
  ///
  /// ### See Also
  /// - [Isolation]
  /// - [getPropagation]
  /// {@endtemplate}
  Isolation getIsolation();

  /// {@template jetleaf_transaction_definition_get_timeout_seconds}
  /// Returns the transaction timeout in seconds, or a non-positive value for
  /// no timeout.
  ///
  /// The timeout is measured from the moment the physical transaction starts.
  /// The manager checks whether it has elapsed before a participant joins or
  /// nests in the transaction, around statements run through the
  /// transaction-bound client, and before committing; when it has, the
  /// transaction is marked rollback-only and fails with a timeout exception.
  /// A value of `0` (or less) disables the check.
  ///
  /// ### Returns
  /// The timeout in seconds. [DefaultTransactionDefinition] defaults to `30`.
  ///
  /// ### See Also
  /// - [isReadOnly]
  /// {@endtemplate}
  int getTimeoutSeconds();

  /// {@template jetleaf_transaction_definition_is_read_only}
  /// Returns `true` when the transaction is a read-only hint.
  ///
  /// For a new transaction the flag is passed to the resource so the driver
  /// can optimize or reject writes. For a participant, a read-only definition
  /// may only join a read-only transaction; joining a read-write one is
  /// rejected. Registered synchronizations also receive the flag in their
  /// before-commit callback.
  ///
  /// ### Returns
  /// `true` for read-only transactions, `false` otherwise.
  /// [DefaultTransactionDefinition] defaults to `false`.
  ///
  /// ### See Also
  /// - [getTimeoutSeconds]
  /// {@endtemplate}
  bool isReadOnly();

  /// {@template jetleaf_transaction_definition_get_rollback_for}
  /// Returns the throwable types that force a rollback.
  ///
  /// When an invocation fails, the interceptor checks the thrown object
  /// against these types (by class name and by subtype) and rolls back if one
  /// matches, unless [getNoRollbackFor] also matches. An empty list means no
  /// throwable triggers a rollback by inclusion alone.
  ///
  /// ### Returns
  /// The rollback types; never `null`. [DefaultTransactionDefinition]
  /// defaults to `Exception` and `Error`.
  ///
  /// ### See Also
  /// - [getNoRollbackFor]
  /// - [ClassType]
  /// {@endtemplate}
  List<ClassType<dynamic>> getRollbackFor();

  /// {@template jetleaf_transaction_definition_get_no_rollback_for}
  /// Returns the throwable types exempt from triggering a rollback.
  ///
  /// Exclusions win over inclusions: if a thrown object matches a type in this
  /// list, the transaction commits even when the same object also matches
  /// [getRollbackFor].
  ///
  /// ### Returns
  /// The exempted types; never `null`, possibly empty.
  /// [DefaultTransactionDefinition] defaults to an empty list.
  ///
  /// ### See Also
  /// - [getRollbackFor]
  /// - [ClassType]
  /// {@endtemplate}
  List<ClassType<dynamic>> getNoRollbackFor();

  /// {@template jetleaf_transaction_definition_get_name}
  /// Returns the descriptive name of this transaction, if one was set.
  ///
  /// The name is informational only: it appears in log messages and exception
  /// text so a failure can be traced back to the annotated method that opened
  /// the transaction. It has no effect on propagation, isolation or rollback.
  ///
  /// ### Returns
  /// The name, or `null` when unnamed. [DefaultTransactionDefinition] defaults
  /// to `null`; the `@Transactional` interceptor supplies
  /// `<declaringClass>#<method>`.
  ///
  /// ### See Also
  /// - [getPropagation]
  /// {@endtemplate}
  String? getName();
}