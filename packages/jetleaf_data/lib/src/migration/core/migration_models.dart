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

import '../../exception/data_access_exception.dart';
import 'migration.dart';

/// {@template jetleaf_migration_type}
/// Classifies a migration by the role it plays in the schema history.
///
/// The type comes from the file-name prefix (versioned, repeatable, undo) or
/// is assigned when a baseline row is written. It is stored on every history
/// row and drives how the resolver and engine treat the migration.
///
/// ### See Also
/// - [MigrationState]
/// - [AppliedMigration]
/// {@endtemplate}
enum MigrationType {
  /// A one-shot migration identified by an ascending version (`V1__init`).
  ///
  /// It runs once; later runs see it as applied unless its checksum changed.
  versioned,

  /// A migration re-applied whenever its checksum changes (`R__seed`).
  ///
  /// It has no version: it is identified by its description and runs again
  /// when its content changes.
  repeatable,

  /// A compensating migration that reverses a versioned migration (`U1__undo`).
  ///
  /// It is applied by the `undo` mode, in descending version order.
  undo,

  /// A synthetic history row that marks a database as already migrated up to a
  /// given version.
  ///
  /// It has no script; it exists only to suppress earlier migrations.
  baseline;

  /// Parses [value] (case-insensitive) into a [MigrationType].
  ///
  /// ### Parameters
  /// - [value]: a full name (`versioned`) or its one-letter alias (`v`).
  ///
  /// ### Returns
  /// The matching type, after trimming and lowercasing.
  ///
  /// ### Throws
  /// [MigrationException] for an unknown value.
  static MigrationType parse(String value) {
    return switch (value.trim().toLowerCase()) {
      'versioned' || 'v' => MigrationType.versioned,
      'repeatable' || 'r' => MigrationType.repeatable,
      'undo' || 'u' => MigrationType.undo,
      'baseline' || 'b' => MigrationType.baseline,
      _ => throw MigrationException('Unsupported migration type "$value"'),
    };
  }
}

/// {@template jetleaf_migration_state}
/// The lifecycle state of a migration relative to the current schema history.
///
/// The resolver computes it for every supplied migration (and for history rows
/// with no supplied migration), and `info` and validation report it.
///
/// ### See Also
/// - [MigrationInfo]
/// - [isResolved]
/// {@endtemplate}
enum MigrationState {
  /// Known to the application but not present in the history table.
  ///
  /// The normal state of a migration that will run next.
  pending,

  /// Successfully applied and matching its recorded checksum.
  applied,

  /// Applied in the past but no longer supplied by any migration source.
  ///
  /// Reported during validation unless missing migrations are ignored.
  missing,

  /// Known to the application but its version is newer than the newest
  /// applied version while out-of-order execution is disabled.
  ///
  /// It waits until the history advances, or until `outOfOrder` is enabled.
  future,

  /// Applied with a checksum that no longer matches the current definition.
  ///
  /// It means the migration was edited after it ran; validation fails on it.
  changed,

  /// Present in the history table with a failed execution marker.
  ///
  /// A `repair` removes the entry so the migration can run again.
  failed,

  /// Present in the history as a baseline marker.
  baseline,

  /// Excluded by target/cherry-pick filtering.
  ///
  /// It is known but deliberately not considered for this run.
  ignored;

  /// Returns `true` for states that need no further action.
  ///
  /// ### Returns
  /// `true` for [applied], [baseline] and [ignored]; `false` for the states that
  /// need attention ([pending], [missing], [future], [changed], [failed]).
  bool isResolved() =>
    this == MigrationState.applied ||
    this == MigrationState.baseline ||
    this == MigrationState.ignored;
}

/// {@template jetleaf_migration_mode}
/// The operation the migration engine performs at startup or on invocation.
///
/// Configured through `jetleaf.data.migration.mode`, dispatched by the
/// migration strategy. [none] disables the run entirely.
/// {@endtemplate}
enum MigrationMode {
  /// Apply all pending migrations.
  ///
  /// The normal mode: resolve, validate (when enabled), and execute each
  /// pending migration.
  migrate,

  /// Verify that applied migrations match the supplied definitions.
  ///
  /// Reports checksum mismatches, missing and future migrations without
  /// changing anything.
  validate,

  /// Print the state of every known migration without changing anything.
  info,

  /// Mark the database as already migrated up to a baseline version.
  ///
  /// It writes one baseline row so earlier migrations are treated as applied.
  baseline,

  /// Remove failed entries and realign recorded checksums.
  repair,

  /// Drop every object managed by the migration engine.
  ///
  /// Guarded by `cleanDisabled`, which defaults to true. It is destructive.
  clean,

  /// Reverse applied versioned migrations in descending order.
  undo,

  /// Generate a migration from the difference between entities and the last
  /// recorded schema snapshot, then apply it.
  generate,

  /// Do nothing.
  ///
  /// The initializer skips the run, as if the subsystem were disabled.
  none;

  /// Parses [value] (case-insensitive) into a [MigrationMode].
  ///
  /// ### Parameters
  /// - [value]: the mode name; `off` is accepted as an alias of `none`.
  ///
  /// ### Returns
  /// The matching mode, after trimming and lowercasing.
  ///
  /// ### Throws
  /// [MigrationException] for an unknown value.
  static MigrationMode parse(String value) {
    return switch (value.trim().toLowerCase()) {
      'migrate' => MigrationMode.migrate,
      'validate' => MigrationMode.validate,
      'info' => MigrationMode.info,
      'baseline' => MigrationMode.baseline,
      'repair' => MigrationMode.repair,
      'clean' => MigrationMode.clean,
      'undo' => MigrationMode.undo,
      'generate' => MigrationMode.generate,
      'none' || 'off' => MigrationMode.none,
      _ => throw MigrationException('Unsupported jetleaf.data.migration.mode value "$value"'),
    };
  }
}

/// {@template jetleaf_applied_migration}
/// An immutable snapshot of one row of the schema history.
///
/// It is the record model the history repositories read and write, and the
/// element type of [MigrationResult]'s applied and reverted lists.
///
/// For versioned migrations [getVersion] is the canonical dotted version
/// (`'2.1'`). For repeatable migrations it is the migration description, since
/// repeatable migrations are identified by name rather than version.
/// {@endtemplate}
final class AppliedMigration with EqualsAndHashCode {
  /// Reflective [Class] handle for [AppliedMigration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<AppliedMigration> CLASS = Class<AppliedMigration>(null, PackageNames.DATA);

  /// The history key: a dotted version or a repeatable description.
  /// For repeatables it is the description, because they have no version.
  final String _version;

  /// The human-readable description, if any.
  /// Repeatables use it as their identity; versioned rows may leave it null.
  final String? _description;

  /// The kind of migration that produced the row.
  /// It decides how the resolver and the engine treat the row.
  final MigrationType _type;

  /// The checksum recorded when it was applied.
  /// Compared with a freshly computed checksum to detect edits.
  final String _checksum;

  /// The principal that applied it.
  /// Empty when the store did not record it.
  final String _installedBy;

  /// When it was applied, if recorded.
  /// Null when the store did not record it.
  final DateTime? _installedOn;

  /// Execution time in milliseconds.
  /// Execution time in milliseconds.
  /// Recorded by the engine; it is not used for decisions.
  final int _executionTime;

  /// Whether the execution completed successfully.
  /// Whether the execution completed successfully.
  /// A failed row blocks the migration until it is repaired.
  final bool _success;

  /// Creates a history row.
  ///
  /// ### Parameters
  /// - [version]: the history key.
  /// - [description]: an optional description.
  /// - [type]: defaults to [MigrationType.versioned].
  /// - [checksum]: defaults to the empty string.
  /// - [installedBy]: defaults to the empty string.
  /// - [installedOn]: optional timestamp.
  /// - [executionTime]: milliseconds, default `0`.
  /// - [success]: default `true`; a failed row carries `false`.
  ///
  /// {@macro jetleaf_applied_migration}
  const AppliedMigration({
    required String version,
    String? description,
    MigrationType type = MigrationType.versioned,
    String checksum = '',
    String installedBy = '',
    DateTime? installedOn,
    int executionTime = 0,
    bool success = true,
  })  : _version = version,
        _description = description,
        _type = type,
        _checksum = checksum,
        _installedBy = installedBy,
        _installedOn = installedOn,
        _executionTime = executionTime,
        _success = success;

  /// Returns the history key (dotted version or repeatable description).
  ///
  /// ### Returns
  /// The value used to match this row against a supplied migration.
  String getVersion() => _version;

  /// Returns the human-readable description, if any.
  ///
  /// ### Returns
  /// The description, or `null`.
  String? getDescription() => _description;

  /// Returns the kind of migration that produced this row.
  ///
  /// ### Returns
  /// A [MigrationType].
  MigrationType getType() => _type;

  /// Returns the checksum recorded when the migration was applied.
  ///
  /// ### Returns
  /// The checksum text, compared against a freshly computed one to detect edits.
  String getChecksum() => _checksum;

  /// Returns the principal that applied the migration.
  ///
  /// ### Returns
  /// The recorded user, or an empty string when unknown.
  String getInstalledBy() => _installedBy;

  /// Returns the timestamp at which the migration was applied.
  ///
  /// ### Returns
  /// The timestamp, or `null` when the store did not record one.
  DateTime? getInstalledOn() => _installedOn;

  /// Returns the execution time in milliseconds.
  ///
  /// ### Returns
  /// The recorded duration, or `0`.
  int getExecutionTime() => _executionTime;

  /// Returns `true` if the execution completed successfully.
  ///
  /// ### Returns
  /// The recorded success flag.
  bool isSuccess() => _success;

  @override
  List<Object?> equalizedProperties() => [
    _version,
    _description,
    _type,
    _checksum,
    _installedBy,
    _installedOn,
    _executionTime,
    _success,
  ];

  @override
  String toString() => 'AppliedMigration($_version, $_type, success: $_success)';
}

/// {@template jetleaf_migration_info}
/// A combined view of a supplied [Migration] and its history record, if any.
///
/// Produced by the resolver and reported by `info` and validation. It pairs
/// the definition with the [MigrationState] the engine computed for it.
/// {@endtemplate}
final class MigrationInfo with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationInfo].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationInfo> CLASS = Class<MigrationInfo>(null, PackageNames.DATA);

  /// The migration definition.
  final Migration _migration;

  /// The resolved state.
  final MigrationState _state;

  /// The matching history row, if one exists.
  final AppliedMigration? _applied;

  /// Creates a migration view.
  ///
  /// ### Parameters
  /// - [migration]: the definition.
  /// - [state]: its resolved state.
  /// - [applied]: the matching history row, when present.
  ///
  /// {@macro jetleaf_migration_info}
  const MigrationInfo({
    required Migration migration,
    required MigrationState state,
    AppliedMigration? applied,
  })  : _migration = migration,
        _state = state,
        _applied = applied;

  /// Returns the migration definition.
  ///
  /// ### Returns
  /// The source definition whose state was resolved. Pair it with [getState]
  /// and [getApplied].
  Migration getMigration() => _migration;

  /// Returns the resolved state.
  ///
  /// ### Returns
  /// A [MigrationState] such as `pending` or `applied`, computed by the
  /// resolver from the definition and the matching history row.
  MigrationState getState() => _state;

  /// Returns the history row backing this migration, if any.
  ///
  /// ### Returns
  /// The matching [AppliedMigration], or `null` for a migration that has never
  /// run.
  AppliedMigration? getApplied() => _applied;

  @override
  List<Object?> equalizedProperties() => [_migration, _state, _applied];
}

/// {@template jetleaf_migration_result}
/// An immutable summary of an engine operation.
///
/// The strategy returns it, and the initializer publishes it in a completed
/// event. Which lists are populated depends on the [MigrationMode]: a migrate
/// fills [getApplied], an undo fills [getReverted], and info fills [getInfos].
/// {@endtemplate}
final class MigrationResult with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationResult].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<MigrationResult> CLASS = Class<MigrationResult>(null, PackageNames.DATA);

  /// The operation that produced the result.
  final MigrationMode _mode;

  /// History rows written by the operation.
  final List<AppliedMigration> _applied;

  /// History rows removed by an undo.
  final List<AppliedMigration> _reverted;

  /// Migration states observed by an info or validation run.
  final List<MigrationInfo> _infos;

  /// Total execution time in milliseconds.
  final int _executionTime;

  /// Whether the operation completed without error.
  final bool _success;

  /// Creates a result.
  ///
  /// ### Parameters
  /// - [mode]: the operation performed.
  /// - [applied]: rows written; defaults to empty.
  /// - [reverted]: rows removed by an undo; defaults to empty.
  /// - [infos]: observed states; defaults to empty.
  /// - [executionTime]: milliseconds, default `0`.
  /// - [success]: default `true`.
  ///
  /// {@macro jetleaf_migration_result}
  const MigrationResult({
    required MigrationMode mode,
    List<AppliedMigration> applied = const [],
    List<AppliedMigration> reverted = const [],
    List<MigrationInfo> infos = const [],
    int executionTime = 0,
    bool success = true,
  })  : _mode = mode,
        _applied = applied,
        _reverted = reverted,
        _infos = infos,
        _executionTime = executionTime,
        _success = success;

  /// Returns the operation that produced this result.
  ///
  /// ### Returns
  /// The [MigrationMode] that produced this result. It tells you which of the
  /// lists ([getApplied], [getReverted], [getInfos]) is populated.
  MigrationMode getMode() => _mode;

  /// Returns the history rows written by this operation.
  ///
  /// ### Returns
  /// The applied rows, empty for operations that write nothing.
  List<AppliedMigration> getApplied() => _applied;

  /// Returns the history rows removed by an undo operation.
  ///
  /// ### Returns
  /// The reverted rows, empty unless the mode was `undo`.
  List<AppliedMigration> getReverted() => _reverted;

  /// Returns the migration states observed by an info operation.
  ///
  /// ### Returns
  /// The reported views, empty for modes that do not inspect state.
  List<MigrationInfo> getInfos() => _infos;

  /// Returns the total execution time in milliseconds.
  ///
  /// ### Returns
  /// The recorded duration in milliseconds, spanning the whole operation.
  int getExecutionTime() => _executionTime;

  /// Returns `true` if the operation completed without error.
  ///
  /// ### Returns
  /// The success flag. When `false`, the operation aborted with an error (see
  /// the thrown `MigrationException`).
  bool isSuccess() => _success;

  @override
  List<Object?> equalizedProperties() => [
    _mode,
    _applied,
    _reverted,
    _infos,
    _executionTime,
    _success,
  ];
}
