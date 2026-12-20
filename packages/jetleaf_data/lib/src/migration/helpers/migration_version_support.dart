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

import '../core/migration.dart';
import '../core/migration_models.dart';
import '../core/migration_version.dart';

/// {@template jetleaf_migration_version_support}
/// Version arithmetic shared by the engine services: baseline lookup, highest
/// applied/available versions, and allocation of the next version.
/// {@endtemplate}
final class MigrationVersionSupport with EqualsAndHashCode {
  /// Reflective [Class] handle for [MigrationVersionSupport].
  static final Class<MigrationVersionSupport> CLASS =
      Class<MigrationVersionSupport>(null, PackageNames.DATA);

  /// {@macro jetleaf_migration_version_support}
  const MigrationVersionSupport();

  /// Returns the version recorded by the latest baseline row, if any.
  MigrationVersion? baselineOf(List<AppliedMigration> applied) {
    for (final row in applied) {
      if (row.getType() == MigrationType.baseline) {
        return MigrationVersion.tryParse(row.getVersion());
      }
    }
    return null;
  }

  /// Returns the highest applied versioned version, ignoring repeatables and
  /// baselines.
  MigrationVersion? maxApplied(List<AppliedMigration> applied) {
    MigrationVersion? max;
    for (final row in applied) {
      if (row.getType() == MigrationType.baseline || row.getType() == MigrationType.repeatable) {
        continue;
      }
      final version = MigrationVersion.tryParse(row.getVersion());
      if (version == null) continue;
      if (max == null || version.compareTo(max) > 0) max = version;
    }
    return max;
  }

  /// Returns the highest supplied versioned version.
  MigrationVersion? maxAvailable(List<Migration> available) {
    MigrationVersion? max;
    for (final migration in available) {
      if (migration.isRepeatable()) continue;
      final version = migration.getVersion();
      if (max == null || version.compareTo(max) > 0) max = version;
    }
    return max;
  }

  /// Allocates the next version by incrementing the last segment of the
  /// highest known version.
  MigrationVersion next(List<Migration> migrations) {
    MigrationVersion? max;
    for (final migration in migrations) {
      if (migration.isRepeatable()) continue;
      final version = MigrationVersion.tryParse(migration.getVersion().getValue());
      if (version == null) continue;
      if (max == null || version.compareTo(max) > 0) max = version;
    }

    if (max == null) {
      return MigrationVersion(const [1]);
    }

    final segments = [...max.getSegments()];
    segments[segments.length - 1] += 1;
    return MigrationVersion(segments);
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}
