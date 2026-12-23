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

import '../../annotation/transactional.dart';
import '../../driver/client/database_client.dart';
import '../../driver/client/pooled_connection.dart';
import '../status/transaction_context.dart';
import './transaction_resource.dart';
import './transaction_timeout_database_client.dart';

/// {@template jetleaf_pooled_connection_transaction_resource}
/// [TransactionResource] backed by a leased [PooledConnection].
///
/// This is the bridge the transaction manager uses for relational drivers: it
/// turns the transaction algorithm's begin/commit/rollback, isolation,
/// read-only and savepoint calls into calls on one checked-out connection.
/// Because the connection is pooled, [close] returns the lease to the pool
/// instead of destroying the physical connection, and an uncommitted
/// transaction is rolled back by [PooledConnection] before that happens.
///
/// It is created by the data-source transaction manager when a transaction
/// starts and is attached to the shared `TransactionContext` for the duration
/// of the transaction.
/// {@endtemplate}
final class PooledConnectionTransactionResource implements TransactionResource {
  /// {@template jetleaf_pooled_connection_transaction_resource_class_handle}
  /// Reflective [Class] handle for [PooledConnectionTransactionResource].
  ///
  /// A [Class] descriptor is Jetleaf's runtime type token: it pairs the
  /// represented type with the owning package ([PackageNames.DATA]). The
  /// framework uses it when it registers or compares transaction resources,
  /// so every resource type exposes one shared instance.
  /// {@endtemplate}
  static final Class<PooledConnectionTransactionResource> CLASS = Class<PooledConnectionTransactionResource>(null, PackageNames.DATA);

  /// {@template jetleaf_pooled_connection_transaction_resource_connection}
  /// The leased connection every operation is forwarded to.
  ///
  /// It is captured by the constructor and never replaced, so one resource
  /// instance always maps to exactly one pool checkout. [close] releases the
  /// lease; using it afterwards is a driver error.
  /// {@endtemplate}
  final PooledConnection _connection;

  /// {@template jetleaf_pooled_connection_transaction_resource_context}
  /// The transaction context this resource belongs to, when known.
  ///
  /// It is supplied by the transaction manager at begin time and used only by
  /// [getClient] to wrap the connection in a timeout-checking client. It is
  /// `null` when the resource is built directly (for example in a test), in
  /// which case [getClient] returns the raw connection.
  /// {@endtemplate}
  final TransactionContext? _context;

  /// {@template jetleaf_pooled_connection_transaction_resource_constructor}
  /// Wraps a leased [connection] as a transaction resource.
  ///
  /// The constructor keeps a reference to the lease; it does not begin a
  /// transaction or check the connection out. The caller (normally the
  /// data-source transaction manager) already owns the lease and drives it
  /// through this resource.
  ///
  /// ### Parameters
  /// - [connection]: the checked-out pooled connection to forward to.
  /// - [context]: the transaction context, when the resource is created by a
  ///   manager. Supplying it lets [getClient] enforce the transaction timeout
  ///   at statement boundaries; leave it `null` when constructing the resource
  ///   directly.
  ///
  /// ### Example
  /// ```dart
  /// final resource = PooledConnectionTransactionResource(connection);
  /// await resource.begin();
  /// // ... run statements on resource.getConnection() ...
  /// await resource.commit();
  /// ```
  /// {@endtemplate}
  const PooledConnectionTransactionResource(this._connection, {TransactionContext? context}) : _context = context;

  /// {@template jetleaf_pooled_connection_transaction_resource_get_connection}
  /// Returns the leased [PooledConnection].
  ///
  /// Unlike [getClient], which is typed as the general [DatabaseClient]
  /// returned by the interface, this exposes the concrete pooled lease so
  /// callers can inspect or release it directly. Use it when you need pooled
  /// connection lifecycle (for example `isOpen` or `isInTransaction`).
  ///
  /// ### Returns
  /// The same connection this resource was constructed with.
  /// {@endtemplate}
  PooledConnection getConnection() => _connection;

  /// {@template jetleaf_pooled_connection_transaction_resource_get_client}
  /// Returns the client statements should run on.
  ///
  /// When the resource carries a [TransactionContext], the connection is
  /// wrapped in a [TransactionTimeoutDatabaseClient], which checks the
  /// transaction timeout before and after every query, update and document
  /// operation. That makes the timeout reachable from ordinary repository
  /// work instead of only from the commit path. Without a context the raw
  /// [PooledConnection] is returned.
  ///
  /// ### Returns
  /// The timeout-checking client, or the raw pooled connection.
  /// {@endtemplate}
  @override
  DatabaseClient getClient() {
    final context = _context;
    return context == null ? _connection : TransactionTimeoutDatabaseClient(_connection, context);
  }

  @override
  Future<void> begin() => _connection.beginTransaction();

  @override
  Future<void> commit() => _connection.commitTransaction();

  @override
  Future<void> rollback() => _connection.rollbackTransaction();

  @override
  Future<void> setReadOnly(bool readOnly) => _connection.setReadOnly(readOnly);

  @override
  bool supportsIsolationLevels() => _connection.supportsIsolationLevels();

  @override
  Future<void> setIsolationLevel(Isolation isolation) => _connection.setIsolationLevel(isolation);

  @override
  bool supportsSavepoints() => _connection.supportsSavepoints();

  @override
  Future<void> createSavepoint(String name) => _connection.createSavepoint(name);

  @override
  Future<void> rollbackToSavepoint(String name) => _connection.rollbackToSavepoint(name);

  @override
  Future<void> releaseSavepoint(String name) => _connection.releaseSavepoint(name);

  @override
  Future<void> close() => _connection.close();
}