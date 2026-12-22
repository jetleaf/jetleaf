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

/// {@template jetleaf_data_transaction_library}
/// 🔄 **JetLeaf Transaction Management Library**
///
/// Declarative (`@Transactional`) and programmatic transaction coordination
/// across `Zone`-bound database connections:
/// - **Managers**: [PlatformTransactionManager],
///   [AbstractPlatformTransactionManager], [DataSourceTransactionManager] and
///   the XA managers with [XaResource] and [InMemoryXaResource].
/// - **Definitions and status**: [TransactionDefinition],
///   [DefaultTransactionDefinition], [TransactionStatus],
///   [DefaultTransactionStatus] and [TransactionContext].
/// - **Interception**: [TransactionInterceptor] and
///   [TransactionalMethodInterceptor].
/// - **Zone and synchronization**: [ZoneTransactionHolder],
///   [TransactionSynchronization], [TransactionSynchronizationManager] and
///   [TransactionOutcome].
/// - **Resources and templates**: [TransactionResource],
///   [PooledConnectionTransactionResource] and [TransactionTemplate].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/transaction.dart';
///
/// final manager = DataSourceTransactionManager(connectionPool);
/// final status = await manager.getTransaction(const DefaultTransactionDefinition());
/// try {
///   await manager.commit(status);
/// } catch (_) {
///   await manager.rollback(status);
///   rethrow;
/// }
/// ```
/// {@endtemplate}
library;

export './src/transaction/definition/default_transaction_definition.dart';
export './src/transaction/definition/transaction_definition.dart';
export './src/transaction/holder/zone_transaction_holder.dart';
export './src/transaction/interceptor/transaction_interceptor.dart';
export './src/transaction/interceptor/transactional_method_interceptor.dart';
export './src/transaction/xa/in_memory_xa_resource.dart';
export './src/transaction/xa/xa_resource.dart';
export './src/transaction/xa/xa_transaction_manager.dart';
export './src/transaction/manager/abstract_platform_transaction_manager.dart';
export './src/transaction/manager/data_source_transaction_manager.dart';
export './src/transaction/manager/platform_transaction_manager.dart';
export './src/transaction/status/default_transaction_status.dart';
export './src/transaction/status/transaction_context.dart';
export './src/transaction/status/transaction_status.dart';
export './src/transaction/support/pooled_connection_transaction_resource.dart';
export './src/transaction/support/transaction_resource.dart';
export './src/transaction/support/transaction_synchronization.dart';
export './src/transaction/support/transaction_synchronization_manager.dart';
export './src/transaction/support/transaction_template.dart';