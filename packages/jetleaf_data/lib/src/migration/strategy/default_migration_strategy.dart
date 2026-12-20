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

import './migration_strategy.dart';
import '../engine/configurable_migration_engine.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_default_migration_strategy}
/// The default [MigrationStrategy]: it dispatches to the mode configured in
/// `jetleaf.data.migration.mode`.
///
/// `MigrationAutoConfiguration` registers it when the application defines no
/// other [MigrationStrategy] pod, and the initializer resolves it before every
/// run. [run] reads the mode from the engine with `getMode()` and executes
/// exactly that mode with [ConfigurableMigrationEngine.execute], so it performs
/// whichever operation the application
/// configured: migrate, validate, info, baseline, repair, clean, undo,
/// generate, or none (which returns an empty result without touching the
/// database).
///
/// The strategy keeps no state, so it can be `const` and shared.
///
/// ### See Also
/// - [MigrationStrategy]
/// - [ConfigurableMigrationEngine]
/// {@endtemplate}
final class DefaultMigrationStrategy implements MigrationStrategy {
  /// {@template jetleaf_default_migration_strategy_class}
  /// Reflective [Class] handle for [DefaultMigrationStrategy].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the owning package instead of relying on `dart:mirrors`. The pod
  /// registry uses the handle to resolve this strategy when the application has
  /// not registered its own `MigrationStrategy`.
  /// {@endtemplate}
  static final Class<DefaultMigrationStrategy> CLASS = Class<DefaultMigrationStrategy>(null, PackageNames.DATA);
  /// {@template jetleaf_default_migration_strategy_constructor}
  /// Creates the default strategy.
  ///
  /// It holds no state: the mode is read from the engine on every [run], so one
  /// `const` instance can be shared across runs and applications.
  /// {@endtemplate}
  const DefaultMigrationStrategy();

  @override
  Future<MigrationResult> run(ConfigurableMigrationEngine engine) async {
    final mode = engine.getMode();
    return engine.execute(mode);
  }
}
