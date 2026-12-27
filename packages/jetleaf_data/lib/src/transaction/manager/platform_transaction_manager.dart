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

import '../definition/transaction_definition.dart';
import '../status/transaction_status.dart';

/// {@template jetleaf_platform_transaction_manager}
/// Central strategy interface in Jetleaf Data's transaction infrastructure.
///
/// A [PlatformTransactionManager] is the seam between a declarative
/// transactional boundary (for example a `@Transactional` method) and the
/// physical resource that actually runs the transaction. Callers never open or
/// close connections themselves: they ask the manager for a [TransactionStatus]
/// with [getTransaction], do their work, then call [commit] or [rollback] on
/// that status. The manager translates the requested [TransactionDefinition]
/// - propagation, isolation, timeout, read-only flag - into resource
/// operations.
///
/// The propagation, suspension, completion and timeout algorithm lives in
/// `AbstractPlatformTransactionManager`; concrete managers such as
/// `DataSourceTransactionManager` only bind it to a resource (a pooled
/// connection, for instance). Application code and the transactional
/// interceptor depend on this interface so they stay independent of the
/// concrete backend.
///
/// ### Contract and invariants
/// - Every status returned by [getTransaction] must eventually be passed to
///   [commit] or [rollback]; leaving one unfinished leaks the physical
///   transaction.
/// - A status is single-use: committing or rolling it back marks it completed,
///   and a second call on it is rejected.
/// - When a propagation joins an existing transaction, [commit] and [rollback]
///   may only release a savepoint or mark the shared transaction rollback-only
///   instead of ending the outer transaction.
///
/// ### See Also
/// - [TransactionDefinition]
/// - [TransactionStatus]
/// - `AbstractPlatformTransactionManager`
/// - `DataSourceTransactionManager`
/// {@endtemplate}
abstract interface class PlatformTransactionManager {
  /// {@template jetleaf_platform_transaction_manager_class}
  /// Reflective [Class] handle for [PlatformTransactionManager].
  ///
  /// A [Class] descriptor names a type at runtime so Jetleaf's reflection and
  /// dependency-injection layers can look it up without importing the concrete
  /// implementation. This handle identifies the interface itself and is tagged
  /// with `PackageNames.DATA`, the package that owns it.
  ///
  /// ### See Also
  /// - [PlatformTransactionManager]
  /// {@endtemplate}
  static final Class<PlatformTransactionManager> CLASS = Class<PlatformTransactionManager>(null, PackageNames.DATA);

  /// {@template jetleaf_platform_transaction_manager_get_transaction}
  /// Returns a [TransactionStatus] for a new or existing transaction according
  /// to [definition].
  ///
  /// This is the entry point of every transactional boundary. The manager reads
  /// the requested propagation from [definition], inspects the ambient
  /// transaction (if any), and either joins it, starts a new physical
  /// transaction, suspends the current one, executes non-transactionally, or
  /// rejects the call. The returned status carries the shared context, the
  /// savepoint name for nested transactions, and any suspended resources that
  /// must be resumed when the boundary finishes.
  ///
  /// ### Parameters
  /// - [definition]: the propagation, isolation, timeout and read-only
  ///   attributes to honour. When it is `null`, a default definition is used
  ///   (`Propagation.required`, driver-default isolation, read-write).
  ///
  /// ### Returns
  /// A [TransactionStatus] describing the participant. Its `isNewTransaction`
  /// flag is `true` only when a fresh physical transaction was started; joining
  /// or non-transactional execution returns `false`.
  ///
  /// ### Throws
  /// - `MandatoryTransactionException` when `Propagation.mandatory` is requested
  ///   with no active transaction.
  /// - `TransactionSystemException` when `Propagation.never` is requested while
  ///   a transaction is active, or when a required second connection exceeds
  ///   the pool capacity.
  /// - `NestedTransactionException` when `Propagation.nested` needs a savepoint
  ///   but the active resource cannot create one.
  /// - `TransactionTimedOutException` when the active transaction has already
  ///   exceeded its timeout and the call tries to join or nest in it; the
  ///   transaction is marked rollback-only.
  /// - `IllegalStateException` when a participating transaction asks for a
  ///   different isolation level, or tries to join a read-only transaction as
  ///   read-write.
  /// {@endtemplate}
  Future<TransactionStatus> getTransaction(TransactionDefinition? definition);

  /// {@template jetleaf_platform_transaction_manager_commit}
  /// Commits the transaction represented by [status], or rolls it back if it
  /// was marked rollback-only.
  ///
  /// For a status that started a new physical transaction, the manager runs the
  /// before-commit callbacks, commits the resource, then runs the after-commit
  /// and after-completion callbacks and releases the resource. For a participant
  /// that only holds a savepoint, it releases that savepoint and leaves the
  /// outer transaction open. Either way the status is marked completed and any
  /// suspended resources are resumed.
  ///
  /// ### Parameters
  /// - [status]: the status returned earlier by [getTransaction].
  ///
  /// ### Throws
  /// - `IllegalStateException` when [status] has already completed.
  /// - `TransactionTimedOutException` when the transaction exceeded its
  ///   timeout; the transaction is rolled back first.
  /// - `UnexpectedRollbackException` when a participant marked the shared
  ///   transaction rollback-only; the transaction is rolled back instead of
  ///   committed.
  /// - `TransactionSystemException` when the commit itself fails; the manager
  ///   attempts a rollback and releases the resource before rethrowing.
  /// {@endtemplate}
  Future<void> commit(TransactionStatus status);

  /// {@template jetleaf_platform_transaction_manager_rollback}
  /// Rolls back the transaction represented by [status], or marks the shared
  /// transaction rollback-only when participating in an outer transaction.
  ///
  /// A new physical transaction is rolled back and its resource released. A
  /// participant with a savepoint rolls back to that savepoint and pops it,
  /// leaving the outer transaction usable. A plain participant with no
  /// savepoint cannot roll back the outer transaction, so it marks it
  /// rollback-only and the eventual outer commit turns into a rollback. In
  /// every case the status is marked completed and suspended resources are
  /// resumed.
  ///
  /// ### Parameters
  /// - [status]: the status returned earlier by [getTransaction].
  ///
  /// ### Throws
  /// - `IllegalStateException` when [status] has already completed.
  /// - `TransactionSystemException` when the physical rollback fails; the
  ///   resource is still released before the error propagates.
  /// {@endtemplate}
  Future<void> rollback(TransactionStatus status);
}