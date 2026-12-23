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

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';

import '../../driver/pool/connection_factory.dart';
import '../../transaction/interceptor/transaction_interceptor.dart';
import '../../transaction/manager/data_source_transaction_manager.dart';
import '../../transaction/manager/platform_transaction_manager.dart';

/// {@template jetleaf_transaction_manager_binder}
/// The infrastructure contract that connects transactional interception to a
/// transaction manager.
///
/// A binder runs during startup, finds or builds a
/// [PlatformTransactionManager] and attaches it to the
/// [TransactionInterceptor]. It exists so the interceptor does not need to
/// know how the application configures its database: the same interceptor
/// works with an explicit manager, with an implicit one built from a
/// [ConnectionFactory], or with none at all.
///
/// [DefaultTransactionManagerBinder] is registered when no other binder pod
/// exists.
///
/// ### See Also
/// - [DefaultTransactionManagerBinder]
/// - [TransactionInterceptor]
/// - [PlatformTransactionManager]
/// {@endtemplate}
abstract interface class TransactionManagerBinder {
  /// {@template jetleaf_transaction_manager_binder_class}
  /// Reflective [Class] handle for [TransactionManagerBinder].
  ///
  /// A [Class] is Jetleaf's runtime type descriptor. The application context
  /// uses this handle to discover whether any binder pod is registered, so the
  /// default binder is only added when none exists. It has no instance and is
  /// tagged with [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [TransactionManagerBinder]
  /// - [DefaultTransactionManagerBinder]
  /// {@endtemplate}
  static final Class<TransactionManagerBinder> CLASS = Class<TransactionManagerBinder>(null, PackageNames.DATA);
}

/// {@template jetleaf_default_transaction_manager_binder}
/// The default [TransactionManagerBinder].
///
/// On application-context ready it resolves, in order:
/// 1. a [PlatformTransactionManager] pod, used as-is;
/// 2. otherwise a [ConnectionFactory] pod, wrapped in a
///    [DataSourceTransactionManager];
/// 3. otherwise nothing, in which case a `@Transactional` call later fails
///    with a clear `TransactionSystemException`.
///
/// The manager is attached to the [TransactionInterceptor] only when an
/// interceptor pod is registered.
///
/// ### Why the failure is deferred
/// Binding happens at startup, but the failure surfaces on first use, so an
/// application without transactions can still start and serve non-transactional
/// work. The outcome is logged at startup.
///
/// ### See Also
/// - [TransactionManagerBinder]
/// - [PlatformTransactionManager]
/// - [DataSourceTransactionManager]
/// {@endtemplate}
final class DefaultTransactionManagerBinder with EqualsAndHashCode implements TransactionManagerBinder, ApplicationContextAware {
  /// {@template jetleaf_default_transaction_manager_binder_class}
  /// Reflective [Class] handle for [DefaultTransactionManagerBinder].
  ///
  /// A [Class] is Jetleaf's runtime type descriptor. The pod registry uses it
  /// to identify this binder by type without importing it. The descriptor has
  /// no instance and belongs to [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [DefaultTransactionManagerBinder]
  /// {@endtemplate}
  static final Class<DefaultTransactionManagerBinder> CLASS =  Class<DefaultTransactionManagerBinder>(null, PackageNames.DATA);

  /// {@template jetleaf_default_transaction_manager_binder_context_field}
  /// The application context injected through [setApplicationContext], or
  /// `null` until the container provides it.
  ///
  /// [bind] reads it to look up transaction managers and interceptors. When it
  /// is still `null`, [bind] returns without doing anything, which is why the
  /// setter must run before the post-construct hook.
  ///
  /// ### See Also
  /// - [ApplicationContext]
  /// - [ApplicationContextAware]
  /// {@endtemplate}
  ApplicationContext? _context;

  /// {@template jetleaf_default_transaction_manager_binder_logger}
  /// Logger for startup diagnostics of the transaction binder.
  ///
  /// Obtained from [LogFactory] under the name `transactionManagerBinder`. It
  /// reports which transaction manager was bound, or why the interceptor was
  /// left unbound, so startup logs explain the resulting transactional
  /// behaviour.
  ///
  /// ### See Also
  /// - [Log]
  /// - [LogFactory]
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog("transactionManagerBinder");

  /// {@template jetleaf_default_transaction_manager_binder_constructor}
  /// Creates the default transaction manager binder.
  ///
  /// The instance holds no configuration of its own: the application context
  /// is supplied later through [setApplicationContext], and [bind] resolves
  /// everything else from that context. It is normally created and registered
  /// by the data configuration when no other [TransactionManagerBinder] pod
  /// exists.
  ///
  /// ### See Also
  /// - [TransactionManagerBinder]
  /// - [bind]
  /// {@endtemplate}
  DefaultTransactionManagerBinder();

  @override
  List<Object?> equalizedProperties() => [runtimeType];

  /// {@template jetleaf_default_transaction_manager_binder_bind}
  /// Resolves a transaction manager and binds it to the transaction
  /// interceptor.
  ///
  /// It runs as a `@PostConstruct` hook, after the application context has been
  /// injected. The resolution order is:
  /// 1. A registered [PlatformTransactionManager] pod, used as-is.
  /// 2. Otherwise, a registered [ConnectionFactory] pod, wrapped in a new
  ///    [DataSourceTransactionManager].
  /// 3. Otherwise nothing is bound, and `@Transactional` methods later fail
  ///    with a `TransactionSystemException`.
  ///
  /// When a manager was found, it is bound to the [TransactionInterceptor] only
  /// if an interceptor pod is registered; with no interceptor the manager is
  /// resolved but not attached. Each outcome is logged.
  ///
  /// ### Behavior
  /// - Returns immediately when `_context` is `null`.
  /// - Does not throw for a missing manager or interceptor; it logs and stops.
  /// - Lookup failures from the application context propagate.
  ///
  /// ### See Also
  /// - [PlatformTransactionManager]
  /// - [DataSourceTransactionManager]
  /// - [TransactionInterceptor]
  /// {@endtemplate}
  @PostConstruct()
  Future<void> bind() async {
    final context = _context;
    if (context == null) {
      return;
    }

    PlatformTransactionManager? manager;
    if (await context.containsType(PlatformTransactionManager.CLASS)) {
      manager = await context.get(PlatformTransactionManager.CLASS);
      _logger.info("Bound TransactionInterceptor to the registered PlatformTransactionManager ${manager.runtimeType}");
    } else if (await context.containsType(ConnectionFactory.CLASS)) {
      final factory = await context.get(ConnectionFactory.CLASS);
      manager = DataSourceTransactionManager(factory);
      _logger.info("No PlatformTransactionManager found — created DataSourceTransactionManager from ConnectionFactory ${factory.runtimeType}");
    }

    if (manager == null) {
      _logger.info("No PlatformTransactionManager or ConnectionFactory pod found — @Transactional methods will fail with TransactionSystemException");
      return;
    }

    if (await context.containsType(TransactionInterceptor.CLASS)) {
      final interceptor = await context.get(TransactionInterceptor.CLASS);
      interceptor.bind(manager);
    }
  }

  @override
  void setApplicationContext(ApplicationContext applicationContext) {
    _context = applicationContext;
  }
}