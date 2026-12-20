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
        _optional = optional;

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
  ];
}