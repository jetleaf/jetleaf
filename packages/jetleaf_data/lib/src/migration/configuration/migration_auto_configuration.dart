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

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_core/lang.dart';

import '../../dialect/base/database_dialect.dart';
import '../../driver/client/database_client.dart';
import '../../mapping/entity_metadata_registry.dart';

import '../checksum/migration_checksum.dart';
import '../engine/migration_engine_factory.dart';
import '../naming/migration_naming_strategy.dart';
import '../operations/migration_operations_factory.dart';
import '../resolver/migration_resolver.dart';
import '../resource/migration_resource_loader.dart';
import '../strategy/migration_strategy.dart';
import './migration_initializer.dart';
import '../operations/client_migration_operations_factory.dart';
import '../engine/default_migration_engine_factory.dart';
import '../naming/default_migration_naming_strategy.dart';
import '../resolver/default_migration_resolver.dart';
import '../strategy/default_migration_strategy.dart';
import '../resource/asset_migration_resource_loader.dart';
import '../resource/composite_migration_resource_loader.dart';
import '../resource/filesystem_migration_resource_loader.dart';
import '../checksum/fnv1a_migration_checksum.dart';
import './migration_properties.dart';
import './migration_repository_context_participant.dart';

/// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_auto_configuration}
/// Auto-configuration for the migration subsystem.
///
/// It registers one default pod for each migration SPI: properties, naming
/// strategy, checksum, resolver, resource loader, snapshot repository, schema
/// differ, script writer, schema generator, synchronizer factory, migration
/// runner, operations factory, engine factory, strategy, SQL init properties
/// and the lifecycle initializer.
///
/// Every default carries `@ConditionalOnMissingPod`, so an application
/// customizes the subsystem in one of two ways:
/// - set `jetleaf.data.migration.*` properties, read by [MigrationProperties];
/// - register its own pod of the same type, which makes the default back off.
///
/// The schema generator pod is additionally conditional on a
/// [DatabaseDialect] and an [EntityMetadataRegistry] being present.
///
/// ### Pod names
/// Each pod has a public name constant (`...POD_NAME`) so it can be resolved or
/// overridden by name.
///
/// ### See Also
/// - [MigrationProperties]
/// - [MigrationInitializer]
/// {@endtemplate}
@AutoConfiguration()
@Named(MigrationAutoConfiguration.NAME)
final class MigrationAutoConfiguration {
  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_class}
  /// Reflective [Class] handle for [MigrationAutoConfiguration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [MigrationAutoConfiguration]
  /// {@endtemplate}
  static final Class<MigrationAutoConfiguration> CLASS = Class<MigrationAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_name}
  /// The pod name of this configuration class.
  ///
  /// Set through `@Named` so the configuration can be identified alongside the
  /// pods it declares.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.migration.configuration';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_properties_pod_name}
  /// Pod name of [MigrationProperties].
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  /// {@endtemplate}
  static const String PROPERTIES_POD_NAME = 'jetleaf.data.migration.properties';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_naming_strategy_pod_name}
  /// Pod name of the naming strategy.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. The naming strategy maps migration file names to ids.
  /// {@endtemplate}
  static const String NAMING_STRATEGY_POD_NAME = 'jetleaf.data.migration.namingStrategy';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_checksum_pod_name}
  /// Pod name of the checksum strategy.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. One algorithm must be kept per history table.
  /// {@endtemplate}
  static const String CHECKSUM_POD_NAME = 'jetleaf.data.migration.checksum';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_resolver_pod_name}
  /// Pod name of the resolver.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. The resolver orders migrations and computes states.
  /// {@endtemplate}
  static const String RESOLVER_POD_NAME = 'jetleaf.data.migration.resolver';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_resource_loader_pod_name}
  /// Pod name of the resource loader.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. The loader reads and writes migration scripts.
  /// {@endtemplate}
  static const String RESOURCE_LOADER_POD_NAME = 'jetleaf.data.migration.resourceLoader';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_snapshot_repository_pod_name}
  /// Pod name of the schema snapshot repository.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. It stores the last schema snapshot used for
  /// generation.
  /// {@endtemplate}
  static const String SNAPSHOT_REPOSITORY_POD_NAME = 'jetleaf.data.migration.snapshotRepository';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_schema_differ_pod_name}
  /// Pod name of the schema differ.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. It compares two schema snapshots.
  /// {@endtemplate}
  static const String SCHEMA_DIFFER_POD_NAME = 'jetleaf.data.migration.schemaDiffer';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_script_writer_pod_name}
  /// Pod name of the script writer.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. It writes generated SQL to disk.
  /// {@endtemplate}
  static const String SCRIPT_WRITER_POD_NAME = 'jetleaf.data.migration.scriptWriter';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_strategy_pod_name}
  /// Pod name of the strategy.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. The strategy dispatches on the configured mode.
  /// {@endtemplate}
  static const String STRATEGY_POD_NAME = 'jetleaf.data.migration.strategy';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_initializer_pod_name}
  /// Pod name of the initializer.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. The initializer is the lifecycle entry point.
  /// {@endtemplate}
  static const String INITIALIZER_POD_NAME = 'jetleaf.data.migration.initializer';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_sql_init_properties_pod_name}
  /// Pod name of the SQL init properties.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. It configures `schema.sql`/`data.sql` initialization.
  /// {@endtemplate}
  static const String SQL_INIT_PROPERTIES_POD_NAME = 'jetleaf.data.sql.init.properties';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_operations_factory_pod_name}
  /// Pod name of the operations factory.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. It creates the operations handle migrations execute
  /// with.
  /// {@endtemplate}
  static const String OPERATIONS_FACTORY_POD_NAME = 'jetleaf.data.migration.operationsFactory';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_engine_factory_pod_name}
  /// Pod name of the engine factory.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. It builds the engine from the customization.
  /// {@endtemplate}
  static const String ENGINE_FACTORY_POD_NAME = 'jetleaf.data.migration.engineFactory';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_schema_generator_pod_name}
  /// Pod name of the schema generator.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. It renders DDL from a schema diff.
  /// {@endtemplate}
  static const String SCHEMA_GENERATOR_POD_NAME = 'jetleaf.data.schemaGenerator';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_schema_synchronizer_factory_pod_name}
  /// Pod name of the schema synchronizer factory.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default. It creates the synchronizer used by `ddl-auto`.
  /// {@endtemplate}
  static const String SCHEMA_SYNCHRONIZER_FACTORY_POD_NAME = 'jetleaf.data.schemaSynchronizerFactory';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_context_participant_pod_name}
  /// Pod name of the migration lifecycle participant.
  ///
  /// The participant runs the initializer from the repository context.
  /// {@endtemplate}
  static const String MIGRATION_CONTEXT_PARTICIPANT_POD_NAME = 'jetleaf.data.migration.repositoryContextParticipant';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_schema_sync_participant_pod_name}
  /// Pod name of the schema synchronization participant.
  ///
  /// The participant applies `ddl-auto` schema synchronization.
  /// {@endtemplate}
  static const String SCHEMA_SYNC_PARTICIPANT_POD_NAME = 'jetleaf.data.schemaSynchronizationParticipant';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_runner_pod_name}
  /// Pod name of the migration runner.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  /// {@endtemplate}
  static const String MIGRATION_RUNNER_POD_NAME = 'jetleaf.data.migration.runner';

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_constructor}
  /// Creates the configuration.
  ///
  /// It holds no state: every pod is a factory method, so a single const
  /// instance is enough.
  ///
  /// ### See Also
  /// - [MigrationAutoConfiguration]
  /// {@endtemplate}
  const MigrationAutoConfiguration();

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_properties}
  /// Registers [MigrationProperties].
  ///
  /// The properties object is bound from `jetleaf.data.migration.*` and is read
  /// by almost every other pod here (naming, snapshot location, strategy mode,
  /// and so on). It backs off when the application already defines one.
  ///
  /// ### Returns
  /// A properties instance with the framework defaults.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: PROPERTIES_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationProperties])
  MigrationProperties migrationProperties() => MigrationProperties();

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_naming_strategy}
  /// Registers the file naming strategy.
  ///
  /// Builds a [DefaultMigrationNamingStrategy] from the configured versioned,
  /// repeatable and undo prefixes, the separator and the accepted suffixes. It
  /// decides how migration file names map to migration ids.
  ///
  /// ### Parameters
  /// - [properties]: the migration configuration.
  ///
  /// ### Returns
  /// The naming strategy used to discover migration files.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: NAMING_STRATEGY_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationNamingStrategy])
  MigrationNamingStrategy migrationNamingStrategy(MigrationProperties properties) => DefaultMigrationNamingStrategy(
    versionedPrefix: properties.sqlMigrationPrefix,
    repeatablePrefix: properties.repeatableSqlMigrationPrefix,
    undoPrefix: properties.undoMigrationPrefix,
    separator: properties.separator,
    suffixes: properties.suffixes,
  );

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_checksum}
  /// Registers the checksum strategy.
  ///
  /// The default is 64-bit FNV-1a over each migration's checksum payload. It is
  /// recorded in the history table and compared on later runs, so replace it
  /// only if your history must use another format - and keep one algorithm per
  /// history table.
  ///
  /// ### Returns
  /// The checksum implementation used by the engine and validator.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CHECKSUM_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationChecksum])
  MigrationChecksum migrationChecksum() => const FnV1aMigrationChecksum();

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_resolver}
  /// Registers the migration resolver.
  ///
  /// The resolver turns the available migrations and the applied history into
  /// the ordered list to run, applying baseline suppression, target,
  /// cherry-pick and deterministic ordering.
  ///
  /// ### Returns
  /// The default resolver.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: RESOLVER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationResolver])
  MigrationResolver migrationResolver() => const DefaultMigrationResolver();

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_resource_loader}
  /// Registers the migration resource loader.
  ///
  /// It composes a [FileSystemMigrationResourceLoader] (for local directories,
  /// absolute and relative paths and `file:` URIs) with an
  /// [AssetMigrationResourceLoader] (for package assets), so both kinds of
  /// location are supported.
  ///
  /// ### Returns
  /// The loader used for migration scripts and snapshots.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: RESOURCE_LOADER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationResourceLoader])
  MigrationResourceLoader migrationResourceLoader() => const CompositeMigrationResourceLoader([
        FileSystemMigrationResourceLoader(),
        AssetMigrationResourceLoader(),
      ]);


  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_operations_factory}
  /// Registers the operations factory.
  ///
  /// It produces the operations handle over the active [DatabaseClient], which
  /// is what migration `up()` methods and callbacks use to run statements.
  ///
  /// ### Returns
  /// The client-backed operations factory.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: OPERATIONS_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationOperationsFactory])
  MigrationOperationsFactory migrationOperationsFactory() => const ClientMigrationOperationsFactory();

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_engine_factory}
  /// Registers the engine factory.
  ///
  /// It builds the migration engine that coordinates history, locking,
  /// validation, callbacks and the execution of each migration.
  ///
  /// ### Returns
  /// The default engine factory.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: ENGINE_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationEngineFactory])
  MigrationEngineFactory migrationEngineFactory() => const DefaultMigrationEngineFactory();

  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_strategy}
  /// Registers the default strategy.
  ///
  /// It dispatches to the mode configured in `jetleaf.data.migration.mode`
  /// (migrate, validate, info, baseline, repair, clean, undo, generate or
  /// none; `none` skips the run).
  ///
  /// ### Returns
  /// The mode-dispatching strategy.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: STRATEGY_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationStrategy])
  MigrationStrategy migrationStrategy() => const DefaultMigrationStrategy();


  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_repository_context_participant}
  /// Registers the migration lifecycle participant.
  ///
  /// The participant runs the migration initializer when the repository
  /// context becomes ready and on hot reload.
  ///
  /// ### Returns
  /// A new participant with no state.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MIGRATION_CONTEXT_PARTICIPANT_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationRepositoryContextParticipant])
  MigrationRepositoryContextParticipant migrationRepositoryContextParticipant() =>
      MigrationRepositoryContextParticipant();


  /// {@template jetleaf_data_migration_configuration_migration_auto_configuration_migration_initializer}
  /// Registers the lifecycle initializer.
  ///
  /// It is the entry point of the subsystem at application startup: it resolves
  /// the database client (directly or by leasing a pooled connection), the
  /// dialect and every overridable SPI pod, then delegates to the strategy.
  ///
  /// ### Returns
  /// The default initializer.
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: INITIALIZER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationInitializer])
  MigrationInitializer migrationInitializer() => DefaultMigrationInitializer();
}