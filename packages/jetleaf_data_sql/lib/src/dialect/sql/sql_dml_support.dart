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
import 'package:jetleaf_data/jetleaf_data.dart';
import '../base/sql_dialect.dart';

/// {@template jetleaf_sql_dml_support}
/// Mixin that supplies the row-changing SQL statements of a [SqlDialect].
///
/// It renders `INSERT`, `UPDATE` and `DELETE` statements for an
/// [EntityMetadata], using the dialect's placeholder style
/// ([SqlDialect.getParameterStyle]) and, where supported, a `RETURNING` clause
/// for generated ids. The statements contain placeholders only; values are
/// bound separately by the caller.
///
/// The `...For` entry points accept an explicit column subset and an optional
/// table override. They exist so a persistence layer can split a hierarchy
/// write across several tables without knowing any SQL: it decides which
/// columns belong to which table and this mixin renders the statement. The
/// single-table methods are thin wrappers over them and keep their original
/// output.
///
/// It is mixed into `AbstractSqlDialect` and relies on [SqlDialect] helpers
/// such as [SqlDialect.getQualifiedTable] and [SqlDialect.escapeIdentifier].
///
/// ### Contract and invariants
/// - `UPDATE` and `DELETE` address exactly one row by their where columns,
///   which include the id and, when optimistic locking is enabled, the version
///   column.
/// - Placeholder numbering restarts at 1 for each statement and follows the
///   textual order: insert columns, then update assignments, then where
///   predicates.
/// - The explicit methods render exactly the supplied columns; they never add
///   relationship or discriminator columns on their own.
///
/// ### See Also
/// - [SqlDialect]
/// - [EntityMetadata]
/// - [ColumnMetadata]
/// {@endtemplate}
mixin SqlDmlSupport on SqlDialect {
  @override
  String buildInsertQuery(EntityMetadata<dynamic> metadata) {
    final discriminatorColumn = metadata.getDiscriminatorValue() == null
        ? null
        : metadata.getDiscriminatorColumn();

    return buildInsertQueryFor(metadata, [
      ...metadata.getInsertColumns(),
      ..._relationshipColumns(metadata),
      if (discriminatorColumn != null)
        ColumnMetadata(
          name: discriminatorColumn,
          property: discriminatorColumn,
          fieldType: String,
        ),
    ]);
  }

  /// {@template jetleaf_sql_dml_support_build_insert_query_for}
  /// Renders an `INSERT` for an explicit column subset.
  ///
  /// Use it when one entity row is split across several tables: pass the
  /// columns owned by one table and, when that table is not the entity's own,
  /// a [tableOverride]. Every supplied column becomes one escaped column name
  /// and one placeholder, in order.
  ///
  /// ### Parameters
  /// - [metadata]: the entity being written; supplies the table (unless
  ///   overridden), the identifier for `RETURNING`, and the catalog/schema.
  /// - [columns]: the columns to write, in bind order. An empty list renders
  ///   `DEFAULT VALUES`, matching an entity with nothing to insert.
  /// - [tableOverride]: an unqualified table name that replaces
  ///   [EntityMetadata.getTableName]; the metadata's catalog and schema still
  ///   qualify it.
  ///
  /// ### Returns
  /// The `INSERT` statement with placeholders and, when
  /// [SqlDialect.supportsReturning] and an id column exist,
  /// `RETURNING <id>`.
  ///
  /// ### See Also
  /// - [buildInsertQuery]
  /// - [buildUpdateQueryFor]
  /// - [buildDeleteQueryFor]
  /// {@endtemplate}
  @override
  String buildInsertQueryFor(
    EntityMetadata<dynamic> metadata,
    List<ColumnMetadata> columns, {
    String? tableOverride,
  }) {
    final table = _tableFor(metadata, tableOverride);

    if (columns.isEmpty) {
      return 'INSERT INTO $table DEFAULT VALUES';
    }

    final columnList = columns
        .map((column) => escapeIdentifier(column.getName()))
        .join(', ');
    final placeholders = List<String>.generate(columns.length, _placeholderAt).join(', ');

    final buffer = StringBuffer('INSERT INTO $table ($columnList) VALUES ($placeholders)');
    if (supportsReturning()) {
      final id = metadata.getIdColumn();
      if (id != null) {
        buffer.write(' RETURNING ${escapeIdentifier(id.getName())}');
      }
    }

    return buffer.toString();
  }

  /// {@template jetleaf_sql_dml_support_relationship_columns}
  /// Resolves the owning to-one foreign-key columns to write.
  ///
  /// Relationship columns come after the mapped columns, in declaration
  /// order. A relationship whose target has no id column is skipped, as is one
  /// whose resolved name duplicates an explicitly mapped column. The returned
  /// descriptors carry the target id's field type so callers can bind them
  /// like any other column.
  ///
  /// ### Parameters
  /// - [metadata]: the entity whose associations are resolved.
  ///
  /// ### Returns
  /// The relationship column descriptors, possibly empty.
  /// {@endtemplate}
  List<ColumnMetadata> _relationshipColumns(EntityMetadata<dynamic> metadata) {
    final result = <ColumnMetadata>[];
    for (final relationshipColumn in metadata.getRelationshipColumns()) {
      final target = getMetadataRegistry().getForType(relationshipColumn.getTargetEntity());
      final targetId = target.getIdColumn();
      if (targetId == null) continue;

      final name = relationshipColumn.resolveName(targetId.getName());
      if (metadata.getColumnByName(name) != null) continue;

      result.add(
        ColumnMetadata(
          name: name,
          property: relationshipColumn.getProperty(),
          fieldType: targetId.getFieldType(),
        ),
      );
    }
    return result;
  }

  /// {@template jetleaf_sql_dml_support_placeholder_at}
  /// Returns the bind placeholder for the 0-based parameter [index].
  ///
  /// The dialect's [SqlDialect.getParameterStyle] decides the syntax:
  /// `?` for positional question-mark engines, or `$1`, `$2`, ... (1-based)
  /// for dollar-numbered engines. It keeps insert, update and delete
  /// statements consistent with one another.
  ///
  /// ### Parameters
  /// - [index]: the zero-based position of the parameter in the statement.
  ///
  /// ### Returns
  /// The placeholder text for that position.
  /// {@endtemplate}
  String _placeholderAt(int index) => switch (getParameterStyle()) {
    SqlParameterStyle.questionMark => '?',
    SqlParameterStyle.dollarNumbered => '\$${index + 1}',
  };

  /// {@template jetleaf_sql_dml_support_table_for}
  /// Resolves the escaped table identifier for a statement.
  ///
  /// [tableOverride] replaces only the table name; the metadata's catalog and
  /// schema still qualify it, mirroring [SqlDialect.getQualifiedTable]. When
  /// no override is given the metadata's own qualified table is used.
  ///
  /// ### Parameters
  /// - [metadata]: the entity supplying the qualifiers.
  /// - [tableOverride]: an unqualified table name, or `null`.
  ///
  /// ### Returns
  /// The escaped, optionally qualified table identifier.
  /// {@endtemplate}
  String _tableFor(EntityMetadata<dynamic> metadata, String? tableOverride) {
    if (tableOverride == null) return getQualifiedTable(metadata);

    final table = escapeIdentifier(tableOverride);
    final schema = metadata.getSchema();
    final catalog = metadata.getCatalog();
    final prefix = [
      if (catalog != null) escapeIdentifier(catalog),
      if (schema != null) escapeIdentifier(schema),
    ].join('.');

    return prefix.isEmpty ? table : '$prefix.$table';
  }

  @override
  String buildUpdateQuery(EntityMetadata<dynamic> metadata) {
    final id = metadata.getIdColumn();
    if (id == null) {
      throw EntityMappingException(
        '${metadata.getSimpleName()} has no @Id column — cannot build UPDATE',
        entityType: metadata.getEntityType(),
      );
    }

    final version = metadata.getVersionColumn();

    return buildUpdateQueryFor(
      metadata,
      [...metadata.getUpdateColumns(), ..._relationshipColumns(metadata)],
      whereColumns: [id, ?version],
    );
  }

  /// {@template jetleaf_sql_dml_support_build_update_query_for}
  /// Renders an `UPDATE` for an explicit column subset and predicate.
  ///
  /// It is the hierarchy-aware form of [buildUpdateQuery]: a caller that
  /// stores one entity across several tables groups the columns per table and
  /// passes that table's predicate columns. Assignment placeholders come
  /// first, then the where placeholders, in the order given.
  ///
  /// ### Parameters
  /// - [metadata]: the entity being updated; supplies the table (unless
  ///   overridden) and the catalog/schema.
  /// - [columns]: the columns to assign, in bind order. Must not be empty.
  /// - [whereColumns]: the columns of the predicate, usually the id and the
  ///   previous version. Must not be empty, so no statement can update every
  ///   row by accident.
  /// - [tableOverride]: an unqualified table name that replaces
  ///   [EntityMetadata.getTableName].
  ///
  /// ### Returns
  /// `UPDATE <table> SET <column> = <placeholder>, ... WHERE <column> = <placeholder> AND ...`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [columns] or [whereColumns] is empty.
  ///
  /// ### See Also
  /// - [buildUpdateQuery]
  /// - [buildInsertQueryFor]
  /// {@endtemplate}
  @override
  String buildUpdateQueryFor(
    EntityMetadata<dynamic> metadata,
    List<ColumnMetadata> columns, {
    required List<ColumnMetadata> whereColumns,
    String? tableOverride,
  }) {
    if (columns.isEmpty) {
      throw IllegalArgumentException('Cannot build UPDATE for ${metadata.getSimpleName()}: no columns to assign');
    }
    if (whereColumns.isEmpty) {
      throw IllegalArgumentException('Cannot build UPDATE for ${metadata.getSimpleName()}: no where columns');
    }

    var position = 0;
    String next() => _placeholderAt(position++);

    final sets = columns
        .map((column) => '${escapeIdentifier(column.getName())} = ${next()}')
        .join(', ');
    final predicate = whereColumns
        .map((column) => '${escapeIdentifier(column.getName())} = ${next()}')
        .join(' AND ');

    return 'UPDATE ${_tableFor(metadata, tableOverride)} SET $sets WHERE $predicate';
  }

  @override
  String buildDeleteQuery(EntityMetadata<dynamic> metadata) {
    final id = metadata.getIdColumn();
    if (id == null) {
      throw EntityMappingException(
        '${metadata.getSimpleName()} has no @Id column — cannot build DELETE',
        entityType: metadata.getEntityType(),
      );
    }

    final version = metadata.getVersionColumn();

    return buildDeleteQueryFor(
      metadata,
      whereColumns: [id, ?version],
    );
  }

  /// {@template jetleaf_sql_dml_support_build_delete_query_for}
  /// Renders a `DELETE` for an explicit predicate table.
  ///
  /// A joined hierarchy deletes one table at a time, so the caller supplies
  /// the where columns of that table (usually the shared id) and optionally an
  /// ancestor table name. The placeholders are numbered from the predicate
  /// alone.
  ///
  /// ### Parameters
  /// - [metadata]: the entity being deleted; supplies the table (unless
  ///   overridden) and the catalog/schema.
  /// - [whereColumns]: the columns of the predicate. Must not be empty, so no
  ///   statement can delete every row by accident.
  /// - [tableOverride]: an unqualified table name that replaces
  ///   [EntityMetadata.getTableName].
  ///
  /// ### Returns
  /// `DELETE FROM <table> WHERE <column> = <placeholder> AND ...`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [whereColumns] is empty.
  ///
  /// ### See Also
  /// - [buildDeleteQuery]
  /// - [buildUpdateQueryFor]
  /// {@endtemplate}
  @override
  String buildDeleteQueryFor(
    EntityMetadata<dynamic> metadata, {
    required List<ColumnMetadata> whereColumns,
    String? tableOverride,
  }) {
    if (whereColumns.isEmpty) {
      throw IllegalArgumentException('Cannot build DELETE for ${metadata.getSimpleName()}: no where columns');
    }

    var position = 0;
    String next() => _placeholderAt(position++);

    final predicate = whereColumns
        .map((column) => '${escapeIdentifier(column.getName())} = ${next()}')
        .join(' AND ');

    return 'DELETE FROM ${_tableFor(metadata, tableOverride)} WHERE $predicate';
  }
}
