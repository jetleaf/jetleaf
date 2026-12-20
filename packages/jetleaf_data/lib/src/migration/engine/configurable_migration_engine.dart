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

import '../core/migration_models.dart';
import './migration_executor_engine.dart';
import './migration_generation_engine.dart';
import './migration_maintenance_engine.dart';

/// {@template jetleaf_configurable_migration_engine}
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
  Future<MigrationResult> execute(MigrationMode mode, {Iterable<Type> entityTypes = const []});
}
