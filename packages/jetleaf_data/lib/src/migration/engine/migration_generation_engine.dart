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

import '../core/migration_models.dart';
import './migration_engine.dart';

/// {@template jetleaf_data_migration_engine_migration_generation_engine_type}
/// Engine capability that generates migrations from entity changes.
///
/// Generation closes the loop between your entity definitions and the schema
/// history: it compares `entityTypes` with the last recorded schema snapshot,
/// turns the difference into a migration script, applies it, and records the
/// new snapshot. It backs the `generate` mode of the migration subsystem and
/// is one of the three capability contracts that make up
/// `ConfigurableMigrationEngine`, beside `MigrationExecutorEngine` and
/// `MigrationMaintenanceEngine`.
///
/// The engine only generates when an entity migration generator is
/// configured; otherwise [generate] fails. The new script is allocated the
/// version after the highest known one, so generated migrations sort after
/// everything that already exists.
///
/// ### Example
/// ```dart
/// final result = await engine.generate([User, Order]);
/// for (final row in result.getApplied()) {
///   print('Generated ${row.getVersion()}');
/// }
/// ```
///
/// ### See Also
/// - [MigrationEngine] for the collaborators shared by every engine role.
/// - [MigrationResult] for the outcome of a generation run.
/// - [MigrationMode.generate] for the mode that dispatches to [generate].
/// {@endtemplate}
abstract interface class MigrationGenerationEngine implements MigrationEngine {
  /// {@template jetleaf_data_migration_engine_migration_generation_engine_generate}
  /// Generates a migration from entity changes and applies it.
  ///
  /// The implementation resolves the current history, allocates the next
  /// version, asks the generator for a migration built from the difference
  /// between [entityTypes] and the recorded snapshot, and runs it through the
  /// normal migrate path. After a successful apply it persists the new
  /// snapshot so the next run compares against it.
  ///
  /// ### Parameters
  /// - [entityTypes]: the entity types to inspect. An empty iterable falls
  ///   back to the engine's configured entity-type provider; when that yields
  ///   nothing either, the run is a no-op.
  ///
  /// ### Returns
  /// A [MigrationResult] whose mode is [MigrationMode.generate]. Its
  /// `getApplied()` list holds the row written by the generated migration, and
  /// is empty when no entity change was detected or when the `dryRun` property
  /// is enabled.
  ///
  /// ### Throws
  /// `MigrationException` when no entity migration generator is configured,
  /// when two available migrations share an identity, or when applying the
  /// generated script fails.
  ///
  /// ### Behavior
  /// The history store is initialized before generation, and the generated
  /// script is persisted only after it has been applied. In dry-run mode the
  /// statements are logged instead of executed and nothing is persisted.
  ///
  /// ### See Also
  /// - [MigrationMode.generate] for the mode that dispatches to it.
  /// - [MigrationResult.getApplied] for the row of the generated script.
  /// {@endtemplate}
  Future<MigrationResult> generate(Iterable<Type> entityTypes);
}