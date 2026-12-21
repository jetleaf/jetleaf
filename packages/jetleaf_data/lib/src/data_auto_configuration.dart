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

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';

import './core/configuration/transaction_manager_binder.dart';
import './core/context/default_repository_context.dart';
import './core/context/repository_context.dart';
import './dialect/registry/default_dialect_registry.dart';
import './dialect/registry/dialect_registry.dart';
import './mapping/default_entity_metadata_registry.dart';
import './mapping/default_type_converter_registry.dart';
import './mapping/entity_metadata_registry.dart';
import './mapping/type_converter_registry.dart';
import './transaction/interceptor/transaction_interceptor.dart';
import './transaction/interceptor/transactional_method_interceptor.dart';
import './transaction/manager/platform_transaction_manager.dart';
import './transaction/manager/data_source_transaction_manager.dart';
import './driver/pool/connection_factory.dart';
import './driver/pool/connection_pool_factory.dart';
import 'driver/client/database_client.dart';
import 'repository/factory_support/repository_factory_support.dart';

/// {@template jetleaf_data_auto_configuration}
/// Auto-configuration pod for the **JetLeaf Data module**.
///
/// This configuration registers essential infrastructure pods for repository
/// and transaction management, including:
/// - [RepositoryContext] for repository definitions, method interception, and execution
/// - [DialectRegistry] for database dialect resolution
/// - [EntityMetadataRegistry] for entity mapping metadata
/// - [TypeConverterRegistry] for attribute ↔ column type conversion
/// - [TransactionalMethodInterceptor] for `@Transactional` AOP interception
/// - [TransactionManagerBinder] for activating the transaction interceptor
/// {@endtemplate}
@AutoConfiguration()
@Named(DataAutoConfiguration.NAME)
@ComponentScan(includeFilters: [ComponentScanFilter(FilterType.ANNOTATION, classes: [ClassType<Repository>()])])
final class DataAutoConfiguration {
  /// Reflective class descriptor for [DataAutoConfiguration].
  static final Class<DataAutoConfiguration> CLASS = Class<DataAutoConfiguration>(null, PackageNames.DATA);

  /// The name of this data configuration pod.
  static const String NAME = "jetleaf.data.configuration";

  /// The pod name for the repository context.
  static const String REPOSITORY_CONTEXT_POD_NAME = "jetleaf.data.repositoryContext";

  /// The pod name for the shared dialect registry.
  static const String DIALECT_REGISTRY_POD_NAME = "jetleaf.data.dialectRegistry";

  /// The pod name for the shared entity metadata registry.
  static const String ENTITY_METADATA_REGISTRY_POD_NAME = "jetleaf.data.entityMetadataRegistry";

  /// The pod name for the shared type converter registry.
  static const String TYPE_CONVERTER_REGISTRY_POD_NAME = "jetleaf.data.typeConverterRegistry";

  /// The pod name for the shared transactional interceptor.
  static const String TRANSACTIONAL_INTERCEPTOR_POD_NAME = "jetleaf.data.transactionalMethodInterceptor";

  /// The pod name for the transaction-manager binder.
  static const String TRANSACTION_MANAGER_BINDER_POD_NAME = "jetleaf.data.transactionManagerBinder";

  /// The pod name for the platform transaction manager.
  static const String PLATFORM_TRANSACTION_MANAGER_POD_NAME = "jetleaf.data.platformTransactionManager";

  /// The pod name for the pool-backed database client.
  static const String DATABASE_CLIENT_POD_NAME = "jetleaf.data.databaseClient";

  /// The pod name for the connection pool factory.
  static const String CONNECTION_POOL_FACTORY_POD_NAME = "jetleaf.data.connectionPoolFactory";

  /// Registers a [RepositoryContext] pod if none exists.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: REPOSITORY_CONTEXT_POD_NAME)
  @ConditionalOnMissingPod(values: [RepositoryContext])
  RepositoryContext repositoryContext() => DefaultRepositoryContext();

  /// Registers the shared [DialectRegistry].
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: DIALECT_REGISTRY_POD_NAME)
  @ConditionalOnMissingPod(values: [DialectRegistry])
  DialectRegistry dialectRegistry() => DefaultDialectRegistry.getSharedInstance();

  /// Registers the shared [EntityMetadataRegistry].
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: ENTITY_METADATA_REGISTRY_POD_NAME)
  @ConditionalOnMissingPod(values: [EntityMetadataRegistry])
  EntityMetadataRegistry entityMetadataRegistry() => DefaultEntityMetadataRegistry.getSharedInstance();

  /// Registers the shared [TypeConverterRegistry].
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: TYPE_CONVERTER_REGISTRY_POD_NAME)
  @ConditionalOnMissingPod(values: [TypeConverterRegistry])
  TypeConverterRegistry typeConverterRegistry() => DefaultTypeConverterRegistry.getSharedInstance();

  /// Registers the [TransactionInterceptor] for `@Transactional`
  /// interception.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: TRANSACTIONAL_INTERCEPTOR_POD_NAME)
  @ConditionalOnMissingPod(values: [TransactionInterceptor])
  TransactionInterceptor transactionInterceptor() => TransactionalMethodInterceptor();

  /// Registers a [PlatformTransactionManager] when a [ConnectionFactory] is
  /// available, so `@Transactional` works without manual wiring.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: PLATFORM_TRANSACTION_MANAGER_POD_NAME)
  @ConditionalOnMissingPod(values: [PlatformTransactionManager])
  @ConditionalOnPod([ConnectionFactory])
  PlatformTransactionManager platformTransactionManager(ConnectionFactory connectionFactory) =>
      DataSourceTransactionManager(connectionFactory);

  /// Registers a [DatabaseClient] that leases connections from the
  /// [ConnectionFactory], so consumers that require a client (instead of a
  /// pool) still resolve when an application only provides a pool.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: DATABASE_CLIENT_POD_NAME)
  @ConditionalOnMissingPod(values: [DatabaseClient])
  @ConditionalOnPod([ConnectionFactory])
  DatabaseClient databaseClient(ConnectionFactory connections) => PoolLeasingDatabaseClient(connections);

  /// Registers the default [ConnectionPoolFactory].
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CONNECTION_POOL_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionPoolFactory])
  ConnectionPoolFactory connectionPoolFactory() => const DefaultConnectionPoolFactory();

  /// Registers the [TransactionManagerBinder] which binds the interceptor to
  /// an available transaction manager at startup.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: TRANSACTION_MANAGER_BINDER_POD_NAME)
  @ConditionalOnMissingPod(values: [TransactionManagerBinder])
  TransactionManagerBinder transactionManagerBinder() => DefaultTransactionManagerBinder();
}