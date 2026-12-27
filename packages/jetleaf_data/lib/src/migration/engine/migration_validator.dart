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
import '../checksum/migration_checksum.dart';
import '../core/migration.dart';
import '../core/migration_models.dart';
import '../configuration/migration_properties.dart';
import '../core/migration_version.dart';
import '../helpers/migration_ignore_pattern.dart';
import '../helpers/migration_version_support.dart';

/// {@template jetleaf_data_migration_engine_migration_validator_migration_validator_type}
/// Validates the schema history against the supplied migrations: checksums,
/// missing/future rows, failed rows, and out-of-order pending migrations.
///
/// Validation compares what the history table says was applied with what the
/// migration sources currently supply. It reports drift instead of changing
/// anything: a row whose checksum no longer matches, a row with no matching
/// script, a script older than the newest applied version, or a row left
/// behind by a failed run. The engine runs it before migrating when
/// `validateOnMigrate` is enabled, and the `validate` mode reports the same
/// findings without applying anything.
///
/// Two entry points share one check: [validate] returns the messages, and
/// [validateOrThrow] turns them into an exception. The default implementation
/// is [DefaultMigrationValidator], which honors the configured ignore
/// patterns and the missing/future/out-of-order switches.
///
/// ### Contract and invariants
/// - Validation is read-only: it never writes to the history or the schema.
/// - Each element of the returned list is one human-readable problem; an empty
///   list means the history is consistent with the supplied migrations.
/// - A migration is matched to a history row by its history key
///   ([Migration.getId]).
/// - Rows of type [MigrationType.baseline], and rows at or below the baseline
///   version, are not checked.
///
/// ### See Also
/// - [AppliedMigration] for the history rows.
/// - [MigrationState] for the states a row can be classified into.
/// - [MigrationProperties] for the ignore and tolerance switches.
/// {@endtemplate}
abstract interface class MigrationValidator {
  /// {@template jetleaf_data_migration_engine_migration_validator_migration_validator_class}
  /// Reflective [Class] handle for [MigrationValidator].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<MigrationValidator> CLASS = Class<MigrationValidator>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_engine_migration_validator_migration_validator_validate}
  /// Compares [applied] history rows with [available] migration definitions
  /// and returns one message per inconsistency.
  ///
  /// ### Parameters
  /// - [available]: every migration the sources currently supply. Each is
  ///   matched to a row by its history key ([Migration.getId]).
  /// - [applied]: the rows read from the schema history, in any order.
  ///
  /// ### Returns
  /// A list of error messages, empty when the history is consistent. Each
  /// message names the offending version and what is wrong with it.
  ///
  /// ### Behavior
  /// The default implementation classifies every applied row, skipping
  /// baselines and rows at or below the baseline version:
  ///
  /// | State | Condition | Reported unless |
  /// | --- | --- | --- |
  /// | `failed` | The row's success flag is false | Always reported |
  /// | `changed` | The checksum differs from the current one | The migration is repeatable |
  /// | `missing` | No supplied migration has the row's key | `ignoreMissingMigrations` |
  /// | `future` | The row is newer than every supplied migration | `ignoreFutureMigrations` |
  ///
  /// Entries matching `ignoreMigrationPatterns` are skipped before reporting.
  /// Finally, when `outOfOrder` is disabled, every unapplied versioned
  /// migration older than the newest applied one is reported as out of order.
  ///
  /// ### See Also
  /// - [validateOrThrow] for the same check as an exception.
  /// - [MigrationIgnorePattern] for the pattern syntax.
  /// {@endtemplate}
  List<String> validate(List<Migration> available, List<AppliedMigration> applied);

  /// {@template jetleaf_data_migration_engine_migration_validator_migration_validator_validate_or_throw}
  /// Runs [validate] and throws when it reports at least one problem.
  ///
  /// ### Parameters
  /// - [available]: every migration the sources currently supply.
  /// - [applied]: the rows read from the schema history.
  ///
  /// ### Throws
  /// [MigrationException] whose message lists every error returned by
  /// [validate], one per line, when that list is not empty. The method returns
  /// normally when the history is consistent.
  ///
  /// ### See Also
  /// - [validate] for the messages it throws on.
  /// {@endtemplate}
  void validateOrThrow(List<Migration> available, List<AppliedMigration> applied);
}

/// {@template jetleaf_data_migration_engine_migration_validator_default_migration_validator_type}
/// The default [MigrationValidator].
///
/// It classifies each history row against the supplied migrations using the
/// checksum strategy, the migration properties and the version helper injected
/// into it. Rows are skipped when they are baselines, when they are at or below
/// the baseline version, or when they match an ignore pattern; the remaining
/// ones are reported for a failed run, a checksum mismatch, a missing script or
/// a future version. When out-of-order execution is disabled, it also reports
/// pending migrations whose version is below the newest applied one.
///
/// ### See Also
/// - [MigrationValidator] for the contract it implements.
/// - [MigrationIgnorePattern] for the syntax of ignored states.
/// {@endtemplate}
final class DefaultMigrationValidator implements MigrationValidator {
  /// {@template jetleaf_data_migration_engine_migration_validator_default_migration_validator_class}
  /// Reflective [Class] handle for [DefaultMigrationValidator].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DefaultMigrationValidator> CLASS = Class<DefaultMigrationValidator>(null, PackageNames.DATA);
  /// {@template jetleaf_data_migration_engine_migration_validator_default_migration_validator_checksum}
  /// The checksum strategy used to fingerprint migrations.
  ///
  /// A row is reported as changed when its recorded checksum differs from
  /// [MigrationChecksum.compute] of the matching migration. Repeatable
  /// migrations are exempt because they are expected to change.
  /// {@endtemplate}
  final MigrationChecksum _checksum;
  /// {@template jetleaf_data_migration_engine_migration_validator_default_migration_validator_properties}
  /// The migration configuration read during validation.
  ///
  /// It supplies the ignore patterns and the `ignoreMissingMigrations`,
  /// `ignoreFutureMigrations` and `outOfOrder` switches that decide which
  /// findings are reported.
  /// {@endtemplate}
  final MigrationProperties _properties;
  /// {@template jetleaf_data_migration_engine_migration_validator_default_migration_validator_versions}
  /// The version helper used to locate the baseline and the highest applied
  /// and available versions.
  ///
  /// It parses migration identities into comparable versions, so the validator
  /// can skip rows at or below the baseline and decide whether an applied row is
  /// newer than every supplied migration. The constructor defaults it to a
  /// stateless `const MigrationVersionSupport()`, and it is never null.
  /// {@endtemplate}
  final MigrationVersionSupport _versions;

  /// {@template jetleaf_data_migration_engine_migration_validator_default_migration_validator_constructor}
  /// Creates a validator from its collaborators.
  ///
  /// ### Parameters
  /// - [checksum]: the checksum strategy; required.
  /// - [properties]: the migration configuration; required.
  /// - [versions]: the version helper; defaults to a stateless
  ///   [MigrationVersionSupport].
  ///
  /// {@macro jetleaf_data_migration_engine_migration_validator_default_migration_validator_type}
  /// {@endtemplate}
  const DefaultMigrationValidator({
    required MigrationChecksum checksum,
    required MigrationProperties properties,
    MigrationVersionSupport versions = const MigrationVersionSupport(),
  })  : _checksum = checksum,
        _properties = properties,
        _versions = versions;

  @override
  void validateOrThrow(List<Migration> available, List<AppliedMigration> applied) {
    final errors = validate(available, applied);
    if (errors.isNotEmpty) {
      throw MigrationException('Migration validation failed:\n- ${errors.join('\n- ')}');
    }
  }

  @override
  List<String> validate(List<Migration> available, List<AppliedMigration> applied) {
    final errors = <String>[];
    final availableById = {for (final migration in available) migration.getId(): migration};
    final appliedVersions = {for (final row in applied) row.getVersion()};
    final baseline = _versions.baselineOf(applied);
    final maxApplied = _versions.maxApplied(applied);
    final maxAvailable = _versions.maxAvailable(available);
    final ignorePatterns = MigrationIgnorePattern.parseAll(_properties.ignoreMigrationPatterns);

    bool isIgnored(MigrationType type, String version, String state) =>
        ignorePatterns.any((pattern) => pattern.matches(type, version, state));

    for (final row in applied) {
      if (row.getType() == MigrationType.baseline) continue;

      final version = MigrationVersion.tryParse(row.getVersion());
      if (baseline != null && version != null && version.compareTo(baseline) <= 0) {
        continue;
      }

      final migration = availableById[row.getVersion()];
      final isFuture = migration == null &&
          maxAvailable != null &&
          version != null &&
          version.compareTo(maxAvailable) > 0;

      final state = !row.isSuccess()
          ? 'failed'
          : migration == null
              ? (isFuture ? 'future' : 'missing')
              : (!migration.isRepeatable() && row.getChecksum() != _checksum.compute(migration))
                  ? 'changed'
                  : 'applied';

      if (isIgnored(row.getType(), row.getVersion(), state)) continue;

      if (!row.isSuccess()) {
        errors.add('Migration ${row.getVersion()} previously failed; run repair before migrating again');
        continue;
      }

      if (migration == null) {
        if (isFuture && _properties.ignoreFutureMigrations) continue;
        if (!isFuture && _properties.ignoreMissingMigrations) continue;
        errors.add(
          isFuture
              ? 'Applied migration ${row.getVersion()} is newer than every supplied migration'
              : 'Applied migration ${row.getVersion()} is missing from the supplied set',
        );
        continue;
      }

      if (state == 'changed') {
        errors.add(
          'Checksum mismatch for migration ${row.getVersion()} — it was applied and has since been modified',
        );
      }
    }

    if (maxApplied != null && !_properties.outOfOrder) {
      for (final migration in available) {
        if (migration.isRepeatable()) continue;
        if (appliedVersions.contains(migration.getId())) continue;
        if (migration.getVersion().compareTo(maxApplied) < 0) {
          if (isIgnored(migration.getType(), migration.getId(), 'pending')) continue;
          errors.add(
            'Out-of-order migration ${migration.getId()} is older than the latest applied version ${maxApplied.getValue()}',
          );
        }
      }
    }

    return errors;
  }
}