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

import '../engine/configurable_migration_engine.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_migration_strategy}
/// Strategy hook that decides what happens when the migration initializer runs.
///
/// The default implementation calls `MigrationEngine.migrate()`; a user pod
/// can call `clean()`, `baseline()`, `undo()`, or skip execution entirely.
/// {@endtemplate}
abstract interface class MigrationStrategy {
  /// Reflective [Class] handle for [MigrationStrategy].
  static final Class<MigrationStrategy> CLASS = Class<MigrationStrategy>(null, PackageNames.DATA);

  /// Runs [engine] according to the strategy.
  Future<MigrationResult> run(ConfigurableMigrationEngine engine);
}
