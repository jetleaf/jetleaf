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

import '../engine/configurable_migration_engine.dart';
import '../core/migration_models.dart';

/// {@template jetleaf_data_migration_strategy_migration_strategy}
/// Strategy hook that decides what happens when the migration initializer runs.
///
/// The initializer builds the engine and hands it to [run]; the returned
/// [MigrationResult] is published as a completed event, and an error is
/// published as a failed event before it propagates. The built-in
/// `DefaultMigrationStrategy` dispatches to the mode configured in
/// `jetleaf.data.migration.mode`, while a custom pod can invoke any engine
/// operation (for example `clean`, `baseline` or `undo`) or skip execution
/// entirely.
///
/// A strategy is a pod, so an application can replace the default one by
/// registering its own implementation; `MigrationAutoConfiguration` registers
/// `DefaultMigrationStrategy` only when no other [MigrationStrategy] exists.
///
/// ### Contract and invariants
/// - [run] is called at most once per initializer run, after the engine, its
///   history repository, lock manager and callbacks are assembled.
/// - It receives a fully configured engine; it must not assume a particular
///   [MigrationMode] unless it reads one.
/// - It may return a result without performing any operation, for example an
///   empty result for `none`.
///
/// ### See Also
/// - [ConfigurableMigrationEngine]
/// - [MigrationResult]
/// {@endtemplate}
abstract interface class MigrationStrategy {
  /// {@template jetleaf_data_migration_strategy_migration_strategy_class}
  /// Reflective [Class] handle for [MigrationStrategy].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the owning package instead of relying on `dart:mirrors`. The pod
  /// registry uses the handle to resolve the strategy the initializer will run,
  /// falling back to the default when the application registers none.
  /// {@endtemplate}
  static final Class<MigrationStrategy> CLASS = Class<MigrationStrategy>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_strategy_migration_strategy_run}
  /// Runs [engine] according to the strategy.
  ///
  /// This is the single entry point the migration initializer calls. The
  /// implementation decides which engine operation to invoke: the default
  /// reads the configured mode, while a custom strategy may force one mode,
  /// chain several, or do nothing.
  ///
  /// ### Parameters
  /// - [engine]: the fully configured engine. The strategy decides which of
  ///   its operations to invoke.
  ///
  /// ### Returns
  /// The result of the operation, summarizing what was applied, reverted or
  /// observed. It is published in the completed event, so it should describe
  /// the work that actually happened.
  ///
  /// ### Throws
  /// Whatever the chosen engine operation throws, for example a
  /// `MigrationException` on a validation failure or a database error. The
  /// initializer publishes a failed event and rethrows.
  /// {@endtemplate}
  Future<MigrationResult> run(ConfigurableMigrationEngine engine);
}