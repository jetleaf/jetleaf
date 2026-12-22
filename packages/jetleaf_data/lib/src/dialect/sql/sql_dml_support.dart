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

import '../../mapping/entity_metadata.dart';
import '../base/sql_dialect.dart';
import '../../exception/mapping_exception.dart';

/// {@template jetleaf_sql_dml_support}
/// Mixin that supplies the row-changing SQL statements of a [SqlDialect].
///
/// It renders `INSERT`, `UPDATE` and `DELETE` statements for an
/// [EntityMetadata], using the dialect's placeholder style
/// ([SqlDialect.getParameterStyle]) and, where supported, a `RETURNING` clause
/// for generated ids. The statements contain placeholders only; values are
/// bound separately by the caller.
///
/// It is mixed into `AbstractSqlDialect` and relies on [SqlDialect] helpers
/// such as [SqlDialect.getQualifiedTable] and [SqlDialect.escapeIdentifier].
///
/// ### Contract and invariants
/// - `UPDATE` and `DELETE` address exactly one row by id, plus the version
///   column when optimistic locking is enabled.
/// - Placeholder numbering restarts at 1 for each statement.
///
/// ### See Also
/// - [SqlDialect]
/// - [EntityMetadata]
/// {@endtemplate}
mixin SqlDmlSupport on SqlDialect {
  @override
  String buildInsertQuery(EntityMetadata<dynamic> metadata) {
    final columns = metadata.getInsertColumns();
    final relationshipColumns = _relationshipColumnNames(metadata);
    final discriminatorColumn = metadata.getDiscriminatorValue() == null
        ? null
        : metadata.getDiscriminatorColumn();

    if (columns.isEmpty && relationshipColumns.isEmpty && discriminatorColumn == null) {
      return 'INSERT INTO ${getQualifiedTable(metadata)} DEFAULT VALUES';
    }

    final columnList = [
      ...columns.map((column) => escapeIdentifier(column.getName())),
      ...relationshipColumns.map(escapeIdentifier),
      if (discriminatorColumn != null) escapeIdentifier(discriminatorColumn),
    ].join(', ');
    final placeholders = List<String>.generate(
      columns.length + relationshipColumns.length + (discriminatorColumn == null ? 0 : 1),
      _placeholderAt,
    ).join(', ');

    final buffer = StringBuffer('INSERT INTO ${getQualifiedTable(metadata)} ($columnList) VALUES ($placeholders)');
    if (supportsReturning()) {
      final id = metadata.getIdColumn();
      if (id != null) {
        buffer.write(' RETURNING ${escapeIdentifier(id.getName())}');
      }
    }

    return buffer.toString();
  }

  /// {@template jetleaf_sql_dml_support_relationship_column_names}
  /// Resolves the owning to-one foreign-key column names to write.
  ///
  /// Relationship columns come after the mapped columns, in declaration
  /// order. A relationship whose target has no id column is skipped, as is one
  /// whose resolved name duplicates an explicitly mapped column.
  ///
  /// ### Parameters
  /// - [metadata]: the entity being written.
  ///
  /// ### Returns
  /// The physical column names, possibly empty.
  /// {@endtemplate}
  List<String> _relationshipColumnNames(EntityMetadata<dynamic> metadata) {
    final result = <String>[];
    for (final relationshipColumn in metadata.getRelationshipColumns()) {
      final target = getMetadataRegistry().getForType(relationshipColumn.getTargetEntity());
      final targetId = target.getIdColumn();
      if (targetId == null) continue;

      final name = relationshipColumn.resolveName(targetId.getName());
      if (metadata.getColumnByName(name) != null) continue;
      result.add(name);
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

  @override
  String buildUpdateQuery(EntityMetadata<dynamic> metadata) {
    final id = metadata.getIdColumn();
    if (id == null) {
      throw EntityMappingException(
        '${metadata.getSimpleName()} has no @Id column — cannot build UPDATE',
        entityType: metadata.getEntityType(),
      );
    }

    var position = 0;
    String next() => _placeholderAt(position++);

    final sets = [
      ...metadata
          .getUpdateColumns()
          .map((column) => '${escapeIdentifier(column.getName())} = ${next()}'),
      ..._relationshipColumnNames(metadata)
          .map((name) => '${escapeIdentifier(name)} = ${next()}'),
    ].join(', ');

    final buffer = StringBuffer('UPDATE ${getQualifiedTable(metadata)} SET $sets WHERE ${escapeIdentifier(id.getName())} = ${next()}');

    final version = metadata.getVersionColumn();
    if (version != null) {
      buffer.write(' AND ${escapeIdentifier(version.getName())} = ${next()}');
    }

    return buffer.toString();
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

    var position = 0;
    String next() => _placeholderAt(position++);

    final buffer = StringBuffer('DELETE FROM ${getQualifiedTable(metadata)} WHERE ${escapeIdentifier(id.getName())} = ${next()}');

    final version = metadata.getVersionColumn();
    if (version != null) {
      buffer.write(' AND ${escapeIdentifier(version.getName())} = ${next()}');
    }

    return buffer.toString();
  }
}