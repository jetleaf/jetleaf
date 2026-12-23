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

import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';

import './core/configuration/data_configurer.dart';
import './core/configuration/transaction_manager_binder.dart';
import './core/context/default_repository_context.dart';
import './core/context/repository_context.dart';
import './dialect/registry/default_dialect_registry.dart';
import './dialect/registry/dialect_contributor.dart';
import './dialect/registry/dialect_contributor_configurer.dart';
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
import './driver/pool/connection_factory_registry.dart';
import './driver/pool/connection_pool_factory.dart';
import './driver/execution/batch_executor.dart';
import './driver/template/database_template.dart';
import './persistence/lazy/lazy_loader.dart';
import './transaction/support/transaction_template.dart';
import './callback/default_entity_callbacks.dart';
import './callback/entity_callbacks.dart';
import 'driver/client/database_client.dart';
import 'repository/factory_support/repository_factory_support.dart';

/// {@template jetleaf_data_auto_configuration}
/// Auto-configuration pod for the Jetleaf Data module.
///
/// The pod container discovers it and it registers the infrastructure that
/// repository and transaction support need: the repository context, the
/// dialect, entity-metadata and type-converter registries, the transactional
/// interceptor and its binder, the platform transaction manager, the database
/// client and template, the transaction template, entity callbacks, the lazy
/// loader, the batch executor and the connection pool factory.
///
/// Every pod method is conditional. `@ConditionalOnMissingPod` keeps an
/// application-supplied pod instead of the default, and the methods that need
/// a connection or a client also require a [ConnectionFactory] or
/// [DatabaseClient] pod to be present. The class carries `@AutoConfiguration`,
/// `@Named` and a `@ComponentScan` restricted to `@Repository` types, so
/// repository interfaces are discovered alongside the infrastructure.
///
/// ### See Also
/// - [RepositoryContext]
/// - [DialectRegistry]
/// - [EntityMetadataRegistry]
/// - [TypeConverterRegistry]
/// - [PlatformTransactionManager]
/// - [DatabaseClient]
/// {@endtemplate}
@AutoConfiguration()
@Named(DataAutoConfiguration.NAME)
@ComponentScan(includeFilters: [ComponentScanFilter(FilterType.ANNOTATION, classes: [ClassType<Repository>()])])
final class DataAutoConfiguration {
  /// {@template jetleaf_data_auto_configuration_class}
  /// Reflective [Class] handle for [DataAutoConfiguration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// this configuration type in the runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors, and it is scoped to
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DataAutoConfiguration> CLASS = Class<DataAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_data_auto_configuration_name}
  /// The pod name of this data configuration, `"jetleaf.data.configuration"`.
  ///
  /// It is assigned to the class with `@Named` and is the name under which the
  /// container registers the configuration itself, as opposed to the
  /// infrastructure pods it produces.
  /// {@endtemplate}
  static const String NAME = "jetleaf.data.configuration";

  /// {@template jetleaf_data_auto_configuration_repository_context_pod_name}
  /// Pod name of the [RepositoryContext] registered by [repositoryContext],
  /// `"jetleaf.data.repositoryContext"`.
  ///
  /// Use it to look up, override or exclude the repository context pod by
  /// name.
  /// {@endtemplate}
  static const String REPOSITORY_CONTEXT_POD_NAME = "jetleaf.data.repositoryContext";

  /// {@template jetleaf_data_auto_configuration_dialect_registry_pod_name}
  /// Pod name of the [DialectRegistry] registered by [dialectRegistry],
  /// `"jetleaf.data.dialectRegistry"`.
  /// {@endtemplate}
  static const String DIALECT_REGISTRY_POD_NAME = "jetleaf.data.dialectRegistry";

  /// {@template jetleaf_data_auto_configuration_dialect_contributor_configurer_pod_name}
  /// Pod name of the [DataConfigurer] registered by
  /// [dialectContributorConfigurer], `"jetleaf.data.dialectContributorConfigurer"`.
  /// {@endtemplate}
  static const String DIALECT_CONTRIBUTOR_CONFIGURER_POD_NAME = "jetleaf.data.dialectContributorConfigurer";

  /// {@template jetleaf_data_auto_configuration_entity_metadata_registry_pod_name}
  /// Pod name of the [EntityMetadataRegistry] registered by
  /// [entityMetadataRegistry], `"jetleaf.data.entityMetadataRegistry"`.
  /// {@endtemplate}
  static const String ENTITY_METADATA_REGISTRY_POD_NAME = "jetleaf.data.entityMetadataRegistry";

  /// {@template jetleaf_data_auto_configuration_type_converter_registry_pod_name}
  /// Pod name of the [TypeConverterRegistry] registered by
  /// [typeConverterRegistry], `"jetleaf.data.typeConverterRegistry"`.
  /// {@endtemplate}
  static const String TYPE_CONVERTER_REGISTRY_POD_NAME = "jetleaf.data.typeConverterRegistry";

  /// {@template jetleaf_data_auto_configuration_transactional_interceptor_pod_name}
  /// Pod name of the [TransactionInterceptor] registered by
  /// [transactionInterceptor], `"jetleaf.data.transactionalMethodInterceptor"`.
  /// {@endtemplate}
  static const String TRANSACTIONAL_INTERCEPTOR_POD_NAME = "jetleaf.data.transactionalMethodInterceptor";

  /// {@template jetleaf_data_auto_configuration_transaction_manager_binder_pod_name}
  /// Pod name of the [TransactionManagerBinder] registered by
  /// [transactionManagerBinder], `"jetleaf.data.transactionManagerBinder"`.
  /// {@endtemplate}
  static const String TRANSACTION_MANAGER_BINDER_POD_NAME = "jetleaf.data.transactionManagerBinder";

  /// {@template jetleaf_data_auto_configuration_platform_transaction_manager_pod_name}
  /// Pod name of the [PlatformTransactionManager] registered by
  /// [platformTransactionManager], `"jetleaf.data.platformTransactionManager"`.
  /// {@endtemplate}
  static const String PLATFORM_TRANSACTION_MANAGER_POD_NAME = "jetleaf.data.platformTransactionManager";

  /// {@template jetleaf_data_auto_configuration_database_client_pod_name}
  /// Pod name of the [DatabaseClient] registered by [databaseClient],
  /// `"jetleaf.data.databaseClient"`.
  /// {@endtemplate}
  static const String DATABASE_CLIENT_POD_NAME = "jetleaf.data.databaseClient";

  /// {@template jetleaf_data_auto_configuration_database_template_pod_name}
  /// Pod name of the [DatabaseTemplate] registered by [databaseTemplate],
  /// `"jetleaf.data.databaseTemplate"`.
  /// {@endtemplate}
  static const String DATABASE_TEMPLATE_POD_NAME = "jetleaf.data.databaseTemplate";

  /// {@template jetleaf_data_auto_configuration_transaction_template_pod_name}
  /// Pod name of the [TransactionTemplate] registered by
  /// [transactionTemplate], `"jetleaf.data.transactionTemplate"`.
  /// {@endtemplate}
  static const String TRANSACTION_TEMPLATE_POD_NAME = "jetleaf.data.transactionTemplate";

  /// {@template jetleaf_data_auto_configuration_entity_callbacks_pod_name}
  /// Pod name of the [EntityCallbacks] pipeline registered by
  /// [entityCallbacks], `"jetleaf.data.entityCallbacks"`.
  /// {@endtemplate}
  static const String ENTITY_CALLBACKS_POD_NAME = "jetleaf.data.entityCallbacks";

  /// {@template jetleaf_data_auto_configuration_lazy_loader_pod_name}
  /// Pod name of the [LazyLoader] registered by [lazyLoader],
  /// `"jetleaf.data.lazyLoader"`.
  /// {@endtemplate}
  static const String LAZY_LOADER_POD_NAME = "jetleaf.data.lazyLoader";

  /// {@template jetleaf_data_auto_configuration_batch_executor_pod_name}
  /// Pod name of the [BatchExecutor] registered by [batchExecutor],
  /// `"jetleaf.data.batchExecutor"`.
  /// {@endtemplate}
  static const String BATCH_EXECUTOR_POD_NAME = "jetleaf.data.batchExecutor";

  /// {@template jetleaf_data_auto_configuration_connection_pool_factory_pod_name}
  /// Pod name of the [ConnectionPoolFactory] registered by
  /// [connectionPoolFactory], `"jetleaf.data.connectionPoolFactory"`.
  /// {@endtemplate}
  static const String CONNECTION_POOL_FACTORY_POD_NAME = "jetleaf.data.connectionPoolFactory";

  /// {@template jetleaf_data_auto_configuration_connection_factory_registry_pod_name}
  /// Pod name of the [ConnectionFactoryRegistry] registered by
  /// [connectionFactoryRegistry], `"jetleaf.data.connectionFactoryRegistry"`.
  /// {@endtemplate}
  static const String CONNECTION_FACTORY_REGISTRY_POD_NAME = "jetleaf.data.connectionFactoryRegistry";

  /// {@template jetleaf_data_auto_configuration_repository_context}
  /// Registers a [RepositoryContext] pod when none is present.
  ///
  /// ### Returns
  /// A [DefaultRepositoryContext].
  ///
  /// ### Behavior
  /// Skipped when a [RepositoryContext] pod already exists. The pod is named
  /// [REPOSITORY_CONTEXT_POD_NAME] and is marked as infrastructure.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: REPOSITORY_CONTEXT_POD_NAME)
  @ConditionalOnMissingPod(values: [RepositoryContext])
  RepositoryContext repositoryContext() => DefaultRepositoryContext();

  /// {@template jetleaf_data_auto_configuration_dialect_registry}
  /// Registers the shared [ConfigurableDialectRegistry] pod when none is
  /// present.
  ///
  /// The return type is the contribution-oriented contract rather than the
  /// read-only [DialectRegistry], so a consumer that needs to register a
  /// dialect can inject this pod without a cast. It is still assignable to
  /// [DialectRegistry], so read-only consumers resolve it too.
  ///
  /// ### Returns
  /// The process-wide instance from [DefaultDialectRegistry].
  ///
  /// ### Behavior
  /// Skipped when a [DialectRegistry] pod already exists. The pod is named
  /// [DIALECT_REGISTRY_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: DIALECT_REGISTRY_POD_NAME)
  @ConditionalOnMissingPod(values: [DialectRegistry])
  ConfigurableDialectRegistry dialectRegistry() => DefaultDialectRegistry.getSharedInstance();

  /// {@template jetleaf_data_auto_configuration_dialect_contributor_configurer}
  /// Registers a [DataConfigurer] that applies every [DialectContributor] pod.
  ///
  /// Engine packages expose their dialects by registering a
  /// [DialectContributor] pod; this configurer collects them and calls
  /// [ConfigurableDialectRegistry.registerContributor] for each one. The
  /// repository context runs every [DataConfigurer] at startup, so the
  /// contributed dialects and URL patterns become available without the
  /// engine importing `jetleaf_data` configuration code.
  ///
  /// ### Parameters
  /// - [context]: the running application context, used to look up every
  ///   [DialectContributor] pod by type so named and primary contributors are
  ///   both included.
  ///
  /// ### Returns
  /// A [DialectContributorConfigurer] over the resolved contributors.
  ///
  /// ### Behavior
  /// Created only when at least one [DialectContributor] pod exists and no
  /// [DialectContributorConfigurer] was defined by the application. The pod is
  /// named [DIALECT_CONTRIBUTOR_CONFIGURER_POD_NAME].
  ///
  /// Contributors are resolved through
  /// [ApplicationContext.getPodsOf] rather than by injecting a
  /// `Map<String, DialectContributor>`: the pod factory has no bare `Map` pod,
  /// so a map parameter would fail to resolve.
  ///
  /// ### See Also
  /// - [DialectContributorConfigurer]
  /// - [DialectContributor]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: DIALECT_CONTRIBUTOR_CONFIGURER_POD_NAME)
  @ConditionalOnMissingPod(values: [DialectContributorConfigurer])
  @ConditionalOnPod([DialectContributor])
  Future<DataConfigurer> dialectContributorConfigurer(ApplicationContext context) async {
    final contributors = await context.getPodsOf<DialectContributor>(
      DialectContributor.CLASS,
      allowEagerInit: true,
    );
    return DialectContributorConfigurer(contributors.values);
  }

  /// {@template jetleaf_data_auto_configuration_entity_metadata_registry}
  /// Registers the shared [EntityMetadataRegistry] pod when none is present.
  ///
  /// ### Returns
  /// The process-wide instance from [DefaultEntityMetadataRegistry].
  ///
  /// ### Behavior
  /// Skipped when an [EntityMetadataRegistry] pod already exists. The pod is
  /// named [ENTITY_METADATA_REGISTRY_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: ENTITY_METADATA_REGISTRY_POD_NAME)
  @ConditionalOnMissingPod(values: [EntityMetadataRegistry])
  EntityMetadataRegistry entityMetadataRegistry() => DefaultEntityMetadataRegistry.getSharedInstance();

  /// {@template jetleaf_data_auto_configuration_type_converter_registry}
  /// Registers the shared [TypeConverterRegistry] pod when none is present.
  ///
  /// ### Returns
  /// The process-wide instance from [DefaultTypeConverterRegistry].
  ///
  /// ### Behavior
  /// Skipped when a [TypeConverterRegistry] pod already exists. The pod is
  /// named [TYPE_CONVERTER_REGISTRY_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: TYPE_CONVERTER_REGISTRY_POD_NAME)
  @ConditionalOnMissingPod(values: [TypeConverterRegistry])
  TypeConverterRegistry typeConverterRegistry() => DefaultTypeConverterRegistry.getSharedInstance();

  /// {@template jetleaf_data_auto_configuration_transaction_interceptor}
  /// Registers the [TransactionInterceptor] that applies `@Transactional`.
  ///
  /// ### Returns
  /// A [TransactionalMethodInterceptor], which wraps an intercepted method
  /// call in the transaction described by its annotation.
  ///
  /// ### Behavior
  /// Skipped when a [TransactionInterceptor] pod already exists. The pod is
  /// named [TRANSACTIONAL_INTERCEPTOR_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: TRANSACTIONAL_INTERCEPTOR_POD_NAME)
  @ConditionalOnMissingPod(values: [TransactionInterceptor])
  TransactionInterceptor transactionInterceptor() => TransactionalMethodInterceptor();

  /// {@template jetleaf_data_auto_configuration_platform_transaction_manager}
  /// Registers a [PlatformTransactionManager] over the available
  /// [ConnectionFactory].
  ///
  /// It makes `@Transactional` work without manual wiring when the
  /// application provides connections but no transaction manager.
  ///
  /// ### Parameters
  /// - [connectionFactory]: the factory the manager uses to acquire and
  ///   release connections.
  ///
  /// ### Returns
  /// A [DataSourceTransactionManager] backed by [connectionFactory].
  ///
  /// ### Behavior
  /// Skipped when a [PlatformTransactionManager] pod already exists, and not
  /// created at all when no [ConnectionFactory] pod is present. The pod is
  /// named [PLATFORM_TRANSACTION_MANAGER_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: PLATFORM_TRANSACTION_MANAGER_POD_NAME)
  @ConditionalOnMissingPod(values: [PlatformTransactionManager])
  @ConditionalOnPod([ConnectionFactory])
  PlatformTransactionManager platformTransactionManager(ConnectionFactory connectionFactory) =>
      DataSourceTransactionManager(connectionFactory);

  /// {@template jetleaf_data_auto_configuration_database_client}
  /// Registers a [DatabaseClient] that leases connections from a
  /// [ConnectionFactory].
  ///
  /// Consumers that require a client rather than a pool still resolve when the
  /// application only provides a connection factory.
  ///
  /// ### Parameters
  /// - [connections]: the factory the client leases connections from.
  ///
  /// ### Returns
  /// A [PoolLeasingDatabaseClient] over [connections].
  ///
  /// ### Behavior
  /// Skipped when a [DatabaseClient] pod already exists, and not created when
  /// no [ConnectionFactory] pod is present. The pod is named
  /// [DATABASE_CLIENT_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: DATABASE_CLIENT_POD_NAME)
  @ConditionalOnMissingPod(values: [DatabaseClient])
  @ConditionalOnPod([ConnectionFactory])
  DatabaseClient databaseClient(ConnectionFactory connections) => PoolLeasingDatabaseClient(connections);

  /// {@template jetleaf_data_auto_configuration_database_template}
  /// Registers a [DatabaseTemplate] over the available [DatabaseClient].
  ///
  /// ### Parameters
  /// - [client]: the client the template executes statements with.
  ///
  /// ### Returns
  /// A [DatabaseTemplate] wrapping [client].
  ///
  /// ### Behavior
  /// Skipped when a [DatabaseTemplate] pod already exists, and not created
  /// when no [DatabaseClient] pod is present. The pod is named
  /// [DATABASE_TEMPLATE_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: DATABASE_TEMPLATE_POD_NAME)
  @ConditionalOnMissingPod(values: [DatabaseTemplate])
  @ConditionalOnPod([DatabaseClient])
  DatabaseTemplate databaseTemplate(DatabaseClient client) => DatabaseTemplate(client);

  /// {@template jetleaf_data_auto_configuration_transaction_template}
  /// Registers a [TransactionTemplate] over the available
  /// [PlatformTransactionManager].
  ///
  /// The template is the programmatic counterpart of `@Transactional`: it runs
  /// a callback inside a transaction and commits or rolls back around it.
  ///
  /// ### Parameters
  /// - [manager]: the transaction manager the template delegates to.
  ///
  /// ### Returns
  /// A [TransactionTemplate] backed by [manager].
  ///
  /// ### Behavior
  /// Skipped when a [TransactionTemplate] pod already exists, and not created
  /// when no [PlatformTransactionManager] pod is present. The pod is named
  /// [TRANSACTION_TEMPLATE_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: TRANSACTION_TEMPLATE_POD_NAME)
  @ConditionalOnMissingPod(values: [TransactionTemplate])
  @ConditionalOnPod([PlatformTransactionManager])
  TransactionTemplate transactionTemplate(PlatformTransactionManager manager) =>
      TransactionTemplate(manager);

  /// {@template jetleaf_data_auto_configuration_entity_callbacks}
  /// Registers the default [EntityCallbacks] pipeline.
  ///
  /// ### Returns
  /// A [DefaultEntityCallbacks] that dispatches lifecycle callbacks to the
  /// registered callback listeners.
  ///
  /// ### Behavior
  /// Skipped when an [EntityCallbacks] pod already exists. The pod is named
  /// [ENTITY_CALLBACKS_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: ENTITY_CALLBACKS_POD_NAME)
  @ConditionalOnMissingPod(values: [EntityCallbacks])
  EntityCallbacks entityCallbacks() => DefaultEntityCallbacks();

  /// {@template jetleaf_data_auto_configuration_lazy_loader}
  /// Registers the default [LazyLoader].
  ///
  /// ### Returns
  /// A `const` [DefaultLazyLoader] that resolves lazy relationships on demand.
  ///
  /// ### Behavior
  /// Skipped when a [LazyLoader] pod already exists. The pod is named
  /// [LAZY_LOADER_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: LAZY_LOADER_POD_NAME)
  @ConditionalOnMissingPod(values: [LazyLoader])
  LazyLoader lazyLoader() => const DefaultLazyLoader();

  /// {@template jetleaf_data_auto_configuration_batch_executor}
  /// Registers a [BatchExecutor] over the available [DatabaseClient].
  ///
  /// ### Parameters
  /// - [client]: the client the executor sends batched statements through.
  ///
  /// ### Returns
  /// A [DefaultBatchExecutor] backed by [client].
  ///
  /// ### Behavior
  /// Skipped when a [BatchExecutor] pod already exists, and not created when
  /// no [DatabaseClient] pod is present. The pod is named
  /// [BATCH_EXECUTOR_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: BATCH_EXECUTOR_POD_NAME)
  @ConditionalOnMissingPod(values: [BatchExecutor])
  @ConditionalOnPod([DatabaseClient])
  BatchExecutor batchExecutor(DatabaseClient client) => DefaultBatchExecutor(client);

  /// {@template jetleaf_data_auto_configuration_connection_pool_factory}
  /// Registers the default [ConnectionPoolFactory].
  ///
  /// ### Returns
  /// A `const` [DefaultConnectionPoolFactory] that builds connection pools
  /// from a [ConnectionFactory].
  ///
  /// ### Behavior
  /// Skipped when a [ConnectionPoolFactory] pod already exists. The pod is
  /// named [CONNECTION_POOL_FACTORY_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CONNECTION_POOL_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionPoolFactory])
  ConnectionPoolFactory connectionPoolFactory() => const DefaultConnectionPoolFactory();

  /// {@template jetleaf_data_auto_configuration_connection_factory_registry}
  /// Registers a [ConnectionFactoryRegistry] over every
  /// [ConnectionFactory] pod.
  ///
  /// Type-based injection can only deliver one [ConnectionFactory]. This pod
  /// collects all of them, keyed by pod name, so an application with several
  /// databases can select one explicitly while the single-factory case keeps
  /// resolving [ConnectionFactoryRegistry.getDefault] to the only entry.
  ///
  /// ### Parameters
  /// - [context]: the running application context, used to look up every
  ///   [ConnectionFactory] pod by type.
  ///
  /// ### Returns
  /// A [DefaultConnectionFactoryRegistry] over the resolved factories. No
  /// default name is configured, so `getDefault` succeeds only while one
  /// factory exists; mark one `@Primary`, or select by name, when several do.
  ///
  /// ### Behavior
  /// Created only when at least one [ConnectionFactory] pod exists and no
  /// [ConnectionFactoryRegistry] was defined by the application. The pod is
  /// named [CONNECTION_FACTORY_REGISTRY_POD_NAME].
  ///
  /// Factories are resolved through [ApplicationContext.getPodsOf] rather than
  /// by injecting a `Map<String, ConnectionFactory>`: the pod factory has no
  /// bare `Map` pod, so a map parameter would fail to resolve.
  ///
  /// ### See Also
  /// - [ConnectionFactoryRegistry]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CONNECTION_FACTORY_REGISTRY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionFactoryRegistry])
  @ConditionalOnPod([ConnectionFactory])
  Future<ConnectionFactoryRegistry> connectionFactoryRegistry(ApplicationContext context) async {
    final factories = await context.getPodsOf<ConnectionFactory>(
      ConnectionFactory.CLASS,
      allowEagerInit: true,
    );
    return DefaultConnectionFactoryRegistry(factories);
  }

  /// {@template jetleaf_data_auto_configuration_transaction_manager_binder}
  /// Registers the [TransactionManagerBinder] that activates the transaction
  /// interceptor.
  ///
  /// ### Returns
  /// A [DefaultTransactionManagerBinder], which binds the interceptor to an
  /// available [PlatformTransactionManager] at startup.
  ///
  /// ### Behavior
  /// Skipped when a [TransactionManagerBinder] pod already exists. The pod is
  /// named [TRANSACTION_MANAGER_BINDER_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: TRANSACTION_MANAGER_BINDER_POD_NAME)
  @ConditionalOnMissingPod(values: [TransactionManagerBinder])
  TransactionManagerBinder transactionManagerBinder() => DefaultTransactionManagerBinder();
}