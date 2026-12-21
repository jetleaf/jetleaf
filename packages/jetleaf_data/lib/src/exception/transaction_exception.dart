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

import './data_access_exception.dart';

/// {@template jetleaf_transaction_exception}
/// The base class for transaction management failures.
///
/// Catch it to handle any transaction problem; the concrete subclasses say
/// which one. It is itself thrown only rarely - usually the specific subtype is.
/// {@endtemplate}
class TransactionException extends DataAccessException {
  /// {@template jetleaf_transaction_exception_constructor}
  /// Creates a transaction exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  TransactionException(super.message, [super.cause]);
}

/// {@template jetleaf_mandatory_transaction_exception}
/// A method requiring an ambient transaction was called without one.
///
/// Thrown when `Propagation.mandatory` is used outside a transaction.
///
/// ### Handling
/// Call the method from within a transactional boundary, or change the
/// propagation to `required` if starting a transaction is acceptable.
/// {@endtemplate}
class MandatoryTransactionException extends TransactionException {
  /// {@template jetleaf_mandatory_transaction_exception_constructor}
  /// Creates a mandatory-transaction exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  MandatoryTransactionException(super.message, [super.cause]);
}

/// {@template jetleaf_nested_transaction_exception}
/// A nested transaction or savepoint was requested where the driver does not
/// support it.
///
/// Thrown when `Propagation.nested` is used on a driver without savepoint
/// support and nested transactions are not allowed to fall back.
/// {@endtemplate}
class NestedTransactionException extends TransactionException {
  /// {@template jetleaf_nested_transaction_exception_constructor}
  /// Creates a nested-transaction exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  NestedTransactionException(super.message, [super.cause]);
}

/// {@template jetleaf_transaction_system_exception}
/// A general transaction system error.
///
/// It is thrown for a missing transaction manager (when a `@Transactional`
/// method is invoked with none bound) and for `Propagation.never` when a
/// transaction is already active.
///
/// ### Handling
/// For a missing manager, register one. For `never`, stop calling the method
/// inside a transaction.
/// {@endtemplate}
class TransactionSystemException extends TransactionException {
  /// {@template jetleaf_transaction_system_exception_constructor}
  /// Creates a transaction-system exception.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  TransactionSystemException(super.message, [super.cause]);
}

/// {@template jetleaf_unexpected_rollback_exception}
/// A transaction that the caller asked to commit was rolled back because a
/// participant had marked it rollback-only.
///
/// This usually means an inner `@Transactional` method failed and its exception
/// was swallowed by the caller. The outer transaction cannot commit, so it is
/// rolled back and this exception tells the caller that its "successful" commit
/// did not happen.
/// {@endtemplate}
class UnexpectedRollbackException extends TransactionException {
  /// {@template jetleaf_unexpected_rollback_exception_constructor}
  /// Creates an unexpected-rollback exception.
  ///
  /// Pass the message the participant used to mark the transaction
  /// rollback-only as [message], and the swallowed inner error as [cause] so
  /// the original failure is not lost.
  ///
  /// ### Parameters
  /// - [message]: what went wrong.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  UnexpectedRollbackException(super.message, [super.cause]);
}

/// {@template jetleaf_transaction_timed_out_exception}
/// A transaction exceeded its configured timeout and was rolled back.
///
/// The timeout comes from `TransactionDefinition.getTimeoutSeconds()` (or
/// `@Transactional(timeoutSeconds:)`). A value of `0` means no timeout.
/// {@endtemplate}
class TransactionTimedOutException extends TransactionException {
  /// {@template jetleaf_transaction_timed_out_exception_constructor}
  /// Creates a transaction-timeout exception.
  ///
  /// ### Parameters
  /// - [message]: the timeout description, usually including the configured
  ///   limit in seconds.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  TransactionTimedOutException(super.message, [super.cause]);
}