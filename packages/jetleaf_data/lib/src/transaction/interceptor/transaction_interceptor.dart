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

import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';

import '../manager/platform_transaction_manager.dart';

/// {@template jetleaf_transaction_interceptor}
/// Contract for the AOP interceptor that turns `@Transactional` annotations
/// into transaction boundaries.
///
/// The default implementation is `TransactionalMethodInterceptor`, registered
/// as a pod behind `@ConditionalOnMissingPod`.
///
/// An implementation participates in JetLeaf's method-interception pipeline as
/// an [AroundMethodInterceptor]: it decides whether an invocation is
/// transactional and, if so, wraps the call so that a transaction is started
/// before it and committed or rolled back after it. The manager it uses is
/// supplied at runtime, which lets the same interceptor serve any transaction
/// resource (a database connection, a pool, and so on) through a
/// [PlatformTransactionManager].
///
/// ### Contract and invariants
/// - [getTransactionManager] may return `null` before a manager is bound;
///   implementations must handle that case when an invocation actually needs a
///   transaction.
/// - [setTransactionManager] and [bind] configure the same underlying slot;
///   [bind] is the non-null convenience form.
///
/// ### See Also
/// - [PlatformTransactionManager]
/// - [AroundMethodInterceptor]
/// {@endtemplate}
abstract interface class TransactionInterceptor implements AroundMethodInterceptor {
  /// {@template transaction_interceptor_class}
  /// Reflective [Class] handle for [TransactionInterceptor].
  ///
  /// A [Class] descriptor is JetLeaf's runtime representation of a Dart type,
  /// carrying its name, package and generic information for the container and
  /// reflection utilities. This handle describes the interceptor contract and
  /// is registered under [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [Class]
  /// - [PackageNames]
  /// {@endtemplate}
  static final Class<TransactionInterceptor> CLASS =
      Class<TransactionInterceptor>(null, PackageNames.DATA);

  /// {@template transaction_interceptor_get_transaction_manager}
  /// Returns the transaction manager currently bound to this interceptor.
  ///
  /// The manager is the strategy that actually creates, commits and rolls back
  /// transactions; the interceptor only orchestrates the boundary around a
  /// method invocation. Callers use this to inspect or reuse the same manager
  /// the interceptor will use.
  ///
  /// ### Returns
  /// The bound [PlatformTransactionManager], or `null` when none has been set
  /// yet (for example before the container wires the interceptor).
  ///
  /// ### See Also
  /// - [setTransactionManager]
  /// - [bind]
  /// {@endtemplate}
  PlatformTransactionManager? getTransactionManager();

  /// {@template transaction_interceptor_set_transaction_manager}
  /// Binds [manager] to this interceptor, replacing any previous binding.
  ///
  /// Passing `null` clears the binding, after which a transactional invocation
  /// has no manager to delegate to and must fail with a clear error. This
  /// setter is the general form used by the container and by code that needs
  /// to unbind; [bind] is the non-null shorthand.
  ///
  /// ### Parameters
  /// - [manager]: the manager to use for subsequent invocations, or `null` to
  ///   clear it.
  ///
  /// ### See Also
  /// - [bind]
  /// - [getTransactionManager]
  /// {@endtemplate}
  void setTransactionManager(PlatformTransactionManager? manager);

  /// {@template transaction_interceptor_bind}
  /// Binds [manager] to this interceptor.
  ///
  /// Convenience form of [setTransactionManager] for callers that have a
  /// non-null manager, such as a transaction manager binder during startup.
  ///
  /// ### Parameters
  /// - [manager]: the non-null manager to use for subsequent invocations.
  ///
  /// ### See Also
  /// - [setTransactionManager]
  /// {@endtemplate}
  void bind(PlatformTransactionManager manager);
}
