import 'package:jetleaf_core/lang.dart';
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

import 'migration_strategy.dart';
import '../engine/configurable_migration_engine.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_default_migration_strategy}
/// Default [MigrationStrategy] that dispatches to the mode configured in
/// `jetleaf.data.migration.mode`.
/// {@endtemplate}
final class DefaultMigrationStrategy implements MigrationStrategy {
  /// Reflective [Class] handle for [DefaultMigrationStrategy].
  static final Class<DefaultMigrationStrategy> CLASS = Class<DefaultMigrationStrategy>(null, PackageNames.DATA);
  /// {@macro jetleaf_default_migration_strategy}
  const DefaultMigrationStrategy();

  @override
  Future<MigrationResult> run(ConfigurableMigrationEngine engine) async {
    final mode = engine.getMode();
    return engine.execute(mode);
  }
}
