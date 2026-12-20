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

import 'column_metadata.dart';
import 'relationship_metadata.dart';

/// {@template jetleaf_entity_index}
/// Immutable metadata descriptor representing a **physical database index**
/// declared on an `@Entity` via `@Index` or `@Indexes`.
///
/// ### Usage Example
/// ```dart
/// const index = EntityIndex(
///   name: 'idx_users_email',
///   columnList: 'email',
///   unique: true,
/// );
/// print(index.getName()); // "idx_users_email"
/// print(index.isUnique()); // true
/// ```
///
/// ### See Also
/// - `Index`
/// - `Indexes`
/// - [EntityMetadata]
/// {@endtemplate}
final class EntityIndex with EqualsAndHashCode {
  /// {@template jetleaf_entity_index_class}
  /// Reflective [Class] handle for [EntityIndex].
  ///
  /// It names the descriptor for framework code that registers or resolves
  /// metadata through a [Class] rather than a Dart [Type]. The handle holds no
  /// instance state, so it is shared rather than created per index.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  static final Class<EntityIndex> CLASS = Class<EntityIndex>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_index_name_field}
  /// The resolved physical index name stored by this descriptor.
  ///
  /// It is the explicit name from `@Index`/`@Indexes` when one was declared, or
  /// the derived `idx_{table}_{columns}` name computed by
  /// `Index.getEffectiveName` otherwise. [getName] exposes it; the value is
  /// never null.
  ///
  /// ### See Also
  /// - [getName]
  /// {@endtemplate}
  final String _name;

  /// {@template jetleaf_entity_index_column_list_field}
  /// The comma-separated column specification of the index.
  ///
  /// It mirrors the `columnList` of the source `@Index` annotation, for
  /// example `'last_name, first_name DESC'`, and is returned unchanged by
  /// [getColumnList]. Parsing the specification is left to the dialect that
  /// emits the DDL.
  ///
  /// ### See Also
  /// - [getColumnList]
  /// {@endtemplate}
  final String _columnList;

  /// {@template jetleaf_entity_index_unique_field}
  /// Whether the index enforces a `UNIQUE` constraint.
  ///
  /// Defaults to `false` when the annotation does not request uniqueness.
  /// [isUnique] exposes it to schema generation.
  ///
  /// ### See Also
  /// - [isUnique]
  /// {@endtemplate}
  final bool _unique;

  /// {@template jetleaf_entity_index_constructor}
  /// Creates an immutable index descriptor.
  ///
  /// Instances are normally produced by `EntityMetadataBuilder` from
  /// `@Index`/`@Indexes` declarations, but the constructor is public so tests
  /// and custom metadata sources can build one directly.
  ///
  /// ### Parameters
  /// - [name]: the physical index name. Required and non-null.
  /// - [columnList]: the comma-separated column specification. Required.
  /// - [unique]: whether the index enforces uniqueness. Defaults to `false`.
  ///
  /// ### Example
  /// ```dart
  /// const index = EntityIndex(
  ///   name: 'idx_users_email',
  ///   columnList: 'email',
  ///   unique: true,
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  const EntityIndex({
    required String name,
    required String columnList,
    bool unique = false,
  })  : _name = name,
        _columnList = columnList,
        _unique = unique;

  /// {@template jetleaf_entity_index_get_name}
  /// Returns the resolved physical index name.
  ///
  /// The name is already resolved at construction, so callers receive the
  /// exact identifier a dialect should use in `CREATE INDEX` statements.
  ///
  /// ### Returns
  /// The non-null index name.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  String getName() => _name;

  /// {@template jetleaf_entity_index_get_column_list}
  /// Returns the comma-separated column specification of the index.
  ///
  /// The string is the raw annotation value, including any ordering keywords
  /// such as `DESC`; it is not split or normalized here.
  ///
  /// ### Returns
  /// The non-null column specification.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  String getColumnList() => _columnList;

  /// {@template jetleaf_entity_index_is_unique}
  /// Returns whether the index enforces a `UNIQUE` constraint.
  ///
  /// ### Returns
  /// `true` when the source annotation declared `unique: true`; otherwise
  /// `false`.
  ///
  /// ### See Also
  /// - [EntityIndex]
  /// {@endtemplate}
  bool isUnique() => _unique;

  @override
  List<Object?> equalizedProperties() => [_name, _columnList, _unique];
}

/// {@template jetleaf_entity_metadata}
/// Complete, immutable reflective descriptor for a persistent `@Entity` class
/// of type [T].
///
/// Built once per entity type by `EntityMetadataBuilder` and cached in
/// `EntityMetadataRegistry`. Provides dialects, schema generators, row mappers,
/// and repository executors with uniform access to table coordinates, column
/// mappings, relationships, indexes, and reflective field accessors.
///
/// ### Features
/// - Resolves primary key ([getIdColumn]), optimistic lock version
///   ([getVersionColumn]), and auditing columns ([getCreatedDateColumn],
///   [getLastModifiedDateColumn], [getCreatedByColumn],
///   [getLastModifiedByColumn]).
/// - Pre-computes insertable ([getInsertColumns]), updatable
///   ([getUpdateColumns]), and selectable ([getSelectColumns]) column lists.
/// - Instantiates new entities via [newInstance] and reads/writes attributes
///   reflectively via [readAttribute] and [writeAttribute].
///
/// ### See Also
/// - [ColumnMetadata]
/// - [RelationshipMetadata]
/// - [EntityIndex]
/// - `EntityMetadataBuilder`
/// - `EntityMetadataRegistry`
/// {@endtemplate}
@Generic(EntityMetadata)
final class EntityMetadata<T> with EqualsAndHashCode {
  /// {@template jetleaf_entity_metadata_class}
  /// Reflective [Class] handle for [EntityMetadata].
  ///
  /// It is the [Class] descriptor used when metadata is registered or looked
  /// up through generic APIs that work with [Class] rather than a concrete
  /// entity [Type]. The handle is stateless and shared.
  ///
  /// ### See Also
  /// - [EntityMetadata]
  /// {@endtemplate}
  static final Class<EntityMetadata> CLASS = Class<EntityMetadata>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_metadata_entity_class_field}
  /// The reflective [Class] handle of the mapped entity type [T].
  ///
  /// It is retained so [newInstance] can construct entities and so callers can
  /// inspect the entity class reflectively. [getEntityClass] exposes it.
  ///
  /// ### See Also
  /// - [getEntityClass]
  /// - [newInstance]
  /// {@endtemplate}
  final Class<T> _entityClass;

  /// {@template jetleaf_entity_metadata_entity_type_field}
  /// The Dart runtime [Type] of the mapped entity.
  ///
  /// Unlike [_entityClass], which is a reflective descriptor, this is the plain
  /// [Type] value used as a registry key and as part of equality. It is what
  /// [getEntityType] returns and what `EntityMetadataRegistry` indexes on.
  ///
  /// ### See Also
  /// - [getEntityType]
  /// {@endtemplate}
  final Type _entityType;

  /// {@template jetleaf_entity_metadata_simple_name_field}
  /// The unqualified simple name of the entity class.
  ///
  /// It is used in diagnostics such as the error raised by [writeAttribute]
  /// when a property is not mapped, and it is the input from which the builder
  /// derives a default table name. [getSimpleName] exposes it.
  ///
  /// ### See Also
  /// - [getSimpleName]
  /// {@endtemplate}
  final String _simpleName;

  /// {@template jetleaf_entity_metadata_table_name_field}
  /// The physical table or collection name.
  ///
  /// It is resolved by the builder from `@Table`, `@Entity` or the naming
  /// strategy, without catalog or schema. [getTableName] exposes it and
  /// [getQualifiedTableName] composes the qualified form.
  ///
  /// ### See Also
  /// - [getTableName]
  /// - [getQualifiedTableName]
  /// {@endtemplate}
  final String _tableName;

  /// {@template jetleaf_entity_metadata_catalog_field}
  /// The optional database catalog qualifier.
  ///
  /// It is `null` unless `@Table(catalog: ...)` declared one. [getCatalog]
  /// exposes it and [getQualifiedTableName] prefixes it when present.
  ///
  /// ### See Also
  /// - [getCatalog]
  /// {@endtemplate}
  final String? _catalog;

  /// {@template jetleaf_entity_metadata_schema_field}
  /// The optional database schema qualifier.
  ///
  /// It is `null` unless `@Table(schema: ...)` declared one. [getSchema]
  /// exposes it and [getQualifiedTableName] inserts it when present.
  ///
  /// ### See Also
  /// - [getSchema]
  /// {@endtemplate}
  final String? _schema;

  /// {@template jetleaf_entity_metadata_columns_field}
  /// The immutable list of mapped column descriptors.
  ///
  /// The constructor copies the supplied list with `List.unmodifiable`, so
  /// later changes to the builder's list cannot leak into the metadata.
  /// [getColumns] exposes the same instance.
  ///
  /// ### See Also
  /// - [getColumns]
  /// {@endtemplate}
  final List<ColumnMetadata> _columns;

  /// {@template jetleaf_entity_metadata_relationships_field}
  /// The immutable list of mapped association descriptors.
  ///
  /// Stored via `List.unmodifiable`; relationship properties are deliberately
  /// kept separate from [_columns] and [_fields]. [getRelationships] exposes
  /// the same instance.
  ///
  /// ### See Also
  /// - [getRelationships]
  /// {@endtemplate}
  final List<RelationshipMetadata> _relationships;

  /// {@template jetleaf_entity_metadata_indexes_field}
  /// The immutable list of declared index descriptors.
  ///
  /// Stored via `List.unmodifiable`. [getIndexes] exposes the same instance.
  ///
  /// ### See Also
  /// - [getIndexes]
  /// {@endtemplate}
  final List<EntityIndex> _indexes;

  /// {@template jetleaf_entity_metadata_fields_field}
  /// The immutable map of reflective [Field] handles keyed by property name.
  ///
  /// Only fields that were mapped as columns are present: `@Transient` fields,
  /// static and const fields, and relationship properties are excluded by the
  /// builder. [readAttribute] and [writeAttribute] resolve properties through
  /// this map, so an absent key means the property cannot be accessed
  /// reflectively. [getFields] exposes the same instance.
  ///
  /// ### See Also
  /// - [getFields]
  /// - [readAttribute]
  /// - [writeAttribute]
  /// {@endtemplate}
  final Map<String, Field> _fields;

  /// {@template jetleaf_entity_metadata_constructor}
  /// Creates immutable metadata for one entity type.
  ///
  /// Instances are normally built by `EntityMetadataBuilder` and cached by an
  /// `EntityMetadataRegistry`; the constructor is public so tests and custom
  /// registries can construct metadata directly.
  ///
  /// ### Parameters
  /// - [entityClass]: the reflective [Class] handle of [T].
  /// - [entityType]: the runtime [Type] of [T].
  /// - [simpleName]: the unqualified entity class name.
  /// - [tableName]: the physical table or collection name.
  /// - [catalog]: the optional catalog qualifier.
  /// - [schema]: the optional schema qualifier.
  /// - [columns]: the mapped columns; copied to an unmodifiable list.
  /// - [relationships]: the mapped associations; copied to an unmodifiable
  ///   list.
  /// - [indexes]: the declared indexes; copied to an unmodifiable list.
  /// - [fields]: the reflective field handles by property name; copied to an
  ///   unmodifiable map.
  ///
  /// ### See Also
  /// - [EntityMetadata]
  /// {@endtemplate}
  EntityMetadata({
    required Class<T> entityClass,
    required Type entityType,
    required String simpleName,
    required String tableName,
    String? catalog,
    String? schema,
    required List<ColumnMetadata> columns,
    required List<RelationshipMetadata> relationships,
    required List<EntityIndex> indexes,
    required Map<String, Field> fields,
  })  : _entityClass = entityClass,
        _entityType = entityType,
        _simpleName = simpleName,
        _tableName = tableName,
        _catalog = catalog,
        _schema = schema,
        _columns = List.unmodifiable(columns),
        _relationships = List.unmodifiable(relationships),
        _indexes = List.unmodifiable(indexes),
        _fields = Map.unmodifiable(fields);

  /// {@template jetleaf_entity_metadata_get_entity_class}
  /// Returns the reflective [Class] handle for the entity type [T].
  ///
  /// Use it when an API needs a [Class] rather than a plain [Type], for example
  /// to construct instances or to read annotations from the entity class.
  ///
  /// ### Returns
  /// The [Class] passed to the constructor; never null.
  ///
  /// ### See Also
  /// - [getEntityType]
  /// - [newInstance]
  /// {@endtemplate}
  Class<T> getEntityClass() => _entityClass;

  /// {@template jetleaf_entity_metadata_get_entity_type}
  /// Returns the Dart runtime [Type] of the entity.
  ///
  /// This is the value registries use as a key and equality uses to compare
  /// metadata. It is the plain [Type], not the reflective [Class] returned by
  /// [getEntityClass].
  ///
  /// ### Returns
  /// The entity [Type]; never null.
  ///
  /// ### See Also
  /// - [getEntityClass]
  /// {@endtemplate}
  Type getEntityType() => _entityType;

  /// {@template jetleaf_entity_metadata_get_simple_name}
  /// Returns the unqualified simple name of the entity class.
  ///
  /// It is the class name without a library or package prefix, as produced by
  /// the reflective class API. Diagnostics use it to identify the entity.
  ///
  /// ### Returns
  /// The simple class name; never null.
  /// {@endtemplate}
  String getSimpleName() => _simpleName;

  /// {@template jetleaf_entity_metadata_get_table_name}
  /// Returns the physical table or collection name.
  ///
  /// This is the unqualified name resolved by the builder; catalog and schema
  /// are not included. Use [getQualifiedTableName] when a statement needs the
  /// fully qualified identifier.
  ///
  /// ### Returns
  /// The table or collection name; never null.
  ///
  /// ### See Also
  /// - [getQualifiedTableName]
  /// {@endtemplate}
  String getTableName() => _tableName;

  /// {@template jetleaf_entity_metadata_get_catalog}
  /// Returns the database catalog qualifier, if configured.
  ///
  /// ### Returns
  /// The catalog declared by `@Table(catalog: ...)`, or `null` when the entity
  /// does not specify one.
  ///
  /// ### See Also
  /// - [getQualifiedTableName]
  /// {@endtemplate}
  String? getCatalog() => _catalog;

  /// {@template jetleaf_entity_metadata_get_schema}
  /// Returns the database schema qualifier, if configured.
  ///
  /// ### Returns
  /// The schema declared by `@Table(schema: ...)`, or `null` when the entity
  /// does not specify one.
  ///
  /// ### See Also
  /// - [getQualifiedTableName]
  /// {@endtemplate}
  String? getSchema() => _schema;

  /// {@template jetleaf_entity_metadata_get_columns}
  /// Returns the immutable list of all mapped [ColumnMetadata] entries.
  ///
  /// The list preserves the order in which the builder walked the entity
  /// fields, starting with the most derived class. It contains no relationship
  /// descriptors, which live in [getRelationships].
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list; never null.
  ///
  /// ### See Also
  /// - [getRelationships]
  /// - [getColumnByProperty]
  /// {@endtemplate}
  List<ColumnMetadata> getColumns() => _columns;

  /// {@template jetleaf_entity_metadata_get_relationships}
  /// Returns the immutable list of all mapped [RelationshipMetadata] entries.
  ///
  /// Each entry describes one association property, in builder walk order.
  /// Relationship properties are not part of [getColumns] or [getFields].
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list; never null.
  ///
  /// ### See Also
  /// - [getRelationshipByProperty]
  /// {@endtemplate}
  List<RelationshipMetadata> getRelationships() => _relationships;

  /// {@template jetleaf_entity_metadata_get_indexes}
  /// Returns the immutable list of all declared [EntityIndex] entries.
  ///
  /// It holds the single `@Index` declaration first, followed by the entries
  /// of `@Indexes`, in declaration order.
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty list; never null.
  /// {@endtemplate}
  List<EntityIndex> getIndexes() => _indexes;

  /// {@template jetleaf_entity_metadata_get_fields}
  /// Returns the immutable map of reflective [Field] handles by property name.
  ///
  /// Only column-mapped properties are present; transient fields, static and
  /// const fields, and relationship properties are absent. The map is the
  /// backing store for [readAttribute] and [writeAttribute].
  ///
  /// ### Returns
  /// An unmodifiable, possibly empty map; never null.
  ///
  /// ### See Also
  /// - [readAttribute]
  /// - [writeAttribute]
  /// {@endtemplate}
  Map<String, Field> getFields() => _fields;

  /// {@template jetleaf_entity_metadata_get_id_column}
  /// Returns the primary key (`@Id`) [ColumnMetadata], or `null` if none.
  ///
  /// It scans [getColumns] in order and returns the first column whose
  /// [ColumnMetadata.isId] is `true`. A well-formed entity has exactly one id
  /// column, enforced by the builder, so the first match is the identifier.
  ///
  /// ### Returns
  /// The id column, or `null` when the metadata has no id column (for example
  /// hand-built metadata).
  ///
  /// ### See Also
  /// - [getVersionColumn]
  /// {@endtemplate}
  ColumnMetadata? getIdColumn() {
    for (final column in _columns) {
      if (column.isId()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_version_column}
  /// Returns the optimistic lock version (`@DataVersion`) [ColumnMetadata],
  /// or `null` if none.
  ///
  /// The version column backs optimistic concurrency control: updates and
  /// deletes predicate on its current value and increment it. The scan returns
  /// the first column whose [ColumnMetadata.isVersion] is `true`.
  ///
  /// ### Returns
  /// The version column, or `null` when the entity is not versioned.
  ///
  /// ### See Also
  /// - [getIdColumn]
  /// {@endtemplate}
  ColumnMetadata? getVersionColumn() {
    for (final column in _columns) {
      if (column.isVersion()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_created_date_column}
  /// Returns the `@CreatedDate` [ColumnMetadata], or `null` if none.
  ///
  /// The auditing layer writes the creation timestamp into this column on
  /// insert. The scan returns the first column whose
  /// [ColumnMetadata.isCreatedDate] is `true`.
  ///
  /// ### Returns
  /// The created-date column, or `null` when auditing is not configured.
  ///
  /// ### See Also
  /// - [getLastModifiedDateColumn]
  /// {@endtemplate}
  ColumnMetadata? getCreatedDateColumn() {
    for (final column in _columns) {
      if (column.isCreatedDate()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_last_modified_date_column}
  /// Returns the `@LastModifiedDate` [ColumnMetadata], or `null` if none.
  ///
  /// The auditing layer refreshes this timestamp on insert and on every
  /// update. The scan returns the first column whose
  /// [ColumnMetadata.isLastModifiedDate] is `true`.
  ///
  /// ### Returns
  /// The last-modified-date column, or `null` when auditing is not configured.
  ///
  /// ### See Also
  /// - [getCreatedDateColumn]
  /// {@endtemplate}
  ColumnMetadata? getLastModifiedDateColumn() {
    for (final column in _columns) {
      if (column.isLastModifiedDate()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_created_by_column}
  /// Returns the `@CreatedBy` [ColumnMetadata], or `null` if none.
  ///
  /// The auditing layer stores the creator principal in this column on insert.
  /// The scan returns the first column whose [ColumnMetadata.isCreatedBy] is
  /// `true`.
  ///
  /// ### Returns
  /// The created-by column, or `null` when auditing is not configured.
  ///
  /// ### See Also
  /// - [getLastModifiedByColumn]
  /// {@endtemplate}
  ColumnMetadata? getCreatedByColumn() {
    for (final column in _columns) {
      if (column.isCreatedBy()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_last_modified_by_column}
  /// Returns the `@LastModifiedBy` [ColumnMetadata], or `null` if none.
  ///
  /// The auditing layer stores the last modifier principal in this column on
  /// insert and update. The scan returns the first column whose
  /// [ColumnMetadata.isLastModifiedBy] is `true`.
  ///
  /// ### Returns
  /// The last-modified-by column, or `null` when auditing is not configured.
  ///
  /// ### See Also
  /// - [getCreatedByColumn]
  /// {@endtemplate}
  ColumnMetadata? getLastModifiedByColumn() {
    for (final column in _columns) {
      if (column.isLastModifiedBy()) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_get_insert_columns}
  /// Returns the ordered columns that participate in `INSERT` statements.
  ///
  /// A column is included when [ColumnMetadata.isInsertable] is `true`, except
  /// an id column whose value the database generates
  /// ([ColumnMetadata.isDatabaseGenerated]). Version and auditing columns are
  /// kept when insertable, because their values are written on insert.
  ///
  /// ### Returns
  /// A new, mutable list in [getColumns] order. Mutating it does not affect the
  /// metadata.
  ///
  /// ### See Also
  /// - [getUpdateColumns]
  /// {@endtemplate}
  List<ColumnMetadata> getInsertColumns() {
    final result = <ColumnMetadata>[];
    for (final column in _columns) {
      if (!column.isInsertable()) continue;
      if (column.isId() && column.isDatabaseGenerated()) continue;
      result.add(column);
    }
    return result;
  }

  /// {@template jetleaf_entity_metadata_get_update_columns}
  /// Returns the ordered columns that participate in `UPDATE` statements.
  ///
  /// A column is included when [ColumnMetadata.isUpdatable] is `true` and it
  /// is not the id column. The optimistic lock version column is included: the
  /// update must write its incremented value, while the predicate compares the
  /// previous one.
  ///
  /// ### Returns
  /// A new, mutable list in [getColumns] order. Mutating it does not affect the
  /// metadata.
  ///
  /// ### See Also
  /// - [getInsertColumns]
  /// {@endtemplate}
  List<ColumnMetadata> getUpdateColumns() {
    final result = <ColumnMetadata>[];
    for (final column in _columns) {
      if (!column.isUpdatable()) continue;
      if (column.isId()) continue;
      result.add(column);
    }
    return result;
  }

  /// {@template jetleaf_entity_metadata_get_select_columns}
  /// Returns all columns eligible for `SELECT` projections.
  ///
  /// Every mapped column can be selected, so this returns the same immutable
  /// list as [getColumns] rather than filtering or copying.
  ///
  /// ### Returns
  /// The unmodifiable column list; never null.
  ///
  /// ### See Also
  /// - [getColumns]
  /// {@endtemplate}
  List<ColumnMetadata> getSelectColumns() => _columns;

  /// {@template jetleaf_entity_metadata_get_column_by_property}
  /// Looks up a [ColumnMetadata] by its Dart entity property name.
  ///
  /// The comparison is exact and case-sensitive, and the first matching column
  /// wins. Use [getColumnByName] to match the physical column name instead.
  ///
  /// ### Parameters
  /// - [property]: the Dart field name recorded on the column.
  ///
  /// ### Returns
  /// The matching column, or `null` when no column maps that property.
  ///
  /// ### See Also
  /// - [columnByProperty]
  /// - [getColumnByName]
  /// {@endtemplate}
  ColumnMetadata? getColumnByProperty(String property) {
    for (final column in _columns) {
      if (column.getProperty() == property) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_column_by_property}
  /// Alias of [getColumnByProperty].
  ///
  /// It exists for call sites that read more naturally without the `get`
  /// prefix; the lookup semantics, including case sensitivity and the `null`
  /// result, are identical.
  ///
  /// ### Parameters
  /// - [property]: the Dart field name recorded on the column.
  ///
  /// ### Returns
  /// The matching column, or `null` when none maps the property.
  ///
  /// ### See Also
  /// - [getColumnByProperty]
  /// {@endtemplate}
  ColumnMetadata? columnByProperty(String property) => getColumnByProperty(property);

  /// {@template jetleaf_entity_metadata_get_column_by_name}
  /// Looks up a [ColumnMetadata] by its physical column name.
  ///
  /// The comparison is case-insensitive: both the requested name and each
  /// column name are lower-cased before matching, and the first match wins.
  /// This suits dialect code that receives identifiers with varying casing.
  ///
  /// ### Parameters
  /// - [name]: the physical column or document key name.
  ///
  /// ### Returns
  /// The matching column, or `null` when no column has that name.
  ///
  /// ### See Also
  /// - [columnByName]
  /// - [getColumnByProperty]
  /// {@endtemplate}
  ColumnMetadata? getColumnByName(String name) {
    final lower = name.toLowerCase();
    for (final column in _columns) {
      if (column.getName().toLowerCase() == lower) {
        return column;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_column_by_name}
  /// Alias of [getColumnByName].
  ///
  /// It delegates directly, so the case-insensitive, first-match behaviour is
  /// unchanged.
  ///
  /// ### Parameters
  /// - [name]: the physical column or document key name.
  ///
  /// ### Returns
  /// The matching column, or `null` when none has that name.
  ///
  /// ### See Also
  /// - [getColumnByName]
  /// {@endtemplate}
  ColumnMetadata? columnByName(String name) => getColumnByName(name);

  /// {@template jetleaf_entity_metadata_get_relationship_by_property}
  /// Looks up a [RelationshipMetadata] by its Dart entity property name.
  ///
  /// The comparison is exact and case-sensitive, and the first matching
  /// association wins. Relationship properties are not part of [getColumns],
  /// so this is the way to resolve them.
  ///
  /// ### Parameters
  /// - [property]: the Dart field name of the association.
  ///
  /// ### Returns
  /// The matching relationship, or `null` when no association maps it.
  ///
  /// ### See Also
  /// - [relationshipByProperty]
  /// - [getRelationships]
  /// {@endtemplate}
  RelationshipMetadata? getRelationshipByProperty(String property) {
    for (final relationship in _relationships) {
      if (relationship.getProperty() == property) {
        return relationship;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_relationship_by_property}
  /// Alias of [getRelationshipByProperty].
  ///
  /// It delegates directly; matching stays exact, case-sensitive and
  /// first-match.
  ///
  /// ### Parameters
  /// - [property]: the Dart field name of the association.
  ///
  /// ### Returns
  /// The matching relationship, or `null` when none maps it.
  ///
  /// ### See Also
  /// - [getRelationshipByProperty]
  /// {@endtemplate}
  RelationshipMetadata? relationshipByProperty(String property) => getRelationshipByProperty(property);

  /// {@template jetleaf_entity_metadata_get_qualified_table_name}
  /// Returns the qualified table name.
  ///
  /// Qualifiers are prepended in catalog-then-schema order, each followed by a
  /// dot, so the result is `catalog.schema.table` when both are present,
  /// `schema.table` or `catalog.table` when only one is, and the bare table
  /// name otherwise.
  ///
  /// ### Returns
  /// The composed identifier; never null.
  ///
  /// ### Notes
  /// The check is for `null` only. An empty-string catalog or schema still
  /// contributes its dot to the result.
  ///
  /// ### See Also
  /// - [getTableName]
  /// - [getCatalog]
  /// - [getSchema]
  /// {@endtemplate}
  String getQualifiedTableName() {
    final buffer = StringBuffer();
    if (_catalog != null) {
      buffer.write('$_catalog.');
    }
    if (_schema != null) {
      buffer.write('$_schema.');
    }
    buffer.write(_tableName);
    return buffer.toString();
  }

  /// {@template jetleaf_entity_metadata_new_instance}
  /// Instantiates a new entity using its default zero-argument constructor.
  ///
  /// Row mappers call it to create the empty instance they then populate with
  /// [writeAttribute]. Because it relies on a no-argument constructor, an
  /// entity without one cannot be hydrated; the failure surfaces from the
  /// reflective [Class.newInstance] call.
  ///
  /// ### Returns
  /// A fresh instance of [T].
  ///
  /// ### See Also
  /// - [writeAttribute]
  /// - [getEntityClass]
  /// {@endtemplate}
  T newInstance() => _entityClass.newInstance();

  /// {@template jetleaf_entity_metadata_read_attribute}
  /// Reads the value of [property] from [instance].
  ///
  /// The property is resolved through the reflective field map produced at
  /// build time and its value is read reflectively.
  ///
  /// ### Parameters
  /// - [instance]: the entity to read from.
  /// - [property]: the Dart field name.
  ///
  /// ### Returns
  /// The field value, or `null` when the property is not mapped or its value
  /// is `null`. The two cases are not distinguished, so check [getFields] when
  /// you need to know whether a property exists.
  ///
  /// ### See Also
  /// - [writeAttribute]
  /// - [getFields]
  /// {@endtemplate}
  Object? readAttribute(T instance, String property) => _fields[property]?.getValue(instance);

  /// {@template jetleaf_entity_metadata_write_attribute}
  /// Writes [value] to [property] on [instance].
  ///
  /// It is the counterpart of [readAttribute] used when hydrating an entity
  /// from a row or document.
  ///
  /// ### Parameters
  /// - [instance]: the entity to mutate.
  /// - [property]: the Dart field name.
  /// - [value]: the value to assign; `null` is allowed for nullable fields.
  ///
  /// ### Throws
  /// - [IllegalArgumentException] when [property] is not mapped on the entity.
  /// - Whatever the reflective field setter throws when [value] is not
  ///   assignable to the field type.
  ///
  /// ### See Also
  /// - [readAttribute]
  /// - [getFields]
  /// {@endtemplate}
  void writeAttribute(T instance, String property, Object? value) {
    final field = _fields[property];
    if (field == null) {
      throw IllegalArgumentException('Property "$property" is not mapped on $_simpleName');
    }
    field.setValue(instance, value);
  }

  @override
  List<Object?> equalizedProperties() => [
    _entityType,
    _tableName,
    _columns,
    _relationships,
    _indexes,
  ];
}