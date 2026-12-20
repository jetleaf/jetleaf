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

import '../../../mapping/column_metadata.dart';
import '../../../mapping/entity_metadata.dart';

/// {@template jetleaf_schema_column}
/// Immutable description of a single column in a schema snapshot.
/// {@endtemplate}
final class SchemaColumn with EqualsAndHashCode {
  /// Reflective [Class] handle for [SchemaColumn].
  static final Class<SchemaColumn> CLASS = Class<SchemaColumn>(null, PackageNames.DATA);

  final String _name;
  final String _type;
  final bool _nullable;
  final bool _unique;
  final bool _primaryKey;
  final String? _defaultValue;

  /// {@macro jetleaf_schema_column}
  const SchemaColumn({
    required String name,
    required String type,
    bool nullable = true,
    bool unique = false,
    bool primaryKey = false,
    String? defaultValue,
  })  : _name = name,
        _type = type,
        _nullable = nullable,
        _unique = unique,
        _primaryKey = primaryKey,
        _defaultValue = defaultValue;

  /// Builds a snapshot column from entity [column] metadata.
  factory SchemaColumn.fromMetadata(ColumnMetadata column, String type) => SchemaColumn(
        name: column.getName(),
        type: type,
        nullable: column.isNullable(),
        unique: column.isUnique(),
        primaryKey: column.isId(),
      );

  /// Restores a column from JSON.
  factory SchemaColumn.fromJson(Map<String, Object?> json) => SchemaColumn(
        name: json['name']!.toString(),
        type: json['type']!.toString(),
        nullable: json['nullable'] as bool? ?? true,
        unique: json['unique'] as bool? ?? false,
        primaryKey: json['primaryKey'] as bool? ?? false,
        defaultValue: json['defaultValue']?.toString(),
      );

  /// Returns the physical column name.
  String getName() => _name;

  /// Returns the rendered database type.
  String getType() => _type;

  /// Returns `true` if the column accepts nulls.
  bool isNullable() => _nullable;

  /// Returns `true` if the column has a unique constraint.
  bool isUnique() => _unique;

  /// Returns `true` if the column is the primary key.
  bool isPrimaryKey() => _primaryKey;

  /// Returns the declared default expression, if any.
  String? getDefaultValue() => _defaultValue;

  /// Serializes this column.
  Map<String, Object?> toJson() => {
        'name': _name,
        'type': _type,
        'nullable': _nullable,
        'unique': _unique,
        'primaryKey': _primaryKey,
        if (_defaultValue != null) 'defaultValue': _defaultValue,
      };

  @override
  List<Object?> equalizedProperties() => [_name, _type, _nullable, _unique, _primaryKey, _defaultValue];
}

/// {@template jetleaf_schema_index}
/// Immutable description of a single index in a schema snapshot.
/// {@endtemplate}
final class SchemaIndex with EqualsAndHashCode {
  /// Reflective [Class] handle for [SchemaIndex].
  static final Class<SchemaIndex> CLASS = Class<SchemaIndex>(null, PackageNames.DATA);

  final String _name;
  final String _columnList;
  final bool _unique;

  /// {@macro jetleaf_schema_index}
  const SchemaIndex({
    required String name,
    required String columnList,
    bool unique = false,
  })  : _name = name,
        _columnList = columnList,
        _unique = unique;

  /// Builds a snapshot index from entity [index] metadata.
  factory SchemaIndex.fromMetadata(EntityIndex index) => SchemaIndex(
        name: index.getName(),
        columnList: index.getColumnList(),
        unique: index.isUnique(),
      );

  /// Restores an index from JSON.
  factory SchemaIndex.fromJson(Map<String, Object?> json) => SchemaIndex(
        name: json['name']!.toString(),
        columnList: json['columnList']!.toString(),
        unique: json['unique'] as bool? ?? false,
      );

  /// Returns the physical index name.
  String getName() => _name;

  /// Returns the comma-separated column list.
  String getColumnList() => _columnList;

  /// Returns `true` for a unique index.
  bool isUnique() => _unique;

  /// Serializes this index.
  Map<String, Object?> toJson() => {
        'name': _name,
        'columnList': _columnList,
        'unique': _unique,
      };

  @override
  List<Object?> equalizedProperties() => [_name, _columnList, _unique];
}

/// {@template jetleaf_schema_table}
/// Immutable description of a single table in a schema snapshot.
/// {@endtemplate}
final class SchemaTable with EqualsAndHashCode {
  /// Reflective [Class] handle for [SchemaTable].
  static final Class<SchemaTable> CLASS = Class<SchemaTable>(null, PackageNames.DATA);

  final String _name;
  final Map<String, SchemaColumn> _columns;
  final Map<String, SchemaIndex> _indexes;

  /// {@macro jetleaf_schema_table}
  SchemaTable({
    required String name,
    Map<String, SchemaColumn> columns = const {},
    Map<String, SchemaIndex> indexes = const {},
  })  : _name = name,
        _columns = Map.unmodifiable(columns),
        _indexes = Map.unmodifiable(indexes);

  /// Restores a table from JSON.
  factory SchemaTable.fromJson(Map<String, Object?> json) {
    final columns = <String, SchemaColumn>{};
    final rawColumns = json['columns'];
    if (rawColumns is Map) {
      rawColumns.forEach((key, value) {
        columns[key.toString()] = SchemaColumn.fromJson(Map<String, Object?>.from(value as Map));
      });
    }

    final indexes = <String, SchemaIndex>{};
    final rawIndexes = json['indexes'];
    if (rawIndexes is Map) {
      rawIndexes.forEach((key, value) {
        indexes[key.toString()] = SchemaIndex.fromJson(Map<String, Object?>.from(value as Map));
      });
    }

    return SchemaTable(name: json['name']!.toString(), columns: columns, indexes: indexes);
  }

  /// Returns the physical table name.
  String getName() => _name;

  /// Returns columns keyed by physical name.
  Map<String, SchemaColumn> getColumns() => _columns;

  /// Returns indexes keyed by physical name.
  Map<String, SchemaIndex> getIndexes() => _indexes;

  /// Returns a copy with [columns] and [indexes] replaced.
  SchemaTable copyWith({
    Map<String, SchemaColumn>? columns,
    Map<String, SchemaIndex>? indexes,
  }) =>
      SchemaTable(
        name: _name,
        columns: columns ?? _columns,
        indexes: indexes ?? _indexes,
      );

  /// Serializes this table.
  Map<String, Object?> toJson() => {
        'name': _name,
        'columns': {for (final entry in _columns.entries) entry.key: entry.value.toJson()},
        'indexes': {for (final entry in _indexes.entries) entry.key: entry.value.toJson()},
      };

  @override
  List<Object?> equalizedProperties() => [_name, _columns, _indexes];
}

/// {@template jetleaf_schema_snapshot}
/// Point-in-time description of the persistent schema known to the
/// application.
///
/// Snapshots are what make entity-driven migration generation possible: a new
/// snapshot is diffed against the previous one instead of against the live
/// database only, so removed and renamed members can be detected.
/// {@endtemplate}
final class SchemaSnapshot with EqualsAndHashCode {
  /// Reflective [Class] handle for [SchemaSnapshot].
  static final Class<SchemaSnapshot> CLASS = Class<SchemaSnapshot>(null, PackageNames.DATA);

  final Map<String, SchemaTable> _tables;

  /// {@macro jetleaf_schema_snapshot}
  SchemaSnapshot({Map<String, SchemaTable> tables = const {}}) : _tables = Map.unmodifiable(tables);

  /// Restores a snapshot from JSON.
  factory SchemaSnapshot.fromJson(Map<String, Object?> json) {
    final tables = <String, SchemaTable>{};
    final rawTables = json['tables'];
    if (rawTables is Map) {
      rawTables.forEach((key, value) {
        tables[key.toString()] = SchemaTable.fromJson(Map<String, Object?>.from(value as Map));
      });
    }
    return SchemaSnapshot(tables: tables);
  }

  /// Builds a snapshot from entity metadata, rendering types through
  /// [columnType].
  factory SchemaSnapshot.fromEntities(
    Iterable<EntityMetadata<dynamic>> entities, {
    required String Function(EntityMetadata<dynamic>, ColumnMetadata) columnType,
  }) {
    final tables = <String, SchemaTable>{};

    for (final entity in entities) {
      final columns = <String, SchemaColumn>{};
      for (final column in entity.getColumns()) {
        columns[column.getName().toLowerCase()] = SchemaColumn.fromMetadata(
          column,
          columnType(entity, column),
        );
      }

      final indexes = <String, SchemaIndex>{};
      for (final index in entity.getIndexes()) {
        indexes[index.getName().toLowerCase()] = SchemaIndex.fromMetadata(index);
      }

      tables[entity.getTableName().toLowerCase()] = SchemaTable(
        name: entity.getTableName(),
        columns: columns,
        indexes: indexes,
      );
    }

    return SchemaSnapshot(tables: tables);
  }

  /// Returns tables keyed by lowercase name.
  Map<String, SchemaTable> getTables() => _tables;

  /// Returns the table named [name] (case-insensitive), if present.
  SchemaTable? getTable(String name) => _tables[name.toLowerCase()];

  /// Returns `true` if no tables are recorded.
  bool isEmpty() => _tables.isEmpty;

  /// Serializes this snapshot.
  Map<String, Object?> toJson() => {
        'tables': {for (final entry in _tables.entries) entry.key: entry.value.toJson()},
      };

  @override
  List<Object?> equalizedProperties() => [_tables];
}
