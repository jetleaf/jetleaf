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
///
/// It records the physical name, the rendered database type and the
/// constraints that affect DDL: nullability, uniqueness and primary-key
/// membership, plus an optional default expression. Snapshots are compared to
/// decide whether a column was added, dropped or altered, and the migration
/// script writer reads the same values to render the statement.
///
/// A column is a value object: two columns are equal when all six properties
/// are equal, so a change to any of them shows up as an alteration in a diff.
///
/// ### Example
/// ```dart
/// const column = SchemaColumn(
///   name: 'email',
///   type: 'VARCHAR(255)',
///   nullable: false,
///   unique: true,
/// );
/// print(column.toJson());
/// // {name: email, type: VARCHAR(255), nullable: false, unique: true, primaryKey: false}
/// ```
///
/// ### See Also
/// - [SchemaTable], which groups columns by name.
/// - [ColumnMetadata], the entity mapping this is built from.
/// {@endtemplate}
final class SchemaColumn with EqualsAndHashCode {
  /// {@template jetleaf_schema_column_class}
  /// Reflective [Class] handle for [SchemaColumn].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<SchemaColumn> CLASS = Class<SchemaColumn>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_column_name_field}
  /// Physical column name.
  ///
  /// It is the name used in DDL and the key of the column in its table's map,
  /// and it is exposed by [getName].
  /// {@endtemplate}
  final String _name;

  /// {@template jetleaf_schema_column_type_field}
  /// Rendered database type, as produced by the dialect.
  ///
  /// It is dialect-specific text such as `VARCHAR(255)` or `TIMESTAMP`, not a
  /// Dart type name, and it is exposed by [getType].
  /// {@endtemplate}
  final String _type;

  /// {@template jetleaf_schema_column_nullable_field}
  /// Whether the column accepts nulls.
  ///
  /// It decides between `NULL` and `NOT NULL` in generated DDL and is exposed
  /// by [isNullable].
  /// {@endtemplate}
  final bool _nullable;

  /// {@template jetleaf_schema_column_unique_field}
  /// Whether the column has a unique constraint.
  ///
  /// It is exposed by [isUnique] and drives a `UNIQUE` clause in DDL.
  /// {@endtemplate}
  final bool _unique;

  /// {@template jetleaf_schema_column_primary_key_field}
  /// Whether the column is part of the primary key.
  ///
  /// It is exposed by [isPrimaryKey].
  /// {@endtemplate}
  final bool _primaryKey;

  /// {@template jetleaf_schema_column_default_value_field}
  /// Declared default expression, if any.
  ///
  /// It is `null` when the column has no default, and is exposed by
  /// [getDefaultValue]. Because equality includes it, a default-only change is
  /// reported as an alteration.
  /// {@endtemplate}
  final String? _defaultValue;

  /// {@template jetleaf_schema_column_constructor}
  /// Creates a column description.
  ///
  /// ### Parameters
  /// - [name]: the physical column name; required.
  /// - [type]: the rendered database type; required.
  /// - [nullable]: whether it accepts nulls; defaults to `true`.
  /// - [unique]: whether it has a unique constraint; defaults to `false`.
  /// - [primaryKey]: whether it is part of the primary key; defaults to
  ///   `false`.
  /// - [defaultValue]: the default expression, or `null`.
  ///
  /// The constructor validates nothing beyond the required arguments; it trusts
  /// the caller to pass a type string the target dialect understands.
  /// {@endtemplate}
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

  /// {@template jetleaf_schema_column_from_metadata}
  /// Builds a snapshot column from entity [column] metadata.
  ///
  /// This is the bridge from the mapped model to the snapshot: it copies the
  /// mapped column's name, nullability, uniqueness and id flag, and takes the
  /// already-rendered database type from the caller (normally the active
  /// dialect).
  ///
  /// ### Parameters
  /// - [column]: the mapped column; its name, nullability, uniqueness and id
  ///   flag are copied.
  /// - [type]: the already-rendered database type, usually from the dialect.
  ///
  /// ### Returns
  /// A [SchemaColumn] with no default value, since the mapping does not carry
  /// one into the snapshot.
  ///
  /// ### See Also
  /// - [ColumnMetadata]
  /// {@endtemplate}
  factory SchemaColumn.fromMetadata(ColumnMetadata column, String type) => SchemaColumn(
    name: column.getName(),
    type: type,
    nullable: column.isNullable(),
    unique: column.isUnique(),
    primaryKey: column.isId(),
  );

  /// {@template jetleaf_schema_column_from_json}
  /// Restores a column from JSON.
  ///
  /// It is the inverse of [toJson] and is used when a snapshot file is read
  /// back from disk.
  ///
  /// ### Parameters
  /// - [json]: a map produced by [toJson].
  ///
  /// ### Throws
  /// A type error when `name` or `type` is missing, since both are required.
  /// `nullable`, `unique` and `primaryKey` fall back to their constructor
  /// defaults when absent, and `defaultValue` is read as a string when present.
  /// {@endtemplate}
  factory SchemaColumn.fromJson(Map<String, Object?> json) => SchemaColumn(
    name: json['name']!.toString(),
    type: json['type']!.toString(),
    nullable: json['nullable'] as bool? ?? true,
    unique: json['unique'] as bool? ?? false,
    primaryKey: json['primaryKey'] as bool? ?? false,
    defaultValue: json['defaultValue']?.toString(),
  );

  /// {@template jetleaf_schema_column_get_name}
  /// Returns the physical column name.
  ///
  /// It is the name used in DDL and the key of the column in its table's map.
  /// {@endtemplate}
  String getName() => _name;

  /// {@template jetleaf_schema_column_get_type}
  /// Returns the rendered database type.
  ///
  /// This is the dialect-specific type text (for example `VARCHAR(255)`), not a
  /// Dart type.
  /// {@endtemplate}
  String getType() => _type;

  /// {@template jetleaf_schema_column_is_nullable}
  /// Returns `true` if the column accepts nulls.
  ///
  /// It mirrors the mapped column's nullability and decides between `NULL` and
  /// `NOT NULL` in generated DDL.
  /// {@endtemplate}
  bool isNullable() => _nullable;

  /// {@template jetleaf_schema_column_is_unique}
  /// Returns `true` if the column has a unique constraint.
  ///
  /// It mirrors the mapped column's uniqueness and drives a `UNIQUE` clause in
  /// DDL.
  /// {@endtemplate}
  bool isUnique() => _unique;

  /// {@template jetleaf_schema_column_is_primary_key}
  /// Returns `true` if the column is part of the primary key.
  ///
  /// It mirrors the mapped column's id flag.
  /// {@endtemplate}
  bool isPrimaryKey() => _primaryKey;

  /// {@template jetleaf_schema_column_get_default_value}
  /// Returns the declared default expression, if any.
  ///
  /// `null` when the column has no default.
  /// {@endtemplate}
  String? getDefaultValue() => _defaultValue;

  /// {@template jetleaf_schema_column_to_json}
  /// Serializes this column.
  ///
  /// ### Returns
  /// A map with `name`, `type`, `nullable`, `unique` and `primaryKey`, plus
  /// `defaultValue` only when it is non-null. [SchemaColumn.fromJson] reads it
  /// back. Omitting a null default keeps the stored document compact and lets
  /// the reader fall back to its default.
  /// {@endtemplate}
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
///
/// It holds the index name, the comma-separated column list it covers and
/// whether it enforces uniqueness. Snapshots diff indexes separately from
/// columns, so an index can be added or dropped without altering its table, and
/// a changed index surfaces as a drop followed by an add.
///
/// ### Example
/// ```dart
/// const index = SchemaIndex(
///   name: 'idx_users_email',
///   columnList: 'email',
///   unique: true,
/// );
/// print(index.toJson());
/// // {name: idx_users_email, columnList: email, unique: true}
/// ```
///
/// ### See Also
/// - [SchemaTable], which groups indexes by name.
/// - [EntityIndex], the entity mapping this is built from.
/// {@endtemplate}
final class SchemaIndex with EqualsAndHashCode {
  /// {@template jetleaf_schema_index_class}
  /// Reflective [Class] handle for [SchemaIndex].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<SchemaIndex> CLASS = Class<SchemaIndex>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_index_name_field}
  /// Physical index name.
  ///
  /// It is the name used in DDL and the key of the index in its table's map,
  /// exposed by [getName].
  /// {@endtemplate}
  final String _name;

  /// {@template jetleaf_schema_index_column_list_field}
  /// Comma-separated list of indexed columns.
  ///
  /// It preserves the declaration order of the columns, exposed by
  /// [getColumnList].
  /// {@endtemplate}
  final String _columnList;

  /// {@template jetleaf_schema_index_unique_field}
  /// Whether the index enforces uniqueness.
  ///
  /// Exposed by [isUnique] and rendered as a `UNIQUE` index in DDL.
  /// {@endtemplate}
  final bool _unique;

  /// {@template jetleaf_schema_index_constructor}
  /// Creates an index description.
  ///
  /// ### Parameters
  /// - [name]: the physical index name; required.
  /// - [columnList]: the comma-separated columns the index covers; required.
  /// - [unique]: whether it enforces uniqueness; defaults to `false`.
  /// {@endtemplate}
  const SchemaIndex({
    required String name,
    required String columnList,
    bool unique = false,
  })  : _name = name,
        _columnList = columnList,
        _unique = unique;

  /// {@template jetleaf_schema_index_from_metadata}
  /// Builds a snapshot index from entity [index] metadata.
  ///
  /// ### Parameters
  /// - [index]: the mapped index; its name, column list and uniqueness flag
  ///   are copied.
  ///
  /// ### Returns
  /// A [SchemaIndex] mirroring the mapped index.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  factory SchemaIndex.fromMetadata(EntityIndex index) => SchemaIndex(
    name: index.getName(),
    columnList: index.getColumnList(),
    unique: index.isUnique(),
  );

  /// {@template jetleaf_schema_index_from_json}
  /// Restores an index from JSON.
  ///
  /// It is the inverse of [toJson] and is used when a snapshot file is read
  /// back from disk.
  ///
  /// ### Parameters
  /// - [json]: a map produced by [toJson].
  ///
  /// ### Throws
  /// A type error when `name` or `columnList` is missing. `unique` falls back to
  /// `false` when absent.
  /// {@endtemplate}
  factory SchemaIndex.fromJson(Map<String, Object?> json) => SchemaIndex(
    name: json['name']!.toString(),
    columnList: json['columnList']!.toString(),
    unique: json['unique'] as bool? ?? false,
  );

  /// {@template jetleaf_schema_index_get_name}
  /// Returns the physical index name.
  ///
  /// It is the name used in DDL and the key of the index in its table's map.
  /// {@endtemplate}
  String getName() => _name;

  /// {@template jetleaf_schema_index_get_column_list}
  /// Returns the comma-separated column list.
  ///
  /// The order is the order the columns were declared in the index.
  /// {@endtemplate}
  String getColumnList() => _columnList;

  /// {@template jetleaf_schema_index_is_unique}
  /// Returns `true` for a unique index.
  ///
  /// A unique index rejects duplicate combinations of its columns.
  /// {@endtemplate}
  bool isUnique() => _unique;

  /// {@template jetleaf_schema_index_to_json}
  /// Serializes this index.
  ///
  /// ### Returns
  /// A map with `name`, `columnList` and `unique`, read back by
  /// [SchemaIndex.fromJson].
  /// {@endtemplate}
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
///
/// It groups a table's columns and indexes under its physical name. Both maps
/// are keyed by lowercase member name and are unmodifiable, so a snapshot can
/// be shared safely between the differ, the script writer and a repository
/// without one stage mutating what another sees.
///
/// The name keeps its original casing while the maps are case-insensitive by
/// key, which mirrors how the database treats identifiers and how the diff
/// matches tables to entity metadata.
///
/// ### See Also
/// - [SchemaColumn]
/// - [SchemaIndex]
/// - [SchemaSnapshot]
/// {@endtemplate}
final class SchemaTable with EqualsAndHashCode {
  /// {@template jetleaf_schema_table_class}
  /// Reflective [Class] handle for [SchemaTable].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<SchemaTable> CLASS = Class<SchemaTable>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_table_name_field}
  /// Physical table name, with its original casing.
  ///
  /// Exposed by [getName]. The snapshot stores the table under a lowercase
  /// key, so this field is the only place the declared casing survives.
  /// {@endtemplate}
  final String _name;

  /// {@template jetleaf_schema_table_columns_field}
  /// Columns keyed by lowercase physical name.
  ///
  /// The map is unmodifiable and exposed by [getColumns].
  /// {@endtemplate}
  final Map<String, SchemaColumn> _columns;

  /// {@template jetleaf_schema_table_indexes_field}
  /// Indexes keyed by lowercase physical name.
  ///
  /// The map is unmodifiable and exposed by [getIndexes].
  /// {@endtemplate}
  final Map<String, SchemaIndex> _indexes;

  /// {@template jetleaf_schema_table_constructor}
  /// Creates a table description.
  ///
  /// ### Parameters
  /// - [name]: the physical table name; required.
  /// - [columns]: columns keyed by lowercase name; empty by default.
  /// - [indexes]: indexes keyed by lowercase name; empty by default.
  ///
  /// Both maps are wrapped with [Map.unmodifiable], so later changes to the
  /// arguments do not affect this table. Keys are not normalized: callers must
  /// pass lowercase keys to keep lookups consistent.
  /// {@endtemplate}
  SchemaTable({
    required String name,
    Map<String, SchemaColumn> columns = const {},
    Map<String, SchemaIndex> indexes = const {},
  })  : _name = name,
        _columns = Map.unmodifiable(columns),
        _indexes = Map.unmodifiable(indexes);

  /// {@template jetleaf_schema_table_from_json}
  /// Restores a table from JSON.
  ///
  /// It is the inverse of [toJson] and is used when a snapshot file is read
  /// back from disk.
  ///
  /// ### Parameters
  /// - [json]: a map produced by [toJson].
  ///
  /// ### Behavior
  /// `columns` and `indexes` are decoded only when they are maps; absent or
  /// wrongly typed entries become empty. `name` is required and throws a type
  /// error when missing.
  /// {@endtemplate}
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

  /// {@template jetleaf_schema_table_get_name}
  /// Returns the physical table name.
  ///
  /// It keeps the casing of the entity's table mapping, even though the
  /// snapshot stores the table under a lowercase key.
  /// {@endtemplate}
  String getName() => _name;

  /// {@template jetleaf_schema_table_get_columns}
  /// Returns columns keyed by physical name.
  ///
  /// ### Returns
  /// An unmodifiable map. Use [copyWith] to obtain a table with different
  /// columns.
  /// {@endtemplate}
  Map<String, SchemaColumn> getColumns() => _columns;

  /// {@template jetleaf_schema_table_get_indexes}
  /// Returns indexes keyed by physical name.
  ///
  /// ### Returns
  /// An unmodifiable map. Use [copyWith] to obtain a table with different
  /// indexes.
  /// {@endtemplate}
  Map<String, SchemaIndex> getIndexes() => _indexes;

  /// {@template jetleaf_schema_table_copy_with}
  /// Returns a copy with [columns] and [indexes] replaced.
  ///
  /// The name is always preserved. This is the supported way to change an
  /// otherwise immutable table, because [getColumns] and [getIndexes] expose
  /// unmodifiable maps.
  ///
  /// ### Parameters
  /// - [columns]: the new column map, or `null` to keep the current one.
  /// - [indexes]: the new index map, or `null` to keep the current one.
  ///
  /// ### Returns
  /// A new [SchemaTable] with the same name.
  /// {@endtemplate}
  SchemaTable copyWith({
    Map<String, SchemaColumn>? columns,
    Map<String, SchemaIndex>? indexes,
  }) => SchemaTable(
    name: _name,
    columns: columns ?? _columns,
    indexes: indexes ?? _indexes,
  );

  /// {@template jetleaf_schema_table_to_json}
  /// Serializes this table.
  ///
  /// ### Returns
  /// A map with the table `name` and nested `columns` and `indexes` maps, each
  /// keyed by member name. [SchemaTable.fromJson] reads it back.
  /// {@endtemplate}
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
/// database only, so removed and renamed members can be detected. The previous
/// snapshot is loaded from a [SchemaSnapshotRepository], the current one is
/// built with [SchemaSnapshot.fromEntities], and the result of the diff becomes
/// a migration.
///
/// Tables are keyed by lowercase name, so lookups are case-insensitive while
/// each stored [SchemaTable] keeps its original casing.
///
/// ### See Also
/// - [SchemaTable]
/// - [SchemaSnapshotRepository]
/// - [SchemaDiff]
/// {@endtemplate}
final class SchemaSnapshot with EqualsAndHashCode {
  /// {@template jetleaf_schema_snapshot_class}
  /// Reflective [Class] handle for [SchemaSnapshot].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor: it identifies the
  /// type in the materialized runtime registry so `Class<T>()` comparisons and
  /// lookups work without `dart:mirrors`.
  /// {@endtemplate}
  static final Class<SchemaSnapshot> CLASS = Class<SchemaSnapshot>(null, PackageNames.DATA);

  /// {@template jetleaf_schema_snapshot_tables_field}
  /// Tables keyed by lowercase physical name.
  ///
  /// The map is unmodifiable and exposed by [getTables]. Lowercase keys make
  /// [getTable] case-insensitive.
  /// {@endtemplate}
  final Map<String, SchemaTable> _tables;

  /// {@template jetleaf_schema_snapshot_constructor}
  /// Creates a snapshot from [tables].
  ///
  /// ### Parameters
  /// - [tables]: tables keyed by lowercase name; empty by default.
  ///
  /// The map is wrapped with [Map.unmodifiable], so later changes to the
  /// argument do not affect this snapshot. Keys are not normalized: pass
  /// lowercase keys to keep [getTable] consistent.
  /// {@endtemplate}
  SchemaSnapshot({Map<String, SchemaTable> tables = const {}}) : _tables = Map.unmodifiable(tables);

  /// {@template jetleaf_schema_snapshot_from_json}
  /// Restores a snapshot from JSON.
  ///
  /// It is the inverse of [toJson] and is how a snapshot persisted by
  /// [FileSchemaSnapshotRepository] is read back.
  ///
  /// ### Parameters
  /// - [json]: a map produced by [toJson].
  ///
  /// ### Behavior
  /// `tables` is decoded only when it is a map; otherwise the snapshot is
  /// empty. Each entry is restored with [SchemaTable.fromJson].
  /// {@endtemplate}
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

  /// {@template jetleaf_schema_snapshot_from_entities}
  /// Builds a snapshot from entity metadata, rendering types through
  /// [columnType].
  ///
  /// This produces the "current" side of a generation diff directly from the
  /// mapped model, without inspecting the database. Each entity contributes one
  /// [SchemaTable] named after its table. Columns and indexes are keyed by
  /// lowercase name, so entities that map to the same table
  /// case-insensitively overwrite each other (last one wins).
  ///
  /// ### Parameters
  /// - [entities]: the mapped entities to record.
  /// - [columnType]: renders the database type for an entity column, usually
  ///   by delegating to the active dialect.
  ///
  /// ### Returns
  /// A snapshot whose tables are keyed by lowercase table name.
  ///
  /// ### See Also
  /// - [EntityMetadata]
  /// - [ColumnMetadata]
  /// {@endtemplate}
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

  /// {@template jetleaf_schema_snapshot_get_tables}
  /// Returns tables keyed by lowercase name.
  ///
  /// ### Returns
  /// An unmodifiable map. Use [getTable] for a case-insensitive single
  /// lookup.
  /// {@endtemplate}
  Map<String, SchemaTable> getTables() => _tables;

  /// {@template jetleaf_schema_snapshot_get_table}
  /// Returns the table named [name] (case-insensitive), if present.
  ///
  /// ### Parameters
  /// - [name]: the table name in any casing; it is lowercased before lookup.
  ///
  /// ### Returns
  /// The matching [SchemaTable], or `null` when no table has that name.
  /// {@endtemplate}
  SchemaTable? getTable(String name) => _tables[name.toLowerCase()];

  /// {@template jetleaf_schema_snapshot_is_empty}
  /// Returns `true` if no tables are recorded.
  ///
  /// An empty snapshot is what generation diffs against when no previous
  /// snapshot exists, so every table of the current model is reported as an
  /// addition.
  /// {@endtemplate}
  bool isEmpty() => _tables.isEmpty;

  /// {@template jetleaf_schema_snapshot_to_json}
  /// Serializes this snapshot.
  ///
  /// ### Returns
  /// A map with a single `tables` entry, keyed by lowercase table name.
  /// [SchemaSnapshot.fromJson] reads it back.
  /// {@endtemplate}
  Map<String, Object?> toJson() => {
    'tables': {for (final entry in _tables.entries) entry.key: entry.value.toJson()},
  };

  @override
  List<Object?> equalizedProperties() => [_tables];
}
