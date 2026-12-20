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
import '../checksum/migration_checksum.dart';
import '../core/migration.dart';
import '../core/migration_models.dart';
import '../configuration/migration_properties.dart';
import '../core/migration_version.dart';
import '../helpers/migration_ignore_pattern.dart';
import '../helpers/migration_version_support.dart';

/// {@template jetleaf_migration_validator}
/// Validates the schema history against the supplied migrations: checksums,
/// missing/future rows, failed rows, and out-of-order pending migrations.
/// {@endtemplate}
abstract interface class MigrationValidator {
  /// Reflective [Class] handle for [MigrationValidator].
  static final Class<MigrationValidator> CLASS = Class<MigrationValidator>(null, PackageNames.DATA);

  /// Returns the validation errors, or an empty list when the history is
  /// consistent.
  List<String> validate(List<Migration> available, List<AppliedMigration> applied);

  /// Throws [MigrationException] when [validate] reports errors.
  void validateOrThrow(List<Migration> available, List<AppliedMigration> applied);
}

/// {@template jetleaf_default_migration_validator}
/// Default [MigrationValidator].
/// {@endtemplate}
final class DefaultMigrationValidator implements MigrationValidator {
  /// Reflective [Class] handle for [DefaultMigrationValidator].
  static final Class<DefaultMigrationValidator> CLASS = Class<DefaultMigrationValidator>(null, PackageNames.DATA);
  final MigrationChecksum _checksum;
  final MigrationProperties _properties;
  final MigrationVersionSupport _versions;

  /// {@macro jetleaf_default_migration_validator}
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
