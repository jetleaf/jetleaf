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
import '../core/default_migration_runner.dart';
import '../core/migration_runner.dart';
import '../schema/generator/default_schema_generator.dart';
import '../schema/synchronizer/schema_synchronization_participant.dart';
import '../schema/synchronizer/schema_synchronizer_factory.dart';
import '../schema/generator/schema_generator.dart';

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
import '../schema/script/default_migration_script_writer.dart';
import '../schema/diff/default_schema_differ.dart';
import '../schema/snapshot/file_schema_snapshot_repository.dart';
import '../schema/script/migration_script_writer.dart';
import '../schema/diff/schema_differ.dart';
import '../schema/snapshot/schema_snapshot_repository.dart';
import '../sql/sql_init_properties.dart';
import './migration_repository_context_participant.dart';

/// {@template jetleaf_migration_auto_configuration}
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
  /// Reflective [Class] handle for [MigrationAutoConfiguration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationAutoConfiguration> CLASS = Class<MigrationAutoConfiguration>(null, PackageNames.DATA);

  /// The pod name of this configuration class.
  ///
  /// Set through `@Named` so the configuration can be identified alongside the
  /// pods it declares.
  static const String NAME = 'jetleaf.data.migration.configuration';

  /// Pod name of [MigrationProperties].
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String PROPERTIES_POD_NAME = 'jetleaf.data.migration.properties';

  /// Pod name of the naming strategy.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String NAMING_STRATEGY_POD_NAME = 'jetleaf.data.migration.namingStrategy';

  /// Pod name of the checksum strategy.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String CHECKSUM_POD_NAME = 'jetleaf.data.migration.checksum';

  /// Pod name of the resolver.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String RESOLVER_POD_NAME = 'jetleaf.data.migration.resolver';

  /// Pod name of the resource loader.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String RESOURCE_LOADER_POD_NAME = 'jetleaf.data.migration.resourceLoader';

  /// Pod name of the schema snapshot repository.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String SNAPSHOT_REPOSITORY_POD_NAME = 'jetleaf.data.migration.snapshotRepository';

  /// Pod name of the schema differ.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String SCHEMA_DIFFER_POD_NAME = 'jetleaf.data.migration.schemaDiffer';

  /// Pod name of the script writer.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String SCRIPT_WRITER_POD_NAME = 'jetleaf.data.migration.scriptWriter';

  /// Pod name of the strategy.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String STRATEGY_POD_NAME = 'jetleaf.data.migration.strategy';

  /// Pod name of the initializer.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String INITIALIZER_POD_NAME = 'jetleaf.data.migration.initializer';

  /// Pod name of the SQL init properties.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String SQL_INIT_PROPERTIES_POD_NAME = 'jetleaf.data.sql.init.properties';

  /// Pod name of the operations factory.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String OPERATIONS_FACTORY_POD_NAME = 'jetleaf.data.migration.operationsFactory';

  /// Pod name of the engine factory.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String ENGINE_FACTORY_POD_NAME = 'jetleaf.data.migration.engineFactory';

  /// Pod name of the schema generator.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String SCHEMA_GENERATOR_POD_NAME = 'jetleaf.data.schemaGenerator';

  /// Pod name of the schema synchronizer factory.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String SCHEMA_SYNCHRONIZER_FACTORY_POD_NAME = 'jetleaf.data.schemaSynchronizerFactory';

  /// Pod name of the migration lifecycle participant.
  static const String MIGRATION_CONTEXT_PARTICIPANT_POD_NAME = 'jetleaf.data.migration.repositoryContextParticipant';

  /// Pod name of the schema synchronization participant.
  static const String SCHEMA_SYNC_PARTICIPANT_POD_NAME = 'jetleaf.data.schemaSynchronizationParticipant';

  /// Pod name of the migration runner.
  ///
  /// Resolve it by name when injecting, or register a pod with this name to
  /// replace the default.
  static const String MIGRATION_RUNNER_POD_NAME = 'jetleaf.data.migration.runner';

  /// Creates the configuration.
  ///
  /// It holds no state: every pod is a factory method.
  ///
  /// {@macro jetleaf_migration_auto_configuration}
  const MigrationAutoConfiguration();

  /// Registers [MigrationProperties].
  ///
  /// The properties object is bound from `jetleaf.data.migration.*` and is read
  /// by almost every other pod here (naming, snapshot location, strategy mode,
  /// and so on). It backs off when the application already defines one.
  ///
  /// ### Returns
  /// A properties instance with the framework defaults.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: PROPERTIES_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationProperties])
  MigrationProperties migrationProperties() => MigrationProperties();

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

  /// Registers the checksum strategy.
  ///
  /// The default is 64-bit FNV-1a over each migration's checksum payload. It is
  /// recorded in the history table and compared on later runs, so replace it
  /// only if your history must use another format - and keep one algorithm per
  /// history table.
  ///
  /// ### Returns
  /// The checksum implementation used by the engine and validator.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CHECKSUM_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationChecksum])
  MigrationChecksum migrationChecksum() => const FnV1aMigrationChecksum();

  /// Registers the migration resolver.
  ///
  /// The resolver turns the available migrations and the applied history into
  /// the ordered list to run, applying baseline suppression, target,
  /// cherry-pick and deterministic ordering.
  ///
  /// ### Returns
  /// The default resolver.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: RESOLVER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationResolver])
  MigrationResolver migrationResolver() => const DefaultMigrationResolver();

  /// Registers the filesystem resource loader.
  ///
  /// It reads and writes local directories, accepting absolute paths, relative
  /// paths and `file:` URIs so an
  /// asset-aware loader can handle them.
  ///
  /// ### Returns
  /// The loader used for migration scripts and snapshots.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: RESOURCE_LOADER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationResourceLoader])
  MigrationResourceLoader migrationResourceLoader() => const CompositeMigrationResourceLoader([
        FileSystemMigrationResourceLoader(),
        AssetMigrationResourceLoader(),
      ]);

  /// Registers the file-backed schema snapshot repository.
  ///
  /// It stores schema snapshots as a JSON file under the configured
  /// `generateLocation`, reading and writing through the resource loader.
  ///
  /// ### Parameters
  /// - [loader]: the resource loader.
  /// - [properties]: the migration configuration supplying the location.
  ///
  /// ### Returns
  /// The snapshot repository used by schema generation.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: SNAPSHOT_REPOSITORY_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaSnapshotRepository])
  SchemaSnapshotRepository schemaSnapshotRepository(
    MigrationResourceLoader loader,
    MigrationProperties properties,
  ) => FileSchemaSnapshotRepository(
    loader: loader,
    location: properties.generateLocation,
  );

  /// Registers the schema differ.
  ///
  /// It compares two schema snapshots by lowercase table, column and index
  /// name, and orders the resulting statements so creation precedes alteration
  /// and removal comes last.
  ///
  /// ### Returns
  /// The deterministic, additive-first differ.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: SCHEMA_DIFFER_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaDiffer])
  SchemaDiffer schemaDiffer() => const DefaultSchemaDiffer();

  /// Registers the migration script writer.
  ///
  /// It writes generated migration SQL: it uses the dialect's DDL builders when
  /// entity metadata is available and falls back to escaped raw SQL otherwise.
  ///
  /// ### Returns
  /// The default script writer.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: SCRIPT_WRITER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationScriptWriter])
  MigrationScriptWriter migrationScriptWriter() => const DefaultMigrationScriptWriter();

  /// Registers the default [SchemaGenerator] when a dialect and metadata
  /// registry are available.
  ///
  /// It produces DDL (`CREATE TABLE`, indexes, ...) from entity metadata using
  /// the active dialect's types, quoting and auto-increment rules.
  ///
  /// ### Parameters
  /// - [dialect]: the rendering dialect.
  /// - [metadataRegistry]: the entity metadata source.
  ///
  /// ### Conditions
  /// Registered only when both a [DatabaseDialect] and an
  /// [EntityMetadataRegistry] pod exist, and no [SchemaGenerator] is defined.
  ///
  /// ### Returns
  /// A [DefaultSchemaGenerator] over the given dialect and registry.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: SCHEMA_GENERATOR_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaGenerator])
  @ConditionalOnPod([DatabaseDialect, EntityMetadataRegistry])
  SchemaGenerator schemaGenerator(DatabaseDialect dialect, EntityMetadataRegistry metadataRegistry) =>
      DefaultSchemaGenerator(dialect, metadataRegistry: metadataRegistry);

  /// Registers the default [MigrationRunner] when a client and dialect exist.
  ///
  /// The runner is the programmatic entry point for applying migrations
  /// outside the startup lifecycle; the initializer uses it indirectly through
  /// the engine.
  ///
  /// ### Parameters
  /// - [client]: the database client the runner executes on.
  /// - [dialect]: the rendering dialect.
  ///
  /// ### Conditions
  /// Registered only when a [DatabaseClient] and a [DatabaseDialect] pod exist
  /// and no [MigrationRunner] is defined.
  ///
  /// ### Returns
  /// A [DefaultMigrationRunner] over the given client and dialect.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MIGRATION_RUNNER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationRunner])
  @ConditionalOnPod([DatabaseClient, DatabaseDialect])
  MigrationRunner migrationRunner(DatabaseClient client, DatabaseDialect dialect) =>
      DefaultMigrationRunner(client, dialect);

  /// Registers the default [SchemaSynchronizerFactory].
  ///
  /// The repository context asks it for the synchronizer that applies
  /// `ddl-auto` at startup, so replacing the pod changes automatic schema
  /// management without touching the repository context.
  ///
  /// ### Returns
  /// The default factory.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: SCHEMA_SYNCHRONIZER_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaSynchronizerFactory])
  SchemaSynchronizerFactory schemaSynchronizerFactory() => const DefaultSchemaSynchronizerFactory();

  /// Registers the operations factory.
  ///
  /// It produces the operations handle over the active [DatabaseClient], which
  /// is what migration `up()` methods and callbacks use to run statements.
  ///
  /// ### Returns
  /// The client-backed operations factory.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: OPERATIONS_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationOperationsFactory])
  MigrationOperationsFactory migrationOperationsFactory() => const ClientMigrationOperationsFactory();

  /// Registers the engine factory.
  ///
  /// It builds the migration engine that coordinates history, locking,
  /// validation, callbacks and the execution of each migration.
  ///
  /// ### Returns
  /// The default engine factory.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: ENGINE_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationEngineFactory])
  MigrationEngineFactory migrationEngineFactory() => const DefaultMigrationEngineFactory();

  /// Registers the default strategy.
  ///
  /// It dispatches to the mode configured in `jetleaf.data.migration.mode`
  /// (migrate, validate, info, baseline, repair, clean, undo, generate or
  /// none; `none` skips the run).
  ///
  /// ### Returns
  /// The mode-dispatching strategy.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: STRATEGY_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationStrategy])
  MigrationStrategy migrationStrategy() => const DefaultMigrationStrategy();

  /// Registers [SqlInitProperties].
  ///
  /// Bound from `jetleaf.data.sql.init.*`, it controls when `schema.sql` and
  /// `data.sql` initialization runs.
  ///
  /// ### Returns
  /// The SQL init configuration.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: SQL_INIT_PROPERTIES_POD_NAME)
  @ConditionalOnMissingPod(values: [SqlInitProperties])
  SqlInitProperties sqlInitProperties() => SqlInitProperties();

  /// Registers the migration lifecycle participant.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MIGRATION_CONTEXT_PARTICIPANT_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationRepositoryContextParticipant])
  MigrationRepositoryContextParticipant migrationRepositoryContextParticipant() =>
      MigrationRepositoryContextParticipant();

  /// Registers the schema synchronization participant.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: SCHEMA_SYNC_PARTICIPANT_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaSynchronizationParticipant])
  SchemaSynchronizationParticipant schemaSynchronizationParticipant() =>
      SchemaSynchronizationParticipant();

  /// Registers the lifecycle initializer.
  ///
  /// It is the entry point of the subsystem at application startup: it resolves
  /// the database client (directly or by leasing a pooled connection), the
  /// dialect and every overridable SPI pod, then delegates to the strategy.
  ///
  /// ### Returns
  /// The default initializer.
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: INITIALIZER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationInitializer])
  MigrationInitializer migrationInitializer() => DefaultMigrationInitializer();
}