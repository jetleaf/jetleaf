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

import '../holder/zone_transaction_holder.dart';
import './transaction_synchronization.dart';

/// {@template jetleaf_transaction_synchronization_manager}
/// Zone-scoped access to the current transaction's completion callbacks.
///
/// [TransactionSynchronization] implementations hook into the lifecycle of a
/// transaction (suspend, resume, before and after commit, after completion).
/// This class is the static entry point for registering and querying them
/// without threading a context object through every call site.
///
/// Synchronization is available only while a [TransactionContext] is bound to
/// the zone (that is, inside a transactional scope created by the interceptor
/// or `TransactionTemplate`). Outside such a scope every method is a no-op or
/// returns an empty value instead of throwing.
///
/// ### See Also
/// - [TransactionSynchronization]
/// - [TransactionOutcome]
/// - [ZoneTransactionHolder]
/// {@endtemplate}
final class TransactionSynchronizationManager {
  /// {@template jetleaf_transaction_synchronization_manager_class_handle}
  /// Reflective [Class] handle for [TransactionSynchronizationManager].
  ///
  /// A [Class] descriptor is JetLeaf's runtime type token, pairing the type
  /// with its package ([PackageNames.DATA]). It lets the framework identify
  /// this type during reflection without depending on raw Dart [Type] values.
  /// {@endtemplate}
  static final Class<TransactionSynchronizationManager> CLASS = Class<TransactionSynchronizationManager>(null, PackageNames.DATA);

  /// {@template jetleaf_transaction_synchronization_manager_constructor}
  /// Private constructor that prevents instantiation.
  ///
  /// Every operation on this type is static and delegates to the
  /// [TransactionContext] bound to the current zone, so an instance would
  /// carry no state. The private name keeps the class a pure namespace for
  /// the static helpers.
  /// {@endtemplate}
  const TransactionSynchronizationManager._();

  /// {@template jetleaf_transaction_synchronization_manager_is_synchronization_active}
  /// Returns `true` if callbacks can be registered in the current scope.
  ///
  /// Synchronization becomes active when the transaction starts and is
  /// cleared when it completes. Use this as a guard before
  /// [registerSynchronization], which throws if the scope is not active.
  ///
  /// ### Returns
  /// `true` when a [TransactionContext] is bound to the zone and has
  /// synchronization enabled; `false` otherwise, including outside a
  /// transactional scope.
  /// {@endtemplate}
  static bool isSynchronizationActive() => ZoneTransactionHolder.getCurrent()?.isSynchronizationActive() ?? false;

  /// {@template jetleaf_transaction_synchronization_manager_init_synchronization}
  /// Activates synchronization in the current scope.
  ///
  /// Called by the transaction machinery once the transaction context exists,
  /// enabling [registerSynchronization] for participants. If no context is
  /// bound to the zone the call does nothing.
  /// {@endtemplate}
  static void initSynchronization() => ZoneTransactionHolder.getCurrent()?.initSynchronization();

  /// {@template jetleaf_transaction_synchronization_manager_register_synchronization}
  /// Registers [synchronization] with the current transaction.
  ///
  /// Callbacks run in registration order when the transaction completes.
  ///
  /// ### Parameters
  /// - [synchronization]: the callback implementation to add.
  ///
  /// ### Throws
  /// [IllegalStateException] when synchronization is not active in the current
  /// scope; check [isSynchronizationActive] first. With no bound context the
  /// call silently does nothing.
  /// {@endtemplate}
  static void registerSynchronization(TransactionSynchronization synchronization) =>
      ZoneTransactionHolder.getCurrent()?.registerSynchronization(synchronization);

  /// {@template jetleaf_transaction_synchronization_manager_get_synchronizations}
  /// Returns the registered callbacks.
  ///
  /// The returned list is a snapshot in registration order. Outside a
  /// transactional scope it is the shared empty list.
  ///
  /// ### Returns
  /// The current transaction's synchronizations, or `const []` when there is
  /// none.
  /// {@endtemplate}
  static List<TransactionSynchronization> getSynchronizations() =>
      ZoneTransactionHolder.getCurrent()?.getSynchronizations() ?? const [];

  /// {@template jetleaf_transaction_synchronization_manager_clear_synchronization}
  /// Clears the registered callbacks.
  ///
  /// Called when the transaction completes: it empties the callback list and
  /// deactivates synchronization, so late registrations fail instead of
  /// leaking into the next transaction. It does nothing when no context is
  /// bound.
  /// {@endtemplate}
  static void clearSynchronization() => ZoneTransactionHolder.getCurrent()?.clearSynchronization();
}
