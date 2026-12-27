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

import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';

import '../../annotation/transactional.dart';
import '../../exception/transaction_exception.dart';
import '../definition/default_transaction_definition.dart';
import '../holder/zone_transaction_holder.dart';
import '../manager/platform_transaction_manager.dart';
import './transaction_interceptor.dart';

/// {@template jetleaf_transactional_method_interceptor}
/// AOP [AroundMethodInterceptor] that enforces `@Transactional` boundaries on
/// intercepted pod methods.
///
/// ### Execution Lifecycle
/// 1. Resolves `@Transactional` metadata from the invoked method or its
///    declaring class.
/// 2. Acquires a `TransactionStatus` from the bound
///    [PlatformTransactionManager].
/// 3. Invokes `invocation.proceed()` inside a [Zone] bound to the transaction's
///    `TransactionContext`.
/// 4. Commits on normal return, or rolls back when a thrown exception/error
///    matches `rollbackFor` and is not excluded by `noRollbackFor`.
///
/// ### Contract and invariants
/// - An invocation without `@Transactional` on the method or its declaring
///   class is passed straight through, untouched.
/// - A transactional invocation with no bound manager fails with
///   `TransactionSystemException` before the method runs; it is never executed
///   without a transaction.
/// - On a thrown error the original error and stack trace are always rethrown
///   after the transaction is completed, whether it was committed or rolled
///   back. When the error is a Dart [Error], it is rethrown with
///   `Error.throwWithStackTrace` to preserve the original trace.
/// - The transaction definition's name is
///   `<target class>#<method name>`, which is what appears in logs.
///
/// ### Notes
/// Rollback is decided by [_shouldRollback]: `noRollbackFor` is checked first
/// and wins over `rollbackFor`. An exception that matches neither list is
/// committed, not rolled back - the opposite of an "unchecked always rolls
/// back" policy - so configure `rollbackFor` for the types you care about.
///
/// ### See Also
/// - [TransactionInterceptor]
/// - [ZoneTransactionHolder]
/// - [DefaultTransactionDefinition]
/// - [Transactional]
/// {@endtemplate}
final class TransactionalMethodInterceptor with EqualsAndHashCode implements TransactionInterceptor {
  /// {@template transactional_method_interceptor_class}
  /// Reflective [Class] handle for [TransactionalMethodInterceptor].
  ///
  /// A [Class] descriptor is Jetleaf's runtime representation of a Dart type,
  /// carrying its name, package and generic information so the container and
  /// reflection utilities can identify it. This handle describes the concrete
  /// interceptor and is registered under [PackageNames.DATA].
  ///
  /// ### See Also
  /// - [Class]
  /// - [PackageNames]
  /// {@endtemplate}
  static final Class<TransactionalMethodInterceptor> CLASS = Class<TransactionalMethodInterceptor>(null, PackageNames.DATA);

  /// {@template transactional_method_interceptor_name}
  /// Standard infrastructure pod name for this interceptor.
  ///
  /// The container registers the interceptor under this identifier so other
  /// components can look it up by name and so diagnostics can refer to a stable
  /// label. It is also included in [equalizedProperties], which means two
  /// interceptors with different names are never considered equal.
  ///
  /// ### Notes
  /// The value is fixed; do not use it as a per-instance key.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.transactionalMethodInterceptor';

  /// {@template transactional_method_interceptor_transaction_manager}
  /// The manager that performs the actual transaction work.
  ///
  /// It is supplied to the constructor or replaced through
  /// [setTransactionManager] / [bind], and read in [aroundInvocation] before
  /// a transactional method is entered. It stays `null` until something
  /// binds one; in that state a transactional invocation fails rather than
  /// running without a transaction.
  ///
  /// ### See Also
  /// - [getTransactionManager]
  /// - [setTransactionManager]
  /// {@endtemplate}
  PlatformTransactionManager? _transactionManager;

  /// {@template transactional_method_interceptor_logger}
  /// Logger used to report transaction decisions.
  ///
  /// It is created once per interceptor from the fixed name
  /// `transactionalMethodInterceptor` and is currently used to log a rollback
  /// at debug level. Logging is guarded by
  /// [Log.getIsDebugEnabled], so nothing is formatted when debug output is off.
  ///
  /// ### See Also
  /// - [Log]
  /// - [LogFactory]
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog('transactionalMethodInterceptor');

  /// {@template transactional_method_interceptor_constructor}
  /// Creates an interceptor, optionally binding a transaction manager.
  ///
  /// Use this when the manager is known at construction time (for example in a
  /// test or a manually assembled context). When the container creates the
  /// interceptor, it typically binds the manager afterwards through
  /// [setTransactionManager] or [bind].
  ///
  /// ### Parameters
  /// - [manager]: the initial [PlatformTransactionManager], or `null` to leave
  ///   the interceptor unbound.
  ///
  /// ### Example
  /// ```dart
  /// final interceptor = TransactionalMethodInterceptor(
  ///   DataSourceTransactionManager(connectionFactory),
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [bind]
  /// - [setTransactionManager]
  /// {@endtemplate}
  TransactionalMethodInterceptor([PlatformTransactionManager? manager])
      : _transactionManager = manager;

  @override
  PlatformTransactionManager? getTransactionManager() => _transactionManager;

  @override
  void setTransactionManager(PlatformTransactionManager? manager) {
    _transactionManager = manager;
  }

  @override
  void bind(PlatformTransactionManager manager) => setTransactionManager(manager);

  @override
  bool canIntercept(Method method) {
    return method.getDirectAnnotation<Transactional>() != null ||
        method.getDeclaringClass().hasDirectAnnotation<Transactional>();
  }

  @override
  List<Object?> equalizedProperties() => [NAME, _transactionManager];

  @override
  Future<T?> aroundInvocation<T>(MethodInvocation<T> invocation) async {
    final annotation = _resolveAnnotation(invocation.getMethod());
    if (annotation == null) {
      return invocation.proceed();
    }

    final manager = _transactionManager;
    if (manager == null) {
      throw TransactionSystemException(
        '@Transactional found on ${invocation.getMethod().getName()} but no PlatformTransactionManager is registered — '
        'register one (e.g. DataSourceTransactionManager(connectionFactory)) to enable transactions',
      );
    }

    final definition = DefaultTransactionDefinition(
      propagation: annotation.propagation,
      isolation: annotation.isolation,
      timeoutSeconds: annotation.timeoutSeconds,
      readOnly: annotation.readOnly,
      rollbackFor: annotation.rollbackFor,
      noRollbackFor: annotation.noRollbackFor,
      name: '${invocation.getTargetClass().getName()}#${invocation.getMethod().getName()}',
    );

    final status = await manager.getTransaction(definition);
    final context = status.getContext();

    try {
      final result = await ZoneTransactionHolder.run(
        context,
        () => invocation.proceed(),
      );
      await manager.commit(status);
      return result;
    } catch (error, stackTrace) {
      // A commit that failed (a timeout, a rollback-only transaction or a
      // driver error) has already completed the status and released the
      // resource. Calling commit or rollback again would throw "already
      // completed" and hide the original failure.
      if (!status.isCompleted()) {
        try {
          if (_shouldRollback(annotation, error)) {
            if (_logger.getIsDebugEnabled()) {
              _logger.debug('Rolling back transaction for ${definition.getName()} due to $error');
            }
            await manager.rollback(status);
          } else {
            await manager.commit(status);
          }
        } on Object catch (completionError) {
          _logger.warn('Completing the transaction for ${definition.getName()} failed: $completionError');
        }
      }

      if (error is Error) {
        Error.throwWithStackTrace(error, stackTrace);
      }
      rethrow;
    }
  }

  /// {@template transactional_method_interceptor_resolve_annotation}
  /// Finds the `@Transactional` metadata that governs an invocation.
  ///
  /// A method-level annotation takes precedence; only when the method has none
  /// is the declaring class consulted. This lets a class-wide default be
  /// overridden per method. The lookup is direct - it does not walk the
  /// superclass chain - so an inherited annotation is not seen unless it is
  /// present on the method or class actually invoked.
  ///
  /// ### Parameters
  /// - [method]: the intercepted method.
  ///
  /// ### Returns
  /// The effective [Transactional], or `null` when neither the method nor its
  /// declaring class is annotated.
  ///
  /// ### See Also
  /// - [Transactional]
  /// - [canIntercept]
  /// {@endtemplate}
  Transactional? _resolveAnnotation(Method method) {
    return method.getDirectAnnotation<Transactional>() ??
        method.getDeclaringClass().getDirectAnnotation<Transactional>();
  }

  /// {@template transactional_method_interceptor_should_rollback}
  /// Decides whether a failed invocation must roll back the transaction.
  ///
  /// The `noRollbackFor` list is checked first and wins: if the error matches
  /// any excluded type, the method returns `false` even when the same error
  /// also matches `rollbackFor`. Only then is `rollbackFor` consulted. An
  /// error matching neither list is not rolled back.
  ///
  /// ### Parameters
  /// - [annotation]: the effective `@Transactional` metadata.
  /// - [error]: the thrown object.
  ///
  /// ### Returns
  /// `true` to roll back, `false` to commit despite the error.
  ///
  /// ### See Also
  /// - [_matchesType]
  /// {@endtemplate}
  bool _shouldRollback(Transactional annotation, Object error) {
    final exempted = annotation.noRollbackFor.any((type) => _matchesType(type, error));
    if (exempted) return false;

    return annotation.rollbackFor.any((type) => _matchesType(type, error));
  }

  /// {@template transactional_method_interceptor_matches_type}
  /// Tests whether [error] is an instance of the type described by
  /// [classType].
  ///
  /// The check is intentionally forgiving because a [ClassType] may not carry a
  /// usable name:
  /// 1. The name is read from [ClassType.name]. If it is `null`, the string form
  ///    of [ClassType.getType] is used; if that also fails, the name becomes the
  ///    empty string.
  /// 2. Well-known names are special-cased: `Exception` matches any
  ///    [Exception], `Error` any [Error], and `Object`/`dynamic` match
  ///    everything.
  /// 3. Otherwise the runtime type name of [error] (before any generic
  ///    argument) is compared with the class type name (also before generics).
  /// 4. As a fallback, [Class.forObject] is asked whether the error's class is a
  ///    subclass of [ClassType.toClass]. If reflection throws, the result is
  ///    `false`.
  ///
  /// ### Parameters
  /// - [classType]: the declared type from `rollbackFor` / `noRollbackFor`.
  /// - [error]: the thrown object.
  ///
  /// ### Returns
  /// `true` when the error is considered to match, `false` otherwise.
  ///
  /// ### Notes
  /// Because unrecognised names fall through to a best-effort reflection
  /// check, a type that cannot be resolved is treated as non-matching rather
  /// than raising.
  ///
  /// ### See Also
  /// - [ClassType]
  /// - [Class]
  /// {@endtemplate}
  bool _matchesType(ClassType<dynamic> classType, Object error) {
    var name = classType.name;
    if (name == null) {
      try {
        name = classType.getType().toString();
      } catch (_) {
        name = '';
      }
    }

    switch (name) {
      case 'Exception':
        return error is Exception;
      case 'Error':
        return error is Error;
      case 'Object':
      case 'dynamic':
        return true;
    }

    final current = error.runtimeType.toString().split('<').first;
    if (current == name.split('<').first) {
      return true;
    }

    try {
      return Class.forObject(error).isSubclassOf(classType.toClass());
    } catch (_) {
      return false;
    }
  }
}