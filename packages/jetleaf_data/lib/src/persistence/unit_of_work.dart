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

import '../transaction/definition/default_transaction_definition.dart';
import '../transaction/definition/transaction_definition.dart';
import '../transaction/manager/platform_transaction_manager.dart';

import './context/default_persistence_context.dart';
import './context/persistence_context.dart';
import './persistence_context_holder.dart';

/// {@template jetleaf_unit_of_work}
/// Convenience wrapper that binds a [PersistenceContext] to a block of work.
///
/// Inside [run], repository `save`, `findById` and `delete` register work in
/// the context instead of writing immediately; call the repository's `flush()`
/// (or [runAndFlush]) to write it. The wrapper exists so a service can group
/// several repository calls into one identity map and one flush.
///
/// ### Contract and invariants
/// - Work executed through [run] shares one context for the whole callback.
/// - The context is bound to the zone; nested repository calls resolve it
///   through `PersistenceContextHolder`.
/// - [runInTransaction] commits only when the body and the flush callback both
///   succeed.
///
/// ### Usage Example
/// ```dart
/// final unitOfWork = UnitOfWork();
/// await unitOfWork.run((context) async {
///   final user = await userRepository.findById('1');
///   user?.name = 'Ada';
///   await userRepository.flush();
/// });
/// ```
///
/// ### See Also
/// - [DefaultUnitOfWork]
/// - [PersistenceContextHolder]
/// {@endtemplate}
abstract interface class UnitOfWork {
  /// {@template jetleaf_unit_of_work_class}
  /// Reflective [Class] descriptor for [UnitOfWork].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<UnitOfWork> CLASS = Class<UnitOfWork>(null, PackageNames.DATA);

  /// {@template jetleaf_unit_of_work_factory}
  /// Creates the default unit of work.
  ///
  /// ### Parameters
  /// - [context]: optional persistence context to bind; when omitted a fresh
  ///   [DefaultPersistenceContext] is created.
  ///
  /// ### Returns
  /// A [DefaultUnitOfWork] around the given or a new context.
  ///
  /// ### See Also
  /// - [DefaultUnitOfWork]
  /// {@endtemplate}
  factory UnitOfWork([ConfigurablePersistenceContext? context]) = DefaultUnitOfWork;

  /// {@template jetleaf_unit_of_work_get_context}
  /// Returns the context this unit of work binds.
  ///
  /// ### Returns
  /// The bound [PersistenceContext]; the same instance is passed to [run],
  /// [runAndFlush] and [runInTransaction] callbacks.
  /// {@endtemplate}
  PersistenceContext getContext();

  /// {@template jetleaf_unit_of_work_run}
  /// Runs [body] with the context bound to the zone.
  ///
  /// ### Parameters
  /// - [body]: the work to run; it receives the bound context and may perform
  ///   several repository calls that share it.
  ///
  /// ### Returns
  /// A future that completes with [body]'s result, or with its error.
  ///
  /// ### See Also
  /// - [runAndFlush]
  /// {@endtemplate}
  Future<T> run<T>(Future<T> Function(PersistenceContext context) body);

  /// {@template jetleaf_unit_of_work_run_and_flush}
  /// Runs [body], then [flush].
  ///
  /// ### Parameters
  /// - [body]: the work to run with the bound context.
  /// - [flush]: called after [body] succeeds; typically the repository's
  ///   `flush`.
  ///
  /// ### Returns
  /// A future that completes with [body]'s result once [flush] finishes.
  ///
  /// ### Behavior
  /// If [body] throws, [flush] is skipped and the error propagates. If [flush]
  /// throws, its error propagates instead of the result.
  /// {@endtemplate}
  Future<T> runAndFlush<T>(
    Future<T> Function(PersistenceContext context) body,
    Future<void> Function() flush,
  );

  /// {@template jetleaf_unit_of_work_run_in_transaction}
  /// Runs [body] inside a transaction and a persistence context, flushes, then
  /// commits. Rolls back when [body] or [flush] throws.
  ///
  /// The context is bound to the zone for the whole call, so repository
  /// operations inside [body] join the same unit of work.
  ///
  /// ### Parameters
  /// - [transactionManager]: starts, commits and rolls back the transaction.
  /// - [body]: the work to run with the bound context.
  /// - [flush]: called after [body] succeeds, before the commit.
  /// - [definition]: optional transaction settings; defaults to a
  ///   [DefaultTransactionDefinition].
  ///
  /// ### Returns
  /// A future that completes with [body]'s result after the commit.
  ///
  /// ### Throws
  /// Rethrows whatever [body] or [flush] throws, after rolling back.
  ///
  /// ### Behavior
  /// A rollback also clears the bound context: after a failure no half-written
  /// entries, foreign keys or acknowledged collection snapshots remain, and
  /// the caller can start a fresh unit of work.
  ///
  /// ### See Also
  /// - [runAndFlush]
  /// {@endtemplate}
  Future<T> runInTransaction<T>(
    PlatformTransactionManager transactionManager,
    Future<T> Function(PersistenceContext context) body,
    Future<void> Function() flush, {
    TransactionDefinition? definition,
  });
}

/// {@template jetleaf_default_unit_of_work}
/// Default [UnitOfWork] backed by a [DefaultPersistenceContext].
///
/// It delegates zone binding to [PersistenceContextHolder] and transaction
/// handling to the supplied [PlatformTransactionManager]. Equality is based on
/// the bound context, so two units of work over the same context compare equal.
///
/// ### See Also
/// - [UnitOfWork]
/// - [DefaultPersistenceContext]
/// {@endtemplate}
final class DefaultUnitOfWork with EqualsAndHashCode implements UnitOfWork {
  /// {@template jetleaf_default_unit_of_work_class}
  /// Reflective [Class] descriptor for [DefaultUnitOfWork].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; `PackageNames.DATA` marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<DefaultUnitOfWork> CLASS = Class<DefaultUnitOfWork>(null, PackageNames.DATA);

  /// {@template jetleaf_default_unit_of_work_context}
  /// The persistence context bound by every run method.
  ///
  /// It is fixed for the lifetime of the unit of work and is exposed through
  /// [getContext]. It is never `null`, because the constructor substitutes a
  /// [DefaultPersistenceContext] when none is supplied.
  /// {@endtemplate}
  final ConfigurablePersistenceContext _context;

  /// {@template jetleaf_default_unit_of_work_constructor}
  /// Creates a unit of work over [context].
  ///
  /// ### Parameters
  /// - [context]: the persistence context to bind; when omitted a new
  ///   [DefaultPersistenceContext] is created.
  ///
  /// ### Notes
  /// The context is stored as given; it is not cleared or flushed by the
  /// constructor.
  /// {@endtemplate}
  DefaultUnitOfWork([ConfigurablePersistenceContext? context])
      : _context = context ?? DefaultPersistenceContext();

  @override
  PersistenceContext getContext() => _context;

  @override
  Future<T> run<T>(Future<T> Function(PersistenceContext context) body) =>
      PersistenceContextHolder.run(_context, () => body(_context));

  @override
  Future<T> runAndFlush<T>(
    Future<T> Function(PersistenceContext context) body,
    Future<void> Function() flush,
  ) async {
    return run((context) async {
      final result = await body(context);
      await flush();
      return result;
    });
  }

  @override
  Future<T> runInTransaction<T>(
    PlatformTransactionManager transactionManager,
    Future<T> Function(PersistenceContext context) body,
    Future<void> Function() flush, {
    TransactionDefinition? definition,
  }) async {
    final status = await transactionManager.getTransaction(
      definition ?? const DefaultTransactionDefinition(),
    );

    try {
      final result = await PersistenceContextHolder.run(_context, () async {
        final result = await body(_context);
        await flush();
        return result;
      });
      await transactionManager.commit(status);
      return result;
    } on Object {
      // A rolled-back transaction cannot keep the in-memory work: entries are
      // half-written (foreign keys, generated ids, acknowledged snapshots), so
      // the context is discarded rather than left in a mixed state.
      _context.clear();
      await transactionManager.rollback(status);
      rethrow;
    }
  }

  @override
  List<Object?> equalizedProperties() => [_context];
}