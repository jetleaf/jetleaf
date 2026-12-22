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

/// {@template jetleaf_data_migration_library}
/// 🚀 **JetLeaf Schema Migration & DDL Generation Library**
///
/// Versioned, checksum-verified database migrations and automatic schema DDL
/// generation from `@Entity` metadata:
/// - **Core model**: [Migration], [SqlMigration], [MigrationOperations],
///   [MigrationVersion], [MigrationRunner] and [MigrationRunResult].
/// - **Schema generation**: [SchemaGenerator] and [SchemaGenerationResult],
///   with the schema differ, snapshots and synchronizer for comparing and
///   applying the live schema.
/// - **Engines**: abstract, configurable, default, executor, generation and
///   maintenance engines plus the migration validator and engine factory.
/// - **History and locking**: the migration history repositories and the
///   migration lock managers that serialize concurrent runs.
/// - **Sources and resources**: file, list, pod and composite migration
///   sources with filesystem, asset and composite resource loaders.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/migration.dart';
///
/// final runner = MigrationRunner(
///   client: databaseClient,
///   dialect: dialect,
///   migrations: [
///     SqlMigration(
///       MigrationVersion.parse('V1__create_users'),
///       ['CREATE TABLE users (id TEXT PRIMARY KEY, email TEXT NOT NULL)'],
///     ),
///   ],
/// );
/// final result = await runner.migrate();
/// ```
/// {@endtemplate}
library;

export './src/migration/core/migration.dart';
export './src/migration/configuration/migration_customization.dart';
export './src/migration/core/migration_models.dart';
export './src/migration/configuration/migration_properties.dart';
export './src/migration/engine/abstract_migration_engine.dart';
export './src/migration/engine/configurable_migration_engine.dart';
export './src/migration/engine/default_migration_engine.dart';
export './src/migration/history/historical_migration.dart';
export './src/migration/engine/migration_engine.dart';
export './src/migration/engine/migration_executor_engine.dart';
export './src/migration/engine/migration_generation_engine.dart';
export './src/migration/helpers/migration_ignore_pattern.dart';
export './src/migration/engine/migration_maintenance_engine.dart';
export './src/migration/engine/migration_validator.dart';
export './src/migration/helpers/migration_version_support.dart';
export './src/migration/core/default_migration_runner.dart';
export './src/migration/core/migration_runner.dart';
export './src/migration/core/migration_version.dart';
export './src/migration/schema/generator/schema_generator.dart';
export './src/migration/schema/synchronizer/schema_synchronizer.dart';
export './src/migration/platform/migration_platform.dart';
export './src/migration/generation/migration_generator.dart';
export './src/migration/callback/migration_callback.dart';
export './src/migration/checksum/migration_checksum.dart';
export './src/migration/configuration/migration_configurer.dart';
export './src/migration/engine/migration_engine_factory.dart';
export './src/migration/history/migration_history_repository.dart';
export './src/migration/lock/migration_lock_manager.dart';
export './src/migration/naming/migration_naming_strategy.dart';
export './src/migration/operations/migration_operations_factory.dart';
export './src/migration/resolver/migration_resolver.dart';
export './src/migration/resource/migration_resource_loader.dart';
export './src/migration/source/migration_source.dart';
export './src/migration/strategy/migration_strategy.dart';
export './src/migration/operations/client_migration_operations.dart';
export './src/migration/operations/client_migration_operations_factory.dart';
export './src/migration/source/composite_migration_source.dart';
export './src/migration/resource/asset_migration_resource_loader.dart';
export './src/migration/resource/composite_migration_resource_loader.dart';
export './src/migration/engine/default_migration_engine_factory.dart';
export './src/migration/naming/default_migration_naming_strategy.dart';
export './src/migration/resolver/default_migration_resolver.dart';
export './src/migration/strategy/default_migration_strategy.dart';
export './src/migration/history/document_migration_history_repository.dart';
export './src/migration/source/file_migration_source.dart';
export './src/migration/resource/filesystem_migration_resource_loader.dart';
export './src/migration/checksum/fnv1a_migration_checksum.dart';
export './src/migration/source/list_migration_source.dart';
export './src/migration/lock/noop_migration_lock_manager.dart';
export './src/migration/helpers/placeholder_replacer.dart';
export './src/migration/source/pod_migration_source.dart';
export './src/migration/operations/recording_migration_operations.dart';
export './src/migration/sql/sql_statement_splitter.dart';
export './src/migration/configuration/migration_auto_configuration.dart';
export './src/migration/configuration/migration_initializer.dart';
export './src/event/migration_event.dart';
export './src/migration/schema/synchronizer/schema_synchronizer_factory.dart';
export './src/migration/schema/snapshot/in_memory_schema_snapshot_repository.dart';
export './src/migration/schema/script/migration_script_writer.dart';
export './src/migration/schema/diff/schema_diff.dart';
export './src/migration/schema/diff/schema_differ.dart';
export './src/migration/schema/snapshot/schema_snapshot.dart';
export './src/migration/schema/snapshot/schema_snapshot_repository.dart';
