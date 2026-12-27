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

import '../../dialect/base/database_dialect.dart';
import '../../driver/client/database_client.dart';
import '../configuration/migration_properties.dart';
import '../engine/configurable_migration_engine.dart';
import './migration.dart';
import './migration_version.dart';

/// {@template jetleaf_data_migration_core_migration_runner_migration_run_result}
/// The immutable summary of a [MigrationRunner.migrate] execution.
///
/// It partitions the evaluated migrations into those applied now and those
/// skipped because they were already recorded as successful. Use [getTotal] for
/// the number of migrations evaluated without adding the two lists yourself.
/// {@endtemplate}
final class MigrationRunResult with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_core_migration_runner_migration_run_result_class}
  /// Reflective [Class] handle for [MigrationRunResult].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [MigrationRunResult]
  /// {@endtemplate}
  static final Class<MigrationRunResult> CLASS = Class<MigrationRunResult>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_runner_migration_run_result_applied}
  /// The versions applied during the run.
  ///
  /// ### See Also
  /// - [getApplied]
  /// {@endtemplate}
  final List<MigrationVersion> _applied;

  /// {@template jetleaf_data_migration_core_migration_runner_migration_run_result_skipped}
  /// The versions skipped because they were already applied.
  ///
  /// ### See Also
  /// - [getSkipped]
  /// {@endtemplate}
  final List<MigrationVersion> _skipped;

  /// {@template jetleaf_data_migration_core_migration_runner_migration_run_result_constructor}
  /// Creates a run summary.
  ///
  /// ### Parameters
  /// - [applied]: versions applied now; defaults to empty.
  /// - [skipped]: versions already applied; defaults to empty.
  ///
  /// The lists are stored as given. The default runner passes unmodifiable
  /// lists, so callers of [MigrationRunner.migrate] cannot mutate the result.
  ///
  /// ### See Also
  /// - [MigrationRunResult]
  /// {@endtemplate}
  const MigrationRunResult({
    List<MigrationVersion> applied = const [],
    List<MigrationVersion> skipped = const [],
  })  : _applied = applied,
        _skipped = skipped;

  /// {@template jetleaf_data_migration_core_migration_runner_migration_run_result_get_applied}
  /// Returns the [MigrationVersion]s applied during this run.
  ///
  /// ### Returns
  /// The applied list, in engine order.
  /// {@endtemplate}
  List<MigrationVersion> getApplied() => _applied;

  /// {@template jetleaf_data_migration_core_migration_runner_migration_run_result_get_skipped}
  /// Returns the [MigrationVersion]s skipped because they were already applied.
  ///
  /// ### Returns
  /// The skipped list, in the order the supplied migrations were evaluated.
  /// {@endtemplate}
  List<MigrationVersion> getSkipped() => _skipped;

  /// {@template jetleaf_data_migration_core_migration_runner_migration_run_result_get_total}
  /// Returns the total number of migrations evaluated.
  ///
  /// ### Returns
  /// `getApplied().length + getSkipped().length`.
  /// {@endtemplate}
  int getTotal() => _applied.length + _skipped.length;

  @override
  List<Object?> equalizedProperties() => [_applied, _skipped];
}

/// {@template jetleaf_data_migration_core_migration_runner_migration_runner}
/// Convenience facade over [ConfigurableMigrationEngine] for supplying an
/// explicit list of migrations.
///
/// The contract is a pod, so applications can replace it with their own
/// implementation. `DefaultMigrationRunner` is registered when no other
/// `MigrationRunner` pod exists. Applications that want pod discovery,
/// configuration properties, or lifecycle integration should use
/// `MigrationInitializer`/`MigrationEngine` instead.
///
/// The runner owns the connection details ([getClient], [getDialect]), the
/// configuration ([getProperties]) and the history table name
/// ([getTableName]), and builds an engine for each operation through
/// [createEngine].
///
/// ### Usage Example
/// ```dart
/// final runner = DefaultMigrationRunner(databaseClient, dialect);
/// final result = await runner.migrate([
///   SqlMigration(
///     MigrationVersion.parse('V1__init'),
///     ['CREATE TABLE users (id TEXT PRIMARY KEY)'],
///   ),
/// ]);
/// ```
///
/// ### See Also
/// - [MigrationRunResult]
/// - [ConfigurableMigrationEngine]
/// {@endtemplate}
abstract interface class MigrationRunner {
  /// {@template jetleaf_data_migration_core_migration_runner_migration_runner_class}
  /// Reflective [Class] handle for [MigrationRunner].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [MigrationRunner]
  /// {@endtemplate}
  static final Class<MigrationRunner> CLASS = Class<MigrationRunner>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_runner_migrations_table}
  /// The default bookkeeping table/collection name.
  ///
  /// History rows (version, description, checksum, applied_at) are stored
  /// under this name unless `jetleaf.data.migration.table` overrides it. For
  /// SQL it is also the table the migration lock lives beside.
  /// {@endtemplate}
  static const String MIGRATIONS_TABLE = 'jetleaf_schema_migrations';

  /// {@template jetleaf_data_migration_core_migration_runner_migrations_table_alias}
  /// Alias for [MIGRATIONS_TABLE].
  ///
  /// {@macro jetleaf_data_migration_core_migration_runner_migrations_table}
  /// {@endtemplate}
  static const String migrationsTable = MIGRATIONS_TABLE;

  /// {@template jetleaf_data_migration_core_migration_runner_migration_runner_get_table_name}
  /// Returns the configured history table/collection name.
  ///
  /// ### Returns
  /// The effective name, usually `jetleaf.data.migration.table` or
  /// [MIGRATIONS_TABLE].
  /// {@endtemplate}
  String getTableName();

  /// {@template jetleaf_data_migration_core_migration_runner_migration_runner_get_client}
  /// Returns the [DatabaseClient] used by this runner.
  ///
  /// ### Returns
  /// The client statements execute on.
  /// {@endtemplate}
  DatabaseClient getClient();

  /// {@template jetleaf_data_migration_core_migration_runner_migration_runner_get_dialect}
  /// Returns the [DatabaseDialect] used by this runner.
  ///
  /// ### Returns
  /// The dialect that renders statements.
  /// {@endtemplate}
  DatabaseDialect getDialect();

  /// {@template jetleaf_data_migration_core_migration_runner_migration_runner_get_properties}
  /// Returns the active migration properties.
  ///
  /// ### Returns
  /// The configuration object, including the mode, locations and history
  /// table.
  /// {@endtemplate}
  MigrationProperties getProperties();

  /// {@template jetleaf_data_migration_core_migration_runner_migration_runner_create_engine}
  /// Builds the engine backing this runner.
  ///
  /// ### Parameters
  /// - [migrations]: the explicit migrations to expose to the engine.
  ///
  /// ### Returns
  /// A configurable engine wired with history, locking, resolution,
  /// checksumming, operations, callbacks and placeholders.
  /// {@endtemplate}
  ConfigurableMigrationEngine createEngine(List<Migration> migrations);

  /// {@template jetleaf_data_migration_core_migration_runner_migration_runner_migrate}
  /// Applies all pending migrations in [migrations] in ascending version order.
  ///
  /// ### Parameters
  /// - [migrations]: the migrations to consider.
  ///
  /// ### Returns
  /// The applied and skipped versions.
  /// {@endtemplate}
  Future<MigrationRunResult> migrate(List<Migration> migrations);

  /// {@template jetleaf_data_migration_core_migration_runner_migration_runner_validate}
  /// Validates checksums of already-applied migrations against [migrations].
  ///
  /// ### Parameters
  /// - [migrations]: the current definitions.
  ///
  /// ### Returns
  /// The versions whose recorded checksum differs from the current one, empty
  /// when everything matches.
  /// {@endtemplate}
  Future<List<MigrationVersion>> validate(List<Migration> migrations);
}