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
import 'migration_engine.dart';

/// {@template jetleaf_migration_maintenance_engine}
/// Engine capability that maintains the schema history.
/// {@endtemplate}
abstract interface class MigrationMaintenanceEngine implements MigrationEngine {
  /// Baselines the schema history at the configured version.
  Future<MigrationResult> baseline();

  /// Removes failed history rows and realigns checksums.
  Future<MigrationResult> repair();

  /// Drops the schema history.
  Future<MigrationResult> clean();

  /// Reverses applied versioned migrations in descending order.
  Future<MigrationResult> undo();
}
