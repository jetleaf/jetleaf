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

import '../../../dialect/base/sql_dialect.dart';
import '../../../mapping/entity_metadata.dart';
import '../diff/schema_diff.dart';
import './migration_script_writer.dart';

/// {@template jetleaf_default_migration_script_writer}
/// Default [MigrationScriptWriter] that delegates to [SqlDialect] DDL
/// builders whenever metadata is available, and falls back to escaped raw SQL
/// otherwise.
///
/// Each [SchemaChange] is mapped to one or more statements. When the entity
/// metadata for the change's table is known, the dialect builders render the
/// statement so schema and catalog qualification, quoting and generated-id
/// handling are preserved. Without metadata, the writer reconstructs a minimal
/// statement from the snapshot.
///
/// Statements that cannot be expressed portably (for example altering a
/// column on a dialect whose [SqlDialect.supportsAlterColumn] is `false`) are
/// emitted as `-- MANUAL REVIEW:` comments rather than silently dropped, so a
/// human can finish the migration.
///
/// ### Contract and invariants
/// - Entity metadata is matched case-insensitively by table name.
/// - When metadata is found, the dialect's builders render the statement so
///   schema and catalog qualification are preserved.
/// - When metadata is missing, most changes still render from the snapshot
///   with [SqlDialect.escapeIdentifier]; the result is valid SQL but does not
///   know about constraints the snapshot did not record. A
///   [SchemaChangeKind.createTable] change without metadata produces no
///   statement, because a table cannot be created from a name alone.
/// - An [SchemaChangeKind.alterColumn] without metadata, or on a dialect
///   without in-place alteration, produces a comment. A uniqueness change on an
///   otherwise alterable column also produces a comment.
/// - [SchemaChangeKind.dropColumn] is always rendered as raw
///   `ALTER TABLE ... DROP COLUMN`, qualified by the entity table when known.
///
/// ### See Also
/// - [MigrationScriptWriter]
/// - [SchemaDiff]
/// - [SchemaChange]
/// - [SqlDialect]
/// {@endtemplate}
final class DefaultMigrationScriptWriter implements MigrationScriptWriter {
  /// {@template jetleaf_default_migration_script_writer_class}
  /// Reflective [Class] handle for [DefaultMigrationScriptWriter].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor, pairing the Dart type
  /// with its owning package. It is used for type-token lookups and equality
  /// without `dart:mirrors`, and is registered under [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<DefaultMigrationScriptWriter> CLASS = Class<DefaultMigrationScriptWriter>(null, PackageNames.DATA);
  /// {@template jetleaf_default_migration_script_writer_constructor}
  /// Creates a stateless writer.
  ///
  /// All rendering state lives in locals inside [write], so the instance
  /// stores nothing and one `const` instance can be reused for every diff.
  ///
  /// ### Returns
  /// A const instance.
  /// {@endtemplate}
  ///
  /// {@macro jetleaf_default_migration_script_writer}
  const DefaultMigrationScriptWriter();

  @override
  List<String> write(
    SchemaDiff diff, {
    required Map<String, EntityMetadata<dynamic>> entities,
    required SqlDialect dialect,
  }) {
    final statements = <String>[];

    EntityMetadata<dynamic>? entityFor(String table) => entities[table.toLowerCase()];

    for (final change in diff.getChanges()) {
      final entity = entityFor(change.getTable());
      final table = entity != null
          ? dialect.getQualifiedTable(entity)
          : dialect.escapeIdentifier(change.getTable());

      switch (change.getKind()) {
        case SchemaChangeKind.createTable:
          if (entity != null) {
            statements.add(dialect.buildCreateTableQuery(entity));
            for (final index in entity.getIndexes()) {
              statements.add(dialect.buildCreateIndexQuery(entity, index));
            }
          }

        case SchemaChangeKind.addColumn:
          final snapshot = change.getCurrentColumn();
          if (snapshot == null) break;
          final column = entity?.getColumnByName(snapshot.getName());
          if (entity != null && column != null) {
            statements.add(dialect.buildAddColumnQuery(entity, column));
          } else {
            statements.add(
              'ALTER TABLE $table ADD COLUMN ${dialect.escapeIdentifier(snapshot.getName())} ${snapshot.getType()}'
              '${snapshot.isNullable() ? '' : ' NOT NULL'}',
            );
          }

        case SchemaChangeKind.alterColumn:
          final before = change.getPreviousColumn();
          final after = change.getCurrentColumn();
          if (before == null || after == null) break;
          final column = entity?.getColumnByName(after.getName());

          if (entity == null || column == null || !dialect.supportsAlterColumn()) {
            statements.add(
              '-- MANUAL REVIEW: column "${change.getTable()}.${after.getName()}" changed '
              '(${before.getType()} → ${after.getType()}, nullable ${before.isNullable()} → ${after.isNullable()}); '
              '${dialect.getName()} cannot alter columns in place',
            );
            break;
          }

          if (before.getType() != after.getType()) {
            statements.add(dialect.buildAlterColumnTypeQuery(entity, column, after.getType()));
          }

          if (before.isNullable() != after.isNullable()) {
            statements.add(dialect.buildAlterColumnNullabilityQuery(entity, column, after.isNullable()));
          }

          if (before.isUnique() != after.isUnique()) {
            statements.add(
              '-- MANUAL REVIEW: uniqueness of "${change.getTable()}.${after.getName()}" changed; '
              'add or drop the constraint with an explicit migration',
            );
          }

        case SchemaChangeKind.addIndex:
          final snapshot = change.getCurrentIndex();
          if (snapshot == null) break;
          final index = _indexOf(entity, snapshot.getName());
          if (entity != null && index != null) {
            statements.add(dialect.buildCreateIndexQuery(entity, index));
          } else {
            final unique = snapshot.isUnique() ? 'UNIQUE ' : '';
            statements.add(
              'CREATE ${unique}INDEX ${dialect.escapeIdentifier(snapshot.getName())} '
              'ON $table (${snapshot.getColumnList()})',
            );
          }

        case SchemaChangeKind.dropIndex:
          final snapshot = change.getPreviousIndex();
          if (snapshot == null) break;
          final index = _indexOf(entity, snapshot.getName());
          if (entity != null && index != null) {
            statements.add(dialect.buildDropIndexQuery(entity, index));
          } else {
            statements.add('DROP INDEX ${dialect.escapeIdentifier(snapshot.getName())}');
          }

        case SchemaChangeKind.dropColumn:
          final snapshot = change.getPreviousColumn();
          if (snapshot == null) break;
          statements.add('ALTER TABLE $table DROP COLUMN ${dialect.escapeIdentifier(snapshot.getName())}');

        case SchemaChangeKind.dropTable:
          if (entity != null) {
            statements.add(dialect.buildDropTableQuery(entity));
          } else {
            statements.add('DROP TABLE IF EXISTS $table');
          }
      }
    }

    return statements;
  }

  /// {@template jetleaf_default_migration_script_writer_index_of}
  /// Finds the declared index named [name] on [entity].
  ///
  /// Used to bridge a snapshot index (whose name is folded to lowercase) back
  /// to the metadata object the dialect builders need. It walks the entity's
  /// indexes linearly, which is fine for the small number an entity declares.
  ///
  /// ### Parameters
  /// - [entity]: the entity metadata to search, or `null` when the table is
  ///   unknown.
  /// - [name]: the index name from the snapshot.
  ///
  /// ### Returns
  /// The matching [EntityIndex], or `null` when [entity] is `null` or no index
  /// matches. Matching is case-insensitive because snapshot names are folded
  /// to lowercase while metadata keeps the declared spelling.
  /// {@endtemplate}
  EntityIndex? _indexOf(EntityMetadata<dynamic>? entity, String name) {
    if (entity == null) return null;
    final lower = name.toLowerCase();
    for (final index in entity.getIndexes()) {
      if (index.getName().toLowerCase() == lower) return index;
    }
    return null;
  }
}
