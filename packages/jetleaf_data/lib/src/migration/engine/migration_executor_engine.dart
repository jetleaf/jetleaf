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
import './migration_engine.dart';

/// {@template jetleaf_data_migration_engine_migration_executor_engine_type}
/// Engine capability that applies pending migrations to the database.
///
/// This is the write half of the migration engine hierarchy: it adds [migrate]
/// to the read-only surface of [MigrationEngine] ([MigrationEngine.validate] and
/// [MigrationEngine.info]). The engine resolves the configured sources against
/// the schema history, executes what is still pending, and records each
/// outcome. History maintenance lives on `MigrationMaintenanceEngine`.
///
/// ### Contract and invariants
/// - A migration runs at most once. A successful history row suppresses it,
///   except for a repeatable migration whose checksum changed.
/// - A failed migration leaves a failed history row behind; later runs stop on
///   it until it is repaired.
/// - The migration lock is held for the run and released before the returned
///   future completes, including when the run throws.
///
/// ### Example
/// ```dart
/// final result = await engine.migrate();
/// for (final row in result.getApplied()) {
///   print('${row.getVersion()}: ${row.getDescription()}');
/// }
/// ```
///
/// ### See Also
/// - [MigrationEngine]
/// - `MigrationMaintenanceEngine`
/// - [MigrationResult]
/// - [AppliedMigration]
/// {@endtemplate}
abstract interface class MigrationExecutorEngine implements MigrationEngine {
  /// {@template jetleaf_data_migration_engine_migration_executor_engine_migrate}
  /// Applies every pending migration and records the outcome in the schema
  /// history.
  ///
  /// The run resolves all configured sources and rejects duplicate identities,
  /// initializes the history, and acquires the migration lock. It then executes
  /// `initSqls`, optionally baselines an empty history, validates when
  /// `validate-on-migrate` is enabled, and resolves the pending list. Each
  /// pending migration is applied in order; depending on the configured
  /// properties the run can instead skip execution, record a dry run, or group
  /// every migration in one transaction.
  ///
  /// ### Returns
  /// A [MigrationResult] with mode [MigrationMode.migrate]. Its applied list
  /// holds the success rows written by this run, and its execution time spans
  /// the whole run. The list is empty when nothing was pending, when
  /// `skip-executing-migrations` is set, or during a dry run.
  ///
  /// ### Throws
  /// `MigrationException` when two migrations share an id, when an out-of-order
  /// migration is found and `out-of-order` is disabled, when validation fails,
  /// when a migration fails, or when the migration lock cannot be acquired.
  ///
  /// ### Behavior
  /// - Honours `baseline-on-migrate`, `validate-on-migrate`,
  ///   `clean-on-validation-error`, `skip-executing-migrations`, `dry-run`,
  ///   `dry-run-output`, `group`, `mixed` and `out-of-order`.
  /// - Fires the `beforeMigrate` and `afterMigrate` callbacks around the run,
  ///   and `beforeEach`, `afterEach` and `onError` for each migration.
  /// - Releases the lock in a `finally`, so no lock is held after the future
  ///   completes.
  ///
  /// ### Notes
  /// - The lock is released even when the run throws, and a failed migration
  ///   stays recorded until `repair` removes its row.
  /// - A dry run executes `up()` against a recording handle, so no statement
  ///   reaches the database.
  ///
  /// ### See Also
  /// - [MigrationResult] for the returned outcome.
  /// - [MigrationMode.migrate] for the mode that dispatches to this method.
  /// {@endtemplate}
  Future<MigrationResult> migrate();
}