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

import '../core/migration_models.dart';
import '../core/migration_version.dart';

/// {@template jetleaf_data_migration_naming_migration_naming_strategy}
/// Parses migration file names into versions, types, and descriptions.
///
/// A migration source hands this strategy a file name; the strategy decides
/// whether it is a migration and extracts the type, version and description
/// that the engine records in the schema history. Names are conventionally
/// built as `<prefix><version>__<description>.<suffix>`, for example
/// `V1_2__create_users.sql`, `R__seed_reference.sql` or `U1__drop_users.sql`.
///
/// The file migration source calls [isMigration] for every listed name, then
/// [parseType], [parseDescription] and, for non-repeatable types,
/// [parseVersion]. A custom implementation can be registered as a pod to change
/// the convention; [DefaultMigrationNamingStrategy] is used otherwise.
///
/// ### Contract and invariants
/// - [isMigration] is checked before any other method is called on a name.
/// - [parseVersion] returns `null` for repeatable migrations, which have no
///   version.
/// - [parseDescription] returns a `String`, never `null`.
/// - The methods do not throw for well-formed names; [isMigration] checks only
///   the prefix and suffix, so [parseVersion] may still fail on a malformed
///   version segment.
///
/// ### See Also
/// - [DefaultMigrationNamingStrategy]
/// - [MigrationVersion]
/// - [MigrationType]
/// {@endtemplate}
abstract interface class MigrationNamingStrategy {
  /// {@template jetleaf_data_migration_naming_migration_naming_strategy_class}
  /// Reflective [Class] handle for [MigrationNamingStrategy].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs the runtime
  /// type with the package name [PackageNames.DATA], so the pod registry can
  /// compare and look up types with `Class<T>()` instead of `dart:mirrors`.
  /// Migration configuration resolves the strategy through this handle.
  /// {@endtemplate}
  static final Class<MigrationNamingStrategy> CLASS = Class<MigrationNamingStrategy>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_naming_migration_naming_strategy_is_migration}
  /// Returns `true` if [fileName] looks like a migration.
  ///
  /// It is the gate the migration source checks before calling the other
  /// methods, so unrelated files (README, configuration) are skipped instead
  /// of being parsed.
  ///
  /// ### Parameters
  /// - [fileName]: a bare file name or a full path.
  ///
  /// ### Returns
  /// `true` when the name carries a recognized migration prefix and suffix,
  /// and `false` for unrelated files.
  /// {@endtemplate}
  bool isMigration(String fileName);

  /// {@template jetleaf_data_migration_naming_migration_naming_strategy_parse_type}
  /// Parses the [MigrationType] encoded in [fileName].
  ///
  /// ### Parameters
  /// - [fileName]: the migration file name.
  ///
  /// ### Returns
  /// The type implied by the prefix. [MigrationType.versioned] is the fallback
  /// when no other prefix matches, so a name with an unknown prefix is still
  /// classified as versioned.
  /// {@endtemplate}
  MigrationType parseType(String fileName);

  /// {@template jetleaf_data_migration_naming_migration_naming_strategy_parse_version}
  /// Parses the [MigrationVersion] encoded in [fileName], or `null` for
  /// repeatable migrations.
  ///
  /// The source substitutes the description for a repeatable migration, so a
  /// `null` result here is expected and not an error for that type.
  ///
  /// ### Parameters
  /// - [fileName]: the migration file name.
  ///
  /// ### Returns
  /// The parsed version, or `null` when the migration is repeatable and has no
  /// version.
  /// {@endtemplate}
  MigrationVersion? parseVersion(String fileName);

  /// {@template jetleaf_data_migration_naming_migration_naming_strategy_parse_description}
  /// Parses the human-readable description encoded in [fileName].
  ///
  /// The description is stored on the history row and, for repeatable
  /// migrations, serves as their identity.
  ///
  /// ### Parameters
  /// - [fileName]: the migration file name.
  ///
  /// ### Returns
  /// The description text; never `null`, possibly empty.
  /// {@endtemplate}
  String parseDescription(String fileName);
}