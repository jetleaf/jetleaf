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

import 'package:jetleaf_data/jetleaf_data.dart';
import '../../../dialect/base/sql_dialect.dart';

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