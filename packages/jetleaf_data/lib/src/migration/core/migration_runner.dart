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

import '../../dialect/base/database_dialect.dart';
import '../../driver/client/database_client.dart';
import '../configuration/migration_properties.dart';
import '../engine/configurable_migration_engine.dart';
import './migration.dart';
import './migration_version.dart';

/// {@template jetleaf_migration_run_result}
/// The immutable summary of a [MigrationRunner.migrate] execution.
///
/// It partitions the evaluated migrations into those applied now and those
/// skipped because they were already recorded as successful.
/// {@endtemplate}
final class MigrationRunResult with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationRunResult].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationRunResult> CLASS = Class<MigrationRunResult>(null, PackageNames.DATA);

  /// The versions applied during the run.
  final List<MigrationVersion> _applied;

  /// The versions skipped because they were already applied.
  final List<MigrationVersion> _skipped;

  /// Creates a run summary.
  ///
  /// ### Parameters
  /// - [applied]: versions applied now; defaults to empty.
  /// - [skipped]: versions already applied; defaults to empty.
  ///
  /// The lists are stored as given. The default runner passes unmodifiable
  /// lists.
  ///
  /// {@macro jetleaf_migration_run_result}
  const MigrationRunResult({
    List<MigrationVersion> applied = const [],
    List<MigrationVersion> skipped = const [],
  })  : _applied = applied,
        _skipped = skipped;

  /// Returns the [MigrationVersion]s applied during this run.
  ///
  /// ### Returns
  /// The applied list, in engine order.
  List<MigrationVersion> getApplied() => _applied;

  /// Returns the [MigrationVersion]s skipped because they were already applied.
  ///
  /// ### Returns
  /// The skipped list, in the order the supplied migrations were evaluated.
  List<MigrationVersion> getSkipped() => _skipped;

  /// Returns the total number of migrations evaluated.
  ///
  /// ### Returns
  /// `getApplied().length + getSkipped().length`.
  int getTotal() => _applied.length + _skipped.length;

  @override
  List<Object?> equalizedProperties() => [_applied, _skipped];
}

/// {@template jetleaf_migration_runner}
/// Convenience facade over [ConfigurableMigrationEngine] for supplying an
/// explicit list of migrations.
///
/// The contract is a pod, so applications can replace it with their own
/// implementation. `DefaultMigrationRunner` is registered when no other
/// `MigrationRunner` pod exists. Applications that want pod discovery,
/// configuration properties, or lifecycle integration should use
/// `MigrationInitializer`/`MigrationEngine` instead.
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
/// {@endtemplate}
abstract interface class MigrationRunner {
  /// Reflective [Class] handle for [MigrationRunner].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationRunner> CLASS = Class<MigrationRunner>(null, PackageNames.DATA);

  /// {@template jl_migrations_table}
  /// The default bookkeeping table/collection name.
  ///
  /// History rows (version, description, checksum, applied_at) are stored
  /// under this name unless `jetleaf.data.migration.table` overrides it.
  /// {@endtemplate}
  static const String MIGRATIONS_TABLE = 'jetleaf_schema_migrations';

  /// Alias for [MIGRATIONS_TABLE].
  ///
  /// {@macro jl_migrations_table}
  static const String migrationsTable = MIGRATIONS_TABLE;

  /// Returns the configured history table/collection name.
  ///
  /// ### Returns
  /// The effective name, usually `jetleaf.data.migration.table` or
  /// [MIGRATIONS_TABLE].
  String getTableName();

  /// Returns the [DatabaseClient] used by this runner.
  ///
  /// ### Returns
  /// The client statements execute on.
  DatabaseClient getClient();

  /// Returns the [DatabaseDialect] used by this runner.
  ///
  /// ### Returns
  /// The dialect that renders statements.
  DatabaseDialect getDialect();

  /// Returns the active migration properties.
  ///
  /// ### Returns
  /// The configuration object, including the mode, locations and history
  /// table.
  MigrationProperties getProperties();

  /// Builds the engine backing this runner.
  ///
  /// ### Parameters
  /// - [migrations]: the explicit migrations to expose to the engine.
  ///
  /// ### Returns
  /// A configurable engine wired with history, locking, resolution,
  /// checksumming, operations, callbacks and placeholders.
  ConfigurableMigrationEngine createEngine(List<Migration> migrations);

  /// Applies all pending migrations in [migrations] in ascending version order.
  ///
  /// ### Parameters
  /// - [migrations]: the migrations to consider.
  ///
  /// ### Returns
  /// The applied and skipped versions.
  Future<MigrationRunResult> migrate(List<Migration> migrations);

  /// Validates checksums of already-applied migrations against [migrations].
  ///
  /// ### Parameters
  /// - [migrations]: the current definitions.
  ///
  /// ### Returns
  /// The versions whose recorded checksum differs from the current one, empty
  /// when everything matches.
  Future<List<MigrationVersion>> validate(List<Migration> migrations);
}
