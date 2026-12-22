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

/// 🚀 **JetLeaf SQL Migration Library**
///
/// {@template jetleaf_data_sql_migration_library}
/// The relational half of the migration subsystem: schema snapshots, diffing,
/// DDL script generation and schema synchronization, SQL script
/// initialization, and the SQL-backed migration history repository and lock
/// manager.
///
/// The engine-agnostic migration contracts (`Migration`, `MigrationOperations`,
/// `MigrationVersion`, `MigrationHistoryRepository`, …) stay in
/// `package:jetleaf_data`; this barrel re-exports the SQL-specific
/// implementations and the subset of that API they build on.
///
/// ### Exported groups
/// - `src/migration/callback/sql_script_migration_callback.dart` -
///   [SqlScriptMigrationCallback], which runs SQL scripts as migrations.
/// - `src/migration/history/sql_migration_history_repository.dart` -
///   [SqlMigrationHistoryRepository], the SQL-backed history repository.
/// - `src/migration/lock/table_migration_lock_manager.dart` -
///   [TableMigrationLockManager], the table-based migration lock.
/// - `src/migration/sql/sql_init_properties.dart` and `sql_init_runner.dart` -
///   [SqlInitProperties] and the [SqlInitRunner] for `schema.sql` /
///   `data.sql`.
/// - `src/migration/schema/**` - the [DefaultSchemaDiffer],
///   [DefaultSchemaGenerator], [EntityMigrationGenerator],
///   [DefaultMigrationScriptWriter], [FileSchemaSnapshotRepository] and the
///   [AutoSchemaSynchronizer] with its factory and participant.
/// - `package:jetleaf_data/migration.dart` (shown) - the shared migration
///   models and contracts this layer builds on, such as [SchemaSnapshot],
///   [SchemaChange], [SchemaDiff], [DdlAutoMode] and [SqlStatementSplitter].
/// - `src/migration/sql_migration_platform.dart` - [SqlMigrationPlatform].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_sql/migration.dart';
///
/// // Register the relational platform with the migration engine.
/// const platform = SqlMigrationPlatform();
/// ```
///
/// ### See Also
/// - [SchemaSnapshot]
/// - [SchemaDiffer]
/// - [SqlMigrationPlatform]
/// {@endtemplate}
library;

export './src/migration/callback/sql_script_migration_callback.dart';
export './src/migration/history/sql_migration_history_repository.dart';
export './src/migration/lock/table_migration_lock_manager.dart';
export './src/migration/sql/sql_init_properties.dart';
export './src/migration/sql/sql_init_runner.dart';
export './src/migration/schema/diff/default_schema_differ.dart';
export './src/migration/schema/generator/default_schema_generator.dart';
export './src/migration/schema/migration/entity_migration_generator.dart';
export './src/migration/schema/script/default_migration_script_writer.dart';
export './src/migration/schema/snapshot/file_schema_snapshot_repository.dart';
export './src/migration/schema/synchronizer/schema_synchronization_participant.dart';
export './src/migration/schema/synchronizer/schema_synchronizer.dart';
export './src/migration/schema/synchronizer/schema_synchronizer_factory.dart';
export 'package:jetleaf_data/migration.dart'
    show
        DdlAutoMode,
        GeneratedMigration,
        InMemorySchemaSnapshotRepository,
        MigrationGenerator,
        MigrationScriptWriter,
        SchemaChange,
        SchemaChangeKind,
        SchemaColumn,
        SchemaDiff,
        SchemaDiffer,
        SchemaGenerationResult,
        SchemaGenerator,
        SchemaIndex,
        SchemaSnapshot,
        SchemaSnapshotRepository,
        SchemaSynchronizationResult,
        SchemaTable,
        SchemaSynchronizer,
        SchemaSynchronizerFactory,
        SqlStatementSplitter;
export './src/migration/sql_migration_platform.dart';
