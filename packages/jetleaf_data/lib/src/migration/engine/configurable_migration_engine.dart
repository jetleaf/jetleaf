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
import './migration_executor_engine.dart';
import './migration_generation_engine.dart';
import './migration_maintenance_engine.dart';

/// {@template jetleaf_data_migration_engine_configurable_migration_engine_type}
/// The fully capable engine contract.
///
/// It composes the three engine roles:
/// - [MigrationExecutorEngine] for `migrate`, `validate` and `info`;
/// - [MigrationMaintenanceEngine] for `baseline`, `repair`, `clean` and
///   `undo`;
/// - [MigrationGenerationEngine] for `generate`.
///
/// On top of them it adds [execute], which dispatches one call by mode. That
/// is what the initializer and the strategy invoke.
///
/// ### Example
/// ```dart
/// final result = await engine.execute(MigrationMode.migrate);
/// ```
///
/// ### See Also
/// - [MigrationMode] for the available operations.
/// - [MigrationResult] for the outcome.
/// {@endtemplate}
abstract interface class ConfigurableMigrationEngine
    implements MigrationExecutorEngine, MigrationMaintenanceEngine, MigrationGenerationEngine {
  /// {@template jetleaf_data_migration_engine_configurable_migration_engine_execute}
  /// Executes [mode], optionally supplying entity types for generation.
  ///
  /// ### Parameters
  /// - [mode]: the operation. It maps one-to-one to a method of this engine.
  /// - [entityTypes]: entity types for [MigrationMode.generate]. Ignored by
  ///   every other mode.
  ///
  /// ### Returns
  /// The result reported by the chosen operation. [MigrationMode.none]
  /// returns an empty result without touching the database.
  ///
  /// ### Throws
  /// Whatever the chosen operation throws, for example
  /// `MigrationException` for a validation failure or a database error.
  ///
  /// ### Behavior
  /// The mode is dispatched to the matching method: [MigrationMode.migrate]
  /// runs `migrate`, [MigrationMode.validate] runs `validate`, and so on for
  /// every other mode. [MigrationMode.none] returns an empty
  /// [MigrationResult] immediately and never touches the database.
  ///
  /// ### See Also
  /// - [MigrationExecutorEngine] for the read and apply operations.
  /// - [MigrationMaintenanceEngine] for history maintenance.
  /// - [MigrationGenerationEngine] for generation.
  /// {@endtemplate}
  Future<MigrationResult> execute(MigrationMode mode, {Iterable<Type> entityTypes = const []});
}