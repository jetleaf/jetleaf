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

import '../annotation/relationships.dart';
import './naming_strategies.dart';

/// {@template jetleaf_data_relationship_type}
/// Classifies the **cardinality** of an association between two persistent
/// entities.
///
/// `EntityMetadataBuilder` sets it from the relationship annotation found on
/// a field, and join planners and query parsers read it to decide whether a
/// property path points at one entity or a collection. [RelationshipMetadata]
/// exposes the value through [RelationshipMetadata.getType].
///
/// ### Contract and invariants
/// - [isToOne] and [isToMany] are exact opposites.
/// - Each value corresponds to exactly one relationship annotation.
///
/// ### See Also
/// - [RelationshipMetadata]
/// {@endtemplate}
enum RelationshipType {
  /// {@template jetleaf_data_relationship_type_one_to_one}
  /// A `@OneToOne` association: one owning entity maps to exactly one target.
  ///
  /// Counted as to-one. The owning side typically holds the join column,
  /// while the inverse side names the owning property with `mappedBy`.
  /// {@endtemplate}
  oneToOne,

  /// {@template jetleaf_data_relationship_type_one_to_many}
  /// A `@OneToMany` association: one owning entity maps to a collection of
  /// targets.
  ///
  /// Counted as to-many. It is normally the inverse side of a `@ManyToOne`
  /// and is usually declared with `mappedBy`.
  /// {@endtemplate}
  oneToMany,

  /// {@template jetleaf_data_relationship_type_many_to_one}
  /// A `@ManyToOne` association: many owning entities map to one target.
  ///
  /// Counted as to-one. The owning side usually holds the join column. The
  /// annotation defaults its fetch strategy to `FetchType.eager`.
  /// {@endtemplate}
  manyToOne,

  /// {@template jetleaf_data_relationship_type_many_to_many}
  /// A `@ManyToMany` association: many owning entities map to many targets.
  ///
  /// Counted as to-many. It is backed by a join table whose name and two join
  /// columns are recorded in [RelationshipMetadata].
  /// {@endtemplate}
  manyToMany;

  /// {@template jetleaf_data_relationship_type_is_to_one}
  /// Whether this association targets a single entity.
  ///
  /// ### Returns
  /// `true` for [oneToOne] and [manyToOne], `false` otherwise.
  /// {@endtemplate}
  bool isToOne() => this == oneToOne || this == manyToOne;

  /// {@template jetleaf_data_relationship_type_is_to_many}
  /// Whether this association targets a collection of entities.
  ///
  /// ### Returns
  /// The negation of [isToOne], i.e. `true` for [oneToMany] and [manyToMany].
  /// {@endtemplate}
  bool isToMany() => !isToOne();
}

/// {@template jetleaf_data_relationship_metadata}
/// Immutable reflective descriptor for one **entity association**
/// (`@OneToOne`, `@OneToMany`, `@ManyToOne` or `@ManyToMany`).
///
/// `EntityMetadataBuilder` creates one for every relationship field it finds,
/// copying the annotation's mapping options onto the descriptor. SQL dialects
/// use it to plan implicit joins across nested property paths (for example
/// `findByProfileBioContaining`), document dialects use it to resolve nested
/// dot-notation paths, and query parsers use it to follow a path from one
/// entity to another.
///
/// It records the owning property, the declared field type, the cardinality,
/// the resolved target entity, the optional join information, and the cascade
/// and fetch configuration.
///
/// ### Contract and invariants
/// - Instances are immutable; every value is fixed by the constructor.
/// - [getTargetEntity] is always set. [getTargetEntityName] is an optional
///   companion used by build-time tooling.
/// - [getCascade] may be empty but is never `null`.
/// - [getFetch] defaults to [FetchType.lazy].
///
/// ### See Also
/// - [RelationshipType]
/// - `EntityMetadata`
/// {@endtemplate}
final class RelationshipMetadata with EqualsAndHashCode {
  /// {@template jetleaf_data_relationship_metadata_field_property}
  /// Dart field name of the association on the owning entity.
  ///
  /// Query parsers match property path segments against it and reflection
  /// uses it to read the field. Read through [getProperty].
  /// {@endtemplate}

  final String _property;
  /// {@template jetleaf_data_relationship_metadata_field_type}
  /// Declared Dart [Type] of the association field.
  ///
  /// For a to-many association this is the collection type (for example
  /// `List<Order>`), not the element type. It is used when the annotation does
  /// not declare an explicit target. Read through [getFieldType].
  /// {@endtemplate}
  final Type _fieldType;
  /// {@template jetleaf_data_relationship_metadata_field_type_cardinality}
  /// Cardinality of the association.
  ///
  /// Read through [getType] and classified by [RelationshipType].
  /// {@endtemplate}
  final RelationshipType _type;
  /// {@template jetleaf_data_relationship_metadata_field_target_entity}
  /// Resolved [Type] of the association target.
  ///
  /// Comes from the annotation's `targetEntity` when set, otherwise from the
  /// field type (or its generic element type). It is the runtime lookup key
  /// into the entity metadata registry. Read through [getTargetEntity].
  /// {@endtemplate}
  final Type _targetEntity;
  /// {@template jetleaf_data_relationship_metadata_field_target_entity_name}
  /// Optional name of the association target.
  ///
  /// `null` in runtime metadata, because the builder resolves the target to a
  /// [Type] directly. Build-time tooling, which analyzes sources without a
  /// runtime [Type], can record the name and later resolve it through a
  /// name-based metadata resolver. Read through [getTargetEntityName].
  /// {@endtemplate}
  final String? _targetEntityName;
  /// {@template jetleaf_data_relationship_metadata_field_mapped_by}
  /// Property on the inverse side that owns the foreign-key mapping.
  ///
  /// Set from the annotation's `mappedBy`; `null` on the owning side or when
  /// the association is unidirectional. Read through [getMappedBy].
  /// {@endtemplate}
  final String? _mappedBy;
  /// {@template jetleaf_data_relationship_metadata_field_join_column}
  /// Join column on the owning table.
  ///
  /// Set from the annotation's `joinColumn`; `null` lets the dialect derive a
  /// default name. Read through [getJoinColumn].
  /// {@endtemplate}
  final String? _joinColumn;
  /// {@template jetleaf_data_relationship_metadata_field_join_table}
  /// Intermediate join table for a many-to-many association.
  ///
  /// Set from the annotation's `joinTable`; `null` for associations that do
  /// not use a join table. Read through [getJoinTable].
  /// {@endtemplate}
  final String? _joinTable;
  /// {@template jetleaf_data_relationship_metadata_field_inverse_join_column}
  /// Target-side foreign-key column inside the join table.
  ///
  /// Set from the annotation's `inverseJoinColumn`; `null` when not declared.
  /// Read through [getInverseJoinColumn].
  /// {@endtemplate}
  final String? _inverseJoinColumn;
  /// {@template jetleaf_data_relationship_metadata_field_cascade}
  /// Cascade operations propagated to the target entities.
  ///
  /// Defaults to an empty list. Read through [getCascade] and test individual
  /// operations with [hasCascade].
  /// {@endtemplate}
  final List<CascadeType> _cascade;
  /// {@template jetleaf_data_relationship_metadata_field_fetch}
  /// Fetch strategy for loading the association.
  ///
  /// Defaults to [FetchType.lazy], but the concrete value comes from the
  /// annotation, so a `@ManyToOne` carries [FetchType.eager] unless it says
  /// otherwise. Read through [getFetch].
  /// {@endtemplate}
  final FetchType _fetch;
  /// {@template jetleaf_data_relationship_metadata_field_optional}
  /// Whether the association may be absent.
  ///
  /// Defaults to `true`. The builder copies `optional` only from `@OneToOne`
  /// and `@ManyToOne`; collection associations keep the default. Read through
  /// [isOptional].
  /// {@endtemplate}
  final bool _optional;

  /// {@template jetleaf_data_relationship_metadata_field_is_element_collection}
  /// Whether the association was declared with `@ElementCollection`.
  ///
  /// Element collections have no target entity identity: their values live in
  /// a child table (or document key) keyed by the owning id. Read through
  /// [isElementCollection].
  /// {@endtemplate}
  final bool _isElementCollection;

  /// {@template jetleaf_data_relationship_metadata_field_collection_table}
  /// Child table or collection name declared by `@CollectionTable`.
  ///
  /// `null` when the field is not an element collection or the annotation left
  /// the name to be derived. Read through [getCollectionTable].
  /// {@endtemplate}
  final String? _collectionTable;

  /// {@template jetleaf_data_relationship_metadata_field_value_column}
  /// Value column of an element-collection table.
  ///
  /// Set from `@CollectionTable.valueColumn`; `null` lets the write path derive
  /// a default. Read through [getValueColumn].
  /// {@endtemplate}
  final String? _valueColumn;

  /// {@template jetleaf_data_relationship_metadata_field_mapped_collection}
  /// Storage key declared by `@MappedCollection`, or `null`.
  ///
  /// Read through [getMappedCollection].
  /// {@endtemplate}
  final String? _mappedCollection;
  /// {@template jetleaf_data_relationship_metadata_field_map_key_type}
  /// Key type of a `Map` element collection, or `null` for non-map fields.
  ///
  /// [RelationshipMetadata.getTargetEntity] holds the map's value type in that
  /// case. Read through [getMapKeyType].
  /// {@endtemplate}
  final Type? _mapKeyType;
  
  /// {@template jetleaf_data_relationship_metadata_field_orphan_removal}
  /// Whether elements removed from a to-many collection are deleted.
  ///
  /// Set from the annotation's `orphanRemoval`; `false` on associations that
  /// do not declare it. When `true`, the persistence context schedules a
  /// removed element for deletion instead of only unlinking its foreign key.
  /// Read through [isOrphanRemoval].
  /// {@endtemplate}
  final bool _orphanRemoval;

  /// {@template jetleaf_data_relationship_metadata_constructor}
  /// Creates an immutable relationship descriptor.
  ///
  /// The constructor is `const` and every argument is named. Most code does
  /// not call it directly: `EntityMetadataBuilder` builds instances from a
  /// reflected relationship field. Construct it yourself only in tests or
  /// tooling that synthesizes mapping information.
  ///
  /// ### Parameters
  /// | Parameter | Default | Meaning |
  /// | --- | --- | --- |
  /// | `property` | required | Dart field name on the owning entity. |
  /// | `fieldType` | required | Declared Dart type of the field. |
  /// | `type` | required | Cardinality of the association. |
  /// | `targetEntity` | required | Resolved target [Type]. |
  /// | `targetEntityName` | `null` | Target name for build-time tooling. |
  /// | `mappedBy` | `null` | Inverse-side owning property. |
  /// | `joinColumn` | `null` | Join column on the owning table. |
  /// | `joinTable` | `null` | Join table for many-to-many associations. |
  /// | `inverseJoinColumn` | `null` | Target-side column in the join table. |
  /// | `cascade` | `const []` | Cascade operations. |
  /// | `fetch` | `FetchType.lazy` | Fetch strategy. |
  /// | `optional` | `true` | Whether the association may be absent. |
  /// | `isElementCollection` | `false` | Whether the association is an element collection. |
  /// | `collectionTable` | `null` | Child table or collection name for element collections. |
  /// | `valueColumn` | `null` | Value column of an element-collection table. |
  /// | `mappedCollection` | `null` | Storage key declared by `@MappedCollection`. |
  /// | `mapKeyType` | `null` | Key type when the element collection is a `Map`. |
  /// | `orphanRemoval` | `false` | Whether removed collection elements are deleted. |
  ///
  /// ### Example
  /// ```dart
  /// const relationship = RelationshipMetadata(
  ///   property: 'target',
  ///   fieldType: Object,
  ///   type: RelationshipType.oneToOne,
  ///   targetEntity: Object,
  ///   joinColumn: 'target_id',
  /// );
  /// ```
  /// {@endtemplate}
  const RelationshipMetadata({
    required String property,
    required Type fieldType,
    required RelationshipType type,
    required Type targetEntity,
    String? targetEntityName,
    String? mappedBy,
    String? joinColumn,
    String? joinTable,
    String? inverseJoinColumn,
    List<CascadeType> cascade = const [],
    FetchType fetch = FetchType.lazy,
    bool optional = true,
    bool isElementCollection = false,
    String? collectionTable,
    String? valueColumn,
    String? mappedCollection,
    Type? mapKeyType,
    bool orphanRemoval = false,
  })  : _property = property,
        _fieldType = fieldType,
        _type = type,
        _targetEntity = targetEntity,
        _targetEntityName = targetEntityName,
        _mappedBy = mappedBy,
        _joinColumn = joinColumn,
        _joinTable = joinTable,
        _inverseJoinColumn = inverseJoinColumn,
        _cascade = cascade,
        _fetch = fetch,
        _optional = optional,
        _isElementCollection = isElementCollection,
        _collectionTable = collectionTable,
        _valueColumn = valueColumn,
        _mappedCollection = mappedCollection,
        _mapKeyType = mapKeyType,
        _orphanRemoval = orphanRemoval;

  /// {@template jetleaf_data_relationship_metadata_get_property}
  /// Returns the Dart field name of the association.
  ///
  /// ### Returns
  /// The owning property name fixed at construction, never `null`.
  /// {@endtemplate}
  String getProperty() => _property;

  /// {@template jetleaf_data_relationship_metadata_get_field_type}
  /// Returns the declared Dart [Type] of the association field.
  ///
  /// ### Returns
  /// The collection type for a to-many association, otherwise the entity type.
  /// {@endtemplate}
  Type getFieldType() => _fieldType;

  /// {@template jetleaf_data_relationship_metadata_get_type}
  /// Returns the cardinality of the association.
  ///
  /// ### Returns
  /// A [RelationshipType]; use [RelationshipType.isToOne] or
  /// [RelationshipType.isToMany] to classify it.
  /// {@endtemplate}
  RelationshipType getType() => _type;

  /// {@template jetleaf_data_relationship_metadata_get_target_entity}
  /// Returns the resolved [Type] of the association target.
  ///
  /// This is the runtime lookup key into the entity metadata registry when no
  /// target name is available.
  ///
  /// ### Returns
  /// The explicit `targetEntity` from the annotation, or the field type (or
  /// its generic element type) when none was declared.
  /// {@endtemplate}
  Type getTargetEntity() => _targetEntity;

  /// {@template jetleaf_data_relationship_metadata_get_target_entity_name}
  /// Returns the target entity name, when one was recorded.
  ///
  /// Runtime metadata resolves the target through [getTargetEntity] and
  /// leaves this `null`. Build-time tooling has no [Type] for analyzed
  /// sources, so it records the name here and resolves it through a
  /// name-based metadata resolver.
  ///
  /// ### Returns
  /// The recorded name, or `null` when the target is resolved by type.
  /// {@endtemplate}
  String? getTargetEntityName() => _targetEntityName;

  /// {@template jetleaf_data_relationship_metadata_get_mapped_by}
  /// Returns the inverse-side property that owns the mapping.
  ///
  /// ### Returns
  /// The `mappedBy` value, or `null` for the owning side or a unidirectional
  /// association.
  /// {@endtemplate}
  String? getMappedBy() => _mappedBy;

  /// {@template jetleaf_data_relationship_metadata_get_join_column}
  /// Returns the join column on the owning table.
  ///
  /// ### Returns
  /// The declared column name, or `null` when the dialect should derive a
  /// default.
  /// {@endtemplate}
  String? getJoinColumn() => _joinColumn;

  /// {@template jetleaf_data_relationship_metadata_get_join_table}
  /// Returns the intermediate join table for a many-to-many association.
  ///
  /// ### Returns
  /// The declared table name, or `null` when no join table applies.
  /// {@endtemplate}
  String? getJoinTable() => _joinTable;

  /// {@template jetleaf_data_relationship_metadata_get_inverse_join_column}
  /// Returns the target-side foreign-key column inside the join table.
  ///
  /// ### Returns
  /// The declared column name, or `null` when not declared.
  /// {@endtemplate}
  String? getInverseJoinColumn() => _inverseJoinColumn;

  /// {@template jetleaf_data_relationship_metadata_get_cascade}
  /// Returns the cascade operations configured on the association.
  ///
  /// ### Returns
  /// The stored list, never `null`; it is empty when nothing was configured.
  /// The list is returned as-is, not copied, so callers must not mutate it.
  /// Use [hasCascade] to test a single operation.
  /// {@endtemplate}
  List<CascadeType> getCascade() => _cascade;

  /// {@template jetleaf_data_relationship_metadata_get_fetch}
  /// Returns the fetch strategy of the association.
  ///
  /// ### Returns
  /// The configured [FetchType], [FetchType.lazy] by default.
  /// {@endtemplate}
  FetchType getFetch() => _fetch;

  /// {@template jetleaf_data_relationship_metadata_is_optional}
  /// Whether the association may be absent.
  ///
  /// ### Returns
  /// `true` when the association is optional, which is the default and the
  /// only value collection associations currently carry.
  /// {@endtemplate}
  bool isOptional() => _optional;

  /// {@template jetleaf_data_relationship_metadata_is_element_collection}
  /// Whether the association is an `@ElementCollection`.
  ///
  /// ### Returns
  /// `true` when the field was mapped from `@ElementCollection`; otherwise
  /// `false`.
  /// {@endtemplate}
  bool isElementCollection() => _isElementCollection;

  /// {@template jetleaf_data_relationship_metadata_get_collection_table}
  /// Returns the child table or collection name for an element collection.
  ///
  /// ### Returns
  /// The `@CollectionTable(name: ...)` value, or `null`.
  /// {@endtemplate}
  String? getCollectionTable() => _collectionTable;

  /// {@template jetleaf_data_relationship_metadata_get_value_column}
  /// Returns the value column of an element-collection table.
  ///
  /// ### Returns
  /// The `@CollectionTable(valueColumn: ...)` value, or `null` when it was not
  /// declared and the write path should derive one.
  /// {@endtemplate}
  String? getValueColumn() => _valueColumn;

  /// {@template jetleaf_data_relationship_metadata_resolve_collection_table}
  /// Resolves the element-collection table name.
  ///
  /// Uses the declared `@CollectionTable.name`, otherwise
  /// `<owner table>_<snake property>`.
  ///
  /// ### Parameters
  /// - [ownerTable]: physical table of the owning entity.
  /// {@endtemplate}
  String resolveCollectionTable(String ownerTable) =>
      _collectionTable ?? '${ownerTable}_${SnakeCaseNamingStrategy.toSnakeCase(_property)}';

  /// {@template jetleaf_data_relationship_metadata_resolve_join_column}
  /// Resolves the owner foreign-key column of an element-collection table.
  ///
  /// Uses the declared `@CollectionTable.joinColumn`, otherwise
  /// `<owner table>_<owner id column>`.
  ///
  /// ### Parameters
  /// - [ownerTable]: physical table of the owning entity.
  /// - [ownerIdColumn]: physical id column of the owning entity.
  /// {@endtemplate}
  String resolveJoinColumn(String ownerTable, String ownerIdColumn) =>
      _joinColumn ?? '${ownerTable}_$ownerIdColumn';

  /// {@template jetleaf_data_relationship_metadata_resolve_value_column}
  /// Resolves the value column of an element-collection table.
  ///
  /// Uses the declared `@CollectionTable.valueColumn`, otherwise the snake-cased
  /// property name.
  /// {@endtemplate}
  String resolveValueColumn() => _valueColumn ?? SnakeCaseNamingStrategy.toSnakeCase(_property);

  /// {@template jetleaf_data_relationship_metadata_resolve_map_key_column}
  /// Resolves the key column of a `Map` element-collection table.
  ///
  /// Uses the declared `@MappedCollection(name: ...)`, otherwise `key`.
  /// {@endtemplate}
  String resolveMapKeyColumn() => _mappedCollection ?? 'key';

  /// {@template jetleaf_data_relationship_metadata_get_mapped_collection}
  /// Returns the storage key declared by `@MappedCollection`, or `null`.
  /// {@endtemplate}
  String? getMappedCollection() => _mappedCollection;

  /// {@template jetleaf_data_relationship_metadata_get_map_key_type}
  /// Returns the key type of a `Map` element collection, or `null`.
  ///
  /// ### Returns
  /// The first generic argument of a `Map<K, V>` field; [getTargetEntity]
  /// returns the value type for such a field.
  /// {@endtemplate}
  Type? getMapKeyType() => _mapKeyType;

  /// {@template jetleaf_data_relationship_metadata_is_map_collection}
  /// Returns `true` when this element collection maps a `Map` field.
  /// {@endtemplate}
  bool isMapCollection() => _mapKeyType != null;

  /// {@template jetleaf_data_relationship_metadata_is_orphan_removal}
  /// Whether elements removed from a to-many collection are deleted.
  ///
  /// ### Returns
  /// `true` when the association declared `orphanRemoval`, otherwise `false`
  /// (the default). Only meaningful for to-many associations; the persistence
  /// context reads it while detecting managed collection changes.
  /// {@endtemplate}
  bool isOrphanRemoval() => _orphanRemoval;

  /// {@template jetleaf_data_relationship_metadata_has_cascade}
  /// Whether a cascade operation applies to the association.
  ///
  /// [CascadeType.all] implies every operation, so the check succeeds when
  /// either `all` or [type] is present in [getCascade].
  ///
  /// ### Parameters
  /// - [type]: the cascade operation to test.
  ///
  /// ### Returns
  /// `true` when the operation is configured, directly or through
  /// [CascadeType.all].
  /// {@endtemplate}
  bool hasCascade(CascadeType type) =>
      _cascade.contains(CascadeType.all) || _cascade.contains(type);

  /// {@template jetleaf_data_relationship_metadata_is_to_one}
  /// Whether the association targets a single entity.
  ///
  /// ### Returns
  /// The result of [RelationshipType.isToOne] for [getType].
  /// {@endtemplate}
  bool isToOne() => _type.isToOne();

  /// {@template jetleaf_data_relationship_metadata_is_to_many}
  /// Whether the association targets a collection of entities.
  ///
  /// ### Returns
  /// The result of [RelationshipType.isToMany] for [getType].
  /// {@endtemplate}
  bool isToMany() => _type.isToMany();

  @override
  List<Object?> equalizedProperties() => [
    _property,
    _fieldType,
    _type,
    _targetEntity,
    _targetEntityName,
    _mappedBy,
    _joinColumn,
    _joinTable,
    _inverseJoinColumn,
    _cascade,
    _fetch,
    _optional,
    _isElementCollection,
    _collectionTable,
    _valueColumn,
    _mappedCollection,
    _mapKeyType,
    _orphanRemoval,
  ];
}

/// {@template jetleaf_data_relationship_column_metadata}
/// Describes the foreign-key column that backs an owning to-one association.
///
/// A [RelationshipMetadata] is not a column, but an owning `@OneToOne` or
/// `@ManyToOne` still stores its target's identifier in the owner's table (or
/// document). This descriptor names that storage slot so DDL, DML and the
/// repository write path agree on it:
/// - the name is the relationship's declared `joinColumn`, or
///   `<snake_case property>_<target id column>` ([resolveName]);
/// - the type is the target's id column type, resolved by the consumer through
///   the entity metadata registry;
/// - nullability comes from the association's `optional` flag.
///
/// Inverse associations (`mappedBy` set), to-many collections and element
/// collections have no owning foreign-key column and are not represented.
///
/// ### See Also
/// - [RelationshipMetadata]
/// {@endtemplate}
final class RelationshipColumnMetadata with EqualsAndHashCode {
  /// {@template jetleaf_data_relationship_column_metadata_property}
  /// Dart property of the association field on the owning entity.
  /// {@endtemplate}
  final String _property;

  /// {@template jetleaf_data_relationship_column_metadata_target_entity}
  /// Runtime type of the association target, used to resolve its id column.
  /// {@endtemplate}
  final Type _targetEntity;

  /// {@template jetleaf_data_relationship_column_metadata_join_column}
  /// Explicit `joinColumn` from the relationship annotation, or `null`.
  /// {@endtemplate}
  final String? _joinColumn;

  /// {@template jetleaf_data_relationship_column_metadata_nullable}
  /// Whether the association is optional, and therefore the column nullable.
  /// {@endtemplate}
  final bool _nullable;

  /// {@template jetleaf_data_relationship_column_metadata_constructor}
  /// Creates a foreign-key column descriptor for an owning to-one
  /// association.
  ///
  /// ### Parameters
  /// - [property]: the association property name.
  /// - [targetEntity]: the association target type.
  /// - [joinColumn]: the explicitly declared column name, if any.
  /// - [nullable]: whether the association is optional.
  /// {@endtemplate}
  const RelationshipColumnMetadata({
    required String property,
    required Type targetEntity,
    String? joinColumn,
    bool nullable = true,
  })  : _property = property,
        _targetEntity = targetEntity,
        _joinColumn = joinColumn,
        _nullable = nullable;

  /// {@template jetleaf_data_relationship_column_metadata_get_property}
  /// Returns the association property this column belongs to.
  /// {@endtemplate}
  String getProperty() => _property;

  /// {@template jetleaf_data_relationship_column_metadata_get_target_entity}
  /// Returns the association target type.
  /// {@endtemplate}
  Type getTargetEntity() => _targetEntity;

  /// {@template jetleaf_data_relationship_column_metadata_get_join_column}
  /// Returns the explicitly declared join column, if any.
  /// {@endtemplate}
  String? getJoinColumn() => _joinColumn;

  /// {@template jetleaf_data_relationship_column_metadata_is_nullable}
  /// Returns whether the association, and therefore the column, is optional.
  /// {@endtemplate}
  bool isNullable() => _nullable;

  /// {@template jetleaf_data_relationship_column_metadata_resolve_name}
  /// Resolves the physical column name.
  ///
  /// Uses the declared `joinColumn` when present, otherwise
  /// `<snake_case property>_<targetIdColumn>`, matching the implicit join
  /// naming used by the SQL join planner.
  ///
  /// ### Parameters
  /// - [targetIdColumn]: physical name of the target's id column.
  /// {@endtemplate}
  String resolveName(String targetIdColumn) =>
      _joinColumn ?? '${SnakeCaseNamingStrategy.toSnakeCase(_property)}_${targetIdColumn.replaceFirst(RegExp(r'^_+'), '')}';

  @override
  List<Object?> equalizedProperties() => [_property, _targetEntity, _joinColumn, _nullable];
}