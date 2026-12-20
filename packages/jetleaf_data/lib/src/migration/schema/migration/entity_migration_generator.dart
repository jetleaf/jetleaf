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
import 'package:jetleaf_core/logging.dart';

import '../../../dialect/base/sql_dialect.dart';
import '../../../exception/migration_exception.dart';
import '../../../mapping/entity_metadata.dart';
import '../../../mapping/entity_metadata_registry.dart';
import '../../resource/migration_resource_loader.dart';
import '../../core/migration.dart';
import '../../configuration/migration_properties.dart';
import '../../core/migration_version.dart';
import '../script/migration_script_writer.dart';
import '../diff/schema_diff.dart';
import '../diff/schema_differ.dart';
import '../snapshot/schema_snapshot.dart';
import '../snapshot/schema_snapshot_repository.dart';

/// {@template jetleaf_generated_migration}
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
  /// {@template jetleaf_generated_migration_class}
  /// Reflective [Class] handle for [GeneratedMigration].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<GeneratedMigration> CLASS = Class<GeneratedMigration>(null, PackageNames.DATA);

  /// {@template jetleaf_generated_migration_migration_field}
  /// The migration to apply, or `null` when nothing changed.
  ///
  /// It is exposed by [getMigration] and checked by [hasChanges].
  /// {@endtemplate}
  final Migration? _migration;

  /// {@template jetleaf_generated_migration_diff_field}
  /// The structural diff that produced the migration.
  ///
  /// It is exposed by [getDiff] and is never `null`, even when no migration was
  /// generated.
  /// {@endtemplate}
  final SchemaDiff _diff;

  /// {@template jetleaf_generated_migration_snapshot_field}
  /// The current entity snapshot the diff was computed against.
  ///
  /// It is exposed by [getSnapshot] and is the value to persist after a
  /// successful apply.
  /// {@endtemplate}
  final SchemaSnapshot _snapshot;

  /// {@template jetleaf_generated_migration_script_name_field}
  /// The file name reserved for the generated script, if one was produced.
  ///
  /// It is exposed by [getScriptName] and is `null` when no script is written.
  /// {@endtemplate}
  final String? _scriptName;

  /// {@template jetleaf_generated_migration_constructor}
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

  /// {@template jetleaf_generated_migration_get_migration}
  /// Returns the generated migration, or `null` when the pass produced none.
  ///
  /// ### Returns
  /// The [Migration] to apply, or `null` when entities and snapshot already
  /// agree or the diff rendered no statements. [hasChanges] is the boolean
  /// shorthand for the same check.
  /// {@endtemplate}
  Migration? getMigration() => _migration;

  /// {@template jetleaf_generated_migration_get_diff}
  /// Returns the schema diff computed during the pass.
  ///
  /// ### Returns
  /// Every structural change between the previous snapshot and the current
  /// entity model, in execution order. It may be empty and is never `null`.
  /// {@endtemplate}
  SchemaDiff getDiff() => _diff;

  /// {@template jetleaf_generated_migration_get_snapshot}
  /// Returns the snapshot built from the current entity model.
  ///
  /// ### Returns
  /// The snapshot [getDiff] was computed against. Persist it after a
  /// successful apply so the next pass starts from the applied state.
  /// {@endtemplate}
  SchemaSnapshot getSnapshot() => _snapshot;

  /// {@template jetleaf_generated_migration_get_script_name}
  /// Returns the file name reserved for the generated script.
  ///
  /// ### Returns
  /// A name such as `2.1__auto_users_orders.sql`, or `null` when no script was
  /// generated. The name combines the next version with a slug of the affected
  /// table names.
  /// {@endtemplate}
  String? getScriptName() => _scriptName;

  /// {@template jetleaf_generated_migration_has_changes}
  /// Returns `true` when a migration was generated.
  ///
  /// ### Returns
  /// `true` if [getMigration] is non-null, `false` otherwise.
  /// {@endtemplate}
  bool hasChanges() => _migration != null;

  @override
  List<Object?> equalizedProperties() => [_migration, _diff, _snapshot, _scriptName];
}

/// {@template jetleaf_migration_generator}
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
/// - [EntityMigrationGenerator]
/// {@endtemplate}
abstract interface class MigrationGenerator {
  /// {@template jetleaf_migration_generator_class}
  /// Reflective [Class] handle for [MigrationGenerator].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<MigrationGenerator> CLASS = Class<MigrationGenerator>(null, PackageNames.DATA);

  /// {@template jetleaf_migration_generator_generate}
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

  /// {@template jetleaf_migration_generator_persist}
  /// Writes the generated script and snapshot after a successful apply.
  ///
  /// Call it only once the migration has actually been applied. Implementations
  /// record the snapshot even when the script cannot be written, so the same
  /// change is not generated and applied twice.
  /// {@endtemplate}
  Future<void> persist(GeneratedMigration generated);
}

/// {@template jetleaf_entity_migration_generator}
/// Turns differences between the current `@Entity` model and the last stored
/// [SchemaSnapshot] into a ready-to-run [SqlMigration].
///
/// This is the bridge between `ddl-auto` (apply schema changes directly) and
/// versioned migrations (record, audit, and replay them). It is the default
/// [MigrationGenerator] used when generation is requested: the migration
/// subsystem asks it for a migration, applies it through the normal runner,
/// then asks it to persist the script and snapshot.
///
/// The generator is stateless apart from its collaborators; every call to
/// `generate` recomputes the snapshot from the registry and the repository.
///
/// ### See Also
/// - [MigrationGenerator]
/// - [GeneratedMigration]
/// - [SchemaDiffer]
/// - [MigrationScriptWriter]
/// {@endtemplate}
final class EntityMigrationGenerator implements MigrationGenerator {
  /// {@template jetleaf_entity_migration_generator_class}
  /// Reflective [Class] handle for [EntityMigrationGenerator].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<EntityMigrationGenerator> CLASS = Class<EntityMigrationGenerator>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_migration_generator_metadata_registry}
  /// Resolves entity types to their mapped metadata.
  ///
  /// Each type passed to `generate` is looked up here, so a type that was never
  /// registered fails during generation rather than silently producing an
  /// empty snapshot.
  /// {@endtemplate}
  final EntityMetadataRegistry _metadataRegistry;

  /// {@template jetleaf_entity_migration_generator_snapshot_repository}
  /// Source and sink of the schema snapshot.
  ///
  /// `generate` loads the previous snapshot from it, and `persist` saves the
  /// new one. It may be file-backed or in-memory.
  /// {@endtemplate}
  final SchemaSnapshotRepository _snapshotRepository;

  /// {@template jetleaf_entity_migration_generator_differ}
  /// Computes the structural diff between two snapshots.
  ///
  /// It receives the stored snapshot and the one built from the current model.
  /// {@endtemplate}
  final SchemaDiffer _differ;

  /// {@template jetleaf_entity_migration_generator_script_writer}
  /// Renders a diff into executable DDL statements.
  ///
  /// It receives the entity metadata keyed by table name so it can reuse the
  /// dialect's statement builders.
  /// {@endtemplate}
  final MigrationScriptWriter _scriptWriter;

  /// {@template jetleaf_entity_migration_generator_resource_loader}
  /// Writes generated scripts to the configured resource location.
  ///
  /// It is consulted with the generation location before writing; a loader
  /// that does not support the location is skipped.
  /// {@endtemplate}
  final MigrationResourceLoader _resourceLoader;

  /// {@template jetleaf_entity_migration_generator_dialect}
  /// Renders column types when building the current snapshot.
  ///
  /// It is passed to [SchemaSnapshot.fromEntities] and to the script writer.
  /// {@endtemplate}
  final SqlDialect _dialect;

  /// {@template jetleaf_entity_migration_generator_properties}
  /// Supplies the generation location and the destructive-change policy.
  ///
  /// The location selects where scripts are written, and the policy decides
  /// whether destructive DDL is allowed or rejected.
  /// {@endtemplate}
  final MigrationProperties _properties;

  /// {@template jetleaf_entity_migration_generator_logger}
  /// Logger for non-fatal script and snapshot write failures.
  ///
  /// Write errors during persistence are logged rather than thrown, so one
  /// failed write does not abort the remaining work.
  /// {@endtemplate}
  final Log _logger = LogFactory.getLog('migrationGenerator');

  /// {@template jetleaf_entity_migration_generator_constructor}
  /// Creates a generator from its collaborating components.
  ///
  /// All dependencies are required and are normally supplied by the migration
  /// auto-configuration.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: resolves each entity type to its mapped metadata.
  /// - [snapshotRepository]: loads the previous snapshot and stores the next.
  /// - [differ]: compares the previous and current snapshots.
  /// - [scriptWriter]: renders the diff into DDL statements.
  /// - [resourceLoader]: checks and writes the generated script location.
  /// - [dialect]: renders column types for the snapshot.
  /// - [properties]: reads the generation location and the destructive-change
  ///   flag.
  /// {@endtemplate}
  EntityMigrationGenerator({
    required EntityMetadataRegistry metadataRegistry,
    required SchemaSnapshotRepository snapshotRepository,
    required SchemaDiffer differ,
    required MigrationScriptWriter scriptWriter,
    required MigrationResourceLoader resourceLoader,
    required SqlDialect dialect,
    required MigrationProperties properties,
  })  : _metadataRegistry = metadataRegistry,
        _snapshotRepository = snapshotRepository,
        _differ = differ,
        _scriptWriter = scriptWriter,
        _resourceLoader = resourceLoader,
        _dialect = dialect,
        _properties = properties;

  @override
  Future<GeneratedMigration> generate(
    Iterable<Type> entityTypes, {
    required MigrationVersion nextVersion,
  }) async {
    final entities = <EntityMetadata<dynamic>>[
      for (final type in entityTypes) _metadataRegistry.getForType(type),
    ];

    if (entities.isEmpty) {
      return GeneratedMigration(diff: SchemaDiff(), snapshot: SchemaSnapshot());
    }

    final current = SchemaSnapshot.fromEntities(
      entities,
      columnType: (entity, column) => _dialect.buildColumnType(entity, column),
    );
    final previous = await _snapshotRepository.load() ?? SchemaSnapshot();
    final diff = _differ.diff(previous, current);

    if (diff.isEmpty()) {
      return GeneratedMigration(diff: diff, snapshot: current);
    }

    if (diff.hasDestructiveChanges() && !_properties.allowDestructiveChanges) {
      final destructive = diff.getChanges()
        .where((change) => change.getKind().isDestructive())
        .map((change) => change.getLabel())
        .join(', ');
      throw MigrationException(
        'Entity changes require destructive DDL ($destructive). '
        'Set jetleaf.data.migration.allow-destructive-changes to true or write the migration manually.',
      );
    }

    final entitiesByTable = {
      for (final entity in entities) entity.getTableName().toLowerCase(): entity,
    };
    final statements = _scriptWriter.write(diff, entities: entitiesByTable, dialect: _dialect);

    if (statements.isEmpty) {
      return GeneratedMigration(diff: diff, snapshot: current);
    }

    final version = MigrationVersion(nextVersion.getSegments(), _slug(diff));
    final migration = SqlMigration(version, statements);
    final scriptName = '${version.getValue()}__auto_${_slug(diff)}.sql';

    return GeneratedMigration(
      migration: migration,
      diff: diff,
      snapshot: current,
      scriptName: scriptName,
    );
  }

  @override
  Future<void> persist(GeneratedMigration generated) async {
    final migration = generated.getMigration();
    final scriptName = generated.getScriptName();
    if (migration is! SqlMigration || scriptName == null) return;

    if (_resourceLoader.supports(_properties.generateLocation)) {
      try {
        await _resourceLoader.write(
          _properties.generateLocation,
          scriptName,
          '${migration.getStatements().join(';\n\n')};\n',
        );
      } on Object catch (error) {
        _logger.warn('Could not write generated migration "$scriptName": $error');
      }
    }

    // The snapshot is the memory of what was applied. Save it even when the
    // script could not be written, otherwise the next run would regenerate the
    // same change and try to apply it twice.
    try {
      await _snapshotRepository.save(generated.getSnapshot());
    } on Object catch (error) {
      _logger.warn('Could not persist the schema snapshot: $error');
    }
  }

  /// {@template jetleaf_entity_migration_generator_slug}
  /// Builds a short, file-name-safe slug from the tables touched by [diff].
  ///
  /// It gives a generated script a human-readable name derived from what it
  /// changes, so a migrations directory stays scannable without opening each
  /// file.
  ///
  /// ### Behavior
  /// Table names are lowercased and de-duplicated in change order, and a part
  /// is added before the length check, so the loop stops on the first part that
  /// pushes the joined text past 48 characters (the result may therefore be a
  /// little longer than 48). Anything that is not a lowercase letter or digit
  /// collapses to `_`, and leading or trailing separators are removed.
  ///
  /// ### Parameters
  /// - [diff]: the changes whose table names are folded into the slug.
  ///
  /// ### Returns
  /// The sanitized slug, or `schema` when nothing usable remains (an empty diff
  /// or names made only of separators), so a script name always has a
  /// description.
  /// {@endtemplate}
  String _slug(SchemaDiff diff) {
    final parts = <String>[];
    for (final change in diff.getChanges()) {
      final table = change.getTable().toLowerCase();
      if (!parts.contains(table)) parts.add(table);
      if (parts.join('_').length > 48) break;
    }
    final raw = parts.join('_');
    final sanitized = raw.replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
    return sanitized.isEmpty ? 'schema' : sanitized;
  }
}
