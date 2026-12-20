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

import 'schema_diff.dart';
import 'schema_differ.dart';
import '../snapshot/schema_snapshot.dart';

/// {@template jetleaf_default_schema_differ}
/// Deterministic, additive-first [SchemaDiffer].
///
/// Tables are compared by lowercase name. For each surviving table, columns
/// and indexes are compared by lowercase name. Statements are ordered so that
/// creation happens before alteration and removal happens last:
/// create table → add column → alter column → add index → drop index →
/// drop column → drop table.
/// {@endtemplate}
final class DefaultSchemaDiffer implements SchemaDiffer {
  /// Reflective [Class] handle for [DefaultSchemaDiffer].
  static final Class<DefaultSchemaDiffer> CLASS = Class<DefaultSchemaDiffer>(null, PackageNames.DATA);
  /// {@macro jetleaf_default_schema_differ}
  const DefaultSchemaDiffer();

  @override
  SchemaDiff diff(SchemaSnapshot previous, SchemaSnapshot current) {
    final changes = <SchemaChange>[];
    final previousTables = previous.getTables();
    final currentTables = current.getTables();

    final tableNames = <String>{...previousTables.keys, ...currentTables.keys}.toList()..sort();

    final createdTables = <SchemaChange>[];
    final droppedTables = <SchemaChange>[];
    final columnChanges = <SchemaChange>[];
    final indexChanges = <SchemaChange>[];

    for (final tableName in tableNames) {
      final before = previousTables[tableName];
      final after = currentTables[tableName];
      final displayName = after?.getName() ?? before!.getName();

      if (before == null && after != null) {
        createdTables.add(SchemaChange(kind: SchemaChangeKind.createTable, table: displayName));
        continue;
      }

      if (before != null && after == null) {
        droppedTables.add(SchemaChange(kind: SchemaChangeKind.dropTable, table: displayName));
        continue;
      }

      if (before == null || after == null) {
        continue;
      }

      final beforeColumns = before.getColumns();
      final afterColumns = after.getColumns();
      final columnNames = <String>{...beforeColumns.keys, ...afterColumns.keys}.toList()..sort();

      for (final columnName in columnNames) {
        final oldColumn = beforeColumns[columnName];
        final newColumn = afterColumns[columnName];

        if (oldColumn == null && newColumn != null) {
          columnChanges.add(SchemaChange(
            kind: SchemaChangeKind.addColumn,
            table: displayName,
            currentColumn: newColumn,
          ));
        } else if (oldColumn != null && newColumn == null) {
          columnChanges.add(SchemaChange(
            kind: SchemaChangeKind.dropColumn,
            table: displayName,
            previousColumn: oldColumn,
          ));
        } else if (oldColumn != null && newColumn != null && oldColumn != newColumn) {
          columnChanges.add(SchemaChange(
            kind: SchemaChangeKind.alterColumn,
            table: displayName,
            previousColumn: oldColumn,
            currentColumn: newColumn,
          ));
        }
      }

      final beforeIndexes = before.getIndexes();
      final afterIndexes = after.getIndexes();
      final indexNames = <String>{...beforeIndexes.keys, ...afterIndexes.keys}.toList()..sort();

      for (final indexName in indexNames) {
        final oldIndex = beforeIndexes[indexName];
        final newIndex = afterIndexes[indexName];

        if (oldIndex == null && newIndex != null) {
          indexChanges.add(SchemaChange(
            kind: SchemaChangeKind.addIndex,
            table: displayName,
            currentIndex: newIndex,
          ));
        } else if (oldIndex != null && newIndex == null) {
          indexChanges.add(SchemaChange(
            kind: SchemaChangeKind.dropIndex,
            table: displayName,
            previousIndex: oldIndex,
          ));
        } else if (oldIndex != null && newIndex != null && oldIndex != newIndex) {
          indexChanges
            ..add(SchemaChange(
              kind: SchemaChangeKind.dropIndex,
              table: displayName,
              previousIndex: oldIndex,
            ))
            ..add(SchemaChange(
              kind: SchemaChangeKind.addIndex,
              table: displayName,
              currentIndex: newIndex,
            ));
        }
      }
    }

    changes
      ..addAll(createdTables)
      ..addAll(columnChanges.where((change) => change.getKind() != SchemaChangeKind.dropColumn))
      ..addAll(indexChanges.where((change) => change.getKind() == SchemaChangeKind.addIndex))
      ..addAll(indexChanges.where((change) => change.getKind() == SchemaChangeKind.dropIndex))
      ..addAll(columnChanges.where((change) => change.getKind() == SchemaChangeKind.dropColumn))
      ..addAll(droppedTables);

    return SchemaDiff(changes: changes);
  }
}
