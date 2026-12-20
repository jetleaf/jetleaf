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

import './schema_diff.dart';
import './schema_differ.dart';
import '../snapshot/schema_snapshot.dart';

/// {@template jetleaf_default_schema_differ}
/// Deterministic, additive-first [SchemaDiffer] used by the schema
/// synchronizer and the migration generator.
///
/// The differ treats the two snapshots as sets of named objects. Tables are
/// compared by lowercase name; for each table that exists on both sides, its
/// columns and indexes are compared the same way. Each difference becomes one
/// [SchemaChange] carrying the snapshot objects involved, and the final list is
/// re-ordered so that creation happens before alteration and removal happens
/// last:
///
/// 1. create table
/// 2. add column / alter column
/// 3. add index
/// 4. drop index
/// 5. drop column
/// 6. drop table
///
/// The ordering is what lets a migration script writer execute the changes
/// sequentially: a table exists before its columns are added, and dependent
/// objects are gone before the table is dropped.
///
/// ### Contract and invariants
/// - The output is deterministic: table, column and index names are collected
///   into sorted lists, so the same pair of snapshots always yields the same
///   change list.
/// - A renamed table, column or index appears as a removal plus an addition,
///   because matching is by name only; there is no rename detection.
/// - A changed column is one [SchemaChangeKind.alterColumn]; a changed index
///   yields two changes, a [SchemaChangeKind.dropIndex] and a
///   [SchemaChangeKind.addIndex]. In the final list the addition comes before
///   the removal, following the ordering above.
/// - New tables are created before any of their columns or indexes are
///   touched, and dropped tables are removed only after everything else.
/// - `SchemaColumn` and `SchemaIndex` equality decides whether a member
///   changed, so a default-value-only column change is still an alteration.
///
/// ### Notes
/// - The differ reads snapshots only; it never opens a connection or inspects
///   the live database.
/// - A table that exists only in the previous snapshot is dropped even if it
///   still has indexes, because the whole table is going away.
///
/// ### See Also
/// - [SchemaDiffer]
/// - [SchemaDiff]
/// - [SchemaChange]
/// - [SchemaChangeKind]
/// {@endtemplate}
final class DefaultSchemaDiffer implements SchemaDiffer {
  /// {@template jetleaf_default_schema_differ_class}
  /// Reflective [Class] handle for [DefaultSchemaDiffer].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it pairs a Dart type
  /// with the package that owns it, so type lookups and equality checks work
  /// without `dart:mirrors`. The handle is registered under
  /// [PackageNames.DATA] and is used by the runtime when this differ is
  /// registered or resolved as a pod, and by code that needs to compare type
  /// tokens.
  /// {@endtemplate}
  static final Class<DefaultSchemaDiffer> CLASS = Class<DefaultSchemaDiffer>(null, PackageNames.DATA);

  /// {@template jetleaf_default_schema_differ_constructor}
  /// Creates a stateless differ.
  ///
  /// All diffing state lives in locals inside [diff], so the instance stores
  /// nothing and a single `const DefaultSchemaDiffer()` can be shared across
  /// callers. Concurrent calls to [diff] do not interfere with each other.
  ///
  /// ### Returns
  /// A const instance. Any two instances are interchangeable.
  ///
  /// ### Example
  /// ```dart
  /// final differ = DefaultSchemaDiffer();
  /// final diff = differ.diff(previousSnapshot, currentSnapshot);
  /// ```
  /// {@endtemplate}
  ///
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
