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

import '../../exception/transaction_exception.dart';
import '../definition/transaction_definition.dart';
import '../support/transaction_resource.dart';
import '../support/transaction_synchronization.dart';

/// {@template jetleaf_transaction_context_type}
/// Shared state of one physical transaction, bound to the current Dart `Zone`.
///
/// A context is created when the transaction manager starts a new physical
/// transaction and is stored in the zone by `ZoneTransactionHolder`. Every
/// participant that joins the transaction shares the same instance - an inner
/// participant reaches it through `TransactionStatus.getContext()` - so an
/// inner scope can mark the outer transaction rollback-only, create and pop
/// savepoints, and register completion callbacks that the outermost boundary
/// then runs.
///
/// The context owns:
/// - the [TransactionDefinition] the transaction started with and its start
///   time (UTC),
/// - the bound [TransactionResource],
/// - the rollback-only flag shared by all participants,
/// - a stack of savepoint names,
/// - the registered [TransactionSynchronization] callbacks and whether
///   registration is currently allowed.
///
/// ### Contract and invariants
/// - [getDefinition] and [getStartedAt] never change. The remaining state is
///   mutable for the lifetime of the physical transaction.
/// - [getResource] throws when no resource is attached; [getResourceOrNull]
///   is the non-throwing probe.
/// - Savepoint names are unique only among the savepoints currently on the
///   stack; a name can be generated again after a pop.
/// - Synchronizations can be registered only between [initSynchronization]
///   and [clearSynchronization].
///
/// ### See Also
/// - [TransactionSynchronization]
/// - [TransactionResource]
/// - [TransactionDefinition]
/// {@endtemplate}
final class TransactionContext with EqualsAndHashCode {
  /// {@template jetleaf_transaction_context_class_handle}
  /// Reflective type handle for [TransactionContext].
  ///
  /// [Class] is Jetleaf's runtime type descriptor, used by framework code to
  /// identify the type when looking up metadata and resolving pod
  /// registrations without a Dart mirror. `null` as the domain selects the
  /// current protection domain and [PackageNames.DATA] scopes the handle to
  /// this package.
  ///
  /// ### Notes
  /// The handle is a static constant created once and shared by all users of
  /// the class.
  /// {@endtemplate}
  static final Class<TransactionContext> CLASS = Class<TransactionContext>(null, PackageNames.DATA);

  /// {@template jetleaf_transaction_context_definition_field}
  /// The definition the physical transaction started with.
  ///
  /// Fixed at construction and returned by [getDefinition]. [isTimedOut] reads
  /// its timeout, and the manager compares it with a joining participant's
  /// definition when checking isolation and read-only compatibility. Never
  /// `null`.
  /// {@endtemplate}
  final TransactionDefinition _definition;
  /// {@template jetleaf_transaction_context_started_at_field}
  /// When the physical transaction began, in UTC.
  ///
  /// Set once at construction, either from the `startedAt` argument or from
  /// the current UTC time. [isTimedOut] measures elapsed time from it, and it
  /// participates in equality.
  /// {@endtemplate}
  final DateTime _startedAt;

  /// {@template jetleaf_transaction_context_resource_field}
  /// The physical resource bound to this transaction, if any.
  ///
  /// `null` until the manager attaches it with [attachResource] (or passes it
  /// to the constructor). Read through [getResource] and
  /// [getResourceOrNull], and used for commit, rollback, savepoints and
  /// cleanup.
  /// {@endtemplate}
  TransactionResource? _resource;

  /// {@template jetleaf_transaction_context_rollback_only_field}
  /// Whether some participant requested a rollback of the whole transaction.
  ///
  /// Starts as `false`; written by [setRollbackOnly] and read by
  /// [isRollbackOnly]. Because the context is shared, the flag is global to
  /// the physical transaction.
  /// {@endtemplate}
  bool _rollbackOnly = false;

  /// {@template jetleaf_transaction_context_savepoints_field}
  /// Stack of active savepoint names, outermost first.
  ///
  /// Starts empty. [pushSavepoint] appends, [popSavepoint] removes the last
  /// entry, and [getCurrentSavepoint] reads the top. It tracks nesting only;
  /// the database savepoints themselves live on the resource.
  /// {@endtemplate}
  final List<String> _savepoints = [];

  /// {@template jetleaf_transaction_context_synchronizations_field}
  /// Registered completion callbacks, in registration order.
  ///
  /// Starts empty and is exposed read-only by [getSynchronizations]. The
  /// manager iterates it forward for "before" hooks and in reverse for
  /// after-completion and suspension.
  /// {@endtemplate}
  final List<TransactionSynchronization> _synchronizations = [];
  
  /// {@template jetleaf_transaction_context_synchronization_active_field}
  /// Whether new completion callbacks may currently be registered.
  ///
  /// Starts as `false`, becomes `true` in [initSynchronization] and returns to
  /// `false` in [clearSynchronization]. [registerSynchronization] rejects calls
  /// while it is `false`.
  /// {@endtemplate}
  bool _synchronizationActive = false;

  /// {@template jetleaf_transaction_context_constructor}
  /// Creates the shared state for a physical transaction.
  ///
  /// ### Parameters
  /// - [definition]: the definition the transaction started with. Required and
  ///   stored by reference.
  /// - [resource]: the physical resource to bind immediately, when it is
  ///   already known. When omitted, the manager attaches it later with
  ///   [attachResource].
  /// - [startedAt]: the start time used for timeout measurement. Defaults to
  ///   the current UTC time; pass an explicit value in tests to control
  ///   [isTimedOut].
  ///
  /// ### Behavior
  /// The rollback-only flag starts as `false`, the savepoint stack and the
  /// synchronization list start empty, and synchronization starts inactive.
  /// No resource is required at construction.
  ///
  /// ### Notes
  /// Equality (from [EqualsAndHashCode]) considers only the definition and the
  /// start time, not the resource or the mutable state.
  /// {@endtemplate}
  TransactionContext({
    required TransactionDefinition definition,
    TransactionResource? resource,
    DateTime? startedAt,
  })  : _definition = definition,
        _resource = resource,
        _startedAt = startedAt ?? DateTime.now().toUtc();

  /// {@template jetleaf_transaction_context_get_definition}
  /// Returns the definition the physical transaction started with.
  ///
  /// It is the fixed snapshot captured at construction, not the definition of
  /// a participant that later joined. The timeout in [isTimedOut] and the
  /// manager's isolation and read-only checks read it.
  ///
  /// ### Returns
  /// The non-null [TransactionDefinition] given to the constructor.
  /// {@endtemplate}
  TransactionDefinition getDefinition() => _definition;

  /// {@template jetleaf_transaction_context_get_started_at}
  /// Returns when the physical transaction began, in UTC.
  ///
  /// Set at construction (or supplied explicitly) and never updated. It is the
  /// reference point for [isTimedOut] and part of this context's equality.
  ///
  /// ### Returns
  /// The start timestamp in UTC.
  /// {@endtemplate}
  DateTime getStartedAt() => _startedAt;

  /// {@template jetleaf_transaction_context_get_resource}
  /// Returns the physical resource bound to this transaction.
  ///
  /// Use it once a resource is known to be attached, for example when
  /// committing, rolling back or creating savepoints.
  ///
  /// ### Returns
  /// The attached [TransactionResource].
  ///
  /// ### Throws
  /// [IllegalStateException] when no resource has been bound yet. It signals a
  /// manager bug or use of a context outside a transaction; callers that only
  /// probe should use [getResourceOrNull].
  /// {@endtemplate}
  TransactionResource getResource() =>
      _resource ??
      (throw IllegalStateException('No transaction resource is bound to this context'));

  /// {@template jetleaf_transaction_context_get_resource_or_null}
  /// Returns the bound resource, or `null` when none is attached.
  ///
  /// Non-throwing counterpart of [getResource]. The manager uses it to test
  /// whether a transaction is actually active before acting on it.
  ///
  /// ### Returns
  /// The attached [TransactionResource], or `null`.
  /// {@endtemplate}
  TransactionResource? getResourceOrNull() => _resource;

  /// {@template jetleaf_transaction_context_attach_resource}
  /// Binds [resource] to this context.
  ///
  /// Called by the transaction manager right after the resource begins the
  /// transaction. A later call replaces the previous binding without
  /// releasing it; the manager is responsible for closing the old resource.
  ///
  /// ### Parameters
  /// - [resource]: the resource to bind; it cannot be `null`.
  /// {@endtemplate}
  void attachResource(TransactionResource resource) => _resource = resource;

  /// {@template jetleaf_transaction_context_is_rollback_only}
  /// Returns whether any participant marked this transaction rollback-only.
  ///
  /// The value is shared by every participant bound to this context. When it
  /// is `true`, the manager rolls the physical transaction back instead of
  /// committing it.
  ///
  /// ### Returns
  /// The current rollback-only flag.
  /// {@endtemplate}
  bool isRollbackOnly() => _rollbackOnly;

  /// {@template jetleaf_transaction_context_set_rollback_only}
  /// Sets or clears the rollback-only flag of this physical transaction.
  ///
  /// Participants call it with no argument when they want the outer
  /// transaction to roll back. Because the context is shared, the effect is
  /// visible to every participant immediately.
  ///
  /// ### Parameters
  /// - [rollbackOnly]: the new value. Defaults to `true`; pass `false` to
  ///   clear the flag, which the manager does not normally do.
  /// {@endtemplate}
  void setRollbackOnly([bool rollbackOnly = true]) {
    _rollbackOnly = rollbackOnly;
  }

  /// {@template jetleaf_transaction_context_is_timed_out}
  /// Returns whether the transaction's timeout has elapsed.
  ///
  /// Reads the timeout from [getDefinition] and measures whole seconds
  /// between [getStartedAt] and the current UTC time. A timeout of `0` or less
  /// means no timeout.
  ///
  /// ### Returns
  /// `true` once `now - startedAt >= timeoutSeconds`, otherwise `false`.
  ///
  /// ### Notes
  /// The comparison uses the wall clock in UTC and truncates to whole
  /// seconds, so it is not a high-resolution timer and is affected by system
  /// clock changes. It is a pure predicate; [checkTimeout] is the enforcing
  /// counterpart that throws.
  /// {@endtemplate}
  bool isTimedOut() {
    final timeout = _definition.getTimeoutSeconds();
    if (timeout <= 0) return false;
    return DateTime.now().toUtc().difference(_startedAt).inSeconds >= timeout;
  }

  /// {@template jetleaf_transaction_context_get_elapsed}
  /// Returns the time elapsed since the physical transaction started.
  ///
  /// Measured against [getStartedAt] with the current UTC clock, using the
  /// same wall-clock source as [isTimedOut]. It is informational: nothing in
  /// the transaction algorithm depends on it.
  ///
  /// ### Returns
  /// The elapsed [Duration], never negative in normal operation.
  /// {@endtemplate}
  Duration getElapsed() => DateTime.now().toUtc().difference(_startedAt);

  /// {@template jetleaf_transaction_context_get_remaining}
  /// Returns the time left before the timeout fires, or `null` when the
  /// transaction has no timeout.
  ///
  /// A transaction without a timeout (a non-positive value in
  /// [getDefinition]) returns `null`. Once the timeout has elapsed the result
  /// is [Duration.zero] rather than a negative duration, so callers can use it
  /// directly as a deadline for driver-level statement timeouts.
  ///
  /// ### Returns
  /// The remaining [Duration], clamped at zero, or `null` for no timeout.
  ///
  /// ### See Also
  /// - [isTimedOut]
  /// - [checkTimeout]
  /// {@endtemplate}
  Duration? getRemaining() {
    final timeout = _definition.getTimeoutSeconds();
    if (timeout <= 0) return null;
    final remaining = Duration(seconds: timeout) - getElapsed();
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// {@template jetleaf_transaction_context_check_timeout}
  /// Throws when the transaction's timeout has elapsed and marks it
  /// rollback-only.
  ///
  /// This is the enforcing counterpart of [isTimedOut]. It is called at every
  /// point where the framework can still act on a timeout: when a participant
  /// tries to join or nest in an existing transaction, before a commit, and
  /// around statements executed through the transaction-bound client. When the
  /// timeout has elapsed the flag from [setRollbackOnly] is set first, so an
  /// outer boundary that later commits turns into a rollback even if the thrown
  /// exception is swallowed, and then [TransactionTimedOutException] is thrown.
  ///
  /// ### Throws
  /// [TransactionTimedOutException] when [isTimedOut] is `true`.
  ///
  /// ### Notes
  /// The check is cooperative. It cannot cancel an awaited driver call that is
  /// already in flight: without driver support there is no handle to interrupt a
  /// statement. It runs at statement boundaries instead, so a single long
  /// statement is only detected after it completes. To bound one statement, pass
  /// a `StatementOptions.queryTimeout` to the driver, which may cancel it if the
  /// driver implements it.
  /// {@endtemplate}
  void checkTimeout() {
    if (!isTimedOut()) return;
    _rollbackOnly = true;
    final name = _definition.getName();
    final label = name == null ? 'Transaction' : 'Transaction "$name"';
    throw TransactionTimedOutException('$label timed out after ${_definition.getTimeoutSeconds()}s');
  }

  /// {@template jetleaf_transaction_context_next_savepoint_name}
  /// Returns a name for a new savepoint.
  ///
  /// The name is `JETLEAF_SAVEPOINT_<n>` where `n` is the current stack size
  /// plus one. This method does not push it: the caller creates the savepoint
  /// on the resource and then calls [pushSavepoint].
  ///
  /// ### Returns
  /// A savepoint name derived from the current stack depth.
  ///
  /// ### Notes
  /// Because `n` derives from the stack size, a name can be produced again
  /// after [popSavepoint]. It is unique only among the savepoints currently on
  /// the stack.
  /// {@endtemplate}
  String nextSavepointName() => 'JETLEAF_SAVEPOINT_${_savepoints.length + 1}';

  /// {@template jetleaf_transaction_context_push_savepoint}
  /// Pushes [name] onto the savepoint stack.
  ///
  /// Called after the resource created the savepoint, so that
  /// [getCurrentSavepoint] and [popSavepoint] track the nestable scopes in
  /// creation order.
  ///
  /// ### Parameters
  /// - [name]: the savepoint name. It is not validated or deduplicated.
  /// {@endtemplate}
  void pushSavepoint(String name) => _savepoints.add(name);

  /// {@template jetleaf_transaction_context_get_current_savepoint}
  /// Returns the innermost savepoint name, or `null` when the stack is empty.
  ///
  /// The stack is LIFO, so the last name pushed is the one a rollback to a
  /// savepoint would target.
  ///
  /// ### Returns
  /// The top of the stack, or `null`.
  /// {@endtemplate}
  String? getCurrentSavepoint() => _savepoints.isEmpty ? null : _savepoints.last;

  /// {@template jetleaf_transaction_context_pop_savepoint}
  /// Removes the innermost savepoint from the stack.
  ///
  /// Does nothing when the stack is empty. It only updates the stack; the
  /// resource's savepoint must be released or rolled back to separately
  /// through the [TransactionResource].
  /// {@endtemplate}
  void popSavepoint() {
    if (_savepoints.isNotEmpty) _savepoints.removeLast();
  }

  /// {@template jetleaf_transaction_context_is_synchronization_active}
  /// Returns whether completion callbacks may be registered.
  ///
  /// It is `false` until [initSynchronization] is called and `false` again
  /// after [clearSynchronization]. The manager triggers callbacks only while
  /// it is `true`.
  ///
  /// ### Returns
  /// The current synchronization-active flag.
  /// {@endtemplate}
  bool isSynchronizationActive() => _synchronizationActive;

  /// {@template jetleaf_transaction_context_init_synchronization}
  /// Activates synchronization for this transaction.
  ///
  /// Called by the manager once the transaction has begun. It is idempotent:
  /// calling it again leaves the flag `true` and keeps already registered
  /// callbacks.
  /// {@endtemplate}
  void initSynchronization() => _synchronizationActive = true;

  /// {@template jetleaf_transaction_context_register_synchronization}
  /// Registers a completion callback.
  ///
  /// Callbacks run in registration order for the "before" hooks and in reverse
  /// order for after-completion and suspension. The manager logs a failing
  /// callback and continues with the others.
  ///
  /// ### Parameters
  /// - [synchronization]: the callback to add.
  ///
  /// ### Throws
  /// [IllegalStateException] when [isSynchronizationActive] is `false`.
  /// {@endtemplate}
  void registerSynchronization(TransactionSynchronization synchronization) {
    if (!_synchronizationActive) {
      throw IllegalStateException('Transaction synchronization is not active');
    }
    _synchronizations.add(synchronization);
  }

  /// {@template jetleaf_transaction_context_get_synchronizations}
  /// Returns the registered callbacks in registration order.
  ///
  /// The list is an unmodifiable copy taken at call time, so later
  /// registrations are not visible through it. The manager uses it to trigger
  /// the callbacks.
  ///
  /// ### Returns
  /// An unmodifiable snapshot of the registered
  /// [TransactionSynchronization] callbacks.
  /// {@endtemplate}
  List<TransactionSynchronization> getSynchronizations() => List.unmodifiable(_synchronizations);

  /// {@template jetleaf_transaction_context_clear_synchronization}
  /// Deactivates synchronization and drops all registered callbacks.
  ///
  /// Called after the final after-completion hooks ran. It does not invoke the
  /// callbacks itself: it clears the list and sets the active flag to `false`,
  /// so a callback registered afterwards is rejected.
  /// {@endtemplate}
  void clearSynchronization() {
    _synchronizations.clear();
    _synchronizationActive = false;
  }

  @override
  List<Object?> equalizedProperties() => [_definition, _startedAt];
}