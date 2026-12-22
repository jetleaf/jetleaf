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
import '../core/migration_version.dart';
import '../schema/diff/schema_diff.dart';
import '../schema/snapshot/schema_snapshot.dart';

/// {@template jetleaf_data_migration_generation_generated_migration}
/// Outcome of an entity-driven generation pass.
///
/// A generation pass compares the current entity model with the last stored
/// schema snapshot and, when they differ, produces a migration script. This
/// value object carries every part of that outcome so a caller can decide
/// whether to apply it and can log or inspect the intermediate state.
///
/// The migration is `null` when entities and snapshot already agree, when the
/// diff is empty, or when the script writer produced no statements. The diff
/// and snapshot are always populated, even then, so callers can see what was
/// compared. [hasChanges] is the boolean shorthand for "a migration exists".
///
/// A typical caller applies [getMigration] when present, then hands the same
/// object to [MigrationGenerator.persist] so the snapshot is recorded.
///
/// ### See Also
/// - [MigrationGenerator]
/// - [SchemaDiff]
/// - [SchemaSnapshot]
/// {@endtemplate}
final class GeneratedMigration with EqualsAndHashCode {
  /// {@template jetleaf_data_migration_generation_generated_migration_class_handle}
  /// Reflective [Class] handle for [GeneratedMigration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<GeneratedMigration> CLASS = Class<GeneratedMigration>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_generation_generated_migration_migration_field}
  /// The migration to apply, or `null` when nothing changed.
  ///
  /// It is exposed by [getMigration] and checked by [hasChanges].
  /// {@endtemplate}
  final Migration? _migration;

  /// {@template jetleaf_data_migration_generation_generated_migration_diff_field}
  /// The structural diff that produced the migration.
  ///
  /// It is exposed by [getDiff] and is never `null`, even when no migration was
  /// generated.
  /// {@endtemplate}
  final SchemaDiff _diff;

  /// {@template jetleaf_data_migration_generation_generated_migration_snapshot_field}
  /// The current entity snapshot the diff was computed against.
  ///
  /// It is exposed by [getSnapshot] and is the value to persist after a
  /// successful apply.
  /// {@endtemplate}
  final SchemaSnapshot _snapshot;

  /// {@template jetleaf_data_migration_generation_generated_migration_script_name_field}
  /// The file name reserved for the generated script, if one was produced.
  ///
  /// It is exposed by [getScriptName] and is `null` when no script is written.
  /// {@endtemplate}
  final String? _scriptName;

  /// {@template jetleaf_data_migration_generation_generated_migration_constructor}
  /// Creates a generation outcome.
  ///
  /// ### Parameters
  /// - [migration]: the generated migration, or `null` when nothing changed.
  /// - [diff]: the schema diff that produced it; required.
  /// - [snapshot]: the current entity snapshot the diff was computed against;
  ///   required.
  /// - [scriptName]: the file name reserved for the script, or `null` when no
  ///   script is written.
  ///
  /// The constructor is const and only stores its arguments; it does not
  /// validate that a migration and a script name are supplied together.
  /// {@endtemplate}
  const GeneratedMigration({
    Migration? migration,
    required SchemaDiff diff,
    required SchemaSnapshot snapshot,
    String? scriptName,
  })  : _migration = migration,
        _diff = diff,
        _snapshot = snapshot,
        _scriptName = scriptName;

  /// {@template jetleaf_data_migration_generation_generated_migration_get_migration}
  /// Returns the generated migration, or `null` when the pass produced none.
  ///
  /// ### Returns
  /// The [Migration] to apply, or `null` when entities and snapshot already
  /// agree or the diff rendered no statements. [hasChanges] is the boolean
  /// shorthand for the same check.
  /// {@endtemplate}
  Migration? getMigration() => _migration;

  /// {@template jetleaf_data_migration_generation_generated_migration_get_diff}
  /// Returns the schema diff computed during the pass.
  ///
  /// ### Returns
  /// Every structural change between the previous snapshot and the current
  /// entity model, in execution order. It may be empty and is never `null`.
  /// {@endtemplate}
  SchemaDiff getDiff() => _diff;

  /// {@template jetleaf_data_migration_generation_generated_migration_get_snapshot}
  /// Returns the snapshot built from the current entity model.
  ///
  /// ### Returns
  /// The snapshot [getDiff] was computed against. Persist it after a
  /// successful apply so the next pass starts from the applied state.
  /// {@endtemplate}
  SchemaSnapshot getSnapshot() => _snapshot;

  /// {@template jetleaf_data_migration_generation_generated_migration_get_script_name}
  /// Returns the file name reserved for the generated script.
  ///
  /// ### Returns
  /// A name such as `2.1__auto_users_orders.sql`, or `null` when no script was
  /// generated. The name combines the next version with a slug of the affected
  /// table names.
  /// {@endtemplate}
  String? getScriptName() => _scriptName;

  /// {@template jetleaf_data_migration_generation_generated_migration_has_changes}
  /// Returns `true` when a migration was generated.
  ///
  /// ### Returns
  /// `true` if [getMigration] is non-null, `false` otherwise.
  /// {@endtemplate}
  bool hasChanges() => _migration != null;

  @override
  List<Object?> equalizedProperties() => [_migration, _diff, _snapshot, _scriptName];
}

/// {@template jetleaf_data_migration_generation_migration_generator}
/// Produces and persists migrations from entity changes.
///
/// Implementations turn the difference between the current `@Entity` model and
/// the last stored schema snapshot into a migration, then write it and record
/// the new snapshot once it has been applied. The two steps are separate so a
/// failed apply never leaves the history claiming the change happened:
/// [generate] is side-effect free, and [persist] is called only after success.
///
/// ### See Also
/// - [GeneratedMigration]
/// - [SchemaSnapshot]
/// {@endtemplate}
abstract interface class MigrationGenerator {
  /// {@template jetleaf_data_migration_generation_migration_generator_class_handle}
  /// Reflective [Class] handle for [MigrationGenerator].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<MigrationGenerator> CLASS = Class<MigrationGenerator>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_generation_migration_generator_generate}
  /// Generates a migration for [entityTypes] using [nextVersion].
  ///
  /// It resolves each type through the metadata registry, builds the current
  /// snapshot, loads the previous one and diffs the two. Nothing is written
  /// yet; the result only describes what would be applied.
  ///
  /// ### Parameters
  /// - [entityTypes]: the entity types to include; each is resolved through
  ///   the metadata registry.
  /// - [nextVersion]: the version assigned to a generated migration.
  ///
  /// ### Returns
  /// A [GeneratedMigration] carrying the diff and snapshot, and the migration
  /// itself when the diff rendered statements. Nothing is written yet.
  ///
  /// ### Throws
  /// [MigrationException] when the diff contains destructive changes and the
  /// configuration does not allow them.
  /// {@endtemplate}
  Future<GeneratedMigration> generate(Iterable<Type> entityTypes, {required MigrationVersion nextVersion});

  /// {@template jetleaf_data_migration_generation_migration_generator_persist}
  /// Writes the generated script and snapshot after a successful apply.
  ///
  /// Call it only once the migration has actually been applied. Implementations
  /// record the snapshot even when the script cannot be written, so the same
  /// change is not generated and applied twice.
  /// {@endtemplate}
  Future<void> persist(GeneratedMigration generated);
}
