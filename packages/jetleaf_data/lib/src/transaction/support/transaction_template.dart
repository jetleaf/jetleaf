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

import '../definition/default_transaction_definition.dart';
import '../definition/transaction_definition.dart';
import '../holder/zone_transaction_holder.dart';
import '../manager/platform_transaction_manager.dart';
import '../status/transaction_status.dart';

/// {@template jetleaf_transaction_template}
/// Programmatic transaction API.
///
/// Where `@Transactional` declares transaction boundaries on methods, this
/// type runs an arbitrary callback inside a transaction you control from code.
/// It pairs a [PlatformTransactionManager] with a [TransactionDefinition] and
/// handles the begin, commit and rollback sequence so callers do not have to.
///
/// Use it for scripts, batch jobs, tests or code paths that cannot be
/// annotated, and when you need to choose the definition at runtime.
///
/// ### Usage Example
/// ```dart
/// final template = TransactionTemplate(transactionManager);
/// final user = await template.execute((status) async {
///   return await repository.save(user);
/// });
/// ```
///
/// ### Contract and invariants
/// - A normal return from the callback commits; a thrown object rolls back and
///   is rethrown.
/// - The [TransactionStatus] context is bound to the current zone while the
///   callback runs, so nested framework calls join the same transaction.
/// - [execute] returns `null` when the callback returns `null`.
///
/// ### See Also
/// - [TransactionDefinition]
/// - [DefaultTransactionDefinition]
/// - [TransactionStatus]
/// {@endtemplate}
final class TransactionTemplate with EqualsAndHashCode {
  /// {@template jetleaf_transaction_template_class_handle}
  /// Reflective [Class] handle for [TransactionTemplate].
  ///
  /// A [Class] descriptor is Jetleaf's runtime type token, pairing the type
  /// with its package ([PackageNames.DATA]). The framework uses it for
  /// reflection and identity instead of raw Dart [Type] values.
  /// {@endtemplate}
  static final Class<TransactionTemplate> CLASS = Class<TransactionTemplate>(null, PackageNames.DATA);

  /// {@template jetleaf_transaction_template_transaction_manager}
  /// The manager that opens, commits and rolls back the transactions.
  ///
  /// It is supplied once at construction and exposed through
  /// [getTransactionManager]. It is part of the template's equality, so two
  /// templates are equal only when they share the same manager and definition.
  /// {@endtemplate}
  final PlatformTransactionManager _transactionManager;

  /// {@template jetleaf_transaction_template_definition}
  /// The active definition: propagation, isolation, timeout, read-only mode
  /// and rollback rules.
  ///
  /// Mutable because [setDefinition] can swap it between executions. It
  /// defaults to a [DefaultTransactionDefinition] when the constructor is given
  /// none, and it is read on every [execute] call.
  /// {@endtemplate}
  TransactionDefinition _definition;

  /// {@template jetleaf_transaction_template_constructor}
  /// Creates a template bound to [transactionManager].
  ///
  /// ### Parameters
  /// - [transactionManager]: the manager used for every execution.
  /// - [definition]: the transaction attributes; when omitted a
  ///   [DefaultTransactionDefinition] is used (`Propagation.required`, a
  ///   30-second timeout, read-write, rollback on [Exception] and [Error]).
  ///
  /// ### Example
  /// ```dart
  /// final template = TransactionTemplate(
  ///   transactionManager,
  ///   definition: const DefaultTransactionDefinition(readOnly: true),
  /// );
  /// ```
  /// {@endtemplate}
  TransactionTemplate(
    this._transactionManager, {
    TransactionDefinition? definition,
  }) : _definition = definition ?? const DefaultTransactionDefinition();

  /// {@template jetleaf_transaction_template_get_transaction_manager}
  /// Returns the manager this template executes against.
  ///
  /// Exposed for callers that need to inspect capabilities or reuse the same
  /// manager for code outside the template.
  ///
  /// ### Returns
  /// The manager passed to the constructor.
  /// {@endtemplate}
  PlatformTransactionManager getTransactionManager() => _transactionManager;

  /// {@template jetleaf_transaction_template_get_definition}
  /// Returns the currently active transaction definition.
  ///
  /// This is the definition applied by the next [execute] call, after any
  /// [setDefinition] replacement.
  ///
  /// ### Returns
  /// The active definition; never `null`.
  /// {@endtemplate}
  TransactionDefinition getDefinition() => _definition;

  /// {@template jetleaf_transaction_template_set_definition}
  /// Replaces the active transaction definition.
  ///
  /// Use it to change propagation, isolation, timeout, read-only mode or
  /// rollback rules between executions without building a new template.
  ///
  /// ### Parameters
  /// - [definition]: the definition applied by subsequent [execute] calls.
  /// {@endtemplate}
  void setDefinition(TransactionDefinition definition) => _definition = definition;

  /// {@template jetleaf_transaction_template_execute}
  /// Runs [action] inside a transaction.
  ///
  /// Commits when [action] returns normally and rolls back when it throws.
  /// The transaction context is bound to the current zone for the duration of
  /// [action], so `ZoneTransactionHolder` and
  /// `TransactionSynchronizationManager` see it.
  ///
  /// ### Type parameters
  /// - `T`: the callback's result type.
  ///
  /// ### Parameters
  /// - [action]: receives the active [TransactionStatus] and performs the work.
  ///
  /// ### Returns
  /// The value returned by [action], possibly `null`.
  ///
  /// ### Throws
  /// Rethrows whatever [action] throws, after the transaction has been rolled
  /// back.
  ///
  /// ### Example
  /// ```dart
  /// final template = TransactionTemplate(transactionManager);
  /// final id = await template.execute((status) async {
  ///   return await repository.save(user);
  /// });
  /// ```
  /// {@endtemplate}
  Future<T?> execute<T>(Future<T?> Function(TransactionStatus status) action) async {
    final status = await _transactionManager.getTransaction(_definition);
    try {
      final result = await ZoneTransactionHolder.run(
        status.getContext(),
        () => action(status),
      );
      await _transactionManager.commit(status);
      return result;
    } on Object {
      // A failed commit already rolls the transaction back and marks the
      // status completed (for example when it timed out). Rolling it back
      // again would throw "already completed" and hide the real failure.
      if (!status.isCompleted()) {
        try {
          await _transactionManager.rollback(status);
        } on Object {
          // Keep the original failure; the rollback error is secondary.
        }
      }
      rethrow;
    }
  }

  @override
  List<Object?> equalizedProperties() => [_transactionManager, _definition];
}