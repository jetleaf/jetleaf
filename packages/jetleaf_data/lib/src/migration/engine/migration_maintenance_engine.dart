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

/// {@template jetleaf_data_migration_engine_migration_maintenance_engine_type}
/// Engine capability that maintains the schema history instead of applying
/// migrations.
///
/// The history is the set of [AppliedMigration] rows recording what has run.
/// These operations work on that record directly: [baseline] seeds it for an
/// existing database, [repair] reconciles it with the supplied migrations,
/// [clean] drops it, and [undo] reverses applied versioned migrations. They
/// reuse the history repository and lock exposed by [MigrationEngine].
///
/// ### Contract and invariants
/// - Each operation returns a [MigrationResult] tagged with the matching
///   [MigrationMode].
/// - [clean] is destructive and refuses to run while `clean-disabled` is true
///   (the default).
/// - Operations that change history acquire the migration lock and release it
///   before the future completes.
///
/// ### Example
/// ```dart
/// // Adopt an existing database, then reconcile a failed run.
/// await engine.baseline();
/// final repaired = await engine.repair();
/// print(repaired.getReverted().length);
/// ```
///
/// ### See Also
/// - [MigrationEngine]
/// - `MigrationExecutorEngine`
/// - [AppliedMigration]
/// - [MigrationResult]
/// {@endtemplate}
abstract interface class MigrationMaintenanceEngine implements MigrationEngine {
  /// {@template jetleaf_data_migration_engine_migration_maintenance_engine_baseline}
  /// Marks the database as already migrated up to the configured baseline
  /// version by writing a single baseline row.
  ///
  /// Use it when adopting an existing database: the row tells the engine that
  /// everything at or below `baseline-version` is already in place, so those
  /// migrations are not applied. It requires an empty schema history; a
  /// non-empty history throws instead of being merged with the baseline.
  ///
  /// The row uses `baseline-version` (default `1`), `baseline-description`, an
  /// empty checksum, [MigrationType.baseline], the configured principal
  /// (`installed-by`, or `jetleaf`), and the current UTC timestamp.
  ///
  /// ### Returns
  /// A [MigrationResult] with mode [MigrationMode.baseline] whose applied list
  /// contains the written baseline row.
  ///
  /// ### Throws
  /// `MigrationException` when the schema history already has rows, or when the
  /// migration lock cannot be acquired.
  ///
  /// ### See Also
  /// - [MigrationMode.baseline] for the mode that dispatches to it.
  /// - [AppliedMigration] for the row it writes.
  /// {@endtemplate}
  Future<MigrationResult> baseline();

  /// {@template jetleaf_data_migration_engine_migration_maintenance_engine_repair}
  /// Reconciles the schema history with the supplied migrations.
  ///
  /// Failed history rows are removed so their migrations can run again, and
  /// successful rows whose recorded checksum differs from the current
  /// definition are updated to the freshly computed checksum. Rows with no
  /// matching supplied migration are left untouched, as are rows that already
  /// match.
  ///
  /// ### Returns
  /// A [MigrationResult] with mode [MigrationMode.repair] whose reverted list
  /// holds the failed rows that were removed.
  ///
  /// ### Throws
  /// `MigrationException` when two supplied migrations share an id, or when the
  /// migration lock cannot be acquired.
  ///
  /// ### See Also
  /// - [MigrationMode.repair] for the mode that dispatches to it.
  /// - [MigrationResult.getReverted] for the removed rows.
  /// {@endtemplate}
  Future<MigrationResult> repair();

  /// {@template jetleaf_data_migration_engine_migration_maintenance_engine_clean}
  /// Drops the schema history.
  ///
  /// This is the destructive reset: afterwards the history is empty and every
  /// supplied migration looks pending again. In this implementation it removes
  /// only the history itself (the table is dropped, or the document collection
  /// is emptied); it does not drop the application schema objects that the
  /// migrations created.
  ///
  /// It is guarded by `clean-disabled` (default `true`), so cleaning must be
  /// enabled explicitly before it can run.
  ///
  /// ### Returns
  /// A [MigrationResult] with mode [MigrationMode.clean] and no rows.
  ///
  /// ### Throws
  /// `MigrationException` when `clean-disabled` is true, or when the migration
  /// lock cannot be acquired.
  ///
  /// ### See Also
  /// - [MigrationMode.clean] for the mode that dispatches to it.
  /// {@endtemplate}
  Future<MigrationResult> clean();

  /// {@template jetleaf_data_migration_engine_migration_maintenance_engine_undo}
  /// Reverses applied versioned migrations in descending version order.
  ///
  /// For each successful versioned history row, newest first, it runs the
  /// migration's `down()` and removes the row. The migration used is the
  /// matching undo script (`U<version>`) when one is supplied, otherwise the
  /// original migration. When `target` is set, the loop stops at the first row
  /// whose version is at or below it, so only versions above the target are
  /// reversed. Repeatable and baseline rows are skipped.
  ///
  /// Each reversal runs in a transaction when the client supports SQL and the
  /// dialect is a SQL dialect; the row is removed only after `down()` succeeds.
  ///
  /// ### Returns
  /// A [MigrationResult] with mode [MigrationMode.undo] whose reverted list
  /// holds the removed rows, in the order they were reversed.
  ///
  /// ### Throws
  /// `MigrationException` when an applied version has neither a migration nor
  /// an undo script, when `down()` fails, or when the migration lock cannot be
  /// acquired.
  ///
  /// ### See Also
  /// - [MigrationMode.undo] for the mode that dispatches to it.
  /// - [MigrationType.undo] for compensating scripts.
  /// {@endtemplate}
  Future<MigrationResult> undo();
}