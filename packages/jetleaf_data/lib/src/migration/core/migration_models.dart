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

import '../../exception/migration_exception.dart';
import './migration.dart';

/// {@template jetleaf_data_migration_core_migration_models_migration_type}
/// Classifies a migration by the role it plays in the schema history.
///
/// The type comes from the file-name prefix (versioned, repeatable, undo) or
/// is assigned when a baseline row is written. It is stored on every history
/// row and drives how the resolver and engine treat the migration.
///
/// ### See Also
/// - [MigrationState]
/// - [AppliedMigration]
/// - [MigrationType.parse]
/// {@endtemplate}
enum MigrationType {
  /// {@template jetleaf_data_migration_core_migration_models_migration_type_versioned}
  /// A one-shot migration identified by an ascending version (`V1__init`).
  ///
  /// It runs once; later runs see it as applied unless its checksum changed.
  /// This is the default kind of a migration and the one the naming strategy
  /// assigns to files with the versioned prefix.
  /// {@endtemplate}
  versioned,

  /// {@template jetleaf_data_migration_core_migration_models_migration_type_repeatable}
  /// A migration re-applied whenever its checksum changes (`R__seed`).
  ///
  /// It has no version: it is identified by its description and runs again
  /// when its content changes. Use it for seeds, views and other objects that
  /// should always match their script.
  /// {@endtemplate}
  repeatable,

  /// {@template jetleaf_data_migration_core_migration_models_migration_type_undo}
  /// A compensating migration that reverses a versioned migration (`U1__undo`).
  ///
  /// It is applied by the `undo` mode, in descending version order. Its id is
  /// namespaced with `U` so it never collides with the forward migration.
  /// {@endtemplate}
  undo,

  /// {@template jetleaf_data_migration_core_migration_models_migration_type_baseline}
  /// A synthetic history row that marks a database as already migrated up to a
  /// given version.
  ///
  /// It has no script; it exists only to suppress earlier migrations. Its id is
  /// namespaced with `B`.
  /// {@endtemplate}
  baseline;

  /// {@template jetleaf_data_migration_core_migration_models_migration_type_parse}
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
  ///
  /// ### Example
  /// ```dart
  /// MigrationType.parse('V'); // MigrationType.versioned
  /// MigrationType.parse('repeatable'); // MigrationType.repeatable
  /// ```
  /// {@endtemplate}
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

/// {@template jetleaf_data_migration_core_migration_models_migration_state}
/// The lifecycle state of a migration relative to the current schema history.
///
/// The resolver computes it for every supplied migration (and for history rows
/// with no supplied migration), and `info` and validation report it. It answers
/// the question "what, if anything, must still happen for this migration?".
///
/// ### See Also
/// - [MigrationInfo]
/// - [isResolved]
/// {@endtemplate}
enum MigrationState {
  /// {@template jetleaf_data_migration_core_migration_models_migration_state_pending}
  /// Known to the application but not present in the history table.
  ///
  /// The normal state of a migration that will run next.
  /// {@endtemplate}
  pending,

  /// {@template jetleaf_data_migration_core_migration_models_migration_state_applied}
  /// Successfully applied and matching its recorded checksum.
  ///
  /// The migration is up to date and needs no action.
  /// {@endtemplate}
  applied,

  /// {@template jetleaf_data_migration_core_migration_models_migration_state_missing}
  /// Applied in the past but no longer supplied by any migration source.
  ///
  /// Reported during validation unless missing migrations are ignored. It
  /// usually means a script was deleted or renamed.
  /// {@endtemplate}
  missing,

  /// {@template jetleaf_data_migration_core_migration_models_migration_state_future}
  /// Known to the application but its version is newer than the newest
  /// applied version while out-of-order execution is disabled.
  ///
  /// It waits until the history advances, or until `outOfOrder` is enabled.
  /// {@endtemplate}
  future,

  /// {@template jetleaf_data_migration_core_migration_models_migration_state_changed}
  /// Applied with a checksum that no longer matches the current definition.
  ///
  /// It means the migration was edited after it ran; validation fails on it.
  /// Repair can realign the recorded checksum, or the edit can be reverted.
  /// {@endtemplate}
  changed,

  /// {@template jetleaf_data_migration_core_migration_models_migration_state_failed}
  /// Present in the history table with a failed execution marker.
  ///
  /// A `repair` removes the entry so the migration can run again.
  /// {@endtemplate}
  failed,

  /// {@template jetleaf_data_migration_core_migration_models_migration_state_baseline}
  /// Present in the history as a baseline marker.
  ///
  /// The row was written by a baseline operation rather than by running a
  /// script.
  /// {@endtemplate}
  baseline,

  /// {@template jetleaf_data_migration_core_migration_models_migration_state_ignored}
  /// Excluded by target/cherry-pick filtering.
  ///
  /// It is known but deliberately not considered for this run.
  /// {@endtemplate}
  ignored;

  /// {@template jetleaf_data_migration_core_migration_models_migration_state_is_resolved}
  /// Returns `true` for states that need no further action.
  ///
  /// Use it to filter a list of [MigrationInfo] down to the migrations that
  /// require attention, without listing every terminal state yourself.
  ///
  /// ### Returns
  /// `true` for [applied], [baseline] and [ignored]; `false` for the states that
  /// need attention ([pending], [missing], [future], [changed], [failed]).
  /// {@endtemplate}
  bool isResolved() =>
    this == MigrationState.applied ||
    this == MigrationState.baseline ||
    this == MigrationState.ignored;
}

/// {@template jetleaf_data_migration_core_migration_models_migration_mode}
/// The operation the migration engine performs at startup or on invocation.
///
/// Configured through `jetleaf.data.migration.mode`, dispatched by the
/// migration strategy. [none] disables the run entirely. The mode also decides
/// which lists of a [MigrationResult] are populated.
///
/// ### See Also
/// - [MigrationResult]
/// - [MigrationMode.parse]
/// {@endtemplate}
enum MigrationMode {
  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_migrate}
  /// Apply all pending migrations.
  ///
  /// The normal mode: resolve, validate (when enabled), and execute each
  /// pending migration.
  /// {@endtemplate}
  migrate,

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_validate}
  /// Verify that applied migrations match the supplied definitions.
  ///
  /// Reports checksum mismatches, missing and future migrations without
  /// changing anything.
  /// {@endtemplate}
  validate,

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_info}
  /// Print the state of every known migration without changing anything.
  ///
  /// The result carries a [MigrationInfo] per migration.
  /// {@endtemplate}
  info,

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_baseline}
  /// Mark the database as already migrated up to a baseline version.
  ///
  /// It writes one baseline row so earlier migrations are treated as applied.
  /// The version and description come from the migration properties.
  /// {@endtemplate}
  baseline,

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_repair}
  /// Remove failed entries and realign recorded checksums.
  ///
  /// Use it after a failed run or an intentional edit of an applied migration.
  /// {@endtemplate}
  repair,

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_clean}
  /// Drop every object managed by the migration engine.
  ///
  /// Guarded by `cleanDisabled`, which defaults to true. It is destructive.
  /// {@endtemplate}
  clean,

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_undo}
  /// Reverse applied versioned migrations in descending order.
  ///
  /// It calls [Migration.down] for each applied migration, newest first.
  /// {@endtemplate}
  undo,

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_generate}
  /// Generate a migration from the difference between entities and the last
  /// recorded schema snapshot, then apply it.
  ///
  /// The initializer may switch to this mode when the legacy `ddl-auto` key
  /// requests generation.
  /// {@endtemplate}
  generate,

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_none}
  /// Do nothing.
  ///
  /// The initializer skips the run, as if the subsystem were disabled.
  /// {@endtemplate}
  none;

  /// {@template jetleaf_data_migration_core_migration_models_migration_mode_parse}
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
  ///
  /// ### Example
  /// ```dart
  /// MigrationMode.parse('MIGRATE'); // MigrationMode.migrate
  /// MigrationMode.parse('off'); // MigrationMode.none
  /// ```
  /// {@endtemplate}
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

/// {@template jetleaf_data_migration_core_migration_models_applied_migration}
/// An immutable snapshot of one row of the schema history.
///
/// It is the record model the history repositories read and write, and the
/// element type of [MigrationResult]'s applied and reverted lists.
///
/// For versioned migrations [getVersion] is the canonical dotted version
/// (`'2.1'`). For repeatable migrations it is the migration description, since
/// repeatable migrations are identified by name rather than version.
///
/// Equality is structural: every field participates through
/// `equalizedProperties`, so two rows read from the store compare equal to the
/// rows written for them.
///
/// ### See Also
/// - [MigrationInfo]
/// - [MigrationResult]
/// {@endtemplate}
final class AppliedMigration with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_class}
  /// Reflective [Class] handle for [AppliedMigration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [AppliedMigration]
  /// {@endtemplate}
  static final Class<AppliedMigration> CLASS = Class<AppliedMigration>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_version}
  /// The history key: a dotted version or a repeatable description.
  ///
  /// For repeatable migrations it is the description, because they have no
  /// version. It is the field the resolver matches a supplied migration
  /// against.
  ///
  /// ### See Also
  /// - [getVersion]
  /// {@endtemplate}
  final String _version;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_description}
  /// The human-readable description, if any.
  ///
  /// Repeatable migrations use it as their identity; versioned rows may leave
  /// it null.
  ///
  /// ### See Also
  /// - [getDescription]
  /// {@endtemplate}
  final String? _description;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_type}
  /// The kind of migration that produced the row.
  ///
  /// It decides how the resolver and the engine treat the row.
  ///
  /// ### See Also
  /// - [MigrationType]
  /// - [getType]
  /// {@endtemplate}
  final MigrationType _type;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_checksum}
  /// The checksum recorded when the migration was applied.
  ///
  /// It is compared with a freshly computed checksum to detect edits made
  /// after the migration ran.
  ///
  /// ### See Also
  /// - [getChecksum]
  /// {@endtemplate}
  final String _checksum;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_installed_by}
  /// The principal that applied the migration.
  ///
  /// Empty when the store did not record it.
  ///
  /// ### See Also
  /// - [getInstalledBy]
  /// {@endtemplate}
  final String _installedBy;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_installed_on}
  /// When the migration was applied, if recorded.
  ///
  /// Null when the store did not record it.
  ///
  /// ### See Also
  /// - [getInstalledOn]
  /// {@endtemplate}
  final DateTime? _installedOn;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_execution_time}
  /// Execution time in milliseconds.
  ///
  /// Recorded by the engine for reporting; it is not used for decisions.
  ///
  /// ### See Also
  /// - [getExecutionTime]
  /// {@endtemplate}
  final int _executionTime;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_success}
  /// Whether the execution completed successfully.
  ///
  /// A failed row blocks the migration until it is repaired.
  ///
  /// ### See Also
  /// - [isSuccess]
  /// {@endtemplate}
  final bool _success;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_constructor}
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
  /// ### Example
  /// ```dart
  /// const row = AppliedMigration(
  ///   version: '1',
  ///   description: 'init',
  ///   checksum: 'abc',
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [AppliedMigration]
  /// {@endtemplate}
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

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_get_version}
  /// Returns the history key (dotted version or repeatable description).
  ///
  /// ### Returns
  /// The value used to match this row against a supplied migration.
  /// {@endtemplate}
  String getVersion() => _version;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_get_description}
  /// Returns the human-readable description, if any.
  ///
  /// ### Returns
  /// The description, or `null`.
  /// {@endtemplate}
  String? getDescription() => _description;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_get_type}
  /// Returns the kind of migration that produced this row.
  ///
  /// ### Returns
  /// A [MigrationType].
  /// {@endtemplate}
  MigrationType getType() => _type;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_get_checksum}
  /// Returns the checksum recorded when the migration was applied.
  ///
  /// ### Returns
  /// The checksum text, compared against a freshly computed one to detect
  /// edits.
  /// {@endtemplate}
  String getChecksum() => _checksum;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_get_installed_by}
  /// Returns the principal that applied the migration.
  ///
  /// ### Returns
  /// The recorded user, or an empty string when unknown.
  /// {@endtemplate}
  String getInstalledBy() => _installedBy;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_get_installed_on}
  /// Returns the timestamp at which the migration was applied.
  ///
  /// ### Returns
  /// The timestamp, or `null` when the store did not record one.
  /// {@endtemplate}
  DateTime? getInstalledOn() => _installedOn;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_get_execution_time}
  /// Returns the execution time in milliseconds.
  ///
  /// ### Returns
  /// The recorded duration, or `0`.
  /// {@endtemplate}
  int getExecutionTime() => _executionTime;

  /// {@template jetleaf_data_migration_core_migration_models_applied_migration_is_success}
  /// Returns `true` if the execution completed successfully.
  ///
  /// ### Returns
  /// The recorded success flag.
  /// {@endtemplate}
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
}

/// {@template jetleaf_data_migration_core_migration_models_migration_info}
/// A combined view of a supplied [Migration] and its history record, if any.
///
/// Produced by the resolver and reported by `info` and validation. It pairs
/// the definition with the [MigrationState] the engine computed for it, so a
/// caller can inspect one migration's definition, state and history row
/// together.
///
/// ### See Also
/// - [MigrationState]
/// - [AppliedMigration]
/// {@endtemplate}
final class MigrationInfo with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_core_migration_models_migration_info_class}
  /// Reflective [Class] handle for [MigrationInfo].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [MigrationInfo]
  /// {@endtemplate}
  static final Class<MigrationInfo> CLASS = Class<MigrationInfo>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_models_migration_info_migration}
  /// The migration definition.
  ///
  /// It is the supplied migration whose state was resolved, not the history
  /// row.
  ///
  /// ### See Also
  /// - [getMigration]
  /// {@endtemplate}
  final Migration _migration;

  /// {@template jetleaf_data_migration_core_migration_models_migration_info_state}
  /// The resolved state.
  ///
  /// It is computed by the resolver from the definition and the matching
  /// history row.
  ///
  /// ### See Also
  /// - [MigrationState]
  /// - [getState]
  /// {@endtemplate}
  final MigrationState _state;

  /// {@template jetleaf_data_migration_core_migration_models_migration_info_applied}
  /// The matching history row, if one exists.
  ///
  /// It is `null` for a migration that has never run.
  ///
  /// ### See Also
  /// - [getApplied]
  /// {@endtemplate}
  final AppliedMigration? _applied;

  /// {@template jetleaf_data_migration_core_migration_models_migration_info_constructor}
  /// Creates a migration view.
  ///
  /// ### Parameters
  /// - [migration]: the definition.
  /// - [state]: its resolved state.
  /// - [applied]: the matching history row, when present.
  ///
  /// ### See Also
  /// - [MigrationInfo]
  /// {@endtemplate}
  const MigrationInfo({
    required Migration migration,
    required MigrationState state,
    AppliedMigration? applied,
  })  : _migration = migration,
        _state = state,
        _applied = applied;

  /// {@template jetleaf_data_migration_core_migration_models_migration_info_get_migration}
  /// Returns the migration definition.
  ///
  /// ### Returns
  /// The source definition whose state was resolved. Pair it with [getState]
  /// and [getApplied].
  /// {@endtemplate}
  Migration getMigration() => _migration;

  /// {@template jetleaf_data_migration_core_migration_models_migration_info_get_state}
  /// Returns the resolved state.
  ///
  /// ### Returns
  /// A [MigrationState] such as `pending` or `applied`, computed by the
  /// resolver from the definition and the matching history row.
  /// {@endtemplate}
  MigrationState getState() => _state;

  /// {@template jetleaf_data_migration_core_migration_models_migration_info_get_applied}
  /// Returns the history row backing this migration, if any.
  ///
  /// ### Returns
  /// The matching [AppliedMigration], or `null` for a migration that has never
  /// run.
  /// {@endtemplate}
  AppliedMigration? getApplied() => _applied;

  @override
  List<Object?> equalizedProperties() => [_migration, _state, _applied];
}

/// {@template jetleaf_data_migration_core_migration_models_migration_result}
/// An immutable summary of an engine operation.
///
/// The strategy returns it, and the initializer publishes it in a completed
/// event. Which lists are populated depends on the [MigrationMode]: a migrate
/// fills [getApplied], an undo fills [getReverted], and info fills [getInfos].
///
/// ### See Also
/// - [MigrationMode]
/// - [MigrationInfo]
/// - [AppliedMigration]
/// {@endtemplate}
final class MigrationResult with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_core_migration_models_migration_result_class}
  /// Reflective [Class] handle for [MigrationResult].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()` comparisons
  /// and lookups work without mirrors.
  ///
  /// ### See Also
  /// - [MigrationResult]
  /// {@endtemplate}
  static final Class<MigrationResult> CLASS = Class<MigrationResult>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_mode}
  /// The operation that produced the result.
  ///
  /// It tells you which of the lists is populated.
  ///
  /// ### See Also
  /// - [getMode]
  /// {@endtemplate}
  final MigrationMode _mode;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_applied}
  /// History rows written by the operation.
  ///
  /// ### See Also
  /// - [getApplied]
  /// {@endtemplate}
  final List<AppliedMigration> _applied;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_reverted}
  /// History rows removed by an undo.
  ///
  /// ### See Also
  /// - [getReverted]
  /// {@endtemplate}
  final List<AppliedMigration> _reverted;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_infos}
  /// Migration states observed by an info or validation run.
  ///
  /// ### See Also
  /// - [getInfos]
  /// {@endtemplate}
  final List<MigrationInfo> _infos;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_execution_time}
  /// Total execution time in milliseconds.
  ///
  /// ### See Also
  /// - [getExecutionTime]
  /// {@endtemplate}
  final int _executionTime;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_success}
  /// Whether the operation completed without error.
  ///
  /// ### See Also
  /// - [isSuccess]
  /// {@endtemplate}
  final bool _success;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_constructor}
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
  /// ### See Also
  /// - [MigrationResult]
  /// {@endtemplate}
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

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_get_mode}
  /// Returns the operation that produced this result.
  ///
  /// ### Returns
  /// The [MigrationMode] that produced this result. It tells you which of the
  /// lists ([getApplied], [getReverted], [getInfos]) is populated.
  /// {@endtemplate}
  MigrationMode getMode() => _mode;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_get_applied}
  /// Returns the history rows written by this operation.
  ///
  /// ### Returns
  /// The applied rows, empty for operations that write nothing.
  /// {@endtemplate}
  List<AppliedMigration> getApplied() => _applied;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_get_reverted}
  /// Returns the history rows removed by an undo operation.
  ///
  /// ### Returns
  /// The reverted rows, empty unless the mode was `undo`.
  /// {@endtemplate}
  List<AppliedMigration> getReverted() => _reverted;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_get_infos}
  /// Returns the migration states observed by an info operation.
  ///
  /// ### Returns
  /// The reported views, empty for modes that do not inspect state.
  /// {@endtemplate}
  List<MigrationInfo> getInfos() => _infos;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_get_execution_time}
  /// Returns the total execution time in milliseconds.
  ///
  /// ### Returns
  /// The recorded duration in milliseconds, spanning the whole operation.
  /// {@endtemplate}
  int getExecutionTime() => _executionTime;

  /// {@template jetleaf_data_migration_core_migration_models_migration_result_is_success}
  /// Returns `true` if the operation completed without error.
  ///
  /// ### Returns
  /// The success flag. When `false`, the operation aborted with an error (see
  /// the thrown `MigrationException`).
  /// {@endtemplate}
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