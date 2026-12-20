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

import '../../../dialect/sql_dialect.dart';
import '../../../exception/data_access_exception.dart';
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
/// [migration] is `null` when entities and snapshot already agree. [diff] and
/// [snapshot] are always populated so callers can log or inspect them.
/// {@endtemplate}
final class GeneratedMigration with EqualsAndHashCode {
  /// Reflective [Class] handle for [GeneratedMigration].
  static final Class<GeneratedMigration> CLASS = Class<GeneratedMigration>(null, PackageNames.DATA);

  final Migration? _migration;
  final SchemaDiff _diff;
  final SchemaSnapshot _snapshot;
  final String? _scriptName;

  /// {@macro jetleaf_generated_migration}
  const GeneratedMigration({
    Migration? migration,
    required SchemaDiff diff,
    required SchemaSnapshot snapshot,
    String? scriptName,
  })  : _migration = migration,
        _diff = diff,
        _snapshot = snapshot,
        _scriptName = scriptName;

  /// Returns the generated migration, or `null` when nothing changed.
  Migration? getMigration() => _migration;

  /// Returns the computed schema diff.
  SchemaDiff getDiff() => _diff;

  /// Returns the snapshot the diff was computed against.
  SchemaSnapshot getSnapshot() => _snapshot;

  /// Returns the file name written for the generated script, if any.
  String? getScriptName() => _scriptName;

  /// Returns `true` if a migration was generated.
  bool hasChanges() => _migration != null;

  @override
  List<Object?> equalizedProperties() => [_migration, _diff, _snapshot, _scriptName];
}

/// {@template jetleaf_migration_generator}
/// Produces and persists migrations from entity changes.
/// {@endtemplate}
abstract interface class MigrationGenerator {
  /// Reflective [Class] handle for [MigrationGenerator].
  static final Class<MigrationGenerator> CLASS = Class<MigrationGenerator>(null, PackageNames.DATA);

  /// Generates a migration for [entityTypes] using [nextVersion].
  Future<GeneratedMigration> generate(Iterable<Type> entityTypes, {required MigrationVersion nextVersion});

  /// Writes the generated script and snapshot after a successful apply.
  Future<void> persist(GeneratedMigration generated);
}

/// {@template jetleaf_entity_migration_generator}
/// Turns differences between the current `@Entity` model and the last stored
/// [SchemaSnapshot] into a ready-to-run [SqlMigration].
///
/// This is the bridge between `ddl-auto` (apply schema changes directly) and
/// versioned migrations (record, audit, and replay them).
/// {@endtemplate}
final class EntityMigrationGenerator implements MigrationGenerator {
  /// Reflective [Class] handle for [EntityMigrationGenerator].
  static final Class<EntityMigrationGenerator> CLASS = Class<EntityMigrationGenerator>(null, PackageNames.DATA);
  final EntityMetadataRegistry _metadataRegistry;
  final SchemaSnapshotRepository _snapshotRepository;
  final SchemaDiffer _differ;
  final MigrationScriptWriter _scriptWriter;
  final MigrationResourceLoader _resourceLoader;
  final SqlDialect _dialect;
  final MigrationProperties _properties;
  final Log _logger = LogFactory.getLog('migrationGenerator');

  /// {@macro jetleaf_entity_migration_generator}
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

  /// Generates a migration for [entityTypes] using [nextVersion].
  ///
  /// The generated script is not written and the snapshot is not saved until
  /// [persist] is called, so a failed migration is never recorded as applied.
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

  /// Writes the generated script and stores the snapshot.
  ///
  /// Call this only after the migration was applied successfully.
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
