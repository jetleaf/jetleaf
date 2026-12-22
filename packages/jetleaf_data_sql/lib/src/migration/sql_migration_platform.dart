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

import 'package:jetleaf_core/lang.dart';

import 'package:jetleaf_data/jetleaf_data.dart';
import '../dialect/base/sql_dialect.dart';

import './history/sql_migration_history_repository.dart';
import './lock/table_migration_lock_manager.dart';
import './schema/diff/default_schema_differ.dart';
import './schema/migration/entity_migration_generator.dart';
import './schema/script/default_migration_script_writer.dart';
import './schema/snapshot/file_schema_snapshot_repository.dart';
import './sql/sql_init_properties.dart';
import './sql/sql_init_runner.dart';

/// {@template jetleaf_sql_migration_platform}
/// Relational [MigrationPlatform] for `jetleaf_data_sql`.
///
/// It recognizes every [SqlDialect] and supplies the relational parts of a
/// migration run:
/// - [SqlMigrationHistoryRepository] backed by the history table;
/// - [TableMigrationLockManager] backed by the lock table;
/// - [EntityMigrationGenerator] for entity-driven migration generation;
/// - `schema.sql` / `data.sql` initialization after a successful run.
///
/// Register it as a pod (the SQL auto-configuration does) and `jetleaf_data`'s
/// engine-neutral initializer picks it for SQL dialects.
///
/// ### See Also
/// - [MigrationPlatform]
/// - [SqlDialect]
/// {@endtemplate}
final class SqlMigrationPlatform implements MigrationPlatform {
  /// {@template jetleaf_sql_migration_platform_class}
  /// Reflective [Class] handle for [SqlMigrationPlatform].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<SqlMigrationPlatform> CLASS = Class<SqlMigrationPlatform>(null, PackageNames.DATA);

  /// {@template jetleaf_sql_migration_platform_init_properties}
  /// The SQL initialization configuration, or `null` to use the defaults.
  ///
  /// It is injected from the [SqlInitProperties] pod when one exists, so
  /// `jetleaf.data.sql.init.*` settings still apply. [afterRun] falls back to a
  /// default [SqlInitProperties] when it is `null`, and does nothing when that
  /// configuration is disabled.
  /// {@endtemplate}
  final SqlInitProperties? _initProperties;

  /// {@macro jetleaf_sql_migration_platform}
  const SqlMigrationPlatform({SqlInitProperties? initProperties})
      : _initProperties = initProperties;

  @override
  bool supports(DatabaseDialect dialect) => dialect is SqlDialect;

  @override
  MigrationHistoryRepository createHistoryRepository({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
  }) => SqlMigrationHistoryRepository(
    client: client,
    dialect: dialect as SqlDialect,
    tableName: properties.table,
    schema: properties.schema,
  );

  @override
  MigrationLockManager createLockManager({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationProperties properties,
  }) => TableMigrationLockManager(
    client: client,
    dialect: dialect as SqlDialect,
    schema: properties.schema,
  );

  @override
  MigrationGenerator? createGenerator({
    required DatabaseDialect dialect,
    required MigrationProperties properties,
    required MigrationResourceLoader loader,
    required EntityMetadataRegistry metadataRegistry,
  }) {
    if (dialect is! SqlDialect) return null;
    return EntityMigrationGenerator(
      metadataRegistry: metadataRegistry,
      snapshotRepository: FileSchemaSnapshotRepository(
        loader: loader,
        location: properties.generateLocation,
      ),
      differ: const DefaultSchemaDiffer(),
      scriptWriter: const DefaultMigrationScriptWriter(),
      resourceLoader: loader,
      dialect: dialect,
      properties: properties,
    );
  }

  @override
  Future<void> afterRun({
    required DatabaseClient client,
    required DatabaseDialect dialect,
    required MigrationResourceLoader loader,
  }) async {
    final properties = _initProperties ?? SqlInitProperties();
    if (!properties.enabled) return;

    await SqlInitRunner(
      client: client,
      dialect: dialect,
      loader: loader,
      properties: properties,
    ).run();
  }
}
