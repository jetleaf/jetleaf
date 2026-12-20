import 'package:jetleaf_core/lang.dart';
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

import 'migration_resolver.dart';
import '../core/migration.dart';
import '../core/migration_models.dart';
import '../configuration/migration_properties.dart';
import '../core/migration_version.dart';

/// {@template jetleaf_default_migration_resolver}
/// Default [MigrationResolver]: applies baseline suppression, target,
/// cherry-pick, and deterministic ordering.
///
/// Versioned migrations are ordered numerically and repeatable migrations run
/// last, ordered by name, mirroring Flyway.
/// {@endtemplate}
final class DefaultMigrationResolver implements MigrationResolver {
  /// Reflective [Class] handle for [DefaultMigrationResolver].
  static final Class<DefaultMigrationResolver> CLASS = Class<DefaultMigrationResolver>(null, PackageNames.DATA);
  /// {@macro jetleaf_default_migration_resolver}
  const DefaultMigrationResolver();

  @override
  List<Migration> resolve(
    List<Migration> available, {
    required List<AppliedMigration> applied,
    required MigrationProperties properties,
  }) {
    final baseline = _baselineVersion(applied);
    final target = properties.target != null ? MigrationVersion.parse(properties.target!) : null;
    final cherryPick = properties.cherryPick
        .map((value) => MigrationVersion.tryParse(value)?.getValue() ?? value.trim())
        .toSet();

    final resolved = <Migration>[];
    for (final migration in available) {
      if (!migration.isRepeatable()) {
        final version = migration.getVersion();
        if (baseline != null && version.compareTo(baseline) <= 0) continue;
        if (target != null && version.compareTo(target) > 0) continue;
        if (cherryPick.isNotEmpty && !cherryPick.contains(migration.getId())) continue;
      }
      resolved.add(migration);
    }

    resolved.sort((left, right) {
      if (left.isRepeatable() != right.isRepeatable()) {
        return left.isRepeatable() ? 1 : -1;
      }
      if (left.isRepeatable()) {
        return left.getId().compareTo(right.getId());
      }
      return left.getVersion().compareTo(right.getVersion());
    });

    return resolved;
  }

  MigrationVersion? _baselineVersion(List<AppliedMigration> applied) {
    for (final row in applied) {
      if (row.getType() == MigrationType.baseline) {
        return MigrationVersion.tryParse(row.getVersion());
      }
    }
    return null;
  }
}
