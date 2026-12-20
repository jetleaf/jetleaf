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
import 'migration_executor_engine.dart';
import 'migration_generation_engine.dart';
import 'migration_maintenance_engine.dart';

/// {@template jetleaf_configurable_migration_engine}
/// Fully capable engine contract combining execution, maintenance, and
/// generation, and adding the mode dispatcher.
///
/// Mirrors `ConfigurableListablePodFactory`, which combines
/// `ListablePodFactory` and `ConfigurablePodFactory`.
/// {@endtemplate}
abstract interface class ConfigurableMigrationEngine
    implements MigrationExecutorEngine, MigrationMaintenanceEngine, MigrationGenerationEngine {
  /// Executes [mode], optionally supplying entity types for generation.
  Future<MigrationResult> execute(MigrationMode mode, {Iterable<Type> entityTypes = const []});
}
