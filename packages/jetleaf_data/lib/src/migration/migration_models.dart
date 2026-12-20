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

import 'migration.dart';

/// {@template jetleaf_migration_type}
/// Classifies a migration according to the role it plays in the schema
/// history.
/// {@endtemplate}
enum MigrationType {
  /// A one-shot migration identified by an ascending version (`V1__init`).
  versioned,

  /// A migration re-applied whenever its checksum changes (`R__seed`).
  repeatable,

  /// A compensating migration that reverses a versioned migration (`U1__undo`).
  undo,

  /// A synthetic history row that marks a database as already migrated up to a
  /// given version.
  baseline;

  /// Parses [value] (case-insensitive) into a [MigrationType].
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
/// Lifecycle state of a migration relative to the current schema history.
/// {@endtemplate}
enum MigrationState {
  /// Known to the application but not present in the history table.
  pending,

  /// Successfully applied and matching its recorded checksum.
  applied,

  /// Applied in the past but no longer supplied by any migration source.
  missing,

  /// Known to the application but its version is newer than the newest
  /// applied version while out-of-order execution is disabled.
  future,

  /// Applied with a checksum that no longer matches the current definition.
  changed,

  /// Present in the history table with a failed execution marker.
  failed,

  /// Present in the history as a baseline marker.
  baseline,

  /// Excluded by target/cherry-pick filtering.
  ignored;

  /// Returns `true` for states that need no further action.
  bool isResolved() =>
      this == MigrationState.applied ||
      this == MigrationState.baseline ||
      this == MigrationState.ignored;
}

/// {@template jetleaf_migration_mode}
/// Selects the operation performed by the migration engine during startup or
/// an explicit invocation.
/// {@endtemplate}
enum MigrationMode {
  /// Apply all pending migrations.
  migrate,

  /// Verify that applied migrations match the supplied definitions.
  validate,

  /// Print the state of every known migration without changing anything.
  info,

  /// Mark the database as already migrated up to a baseline version.
  baseline,

  /// Remove failed entries and realign recorded checksums.
  repair,

  /// Drop every object managed by the migration engine.
  clean,

  /// Reverse applied versioned migrations in descending order.
  undo,

  /// Generate a migration from the difference between entities and the last
  /// recorded schema snapshot, then apply it.
  generate,

  /// Do nothing.
  none;

  /// Parses [value] (case-insensitive) into a [MigrationMode].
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
      _ => throw MigrationException(
          'Unsupported jetleaf.data.migration.mode value "$value"',
        ),
    };
  }
}

/// {@template jetleaf_applied_migration}
/// Immutable snapshot of one row of the schema history.
///
/// For versioned migrations [version] is the canonical dotted version
/// (`'2.1'`). For repeatable migrations it is the migration description, since
/// repeatable migrations are identified by name rather than version.
/// {@endtemplate}
final class AppliedMigration with EqualsAndHashCode {
  /// Reflective [Class] handle for [AppliedMigration].
  static final Class<AppliedMigration> CLASS = Class<AppliedMigration>(null, PackageNames.DATA);

  final String _version;
  final String? _description;
  final MigrationType _type;
  final String _checksum;
  final String _installedBy;
  final DateTime? _installedOn;
  final int _executionTime;
  final bool _success;

  /// {@macro jetleaf_applied_migration}
  const AppliedMigration({
    required String version,
    String? description,
    this._type = MigrationType.versioned,
    String checksum = '',
    String installedBy = '',
    DateTime? installedOn,
    int executionTime = 0,
    bool success = true,
  })  : _version = version,
        _description = description,
        _checksum = checksum,
        _installedBy = installedBy,
        _installedOn = installedOn,
        _executionTime = executionTime,
        _success = success;

  /// Returns the history key (dotted version or repeatable description).
  String getVersion() => _version;

  /// Returns the human-readable description, if any.
  String? getDescription() => _description;

  /// Returns the kind of migration that produced this row.
  MigrationType getType() => _type;

  /// Returns the checksum recorded when the migration was applied.
  String getChecksum() => _checksum;

  /// Returns the principal that applied the migration.
  String getInstalledBy() => _installedBy;

  /// Returns the timestamp at which the migration was applied.
  DateTime? getInstalledOn() => _installedOn;

  /// Returns the execution time in milliseconds.
  int getExecutionTime() => _executionTime;

  /// Returns `true` if the execution completed successfully.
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
/// Combined view of a supplied [Migration] and its history record, if any.
/// {@endtemplate}
final class MigrationInfo with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationInfo].
  static final Class<MigrationInfo> CLASS = Class<MigrationInfo>(null, PackageNames.DATA);

  final Migration _migration;
  final MigrationState _state;
  final AppliedMigration? _applied;

  /// {@macro jetleaf_migration_info}
  const MigrationInfo({
    required Migration migration,
    required MigrationState state,
    AppliedMigration? applied,
  })  : _migration = migration,
        _state = state,
        _applied = applied;

  /// Returns the migration definition.
  Migration getMigration() => _migration;

  /// Returns the resolved state.
  MigrationState getState() => _state;

  /// Returns the history row backing this migration, if any.
  AppliedMigration? getApplied() => _applied;

  @override
  List<Object?> equalizedProperties() => [_migration, _state, _applied];
}

/// {@template jetleaf_migration_result}
/// Immutable summary of an engine operation.
/// {@endtemplate}
final class MigrationResult with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationResult].
  static final Class<MigrationResult> CLASS = Class<MigrationResult>(null, PackageNames.DATA);

  final MigrationMode _mode;
  final List<AppliedMigration> _applied;
  final List<AppliedMigration> _reverted;
  final List<MigrationInfo> _infos;
  final int _executionTime;
  final bool _success;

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
  MigrationMode getMode() => _mode;

  /// Returns the history rows written by this operation.
  List<AppliedMigration> getApplied() => _applied;

  /// Returns the history rows removed by an undo operation.
  List<AppliedMigration> getReverted() => _reverted;

  /// Returns the migration states observed by an info operation.
  List<MigrationInfo> getInfos() => _infos;

  /// Returns the total execution time in milliseconds.
  int getExecutionTime() => _executionTime;

  /// Returns `true` if the operation completed without error.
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
