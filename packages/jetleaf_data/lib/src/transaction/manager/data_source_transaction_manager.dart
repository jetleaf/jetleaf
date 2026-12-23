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

import '../../driver/pool/connection_factory.dart';
import '../../driver/client/pooled_connection.dart';
import '../definition/transaction_definition.dart';
import '../holder/zone_transaction_holder.dart';
import '../status/transaction_context.dart';
import '../support/pooled_connection_transaction_resource.dart';
import './abstract_platform_transaction_manager.dart';

/// {@template jetleaf_data_source_transaction_manager_async_pool_connector}
/// Callback invoked with a freshly leased connection before its transaction
/// begins.
///
/// It exists so callers can configure a connection at the exact moment it is
/// checked out and before `beginTransaction` runs - for example to set session
/// variables, the time zone, a statement timeout, or driver-specific flags.
/// The connection is already leased when the callback runs; if it throws, the
/// manager closes the connection and propagates the error, so a misconfigured
/// lease is never returned half-initialised.
///
/// ### Parameters
/// - [connection]: the leased [PooledConnection] about to start a transaction.
///
/// ### See Also
/// - [DataSourceTransactionManager]
/// {@endtemplate}
typedef AsyncPoolConnector = Future<void> Function(PooledConnection connection);

/// {@template jetleaf_data_source_transaction_manager}
/// [AbstractPlatformTransactionManager] that manages transactions on
/// [PooledConnection] leases obtained from a [ConnectionFactory].
///
/// The propagation algorithm is inherited; this class only binds it to the
/// pooled connection. For each new physical transaction it leases a connection,
/// optionally runs an [AsyncPoolConnector] hook, begins the transaction, and
/// attaches a `PooledConnectionTransactionResource` to the context. Commit,
/// rollback and close then delegate to that resource, and the connection is
/// returned to the pool when the boundary ends.
///
/// It also reports the pool's connection limit through `getMaxConnections`, so
/// the base class can refuse a propagation that would need a second connection
/// from a pool that cannot provide one instead of deadlocking on acquisition.
///
/// ### Usage Example
/// ```dart
/// final txManager = DataSourceTransactionManager(connectionPool);
/// final status = await txManager.getTransaction(
///   const DefaultTransactionDefinition(propagation: Propagation.required),
/// );
/// try {
///   await work();
///   await txManager.commit(status);
/// } catch (_) {
///   await txManager.rollback(status);
///   rethrow;
/// }
/// ```
///
/// ### See Also
/// - [ConnectionFactory]
/// - [PooledConnection]
/// - [AsyncPoolConnector]
/// {@endtemplate}
final class DataSourceTransactionManager extends AbstractPlatformTransactionManager {
  /// {@template jetleaf_data_source_transaction_manager_class}
  /// Reflective [Class] handle for [DataSourceTransactionManager].
  ///
  /// A [Class] descriptor identifies a type at runtime for Jetleaf's
  /// reflection and dependency-injection layers. It is tagged with
  /// `PackageNames.DATA` because the type belongs to the Jetleaf Data package.
  ///
  /// ### See Also
  /// - [DataSourceTransactionManager]
  /// {@endtemplate}
  static final Class<DataSourceTransactionManager> CLASS = Class<DataSourceTransactionManager>(null, PackageNames.DATA);

  /// {@template jetleaf_data_source_transaction_manager_factory}
  /// The [ConnectionFactory] this manager leases connections from.
  ///
  /// Typically a `DefaultConnectionPool`, but any factory works. It is read on
  /// every new transaction and by `getMaxConnections`, so the manager always
  /// reflects the live pool. Exposed publicly through [getConnectionFactory].
  /// {@endtemplate}
  final ConnectionFactory _factory;

  /// {@template jetleaf_data_source_transaction_manager_on_connection_acquired}
  /// Optional hook run on each freshly leased connection before its
  /// transaction begins.
  ///
  /// `null` when the constructor was not given one. When set, the begin hook
  /// awaits it after acquiring the connection and before `beginTransaction`;
  /// if it throws, the connection is closed and the error propagates.
  ///
  /// ### See Also
  /// - [AsyncPoolConnector]
  /// {@endtemplate}
  final AsyncPoolConnector? _onConnectionAcquired;

  /// {@template jetleaf_data_source_transaction_manager_constructor}
  /// Creates a transaction manager backed by [factory].
  ///
  /// ### Parameters
  /// - [factory]: the connection source; it must be able to lease
  ///   [PooledConnection]s.
  /// - [onConnectionAcquired]: an optional callback awaited on each leased
  ///   connection before its transaction starts, for one-time configuration.
  ///
  /// ### Example
  /// ```dart
  /// final txManager = DataSourceTransactionManager(connectionPool);
  /// final configured = DataSourceTransactionManager(
  ///   connectionPool,
  ///   onConnectionAcquired: (connection) async {
  ///     await connection.execute('SET TIME ZONE UTC');
  ///   },
  /// );
  /// ```
  /// {@endtemplate}
  DataSourceTransactionManager(this._factory, {AsyncPoolConnector? onConnectionAcquired})
      : _onConnectionAcquired = onConnectionAcquired;

  /// {@template jetleaf_data_source_transaction_manager_get_connection_factory}
  /// Returns the [ConnectionFactory] backing this transaction manager.
  ///
  /// Exposes the pool passed to the constructor for code that needs to lease
  /// connections directly or inspect pool limits. It returns the same instance
  /// stored privately; there is no defensive copy.
  ///
  /// ### Returns
  /// The connection factory supplied at construction.
  ///
  /// ### See Also
  /// - [DataSourceTransactionManager]
  /// {@endtemplate}
  ConnectionFactory getConnectionFactory() => _factory;

  @override
  int? getMaxConnections() => _factory.getMaxConnections();

  @override
  TransactionContext? doGetTransaction() => ZoneTransactionHolder.getCurrent();

  @override
  Future<void> doBegin(TransactionContext context, TransactionDefinition definition) async {
    final connection = await _factory.getConnection();

    try {
      final hook = _onConnectionAcquired;
      if (hook != null) {
        await hook(connection);
      }
      await connection.beginTransaction();
      context.attachResource(PooledConnectionTransactionResource(connection, context: context));
    } on Object {
      try {
        await connection.close();
      } on Object {
        // Best-effort release.
      }
      rethrow;
    }
  }

  @override
  Future<void> doCommit(TransactionContext context) => context.getResource().commit();

  @override
  Future<void> doRollback(TransactionContext context) => context.getResource().rollback();

  @override
  Future<void> doClose(TransactionContext context) => context.getResource().close();

  @override
  Future<void> doSetRollbackOnly(TransactionContext context) async => context.setRollbackOnly();

  @override
  List<Object?> equalizedProperties() => [_factory, runtimeType];
}