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
import 'package:jetleaf_core/logging.dart';

import '../../annotation/transactional.dart';
import '../../exception/transaction_exception.dart';
import '../definition/default_transaction_definition.dart';
import '../definition/transaction_definition.dart';
import '../status/default_transaction_status.dart';
import '../status/transaction_context.dart';
import '../status/transaction_status.dart';
import '../support/transaction_synchronization.dart';
import './platform_transaction_manager.dart';
import 'package:meta/meta.dart';

/// {@template jetleaf_abstract_platform_transaction_manager}
/// Template implementation of [PlatformTransactionManager].
///
/// This base class owns the whole transaction lifecycle so concrete managers do
/// not reimplement it: propagation handling, suspension and resumption,
/// savepoint-based nesting, timeout and rollback-only detection,
/// commit/rollback sequencing, and synchronization callbacks. A subclass binds
/// it to a specific resource by overriding the template hooks
/// ([doGetTransaction], [doBegin], [doCommit], [doRollback], [doClose], and
/// optionally [doSuspend], [doResume] and [doSetRollbackOnly]).
///
/// One boundary runs as: [getTransaction] resolves the propagation and returns
/// a [TransactionStatus]; the caller does its work; [commit] or [rollback] ends
/// the boundary, triggering completion callbacks and releasing the resource.
///
/// ### Contract and invariants
/// - Hooks are called in a fixed order and subclasses must not assume more than
///   one call per boundary: [doBegin] once for a new transaction, then either
///   [doCommit] or [doRollback], then [doClose].
/// - A hook that throws during begin triggers a best-effort rollback and close
///   before the original error is rethrown.
/// - Participating transactions never own the physical transaction; they only
///   validate attributes, release savepoints, or mark it rollback-only.
/// - Synchronization callbacks are invoked only while synchronization is
///   active, which [getTransaction] enables for a new transaction.
///
/// ### See Also
/// - [PlatformTransactionManager]
/// - [TransactionContext]
/// - [TransactionStatus]
/// {@endtemplate}
abstract class AbstractPlatformTransactionManager with EqualsAndHashCode implements PlatformTransactionManager {
  /// {@template jetleaf_abstract_platform_transaction_manager_class}
  /// Reflective [Class] handle for [AbstractPlatformTransactionManager].
  ///
  /// A [Class] descriptor identifies a type at runtime for Jetleaf's
  /// reflection and dependency-injection machinery. It is tagged with
  /// `PackageNames.DATA` because the type lives in the Jetleaf Data package.
  ///
  /// ### See Also
  /// - [AbstractPlatformTransactionManager]
  /// {@endtemplate}
  static final Class<AbstractPlatformTransactionManager> CLASS = Class<AbstractPlatformTransactionManager>(null, PackageNames.DATA);

  /// {@template jetleaf_abstract_platform_transaction_manager_nested_transaction_allowed}
  /// Whether `Propagation.nested` may create a savepoint on an existing
  /// transaction.
  ///
  /// Defaults to `true`. When `false`, a nested propagation that finds an active
  /// transaction raises `NestedTransactionException` instead of creating a
  /// savepoint. It is read by [isNestedTransactionAllowed] and mutated through
  /// [setNestedTransactionAllowed]; the field is private so the getter/setter
  /// pair stays the public surface.
  /// {@endtemplate}
  bool _nestedTransactionAllowed = true;

  /// {@template jetleaf_abstract_platform_transaction_manager_logger}
  /// Logger used for the synchronization callbacks.
  ///
  /// Callback failures during commit or rollback are swallowed and logged here
  /// instead of aborting the transaction, so one misbehaving listener cannot
  /// leave the resource half-released. The category is `transactionManager`.
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog('transactionManager');

  // ---------------------------------------------------------------------------
  // Template hooks
  // ---------------------------------------------------------------------------

  /// {@template jetleaf_abstract_platform_transaction_manager_do_get_transaction}
  /// Returns the ambient transaction context, if any.
  ///
  /// Implemented by a subclass to look up whatever holds the current
  /// transaction for its resource - for a pooled connection, the context bound
  /// to the current Dart zone. The base algorithms call it at the start of
  /// [getTransaction] to decide between joining, starting, suspending, or
  /// rejecting.
  ///
  /// ### Returns
  /// The active [TransactionContext], or `null` when no transaction is bound.
  ///
  /// ### See Also
  /// - [isExistingTransaction]
  /// {@endtemplate}
  @protected
  TransactionContext? doGetTransaction();

  /// {@template jetleaf_abstract_platform_transaction_manager_do_begin}
  /// Begins a new physical transaction and attaches its resource to [context].
  ///
  /// Called only after the framework has decided a fresh transaction is needed
  /// (`Propagation.required` with none active, `requiresNew`, or `nested` with
  /// none active). The implementation should acquire the resource, start it,
  /// and call `context.attachResource(...)` so later steps reach it through
  /// `context.getResource()`.
  ///
  /// ### Parameters
  /// - [context]: the freshly created context; its definition carries the
  ///   timeout, isolation and read-only attributes.
  /// - [definition]: the same definition, passed for convenience.
  ///
  /// ### Throws
  /// Any error from the resource. The framework rolls back and closes what was
  /// started before rethrowing.
  /// {@endtemplate}
  @protected
  Future<void> doBegin(TransactionContext context, TransactionDefinition definition);

  /// {@template jetleaf_abstract_platform_transaction_manager_do_commit}
  /// Commits the physical transaction.
  ///
  /// Invoked by [commit] after the before-commit and before-completion
  /// callbacks ran, and only for a status that represents a new physical
  /// transaction. The implementation delegates to the bound resource's commit.
  /// If it throws, the framework attempts [doRollback] and then [doClose]
  /// before wrapping the error in `TransactionSystemException`.
  ///
  /// ### Parameters
  /// - [context]: the context whose resource should be committed.
  /// {@endtemplate}
  @protected
  Future<void> doCommit(TransactionContext context);

  /// {@template jetleaf_abstract_platform_transaction_manager_do_rollback}
  /// Rolls the physical transaction back.
  ///
  /// Called by [rollback], by [commit] when the transaction timed out or was
  /// marked rollback-only, and as best-effort cleanup when a hook fails. The
  /// implementation delegates to the bound resource's rollback; a failure is
  /// wrapped in `TransactionSystemException` after the after-completion
  /// callback runs and the resource is closed.
  ///
  /// ### Parameters
  /// - [context]: the context whose resource should be rolled back.
  /// {@endtemplate}
  @protected
  Future<void> doRollback(TransactionContext context);

  /// {@template jetleaf_abstract_platform_transaction_manager_do_set_rollback_only}
  /// Marks the shared transaction rollback-only.
  ///
  /// The default forwards to `context.setRollbackOnly()`. It is used when a
  /// participant without a savepoint cannot roll back the outer transaction
  /// itself, so it poisons it instead: the outer commit then detects the flag
  /// and rolls back, raising `UnexpectedRollbackException`. Subclasses override
  /// it when the driver must be told separately.
  ///
  /// ### Parameters
  /// - [context]: the shared context to mark.
  /// {@endtemplate}
  @protected
  Future<void> doSetRollbackOnly(TransactionContext context) async => context.setRollbackOnly();

  /// {@template jetleaf_abstract_platform_transaction_manager_do_suspend}
  /// Suspends resources associated with [context].
  ///
  /// Called when the requested propagation must not see the current
  /// transaction (`requiresNew` and `notSupported`). The default does nothing,
  /// which is correct for resources that live entirely in a forked zone; a
  /// manager with process-wide resources - such as a single connection -
  /// overrides it to detach them so the inner transaction can acquire its own.
  ///
  /// ### Parameters
  /// - [context]: the transaction being suspended.
  /// {@endtemplate}
  @protected
  Future<void> doSuspend(TransactionContext context) async {}

  /// {@template jetleaf_abstract_platform_transaction_manager_do_resume}
  /// Resumes resources associated with [context].
  ///
  /// Called after the inner boundary finishes, to re-attach whatever
  /// [doSuspend] detached. The default does nothing. It receives the same
  /// object that was stored as the completed status's suspended resources.
  ///
  /// ### Parameters
  /// - [context]: the suspended transaction to re-attach.
  /// {@endtemplate}
  @protected
  Future<void> doResume(TransactionContext context) async {}

  /// {@template jetleaf_abstract_platform_transaction_manager_do_close}
  /// Releases the physical transaction's resource.
  ///
  /// Always called at the end of a boundary - after commit, after rollback, and
  /// as best-effort cleanup when an earlier hook fails. Implementations return
  /// the connection to its pool or close the client, and should tolerate a
  /// second close because cleanup paths may call it after a failure.
  ///
  /// ### Parameters
  /// - [context]: the context whose resource should be released.
  /// {@endtemplate}
  @protected
  Future<void> doClose(TransactionContext context);

  /// {@template jetleaf_abstract_platform_transaction_manager_is_existing_transaction}
  /// Returns `true` if [context] represents an active transaction.
  ///
  /// The default treats a context as active when it is non-null and has a bound
  /// resource (`context.getResourceOrNull() != null`). This is the test
  /// [getTransaction] uses to choose between joining and starting, so a
  /// subclass that can have a context without a resource should override it.
  ///
  /// ### Parameters
  /// - [context]: the result of [doGetTransaction], possibly `null`.
  ///
  /// ### Returns
  /// `true` when a transaction is active, `false` otherwise.
  /// {@endtemplate}
  @protected
  bool isExistingTransaction(TransactionContext? context) => context != null && context.getResourceOrNull() != null;

  /// {@template jetleaf_abstract_platform_transaction_manager_get_max_connections}
  /// Maximum number of connections available to this manager, used to fail
  /// fast when a propagation needs a second connection.
  ///
  /// The default returns `null`, meaning unbounded or unknown. A manager backed
  /// by a pool overrides it to expose the pool size; [getTransaction] then
  /// rejects a `requiresNew` request that would need a second connection from a
  /// pool of size one with `TransactionSystemException`, instead of
  /// deadlocking on acquisition.
  ///
  /// ### Returns
  /// The connection limit, or `null` when unbounded.
  /// {@endtemplate}
  @protected
  int? getMaxConnections() => null;

  /// {@template jetleaf_abstract_platform_transaction_manager_is_nested_transaction_allowed}
  /// Returns `true` if nested transactions (savepoints) are allowed.
  ///
  /// Reflects the private flag toggled by [setNestedTransactionAllowed]. When it
  /// is `false`, `Propagation.nested` on an existing transaction is rejected
  /// even if the resource supports savepoints.
  ///
  /// ### Returns
  /// The current value, `true` by default.
  /// {@endtemplate}
  bool isNestedTransactionAllowed() => _nestedTransactionAllowed;

  /// {@template jetleaf_abstract_platform_transaction_manager_set_nested_transaction_allowed}
  /// Enables or disables nested transactions.
  ///
  /// Writes the flag read by [isNestedTransactionAllowed]. Disabling it makes
  /// `Propagation.nested` fail on an existing transaction; it has no effect
  /// when no transaction is active, because nested then behaves like `required`
  /// and starts a new one.
  ///
  /// ### Parameters
  /// - [allowed]: the new value.
  /// {@endtemplate}
  void setNestedTransactionAllowed(bool allowed) => _nestedTransactionAllowed = allowed;

  // ---------------------------------------------------------------------------
  // getTransaction
  // ---------------------------------------------------------------------------

  @override
  Future<TransactionStatus> getTransaction(TransactionDefinition? definition) async {
    final def = definition ?? const DefaultTransactionDefinition();
    final existing = doGetTransaction();
    final isExisting = isExistingTransaction(existing);

    switch (def.getPropagation()) {
      case Propagation.mandatory:
        if (!isExisting) {
          throw MandatoryTransactionException('No transaction is active — Propagation.mandatory requires one');
        }
        return _prepareParticipating(def, existing!);

      case Propagation.required:
        if (isExisting) return _prepareParticipating(def, existing!);
        return _startNew(def);

      case Propagation.requiresNew:
        _guardConnectionCapacity(isExisting, 'Propagation.requiresNew');
        final suspended = isExisting ? await _suspend(existing!) : null;
        return _startNew(def, suspendedResources: suspended);

      case Propagation.supports:
        if (isExisting) return _prepareParticipating(def, existing!);
        return _prepareUnbound(def);

      case Propagation.notSupported:
        final suspended = isExisting ? await _suspend(existing!) : null;
        return _prepareUnbound(def, suspendedResources: suspended);

      case Propagation.never:
        if (isExisting) {
          throw TransactionSystemException('A transaction is active — Propagation.never forbids one');
        }
        return _prepareUnbound(def);

      case Propagation.nested:
        if (!isExisting) return _startNew(def);
        final context = existing!;
        _validateParticipatingAttributes(def, context);
        final resource = context.getResourceOrNull();
        if (!_nestedTransactionAllowed || resource == null || !resource.supportsSavepoints()) {
          throw NestedTransactionException('Propagation.nested requires savepoint support on the active transaction resource');
        }

        final savepoint = context.nextSavepointName();
        await resource.createSavepoint(savepoint);
        context.pushSavepoint(savepoint);

        return DefaultTransactionStatus(
          definition: def,
          context: context,
          newTransaction: false,
          nestedTransaction: true,
          savepoint: savepoint,
        );
    }
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_guard_connection_capacity}
  /// Rejects a propagation that needs a second connection when the pool cannot
  /// provide one.
  ///
  /// When a transaction is already active and the requested propagation will
  /// acquire another connection (`requiresNew`), a pool of size one would block
  /// forever waiting for a free connection. This check reads
  /// [getMaxConnections] and throws `TransactionSystemException` up front when
  /// the limit is below two. It does nothing when no transaction is active or
  /// the limit is unknown.
  ///
  /// ### Parameters
  /// - [isExisting]: whether a transaction is already active.
  /// - [propagation]: the propagation name, used in the error message.
  /// {@endtemplate}
  void _guardConnectionCapacity(bool isExisting, String propagation) {
    if (!isExisting) return;
    final max = getMaxConnections();
    if (max != null && max < 2) {
      throw TransactionSystemException('$propagation needs a second connection but the pool is limited to $max');
    }
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_suspend}
  /// Suspends [context] and returns it.
  ///
  /// Runs every registered synchronization's `suspend` callback in reverse
  /// registration order, then calls [doSuspend]. The context is returned so it
  /// can be stored on the inner status and later passed to [_resume]. The
  /// callbacks are not guarded here: a failing `suspend` aborts the suspension.
  ///
  /// ### Parameters
  /// - [context]: the transaction to suspend.
  ///
  /// ### Returns
  /// The same [context], for resumption.
  /// {@endtemplate}
  Future<TransactionContext?> _suspend(TransactionContext context) async {
    for (final synchronization in context.getSynchronizations().reversed) {
      await synchronization.suspend();
    }
    await doSuspend(context);
    return context;
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_resume}
  /// Resumes a suspended transaction, if there is one.
  ///
  /// Accepts the value stored in a status's suspended resources. When it is not
  /// a [TransactionContext] (the common `null` case) it returns immediately.
  /// Otherwise it runs each synchronization's `resume` callback in registration
  /// order and then calls [doResume] - the mirror image of [_suspend].
  ///
  /// ### Parameters
  /// - [suspendedResources]: the object saved when the transaction was
  ///   suspended.
  /// {@endtemplate}
  Future<void> _resume(Object? suspendedResources) async {
    if (suspendedResources is! TransactionContext) return;
    for (final synchronization in suspendedResources.getSynchronizations()) {
      await synchronization.resume();
    }
    await doResume(suspendedResources);
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_resume_after_failed_start}
  /// Best-effort resume of an outer transaction after a new one failed to
  /// start.
  ///
  /// `requiresNew` and `notSupported` suspend the ambient transaction before
  /// starting the inner boundary. If the inner start throws, the suspended
  /// outer transaction would otherwise be lost. This helper runs the resume
  /// callbacks and [doResume], logging any failure so the original error from
  /// the failed start is the one rethrown to the caller.
  ///
  /// ### Parameters
  /// - [suspendedResources]: the value returned by the suspension, if any.
  /// {@endtemplate}
  Future<void> _resumeAfterFailedStart(Object? suspendedResources) async {
    try {
      await _resume(suspendedResources);
    } on Object catch (error) {
      _logger.warn('Failed to resume the suspended transaction after a failed start: $error');
    }
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_prepare_participating}
  /// Builds a status for joining an existing transaction.
  ///
  /// Before joining, it validates the requested attributes against the ones the
  /// existing transaction already established through
  /// [_validateParticipatingAttributes], including the timeout. Violations
  /// raise `IllegalStateException` (or `TransactionTimedOutException` when the
  /// shared transaction has timed out).
  ///
  /// ### Parameters
  /// - [definition]: the requested attributes.
  /// - [context]: the active transaction to join.
  ///
  /// ### Returns
  /// A [DefaultTransactionStatus] with `newTransaction == false`.
  /// {@endtemplate}
  DefaultTransactionStatus _prepareParticipating(TransactionDefinition definition, TransactionContext context) {
    _validateParticipatingAttributes(definition, context);
    return DefaultTransactionStatus(definition: definition, context: context, newTransaction: false);
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_validate_participating_attributes}
  /// Validates a participant's attributes against the active transaction.
  ///
  /// Three rules apply:
  /// - The shared transaction must not have timed out. The timeout belongs to
  ///   the physical transaction, so a participant fails before doing work
  ///   instead of discovering it at commit. The check marks the transaction
  ///   rollback-only and throws `TransactionTimedOutException`.
  /// - A non-default isolation level must match the existing one exactly,
  ///   otherwise the participant would silently run at a different level.
  /// - A read-write participant may not join a read-only transaction. The
  ///   reverse is allowed: a read-only participant joining a read-write
  ///   transaction only promises to avoid writes, which the existing
  ///   transaction already permits.
  ///
  /// ### Parameters
  /// - [definition]: the requested attributes.
  /// - [context]: the active transaction.
  ///
  /// ### Throws
  /// `TransactionTimedOutException` when the shared transaction timed out, and
  /// `IllegalStateException` for an isolation or read-only mismatch.
  /// {@endtemplate}
  void _validateParticipatingAttributes(TransactionDefinition definition, TransactionContext context) {
    context.checkTimeout();

    final existing = context.getDefinition();
    if (definition.getIsolation() != Isolation.defaultIsolation && definition.getIsolation() != existing.getIsolation()) {
      throw IllegalStateException(
        'Participating transaction requests isolation ${definition.getIsolation().name} '
        'but the existing transaction is ${existing.getIsolation().name}',
      );
    }
    if (!definition.isReadOnly() && existing.isReadOnly()) {
      throw IllegalStateException('Participating transaction is read-write but the existing transaction is read-only');
    }
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_prepare_unbound}
  /// Builds a status for non-transactional execution.
  ///
  /// Used by `supports` (no active transaction), `notSupported`, and `never`:
  /// the caller's code runs without a transaction of its own, but may still
  /// carry suspended resources that must be resumed when it finishes.
  ///
  /// ### Parameters
  /// - [definition]: the requested attributes.
  /// - [suspendedResources]: resources detached from an outer transaction, if
  ///   any.
  ///
  /// ### Returns
  /// An unbound [DefaultTransactionStatus] with no context.
  /// {@endtemplate}
  DefaultTransactionStatus _prepareUnbound(TransactionDefinition definition, {Object? suspendedResources}) =>
      DefaultTransactionStatus.unbound(definition, suspendedResources: suspendedResources);

  /// {@template jetleaf_abstract_platform_transaction_manager_start_new}
  /// Starts a new physical transaction and returns its status.
  ///
  /// Creates a [TransactionContext], calls [doBegin], then applies isolation
  /// (only when the definition asks for a non-default level, and only if the
  /// resource supports it) and the read-only hint. If any step fails it attempts
  /// [doRollback] and [doClose], swallowing their errors, and rethrows the
  /// original. On success it activates synchronization and returns a status
  /// marked as a new transaction, carrying any suspended resources.
  ///
  /// ### Parameters
  /// - [definition]: the attributes for the new transaction.
  /// - [suspendedResources]: an outer transaction detached for this one, if any.
  ///
  /// ### Returns
  /// A [DefaultTransactionStatus] with `newTransaction == true`.
  ///
  /// ### Throws
  /// - `TransactionSystemException` when a non-default isolation is requested
  ///   but the resource does not support isolation levels.
  /// - Any error from [doBegin], after best-effort cleanup.
  /// {@endtemplate}
  Future<TransactionStatus> _startNew(TransactionDefinition definition, {Object? suspendedResources}) async {
    final context = TransactionContext(definition: definition);

    try {
      await doBegin(context, definition);

      final resource = context.getResource();
      if (definition.getIsolation() != Isolation.defaultIsolation) {
        if (!resource.supportsIsolationLevels()) {
          throw TransactionSystemException(
            'Isolation ${definition.getIsolation().name} was requested but '
            '${resource.runtimeType} does not support isolation levels',
          );
        }
        await resource.setIsolationLevel(definition.getIsolation());
      }

      await resource.setReadOnly(definition.isReadOnly());
    } on Object {
      try {
        await doRollback(context);
      } on Object {
        // Best-effort rollback.
      }
      try {
        await doClose(context);
      } on Object {
        // Best-effort release.
      }
      await _resumeAfterFailedStart(suspendedResources);
      rethrow;
    }

    context.initSynchronization();
    return DefaultTransactionStatus(
      definition: definition,
      context: context,
      newTransaction: true,
      suspendedResources: suspendedResources,
    );
  }

  // ---------------------------------------------------------------------------
  // commit / rollback
  // ---------------------------------------------------------------------------

  @override
  Future<void> commit(TransactionStatus status) async {
    if (status.isCompleted()) {
      throw IllegalStateException('Transaction has already completed');
    }

    try {
      final context = status.getContext();

      // The timeout belongs to the physical transaction, so it is enforced for
      // participants and savepoint scopes too, not only for the boundary that
      // started the transaction. A timed-out transaction can never commit.
      if (context != null && context.isTimedOut()) {
        context.setRollbackOnly();
        Object? rollbackFailure;
        if (status.isNewTransaction()) {
          try {
            await _rollbackTransaction(context);
          } on Object catch (error) {
            rollbackFailure = error;
          }
        }
        throw TransactionTimedOutException(
          'Transaction timed out after ${context.getDefinition().getTimeoutSeconds()}s',
          rollbackFailure,
        );
      }

      if (status.isNewTransaction()) {
        if (context == null) {
          return;
        }

        if (context.isRollbackOnly()) {
          Object? rollbackFailure;
          try {
            await _rollbackTransaction(context);
          } on Object catch (error) {
            rollbackFailure = error;
          }
          throw UnexpectedRollbackException(
            'Transaction rolled back because it was marked rollback-only',
            rollbackFailure,
          );
        }

        await _commitTransaction(context);
      } else if (status.hasSavepoint()) {
        final savepoint = status.getSavepointName();
        if (context != null && savepoint != null) {
          try {
            await context.getResource().releaseSavepoint(savepoint);
            context.popSavepoint();
          } on Object {
            // A savepoint that cannot be released leaves the physical
            // transaction in an unknown state; never let it commit.
            context.setRollbackOnly();
            rethrow;
          }
        }
      }
    } finally {
      status.markCompleted();
      await _resume(status.getSuspendedResources());
    }
  }

  @override
  Future<void> rollback(TransactionStatus status) async {
    if (status.isCompleted()) {
      throw IllegalStateException('Transaction has already completed');
    }

    try {
      if (status.isNewTransaction()) {
        final context = status.getContext();
        if (context != null) {
          await _rollbackTransaction(context);
        }
      } else if (status.hasSavepoint()) {
        final context = status.getContext();
        final savepoint = status.getSavepointName();
        if (context != null && savepoint != null) {
          try {
            await context.getResource().rollbackToSavepoint(savepoint);
            context.popSavepoint();
          } on Object {
            // The savepoint could not be restored; the outer transaction can
            // no longer be trusted to commit.
            context.setRollbackOnly();
            rethrow;
          }
        }
      } else {
        final context = status.getContext();
        if (context != null) {
          await doSetRollbackOnly(context);
        }
      }
    } finally {
      status.markCompleted();
      await _resume(status.getSuspendedResources());
    }
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_commit_transaction}
  /// Commits a physical transaction and runs its completion callbacks.
  ///
  /// Sequence: before-commit, before-completion, [doCommit], after-commit,
  /// after-completion (with `committed`), then [doClose]. If [doCommit] throws,
  /// it attempts [doRollback], reports an `unknown` outcome to after-completion,
  /// closes the resource, and wraps the error in `TransactionSystemException`.
  ///
  /// ### Parameters
  /// - [context]: the transaction to commit.
  ///
  /// ### Throws
  /// `TransactionSystemException` when the commit fails.
  /// {@endtemplate}
  Future<void> _commitTransaction(TransactionContext context) async {
    try {
      await _triggerBeforeCommit(context);
      await _triggerBeforeCompletion(context);
      await doCommit(context);
    } on Object catch (error) {
      try {
        await doRollback(context);
      } on Object {
        // Best-effort rollback.
      }
      await _triggerAfterCompletion(context, TransactionOutcome.unknown);
      await doClose(context);
      throw TransactionSystemException('Could not commit transaction', error);
    }

    await _triggerAfterCommit(context);
    await _triggerAfterCompletion(context, TransactionOutcome.committed);
    await doClose(context);
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_rollback_transaction}
  /// Rolls a physical transaction back and runs its completion callbacks.
  ///
  /// Sequence: before-completion, [doRollback], after-completion (with
  /// `rolledBack`), then [doClose]. If [doRollback] throws, it reports an
  /// `unknown` outcome, closes the resource, and wraps the error in
  /// `TransactionSystemException`.
  ///
  /// ### Parameters
  /// - [context]: the transaction to roll back.
  ///
  /// ### Throws
  /// `TransactionSystemException` when the rollback fails.
  /// {@endtemplate}
  Future<void> _rollbackTransaction(TransactionContext context) async {
    try {
      await _triggerBeforeCompletion(context);
      await doRollback(context);
    } on Object catch (error) {
      await _triggerAfterCompletion(context, TransactionOutcome.unknown);
      await doClose(context);
      throw TransactionSystemException('Could not roll back transaction', error);
    }

    await _triggerAfterCompletion(context, TransactionOutcome.rolledBack);
    await doClose(context);
  }

  // ---------------------------------------------------------------------------
  // Synchronization
  // ---------------------------------------------------------------------------

  /// {@template jetleaf_abstract_platform_transaction_manager_trigger_before_commit}
  /// Invokes `beforeCommit` on every registered synchronization.
  ///
  /// Does nothing when synchronization is not active. Each callback receives the
  /// transaction's read-only flag and runs in registration order; a failure is
  /// logged and does not stop the others or the commit.
  ///
  /// ### Parameters
  /// - [context]: the transaction whose synchronizations to notify.
  /// {@endtemplate}
  Future<void> _triggerBeforeCommit(TransactionContext context) async {
    if (!context.isSynchronizationActive()) return;
    for (final synchronization in context.getSynchronizations()) {
      try {
        await synchronization.beforeCommit(context.getDefinition().isReadOnly());
      } on Object catch (error) {
        _logger.warn('beforeCommit callback failed: $error');
      }
    }
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_trigger_before_completion}
  /// Invokes `beforeCompletion` on every registered synchronization.
  ///
  /// Does nothing when synchronization is not active. Runs on both the commit
  /// and rollback paths, in registration order; failures are logged and
  /// ignored.
  ///
  /// ### Parameters
  /// - [context]: the transaction whose synchronizations to notify.
  /// {@endtemplate}
  Future<void> _triggerBeforeCompletion(TransactionContext context) async {
    if (!context.isSynchronizationActive()) return;
    for (final synchronization in context.getSynchronizations()) {
      try {
        await synchronization.beforeCompletion();
      } on Object catch (error) {
        _logger.warn('beforeCompletion callback failed: $error');
      }
    }
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_trigger_after_commit}
  /// Invokes `afterCommit` on every registered synchronization.
  ///
  /// Does nothing when synchronization is not active. Runs only after a
  /// successful commit, in registration order; failures are logged and ignored
  /// because the transaction has already been committed.
  ///
  /// ### Parameters
  /// - [context]: the transaction whose synchronizations to notify.
  /// {@endtemplate}
  Future<void> _triggerAfterCommit(TransactionContext context) async {
    if (!context.isSynchronizationActive()) return;
    for (final synchronization in context.getSynchronizations()) {
      try {
        await synchronization.afterCommit();
      } on Object catch (error) {
        _logger.warn('afterCommit callback failed: $error');
      }
    }
  }

  /// {@template jetleaf_abstract_platform_transaction_manager_trigger_after_completion}
  /// Invokes `afterCompletion` on every registered synchronization and clears
  /// them.
  ///
  /// Does nothing - not even clearing - when synchronization is not active. The
  /// callbacks run in reverse registration order (the reverse of
  /// [_triggerBeforeCompletion]) with the final [outcome], and afterwards
  /// synchronization is cleared so the context can be discarded. Failures are
  /// logged and ignored.
  ///
  /// ### Parameters
  /// - [context]: the transaction whose synchronizations to notify.
  /// - [outcome]: the final [TransactionOutcome] reported to each callback.
  /// {@endtemplate}
  Future<void> _triggerAfterCompletion(TransactionContext context, TransactionOutcome outcome) async {
    if (!context.isSynchronizationActive()) return;
    for (final synchronization in context.getSynchronizations().reversed) {
      try {
        await synchronization.afterCompletion(outcome);
      } on Object catch (error) {
        _logger.warn('afterCompletion callback failed: $error');
      }
    }
    context.clearSynchronization();
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}