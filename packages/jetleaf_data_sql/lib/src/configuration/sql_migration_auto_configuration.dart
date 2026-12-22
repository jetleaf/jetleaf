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

import 'package:jetleaf_data/jetleaf_data.dart';

import '../migration/schema/diff/default_schema_differ.dart';
import '../migration/schema/generator/default_schema_generator.dart';
import '../migration/schema/script/default_migration_script_writer.dart';
import '../migration/schema/snapshot/file_schema_snapshot_repository.dart';
import '../migration/schema/synchronizer/schema_synchronization_participant.dart';
import '../migration/schema/synchronizer/schema_synchronizer_factory.dart';
import '../migration/sql/sql_init_properties.dart';
import 'sql_dialect_configurer.dart';
import '../migration/sql_migration_platform.dart';

/// {@template jetleaf_sql_migration_auto_configuration}
/// Auto-configuration for the relational half of the migration subsystem.
///
/// `jetleaf_data` keeps the migration contracts and the engine-neutral
/// orchestration; this configuration registers the SQL implementations as pods:
/// schema snapshot repository, schema differ, script writer, schema generator,
/// schema synchronizer factory and participant, SQL init properties and the
/// [SqlMigrationPlatform] that the core initializer delegates to.
///
/// Every pod carries `@ConditionalOnMissingPod`, so an application overrides a
/// default by registering its own pod of the same type.
///
/// ### See Also
/// - [MigrationAutoConfiguration] in `package:jetleaf_data`
/// - [SqlMigrationPlatform]
/// {@endtemplate}
@AutoConfiguration()
@Named(SqlMigrationAutoConfiguration.NAME)
final class SqlMigrationAutoConfiguration {
  /// {@template jetleaf_sql_migration_auto_configuration_class}
  /// Reflective [Class] handle for [SqlMigrationAutoConfiguration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<SqlMigrationAutoConfiguration> CLASS = Class<SqlMigrationAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_sql_migration_auto_configuration_name}
  /// The pod name of this configuration class.
  ///
  /// Set through `@Named` so the configuration can be identified alongside the
  /// pods it declares. Other configurations or application code can use it to
  /// look up or override this one by name.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.sql.migration.configuration';

  /// {@macro jetleaf_sql_migration_auto_configuration}
  const SqlMigrationAutoConfiguration();

  /// {@template jetleaf_sql_migration_auto_configuration_schema_snapshot_repository}
  /// Registers the file-backed schema snapshot repository.
  ///
  /// The repository stores the schema snapshot that the next generation run
  /// compares against. [FileSchemaSnapshotRepository] reads and writes it under
  /// [MigrationProperties.generateLocation] through the
  /// [MigrationResourceLoader], so the snapshot survives between runs. The pod
  /// backs off when the application already defines a
  /// [SchemaSnapshotRepository].
  ///
  /// ### Parameters
  /// - `loader`: the resource loader used to read and write the snapshot.
  /// - `properties`: the migration configuration, read for the snapshot
  ///   location.
  ///
  /// ### Returns
  /// A [SchemaSnapshotRepository] backed by the file system.
  ///
  /// ### See Also
  /// - [SchemaSnapshotRepository]
  /// - [MigrationAutoConfiguration]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MigrationAutoConfiguration.SNAPSHOT_REPOSITORY_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaSnapshotRepository])
  SchemaSnapshotRepository schemaSnapshotRepository(
    MigrationResourceLoader loader,
    MigrationProperties properties,
  ) => FileSchemaSnapshotRepository(
    loader: loader,
    location: properties.generateLocation,
  );

  /// {@template jetleaf_sql_migration_auto_configuration_schema_differ}
  /// Registers the schema differ.
  ///
  /// [DefaultSchemaDiffer] compares two schema snapshots and produces the diff
  /// that the generator turns into DDL. The pod backs off when the application
  /// already defines a [SchemaDiffer].
  ///
  /// ### Returns
  /// The default [SchemaDiffer].
  ///
  /// ### See Also
  /// - [SchemaGenerator]
  /// - [SchemaSnapshotRepository]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MigrationAutoConfiguration.SCHEMA_DIFFER_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaDiffer])
  SchemaDiffer schemaDiffer() => const DefaultSchemaDiffer();

  /// {@template jetleaf_sql_migration_auto_configuration_migration_script_writer}
  /// Registers the migration script writer.
  ///
  /// [DefaultMigrationScriptWriter] renders a schema diff as the SQL text of a
  /// migration, including the header the history table records. The pod backs
  /// off when the application already defines a [MigrationScriptWriter].
  ///
  /// ### Returns
  /// The default [MigrationScriptWriter].
  ///
  /// ### See Also
  /// - [SchemaGenerator]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MigrationAutoConfiguration.SCRIPT_WRITER_POD_NAME)
  @ConditionalOnMissingPod(values: [MigrationScriptWriter])
  MigrationScriptWriter migrationScriptWriter() => const DefaultMigrationScriptWriter();

  /// {@template jetleaf_sql_migration_auto_configuration_schema_generator}
  /// Registers the default [SchemaGenerator] when a dialect and metadata
  /// registry are available.
  ///
  /// [DefaultSchemaGenerator] turns a schema diff into dialect-specific DDL,
  /// resolving table and column metadata through [EntityMetadataRegistry]. The
  /// pod is conditional on both a [DatabaseDialect] and an
  /// [EntityMetadataRegistry] being present, and backs off when the application
  /// already defines a [SchemaGenerator].
  ///
  /// ### Parameters
  /// - `dialect`: the SQL dialect used to render the DDL.
  /// - `metadataRegistry`: the registry that resolves entity metadata.
  ///
  /// ### Returns
  /// The default [SchemaGenerator].
  ///
  /// ### See Also
  /// - [SchemaDiffer]
  /// - [MigrationScriptWriter]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MigrationAutoConfiguration.SCHEMA_GENERATOR_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaGenerator])
  @ConditionalOnPod([DatabaseDialect, EntityMetadataRegistry])
  SchemaGenerator schemaGenerator(DatabaseDialect dialect, EntityMetadataRegistry metadataRegistry) =>
      DefaultSchemaGenerator(dialect, metadataRegistry: metadataRegistry);

  /// {@template jetleaf_sql_migration_auto_configuration_schema_synchronizer_factory}
  /// Registers the default [SchemaSynchronizerFactory].
  ///
  /// [DefaultSchemaSynchronizerFactory] creates the synchronizer that applies
  /// `ddl-auto` schema changes at startup. The pod backs off when the
  /// application already defines a [SchemaSynchronizerFactory].
  ///
  /// ### Returns
  /// The default [SchemaSynchronizerFactory].
  ///
  /// ### See Also
  /// - [SchemaSynchronizationParticipant]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MigrationAutoConfiguration.SCHEMA_SYNCHRONIZER_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaSynchronizerFactory])
  SchemaSynchronizerFactory schemaSynchronizerFactory() => const DefaultSchemaSynchronizerFactory();

  /// {@template jetleaf_sql_migration_auto_configuration_schema_synchronization_participant}
  /// Registers the schema synchronization participant that applies `ddl-auto`
  /// at startup.
  ///
  /// [SchemaSynchronizationParticipant] is a repository-context participant: it
  /// runs the `ddl-auto` synchronization once the context is ready. The pod
  /// backs off when the application already defines a
  /// [SchemaSynchronizationParticipant].
  ///
  /// ### Returns
  /// A new participant with no state.
  ///
  /// ### See Also
  /// - [SchemaSynchronizerFactory]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MigrationAutoConfiguration.SCHEMA_SYNC_PARTICIPANT_POD_NAME)
  @ConditionalOnMissingPod(values: [SchemaSynchronizationParticipant])
  SchemaSynchronizationParticipant schemaSynchronizationParticipant() => SchemaSynchronizationParticipant();

  /// {@template jetleaf_sql_migration_auto_configuration_sql_init_properties}
  /// Registers [SqlInitProperties].
  ///
  /// The properties configure `schema.sql`/`data.sql` initialization. The pod
  /// backs off when the application already defines a [SqlInitProperties].
  ///
  /// ### Returns
  /// A new properties instance with the framework defaults.
  ///
  /// ### See Also
  /// - [SqlMigrationPlatform]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: MigrationAutoConfiguration.SQL_INIT_PROPERTIES_POD_NAME)
  @ConditionalOnMissingPod(values: [SqlInitProperties])
  SqlInitProperties sqlInitProperties() => SqlInitProperties();

  /// {@template jetleaf_sql_migration_auto_configuration_sql_dialect_configurer}
  /// Registers the [SqlDialectConfigurer] that contributes the SQL dialects to
  /// the application's [DialectRegistry].
  ///
  /// The returned [DataConfigurer] registers the MySQL, PostgreSQL and SQLite
  /// dialects together with their aliases and URL patterns. The pod backs off
  /// when the application already defines a [SqlDialectConfigurer].
  ///
  /// ### Returns
  /// The dialect configurer as a [DataConfigurer].
  ///
  /// ### See Also
  /// - [SqlDialectConfigurer]
  /// - [DialectRegistry]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod()
  @ConditionalOnMissingPod(values: [SqlDialectConfigurer])
  DataConfigurer sqlDialectConfigurer() => const SqlDialectConfigurer();

  /// {@template jetleaf_sql_migration_auto_configuration_sql_migration_platform}
  /// Registers the relational [MigrationPlatform].
  ///
  /// The core migration initializer picks it for any `SqlDialect` and asks it
  /// for the history repository, lock manager, migration generator and SQL
  /// script initialization. The pod backs off when the application already
  /// defines a [MigrationPlatform].
  ///
  /// ### Parameters
  /// - `initProperties`: the SQL initialization properties used for
  ///   `schema.sql`/`data.sql` handling.
  ///
  /// ### Returns
  /// A [SqlMigrationPlatform] bound to `initProperties`.
  ///
  /// ### See Also
  /// - [MigrationPlatform]
  /// - [SqlInitProperties]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod()
  @ConditionalOnMissingPod(values: [MigrationPlatform])
  MigrationPlatform sqlMigrationPlatform(SqlInitProperties initProperties) =>
      SqlMigrationPlatform(initProperties: initProperties);
}
