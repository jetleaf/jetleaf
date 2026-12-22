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
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_isolation}
/// Defines the **SQL transaction isolation level** requested for a
/// `@Transactional` execution boundary.
///
/// | Level | Dirty Reads | Non-Repeatable Reads | Phantom Reads |
/// |-------|-------------|----------------------|---------------|
/// | [readUncommitted] | Allowed | Allowed | Allowed |
/// | [readCommitted] | Prevented | Allowed | Allowed |
/// | [repeatableRead] | Prevented | Prevented | Allowed |
/// | [serializable] | Prevented | Prevented | Prevented |
/// {@endtemplate}
enum Isolation {
  /// {@template jetleaf_isolation_default_isolation}
  /// Use the database driver's default isolation level.
  ///
  /// The framework does not override it.
  /// {@endtemplate}
  defaultIsolation,

  /// {@template jetleaf_isolation_read_uncommitted}
  /// Allows dirty reads, non-repeatable reads, and phantom reads.
  ///
  /// The weakest level; use it only when the data can tolerate it.
  /// {@endtemplate}
  readUncommitted,

  /// {@template jetleaf_isolation_read_committed}
  /// Prevents dirty reads; default for most relational engines.
  ///
  /// Non-repeatable reads and phantom reads remain possible.
  /// {@endtemplate}
  readCommitted,

  /// {@template jetleaf_isolation_repeatable_read}
  /// Prevents dirty reads and non-repeatable reads.
  ///
  /// Rows inserted by other transactions may still appear as phantoms.
  /// {@endtemplate}
  repeatableRead,

  /// {@template jetleaf_isolation_serializable}
  /// Prevents dirty reads, non-repeatable reads, and phantom reads.
  ///
  /// The strictest level; transactions behave as if run one at a time.
  /// {@endtemplate}
  serializable,
}

/// {@template jetleaf_propagation}
/// Defines **transaction propagation semantics** when a `@Transactional`
/// method is invoked inside or outside an ambient transaction.
///
/// | Value | Active Transaction Present | No Active Transaction |
/// |-------|----------------------------|-----------------------|
/// | [required] | Joins the active transaction | Starts a new transaction |
/// | [requiresNew] | Suspends the active transaction and starts a new one | Starts a new transaction |
/// | [mandatory] | Joins the active transaction | Throws `MandatoryTransactionException` |
/// | [supports] | Joins the active transaction | Executes non-transactionally |
/// | [notSupported] | Suspends the active transaction and executes non-transactionally | Executes non-transactionally |
/// | [never] | Throws `TransactionSystemException` | Executes non-transactionally |
/// | [nested] | Creates a savepoint when supported, else behaves like [required] | Starts a new transaction |
/// {@endtemplate}
enum Propagation {
  /// {@template jetleaf_propagation_required}
  /// Support a current transaction, create a new one if none exists.
  ///
  /// This is the default propagation.
  /// {@endtemplate}
  required,

  /// {@template jetleaf_propagation_requires_new}
  /// Create a new transaction, and suspend the current transaction if one exists.
  ///
  /// The suspended transaction resumes when the new one finishes.
  /// {@endtemplate}
  requiresNew,

  /// {@template jetleaf_propagation_mandatory}
  /// Support a current transaction, throw an exception if none exists.
  ///
  /// Use it when the method must never run outside a transaction.
  /// {@endtemplate}
  mandatory,

  /// {@template jetleaf_propagation_supports}
  /// Support a current transaction, execute non-transactionally if none exists.
  ///
  /// It joins a transaction when one is present and otherwise runs without one.
  /// {@endtemplate}
  supports,

  /// {@template jetleaf_propagation_not_supported}
  /// Execute non-transactionally, suspend the current transaction if one exists.
  ///
  /// The suspended transaction resumes when the method returns.
  /// {@endtemplate}
  notSupported,

  /// {@template jetleaf_propagation_never}
  /// Execute non-transactionally, throw an exception if a transaction exists.
  ///
  /// It is the opposite of [propagation_mandatory].
  /// {@endtemplate}
  never,

  /// {@template jetleaf_propagation_nested}
  /// Execute within a nested transaction if one exists, using a savepoint
  /// when the driver supports it. Behaves like [required] when no transaction
  /// is active.
  ///
  /// A nested rollback undoes only the savepoint's work, leaving the outer
  /// transaction intact when it catches the failure.
  /// {@endtemplate}
  nested,
}

/// {@template jetleaf_transactional_annotation}
/// Declares **transactional execution semantics** on a method or all methods
/// of a class.
///
/// Intercepted by `TransactionalMethodInterceptor`, which coordinates with the
/// active `PlatformTransactionManager` to bind a connection to the current
/// Dart `Zone`, commit on clean exit, and roll back when an uncaught throwable
/// matches [rollbackFor] (and is not excluded by [noRollbackFor]).
///
/// ### Usage Example
/// ```dart
/// @Service()
/// class TransferService {
///   @Transactional(propagation: Propagation.required, isolation: Isolation.serializable)
///   Future<void> transfer(String fromId, String toId, int amount) async {
///     // Executed atomically within a single transaction
///   }
/// }
/// ```
///
/// ### See Also
/// - [Propagation]
/// - [Isolation]
/// {@endtemplate}
@Target({TargetKind.method, TargetKind.classType})
final class Transactional extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Transactional_class}
  /// Reflective [Class] handle for [Transactional].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Transactional> CLASS = Class<Transactional>(null, PackageNames.DATA);

  /// {@template jetleaf_transactional_propagation}
  /// The transaction propagation behavior.
  ///
  /// Defaults to [Propagation.required]; see [Propagation] for how it interacts
  /// with an ambient transaction.
  /// {@endtemplate}
  final Propagation propagation;

  /// {@template jetleaf_transactional_isolation}
  /// The transaction isolation level.
  ///
  /// Defaults to [Isolation.defaultIsolation], which leaves the level to the
  /// database driver.
  /// {@endtemplate}
  final Isolation isolation;

  /// {@template jetleaf_transactional_timeout_seconds}
  /// Transaction timeout in seconds.
  ///
  /// Defaults to `30`. A transaction that runs longer is expected to be rolled
  /// back by the transaction manager.
  /// {@endtemplate}
  final int timeoutSeconds;

  /// {@template jetleaf_transactional_read_only}
  /// Whether the transaction is effectively read-only.
  ///
  /// Defaults to `false`. When `true`, the transaction manager may hint the
  /// driver so it can skip write bookkeeping.
  /// {@endtemplate}
  final bool readOnly;

  /// {@template jetleaf_transactional_rollback_for}
  /// Throwable types that trigger a transaction rollback.
  ///
  /// Defaults to [Exception] and [Error]. A thrown value that matches one of
  /// them rolls the transaction back.
  /// {@endtemplate}
  final List<ClassType<dynamic>> rollbackFor;

  /// {@template jetleaf_transactional_no_rollback_for}
  /// Throwable types that must not trigger a transaction rollback.
  ///
  /// Empty by default. It excludes matching throwables even when they are also
  /// covered by [rollbackFor].
  /// {@endtemplate}
  final List<ClassType<dynamic>> noRollbackFor;

  /// {@macro jetleaf_transactional_annotation}
  const Transactional({
    this.propagation = Propagation.required,
    this.isolation = Isolation.defaultIsolation,
    this.timeoutSeconds = 30,
    this.readOnly = false,
    this.rollbackFor = const [ClassType<Exception>(), ClassType<Error>()],
    this.noRollbackFor = const [],
  });

  @override
  Type get annotationType => Transactional;

  @override
  List<Object?> equalizedProperties() => [
    propagation,
    isolation,
    timeoutSeconds,
    readOnly,
    rollbackFor,
    noRollbackFor,
  ];
}