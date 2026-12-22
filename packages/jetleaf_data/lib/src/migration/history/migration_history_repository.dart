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

import '../core/migration_models.dart';

/// {@template jetleaf_data_migration_history_migration_history_repository}
/// Persists the schema history: one row per applied, failed or baseline
/// migration.
///
/// The history is the source of truth for what has already run. Before
/// applying anything, the engine reads it to decide which migrations are
/// pending, missing, changed or failed; after applying one, it writes the row
/// that makes the change visible on the next run. The history also backs
/// `info`, validation and repair, and `clean` drops it for a clean restart.
///
/// Implementations are replaceable pods: one stores rows in a relational
/// table, another stores the same rows as documents. The engine depends only
/// on this interface, so the backends are interchangeable and a custom one can
/// be supplied by implementing it.
///
/// ### Contract and invariants
/// - A row is identified by its version key: a dotted version for versioned
///   migrations, or the description for repeatable ones.
/// - [findAll] returns rows ordered by installation time, oldest first.
/// - A row written by [recordFailed] survives a restart until it is removed
///   with [remove] or [drop].
/// - [drop] discards every row, so the next run treats the database as
///   unmigrated.
/// - Implementations do not apply migrations; they only record and read what
///   happened.
///
/// ### See Also
/// - [AppliedMigration]
/// - [MigrationType]
/// - [MigrationState]
/// {@endtemplate}
abstract interface class MigrationHistoryRepository {
  /// {@template jetleaf_data_migration_history_migration_history_repository_class}
  /// Reflective [Class] handle for [MigrationHistoryRepository].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it carries the runtime
  /// type and the package that owns it, so registry lookups and `Class<T>()`
  /// comparisons work without mirrors. The handle identifies the contract, not
  /// a particular implementation, when the container resolves a history
  /// repository.
  ///
  /// It is registered under [PackageNames.DATA], so a resolver can find the
  /// contract without importing a concrete implementation.
  /// {@endtemplate}
  static final Class<MigrationHistoryRepository> CLASS = Class<MigrationHistoryRepository>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_history_migration_history_repository_ensure_initialized}
  /// Creates the history table or collection if it does not exist.
  ///
  /// Called once at startup, before the engine reads or writes history, so
  /// every later method can assume the store exists. It is idempotent: an
  /// existing store is left in place, and implementations may also reconcile
  /// missing columns or fields with older schemas.
  ///
  /// ### Behavior
  /// - Must not throw when the store already exists.
  /// - Should tolerate a store created by an older release.
  /// - Does not delete history; use [drop] for that.
  ///
  /// ### See Also
  /// - [exists]
  /// {@endtemplate}
  Future<void> ensureInitialized();

  /// {@template jetleaf_data_migration_history_migration_history_repository_exists}
  /// Reports whether the history store already exists.
  ///
  /// It is a cheap probe used to decide whether initialization is needed and
  /// whether the database has ever been migrated.
  ///
  /// ### Returns
  /// `true` when the table or collection can be read, `false` when it is
  /// absent or inaccessible. Implementations swallow driver errors and return
  /// `false` instead of throwing, so `false` does not distinguish a missing
  /// store from an unreachable database.
  ///
  /// ### See Also
  /// - [ensureInitialized]
  /// {@endtemplate}
  Future<bool> exists();

  /// {@template jetleaf_data_migration_history_migration_history_repository_find_all}
  /// Returns every history row, ordered by installation time.
  ///
  /// The engine loads the whole history once per run and builds a lookup by
  /// version key. The operation is not paged: histories are small and the
  /// ordering matters for resolving the latest state.
  ///
  /// ### Returns
  /// The rows, oldest first. Rows without an installation time compare as
  /// equal to their neighbours, so their relative order is unspecified. An
  /// empty store yields an empty list; a missing store may surface a driver
  /// error.
  ///
  /// ### See Also
  /// - [AppliedMigration]
  /// {@endtemplate}
  Future<List<AppliedMigration>> findAll();

  /// {@template jetleaf_data_migration_history_migration_history_repository_record_applied}
  /// Inserts a history row for a migration that succeeded.
  ///
  /// The engine calls it after a migration commits, so the next run treats the
  /// migration as applied. The row's version is the history key, and its
  /// checksum is what later validation compares against the current
  /// definition.
  ///
  /// ### Parameters
  /// - [migration]: the completed row, including its version key, checksum and
  ///   installation time.
  ///
  /// ### Behavior
  /// Implementations store the row as given, except for a missing installation
  /// time, which they usually replace with the current time.
  ///
  /// ### See Also
  /// - [recordFailed]
  /// {@endtemplate}
  Future<void> recordApplied(AppliedMigration migration);

  /// {@template jetleaf_data_migration_history_migration_history_repository_record_failed}
  /// Inserts a history row for a migration that failed.
  ///
  /// The row carries a failed marker so the failure survives a restart, and
  /// the engine refuses to continue until the row is repaired or removed. It
  /// is written instead of, not in addition to, an applied row.
  ///
  /// ### Parameters
  /// - [migration]: the failed row. Implementations force its success flag to
  ///   `false`, whatever the model says.
  ///
  /// ### See Also
  /// - [recordApplied]
  /// - [remove]
  /// {@endtemplate}
  Future<void> recordFailed(AppliedMigration migration);

  /// {@template jetleaf_data_migration_history_migration_history_repository_remove}
  /// Removes the history row identified by [version].
  ///
  /// Repair uses it to clear a failed row so the migration can run again, and
  /// undo uses it after reversing a migration. Removing a version that is not
  /// present is a no-op.
  ///
  /// ### Parameters
  /// - [version]: the history key of the row to delete.
  ///
  /// ### See Also
  /// - [drop]
  /// {@endtemplate}
  Future<void> remove(String version);

  /// {@template jetleaf_data_migration_history_migration_history_repository_update_checksum}
  /// Replaces the checksum recorded on an existing row.
  ///
  /// Used by repair to realign the history with the current migration content
  /// after a deliberate edit, so validation stops reporting drift. It changes
  /// only the checksum; version, timestamp and success flag stay untouched.
  ///
  /// ### Parameters
  /// - [version]: the history key of the row to update.
  /// - [checksum]: the new checksum.
  ///
  /// ### Behavior
  /// Updating a version that is not present is a no-op.
  /// {@endtemplate}
  Future<void> updateChecksum(String version, String checksum);

  /// {@template jetleaf_data_migration_history_migration_history_repository_drop}
  /// Removes the history table or collection entirely.
  ///
  /// Destructive: every recorded row is lost, so the next run treats the
  /// database as unmigrated. It backs the `clean` operation and is distinct
  /// from [remove], which deletes one row.
  ///
  /// ### See Also
  /// - [remove]
  /// - [ensureInitialized]
  /// {@endtemplate}
  Future<void> drop();
}