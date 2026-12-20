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
import '../core/migration_version.dart';

/// {@template jetleaf_migration_naming_strategy}
/// Parses migration file names into versions, types, and descriptions.
///
/// The default implementation follows Flyway conventions:
/// `V1_2__create_users.sql`, `R__seed_reference.sql`, `U1__drop_users.sql`.
/// {@endtemplate}
abstract interface class MigrationNamingStrategy {
  /// Reflective [Class] handle for [MigrationNamingStrategy].
  static final Class<MigrationNamingStrategy> CLASS = Class<MigrationNamingStrategy>(null, PackageNames.DATA);

  /// Returns `true` if [fileName] looks like a migration.
  bool isMigration(String fileName);

  /// Parses the [MigrationType] encoded in [fileName].
  MigrationType parseType(String fileName);

  /// Parses the [MigrationVersion] encoded in [fileName], or `null` for
  /// repeatable migrations.
  MigrationVersion? parseVersion(String fileName);

  /// Parses the human-readable description encoded in [fileName].
  String parseDescription(String fileName);
}
