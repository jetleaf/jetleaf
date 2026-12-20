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

import '../../annotation/transactional.dart';
import '../../driver/client/database_client.dart';

/// {@template jetleaf_transaction_resource}
/// The physical resource a transaction runs on.
///
/// A [TransactionResource] is the thin adapter between the transaction
/// algorithm (propagation, savepoints, read-only hints, completion callbacks)
/// and a concrete driver connection. The algorithm never drives a
/// [DatabaseClient] directly: it begins, commits and rolls back through this
/// contract, and it asks the resource whether isolation levels or savepoints
/// are available before using them. That indirection keeps one transaction
/// manager usable for a leased `PooledConnection`, a plain client or any other
/// backend.
///
/// Implementations are short-lived. One instance wraps one physical connection
/// for the duration of a transaction, and [close] returns or releases it when
/// the transaction completes.
///
/// ### Contract and invariants
/// - [begin] runs once before any statement; [commit] or [rollback] ends the
///   transaction.
/// - [setIsolationLevel] and the savepoint methods are only valid after the
///   matching `supports...` method returned `true`. Drivers that cannot honour
///   a request throw [UnsupportedOperationException].
/// - [close] must release the resource even after a failed commit or rollback.
///
/// ### See Also
/// - [DatabaseClient]
/// - [Isolation]
/// {@endtemplate}
abstract interface class TransactionResource {
  /// {@template jetleaf_transaction_resource_class_handle}
  /// Reflective [Class] handle for [TransactionResource].
  ///
  /// A [Class] descriptor is the runtime type token JetLeaf uses for
  /// reflection: it carries the represented type and the package it belongs
  /// to ([PackageNames.DATA]) instead of relying on raw Dart [Type] objects.
  /// The framework reads this handle when it registers, discovers or compares
  /// transaction resources, so it is declared once on the contract and shared
  /// by every implementation.
  /// {@endtemplate}
  static final Class<TransactionResource> CLASS = Class<TransactionResource>(null, PackageNames.DATA);

  /// {@template jetleaf_transaction_resource_get_client}
  /// Returns the database client backing this resource, if any.
  ///
  /// This is the optional escape hatch for code that needs the raw
  /// [DatabaseClient] (for example to run a driver-specific statement) rather
  /// than the transactional operations. It exists because not every resource
  /// is connection-backed: resources that only expose begin/commit style
  /// operations return `null`.
  ///
  /// ### Returns
  /// The backing client, or `null` when the resource does not wrap one. The
  /// default implementation returns `null`; connection-backed resources
  /// override it.
  /// {@endtemplate}
  DatabaseClient? getClient() => null;

  /// {@template jetleaf_transaction_resource_begin}
  /// Starts the transaction on the underlying resource.
  ///
  /// Called once by the transaction manager after the resource is attached to
  /// a `TransactionContext` and before the transaction body runs. Drivers that
  /// keep an explicit transaction state (for example `PooledConnection`) mark
  /// the connection as in-transaction here so that an uncommitted lease can be
  /// rolled back later.
  ///
  /// ### Returns
  /// A future that completes when the driver has started the transaction.
  ///
  /// ### Throws
  /// Rethrows whatever the driver raises when the transaction cannot be
  /// started (closed connection, unsupported mode).
  /// {@endtemplate}
  Future<void> begin();

  /// {@template jetleaf_transaction_resource_commit}
  /// Commits the transaction started by [begin].
  ///
  /// The success path of the transaction manager calls this after the body
  /// returns normally. Implementations forward to the driver and clear any
  /// in-transaction marker; a commit failure propagates so the manager can
  /// report an uncertain outcome.
  ///
  /// ### Returns
  /// A future that completes when the commit has been acknowledged.
  ///
  /// ### Throws
  /// Driver-specific errors when the commit fails; the transaction is then no
  /// longer considered cleanly committed.
  /// {@endtemplate}
  Future<void> commit();

  /// {@template jetleaf_transaction_resource_rollback}
  /// Rolls the transaction back to its starting state.
  ///
  /// Called on the failure path, when a participant marked the transaction
  /// rollback-only, or when a leased resource is closed while still in a
  /// transaction. Implementations forward to the driver and clear the
  /// in-transaction marker even when the driver reports an error.
  ///
  /// ### Returns
  /// A future that completes when the rollback has been attempted.
  ///
  /// ### Throws
  /// Driver-specific errors when the rollback itself fails.
  /// {@endtemplate}
  Future<void> rollback();

  /// {@template jetleaf_transaction_resource_set_read_only}
  /// Applies the read-only hint to the current transaction.
  ///
  /// A read-only transaction tells the database that no writes are expected,
  /// which lets drivers skip locking and may route the work to a replica. The
  /// hint is advisory: not every backend honours it.
  ///
  /// ### Parameters
  /// - [readOnly]: `true` to request read-only execution, `false` to restore
  ///   read-write.
  ///
  /// ### Returns
  /// A future that completes when the driver has applied the hint.
  /// {@endtemplate}
  Future<void> setReadOnly(bool readOnly);

  /// {@template jetleaf_transaction_resource_supports_isolation_levels}
  /// Returns `true` when the driver can apply an isolation level.
  ///
  /// Callers use this as a guard before [setIsolationLevel]: a `false` answer
  /// means the requested level cannot be honoured and the transaction should
  /// either continue with the default or fail early.
  ///
  /// ### Returns
  /// The driver's capability flag.
  /// {@endtemplate}
  bool supportsIsolationLevels();

  /// {@template jetleaf_transaction_resource_set_isolation_level}
  /// Applies [isolation] to the current transaction.
  ///
  /// Only meaningful when [supportsIsolationLevels] returns `true`. The level
  /// governs which read anomalies (dirty, non-repeatable, phantom) are
  /// allowed for the transaction.
  ///
  /// ### Parameters
  /// - [isolation]: the requested [Isolation] level.
  ///
  /// ### Returns
  /// A future that completes when the driver has applied the level.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] from drivers that do not implement
  /// isolation changes, so a request is never silently ignored.
  /// {@endtemplate}
  Future<void> setIsolationLevel(Isolation isolation);

  /// {@template jetleaf_transaction_resource_supports_savepoints}
  /// Returns `true` when the driver supports savepoints.
  ///
  /// Savepoints back nested transactions: a participant can mark a point
  /// inside the physical transaction and roll back only to it. Guard
  /// [createSavepoint], [rollbackToSavepoint] and [releaseSavepoint] with this
  /// check.
  ///
  /// ### Returns
  /// The driver's capability flag.
  /// {@endtemplate}
  bool supportsSavepoints();

  /// {@template jetleaf_transaction_resource_create_savepoint}
  /// Creates a savepoint named [name] inside the current transaction.
  ///
  /// Used by nested propagation to give an inner scope an independent
  /// rollback boundary without starting a second physical transaction.
  ///
  /// ### Parameters
  /// - [name]: the savepoint identifier; names are generated by the
  ///   transaction context so they are unique within one transaction.
  ///
  /// ### Returns
  /// A future that completes when the savepoint exists.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when the driver has no savepoint
  /// support.
  /// {@endtemplate}
  Future<void> createSavepoint(String name);

  /// {@template jetleaf_transaction_resource_rollback_to_savepoint}
  /// Rolls the transaction back to the savepoint named [name].
  ///
  /// Everything after the savepoint is undone, but the savepoint itself stays
  /// valid until it is released. This is how an inner nested scope fails
  /// without discarding the outer transaction.
  ///
  /// ### Parameters
  /// - [name]: the savepoint to return to.
  ///
  /// ### Returns
  /// A future that completes when the rollback has been applied.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when the driver has no savepoint
  /// support.
  /// {@endtemplate}
  Future<void> rollbackToSavepoint(String name);

  /// {@template jetleaf_transaction_resource_release_savepoint}
  /// Releases the savepoint named [name] after it is no longer needed.
  ///
  /// Releasing frees the savepoint after a successful nested scope. It does
  /// not commit work; the enclosing transaction still decides the final
  /// outcome.
  ///
  /// ### Parameters
  /// - [name]: the savepoint to release.
  ///
  /// ### Returns
  /// A future that completes when the savepoint is gone.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] when the driver has no savepoint
  /// support.
  /// {@endtemplate}
  Future<void> releaseSavepoint(String name);

  /// {@template jetleaf_transaction_resource_close}
  /// Releases the underlying resource.
  ///
  /// The manager calls this exactly once when the transaction is finished,
  /// whether it committed or rolled back. For a leased connection this returns
  /// the connection to its pool, so the resource must not be used afterwards.
  ///
  /// ### Returns
  /// A future that completes when the resource has been released.
  /// {@endtemplate}
  Future<void> close();
}
