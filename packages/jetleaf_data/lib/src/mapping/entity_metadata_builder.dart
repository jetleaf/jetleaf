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

import '../annotation/auditing.dart';
import '../annotation/entity.dart';
import '../annotation/id.dart';
import '../annotation/index.dart';
import '../annotation/relationships.dart';
import '../annotation/value_generation.dart';
import '../exception/mapping_exception.dart';
import 'column_metadata.dart';
import 'entity_metadata.dart';
import 'entity_metadata_registry.dart';
import 'naming_strategy.dart';
import 'relationship_metadata.dart';

/// {@template jetleaf_entity_metadata_builder}
/// Reflective builder that constructs [EntityMetadata] descriptors from
/// `@Entity`-annotated classes.
///
/// ### Responsibilities
/// 1. Validates the presence of `@Entity` on the target class.
/// 2. Resolves the physical table/collection name (`@Table.getName()` >
///    `@Entity.getTableName()` > [NamingStrategy.classToTableName]).
/// 3. Walks the class hierarchy to map non-static, non-const, non-`@Transient`
///    fields to [ColumnMetadata] or [RelationshipMetadata].
/// 4. Collects `@Index` and `@Indexes` declarations into [EntityIndex] items.
/// 5. Verifies that at least one `@Id` column is declared.
///
/// ### See Also
/// - [EntityMetadata]
/// - [EntityMetadataRegistry]
/// - [NamingStrategy]
/// {@endtemplate}
final class EntityMetadataBuilder with EqualsAndHashCode {
  /// {@template jetleaf_entity_metadata_builder_class}
  /// Reflective [Class] handle for [EntityMetadataBuilder].
  ///
  /// It identifies the builder to framework code that registers or resolves
  /// components through a [Class]. The handle carries no instance state.
  ///
  /// ### See Also
  /// - [EntityMetadataBuilder]
  /// {@endtemplate}
  static final Class<EntityMetadataBuilder> CLASS = Class<EntityMetadataBuilder>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_metadata_builder_naming_strategy_field}
  /// The naming strategy applied when an annotation does not name a table or
  /// column explicitly.
  ///
  /// It is consulted for the table name fallback in [build] and for column
  /// names in [_buildColumn]. [getNamingStrategy] exposes it.
  ///
  /// ### See Also
  /// - [getNamingStrategy]
  /// - [NamingStrategy]
  /// {@endtemplate}
  final NamingStrategy _namingStrategy;

  /// {@template jetleaf_entity_metadata_builder_constructor}
  /// Creates a metadata builder with an optional naming strategy.
  ///
  /// The constructor is `const`, so a builder can be shared as a compile-time
  /// constant. Builders are immutable: the strategy is fixed for the lifetime
  /// of the instance.
  ///
  /// ### Parameters
  /// - [namingStrategy]: the fallback for table and column names. Defaults to
  ///   [NamingStrategy.snakeCase].
  ///
  /// ### Example
  /// ```dart
  /// const builder = EntityMetadataBuilder();
  /// const camelBuilder = EntityMetadataBuilder(
  ///   namingStrategy: NamingStrategy.camelCase,
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [NamingStrategy]
  /// {@endtemplate}
  const EntityMetadataBuilder({
    NamingStrategy namingStrategy = NamingStrategy.snakeCase,
  }) : _namingStrategy = namingStrategy;

  /// {@template jetleaf_entity_metadata_builder_get_naming_strategy}
  /// Returns the configured [NamingStrategy].
  ///
  /// Registries expose it so callers can see how names will be derived for
  /// entities that do not declare them explicitly.
  ///
  /// ### Returns
  /// The strategy passed to the constructor, or
  /// [NamingStrategy.snakeCase] when none was given.
  ///
  /// ### See Also
  /// - [NamingStrategy]
  /// {@endtemplate}
  NamingStrategy getNamingStrategy() => _namingStrategy;

  /// {@template jetleaf_entity_metadata_builder_build}
  /// Builds the [EntityMetadata] for [entityClass].
  ///
  /// The method reflects over the class once and produces the complete
  /// descriptor used by dialects, schema generators, row mappers and
  /// repository executors:
  /// 1. Requires a direct `@Entity` annotation on [entityClass].
  /// 2. Resolves the table name from `@Table.name`, then `@Entity.tableName`,
  ///    then [NamingStrategy.classToTableName].
  /// 3. Walks the class hierarchy and maps each persistent field to a
  ///    [ColumnMetadata] or, when it carries a relationship annotation, to a
  ///    [RelationshipMetadata].
  /// 4. Collects `@Index` and `@Indexes` declarations into [EntityIndex]
  ///    entries.
  /// 5. Requires at least one mapped id column.
  ///
  /// ### Parameters
  /// - [entityClass]: the reflective class handle of the entity type [T].
  ///
  /// ### Returns
  /// A new [EntityMetadata] whose lists and field map are unmodifiable copies.
  ///
  /// ### Throws
  /// - [EntityMappingException] when [entityClass] has no direct `@Entity`
  ///   annotation.
  /// - [EntityMappingException] when no mapped column is an `@Id`.
  /// - [EntityMappingException] from relationship resolution when a
  ///   collection association cannot infer its target type.
  ///
  /// ### Behavior
  /// Static and const fields are skipped, as are fields carrying `@Transient`.
  /// A relationship field is recorded in the relationship list and is not
  /// added to the column list or the field map, so [EntityMetadata.readAttribute]
  /// cannot access it. If a field carries several relationship annotations,
  /// the first one checked wins in the order one-to-one, one-to-many,
  /// many-to-one, many-to-many.
  ///
  /// ### Notes
  /// Table-name fallbacks use `??`, so an explicitly empty `@Table(name: '')`
  /// or `@Entity(tableName: '')` wins over the naming strategy instead of
  /// falling through.
  ///
  /// ### See Also
  /// - [buildForType]
  /// - [EntityMetadata]
  /// - [NamingStrategy]
  /// {@endtemplate}
  EntityMetadata<T> build<T>(Class<T> entityClass) {
    final simpleName = entityClass.getSimpleName();

    final entity = entityClass.getDirectAnnotation<Entity>();
    if (entity == null) {
      throw EntityMappingException(
        '$simpleName is not annotated with @Entity — cannot build EntityMetadata',
        entityType: T,
      );
    }

    final table = entityClass.getDirectAnnotation<Table>();
    final tableName = table?.name ??
        entity.tableName ??
        _namingStrategy.classToTableName(simpleName);

    final columns = <ColumnMetadata>[];
    final relationships = <RelationshipMetadata>[];
    final fields = <String, Field>{};

    for (final field in _walkFields(entityClass)) {
      final fieldName = field.getName();

      if (field.isStatic() || field.isConst()) {
        continue;
      }

      if (field.hasDirectAnnotation<Transient>()) {
        continue;
      }

      final relationship = _buildRelationship(field);
      if (relationship != null) {
        relationships.add(relationship);
        continue;
      }

      fields[fieldName] = field;
      columns.add(_buildColumn(field, _namingStrategy));
    }

    final indexes = <EntityIndex>[];
    final index = entityClass.getDirectAnnotation<Index>();
    if (index != null) {
      indexes.add(
        EntityIndex(
          name: index.getEffectiveName(tableName),
          columnList: index.columnList,
          unique: index.unique,
        ),
      );
    }

    final grouped = entityClass.getDirectAnnotation<Indexes>();
    if (grouped != null) {
      for (final entry in grouped.indexes) {
        indexes.add(
          EntityIndex(
            name: entry.getEffectiveName(tableName),
            columnList: entry.columnList,
            unique: entry.unique,
          ),
        );
      }
    }

    if (!columns.any((column) => column.isId())) {
      throw EntityMappingException(
        '$simpleName has no @Id field — every entity must declare an identifier',
        entityType: T,
      );
    }

    return EntityMetadata<T>(
      entityClass: entityClass,
      entityType: T,
      simpleName: simpleName,
      tableName: tableName,
      catalog: table?.catalog,
      schema: table?.schema,
      columns: columns,
      relationships: relationships,
      indexes: indexes,
      fields: fields,
    );
  }

  /// {@template jetleaf_entity_metadata_builder_build_for_type}
  /// Builds the [EntityMetadata] for the generic entity type [T].
  ///
  /// It is a convenience wrapper around [build] that creates the reflective
  /// class handle from [T] instead of requiring the caller to pass one.
  ///
  /// ### Returns
  /// The metadata produced by `build<T>(Class<T>())`.
  ///
  /// ### Throws
  /// The same exceptions as [build], including [EntityMappingException] for a
  /// missing `@Entity` or `@Id`.
  ///
  /// ### Notes
  /// This relies on `Class<T>()` resolving [T] at runtime. When [T] is not a
  /// concrete type, prefer [build] with an explicit class handle.
  ///
  /// ### See Also
  /// - [build]
  /// {@endtemplate}
  EntityMetadata<T> buildForType<T>() => build<T>(Class<T>());

  /// {@template jetleaf_entity_metadata_builder_walk_fields}
  /// Lazily yields the persistent-candidate fields of [entityClass] and its
  /// superclasses.
  ///
  /// The walk starts at the most derived class and follows
  /// [Class.getSuperClass] until the chain ends or reaches `Object`, which is
  /// skipped. A field-name set deduplicates the result, so a subclass field
  /// that shadows a superclass field is yielded once, from the subclass.
  ///
  /// ### Parameters
  /// - [entityClass]: the class whose hierarchy is walked.
  ///
  /// ### Returns
  /// A lazy iterable in most-derived-first order. It does not filter static,
  /// const, transient or relationship fields; [build] does that.
  ///
  /// ### See Also
  /// - [build]
  /// {@endtemplate}
  Iterable<Field> _walkFields<T>(Class<T> entityClass) sync* {
    final visited = <String>{};
    Class? current = entityClass;

    while (current != null) {
      if (current.getSimpleName() == 'Object') {
        break;
      }

      for (final field in current.getFields()) {
        final name = field.getName();
        if (visited.add(name)) {
          yield field;
        }
      }

      current = current.getSuperClass();
    }
  }

  /// {@template jetleaf_entity_metadata_builder_build_column}
  /// Builds the [ColumnMetadata] for one persistent [field].
  ///
  /// It reads the field's direct annotations and translates them into the
  /// column descriptor, falling back to [namingStrategy] for the physical name
  /// and to the annotation defaults when `@Column` is absent:
  ///
  /// | Attribute | Source | Fallback |
  /// | --- | --- | --- |
  /// | name | `@Column.name` | `namingStrategy.fieldToColumnName` |
  /// | nullable | `@Column.nullable` | `true` |
  /// | unique | `@Column.unique` | `false` |
  /// | insertable | `@Column.insertable` | `true` |
  /// | updatable | `@Column.updatable` | `true` |
  ///
  /// `@Id`, `@GeneratedValue`, `@IdGeneratorType`, `@DataVersion`,
  /// `@CreatedDate`, `@LastModifiedDate`, `@CreatedBy` and `@LastModifiedBy`
  /// set the corresponding lifecycle flags. `@ValueGenerationType` is handled
  /// separately: [_findValueGenerationType] resolves its generator class and
  /// event, which are copied to the column without affecting the generated
  /// flag. A field is marked generated when either `@GeneratedValue` or a
  /// custom id generator is present; the generation strategy is taken only from
  /// `@GeneratedValue`, so it stays `null` for a purely custom generator.
  ///
  /// ### Parameters
  /// - [field]: a non-relationship field selected by [build].
  /// - [namingStrategy]: the strategy for the default column name.
  ///
  /// ### Returns
  /// A populated [ColumnMetadata]. Every value is derived from the field; no
  /// database access happens here.
  ///
  /// ### See Also
  /// - [ColumnMetadata]
  /// - [_findIdGeneratorType]
  /// {@endtemplate}
  ColumnMetadata _buildColumn(Field field, NamingStrategy namingStrategy) {
    final fieldName = field.getName();
    final column = field.getDirectAnnotation<Column>();
    final id = field.getDirectAnnotation<Id>();
    final generatedValue = field.getDirectAnnotation<GeneratedValue>();
    final idGeneratorType = _findIdGeneratorType(field);
    final valueGenerationType = _findValueGenerationType(field);
    final version = field.getDirectAnnotation<DataVersion>();
    final createdDate = field.getDirectAnnotation<CreatedDate>();
    final lastModifiedDate = field.getDirectAnnotation<LastModifiedDate>();
    final createdBy = field.getDirectAnnotation<CreatedBy>();
    final lastModifiedBy = field.getDirectAnnotation<LastModifiedBy>();

    return ColumnMetadata(
      name: column?.name ?? namingStrategy.fieldToColumnName(fieldName),
      property: fieldName,
      fieldType: field.getType(),
      nullable: column?.nullable ?? true,
      unique: column?.unique ?? false,
      length: column?.length,
      precision: column?.precision,
      scale: column?.scale,
      columnDefinition: column?.columnDefinition,
      insertable: column?.insertable ?? true,
      updatable: column?.updatable ?? true,
      isId: id != null,
      isGenerated: generatedValue != null || idGeneratorType != null,
      generationStrategy: generatedValue?.strategy,
      identifierGeneratorClass: idGeneratorType?.generator.toClass(),
      valueGeneratorClass: valueGenerationType?.generator.toClass(),
      valueGenerationEvent: valueGenerationType?.event,
      isVersion: version != null,
      isCreatedDate: createdDate != null,
      isLastModifiedDate: lastModifiedDate != null,
      isCreatedBy: createdBy != null,
      isLastModifiedBy: lastModifiedBy != null,
    );
  }

  /// {@template jetleaf_entity_metadata_builder_find_id_generator_type}
  /// Returns the `@IdGeneratorType` meta-annotation declared by any annotation
  /// on [field], or `null`.
  ///
  /// A custom id generator is declared indirectly: the user annotates a field
  /// with their own annotation, and that annotation class is itself annotated
  /// with `@IdGeneratorType`. This helper walks every direct annotation on the
  /// field, asks for its declaring class and inspects that class for
  /// `@IdGeneratorType`. The first match wins; annotations are checked in
  /// reflection order.
  ///
  /// ### Parameters
  /// - [field]: the field whose annotations are inspected.
  ///
  /// ### Returns
  /// The generator declaration, or `null` when no annotation composes one.
  ///
  /// ### See Also
  /// - [_buildColumn]
  /// - [IdGeneratorType]
  /// {@endtemplate}
  IdGeneratorType? _findIdGeneratorType(Field field) {
    for (final annotation in field.getAllDirectAnnotations()) {
      final generator = annotation.getDeclaringClass().getDirectAnnotation<IdGeneratorType>();
      if (generator != null) return generator;
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_builder_find_value_generation_type}
  /// Returns the `@ValueGenerationType` meta-annotation declared by any
  /// annotation on [field], or `null`.
  ///
  /// It mirrors [_findIdGeneratorType] for value generation: the user annotates
  /// a field with their own annotation, and that annotation class is itself
  /// annotated with `@ValueGenerationType`. The helper walks every direct
  /// annotation on the field, inspects its declaring class and returns the first
  /// declaration found. [_buildColumn] copies its generator class and event
  /// into the column metadata.
  ///
  /// ### Parameters
  /// - [field]: the field whose annotations are inspected.
  ///
  /// ### Returns
  /// The value-generation declaration, or `null` when no annotation composes
  /// one.
  ///
  /// ### See Also
  /// - [_buildColumn]
  /// - [_findIdGeneratorType]
  /// - [ValueGenerationType]
  /// {@endtemplate}
  ValueGenerationType? _findValueGenerationType(Field field) {
    for (final annotation in field.getAllDirectAnnotations()) {
      final generator = annotation.getDeclaringClass().getDirectAnnotation<ValueGenerationType>();
      if (generator != null) return generator;
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_builder_build_relationship}
  /// Builds the [RelationshipMetadata] for [field], or returns `null` when the
  /// field carries no relationship annotation.
  ///
  /// Annotations are checked in a fixed order: `@OneToOne`, `@OneToMany`,
  /// `@ManyToOne`, then `@ManyToMany`. The first match wins, so a field carrying
  /// several relationship annotations is mapped as the earliest one in that
  /// order. Each branch copies the annotation's `mappedBy`, `joinColumn`,
  /// `cascade` and `fetch`; to-one associations also copy `optional`, and
  /// many-to-many copies `joinTable` and `inverseJoinColumn`.
  ///
  /// The target entity is resolved through [_resolveTarget]. To-one
  /// associations fall back to the field type when resolution returns `null`,
  /// while collection associations pass `required: true` and assert a
  /// non-null result, so they throw instead of producing metadata without a
  /// target.
  ///
  /// ### Parameters
  /// - [field]: the field being mapped.
  ///
  /// ### Returns
  /// A populated descriptor, or `null` for a plain column field.
  ///
  /// ### Throws
  /// [EntityMappingException] when a collection association has neither an
  /// explicit target nor a generic element type.
  ///
  /// ### See Also
  /// - [_resolveTarget]
  /// - [RelationshipMetadata]
  /// {@endtemplate}
  RelationshipMetadata? _buildRelationship(Field field) {
    final fieldName = field.getName();
    final fieldType = field.getType();

    final oneToOne = field.getDirectAnnotation<OneToOne>();
    if (oneToOne != null) {
      return RelationshipMetadata(
        property: fieldName,
        fieldType: fieldType,
        type: RelationshipType.oneToOne,
        targetEntity: _resolveTarget(
          oneToOne.targetEntity,
          field,
          relationshipName: 'oneToOne',
        ) ?? fieldType,
        mappedBy: oneToOne.mappedBy,
        joinColumn: oneToOne.joinColumn,
        cascade: oneToOne.cascade,
        fetch: oneToOne.fetch,
        optional: oneToOne.optional,
      );
    }

    final oneToMany = field.getDirectAnnotation<OneToMany>();
    if (oneToMany != null) {
      return RelationshipMetadata(
        property: fieldName,
        fieldType: fieldType,
        type: RelationshipType.oneToMany,
        targetEntity: _resolveTarget(
          oneToMany.targetEntity,
          field,
          relationshipName: 'oneToMany',
          required: true,
        )!,
        mappedBy: oneToMany.mappedBy,
        joinColumn: oneToMany.joinColumn,
        cascade: oneToMany.cascade,
        fetch: oneToMany.fetch,
      );
    }

    final manyToOne = field.getDirectAnnotation<ManyToOne>();
    if (manyToOne != null) {
      return RelationshipMetadata(
        property: fieldName,
        fieldType: fieldType,
        type: RelationshipType.manyToOne,
        targetEntity: _resolveTarget(
          manyToOne.targetEntity,
          field,
          relationshipName: 'manyToOne',
        ) ?? fieldType,
        mappedBy: manyToOne.mappedBy,
        joinColumn: manyToOne.joinColumn,
        cascade: manyToOne.cascade,
        fetch: manyToOne.fetch,
        optional: manyToOne.optional,
      );
    }

    final manyToMany = field.getDirectAnnotation<ManyToMany>();
    if (manyToMany != null) {
      return RelationshipMetadata(
        property: fieldName,
        fieldType: fieldType,
        type: RelationshipType.manyToMany,
        targetEntity: _resolveTarget(
          manyToMany.targetEntity,
          field,
          relationshipName: 'manyToMany',
          required: true,
        )!,
        mappedBy: manyToMany.mappedBy,
        joinColumn: manyToMany.joinColumn,
        joinTable: manyToMany.joinTable,
        inverseJoinColumn: manyToMany.inverseJoinColumn,
        cascade: manyToMany.cascade,
        fetch: manyToMany.fetch,
      );
    }

    return null;
  }

  /// {@template jetleaf_entity_metadata_builder_resolve_target}
  /// Resolves the target entity [Type] of a relationship.
  ///
  /// Resolution has three branches:
  /// 1. When [explicit] is given, it is converted with `toClass().getType()`.
  ///    If that fails, the name (or `toString()`) is looked up through
  ///    `Class.forName` instead.
  /// 2. When [explicit] is absent and [relationshipName] ends with `many`
  ///    (case-insensitive, so `oneToMany` and `manyToMany`), the first generic
  ///    type argument of the field is used. If there is none and [required] is
  ///    `true`, an exception is thrown; otherwise `null` is returned.
  /// 3. Otherwise the declared field type is returned.
  ///
  /// ### Parameters
  /// - [explicit]: the `targetEntity` declared on the annotation, if any.
  /// - [field]: the association field.
  /// - [relationshipName]: the annotation name; only its `many` suffix affects
  ///   the collection branch.
  /// - [required]: whether failing to infer a collection element type is an
  ///   error. Defaults to `false`.
  ///
  /// ### Returns
  /// The resolved target type, or `null` for an optional collection with no
  /// inferable element type.
  ///
  /// ### Throws
  /// - [EntityMappingException] when [required] is `true` and a collection
  ///   target cannot be inferred.
  /// - Any error raised by `Class.forName` when the explicit name cannot be
  ///   resolved; only the first conversion is caught.
  ///
  /// ### See Also
  /// - [_genericTarget]
  /// - [_buildRelationship]
  /// {@endtemplate}
  Type? _resolveTarget(
    ClassType<dynamic>? explicit,
    Field field, {
    required String relationshipName,
    bool required = false,
  }) {
    if (explicit != null) {
      try {
        return explicit.toClass().getType();
      } catch (_) {
        final typeName = explicit.name ?? explicit.toString();
        return Class.forName<dynamic>(typeName).getType();
      }
    }

    if (relationshipName.toLowerCase().endsWith('many')) {
      final generic = _genericTarget(field);
      if (generic != null) {
        return generic;
      }

      if (required) {
        throw EntityMappingException('Cannot infer the target entity of ${field.getName()} — declare the collection with a generic type or pass ClassType<...>()');
      }

      return null;
    }

    return field.getType();
  }

  /// {@template jetleaf_entity_metadata_builder_generic_target}
  /// Returns the first generic type argument of [field], or `null`.
  ///
  /// Collection associations usually declare their element type generically,
  /// for example `List<Order>`. The helper reads the field declaration, takes
  /// its link declaration and returns the type of the first type argument. It is
  /// used by [_resolveTarget] when no explicit `targetEntity` was given.
  ///
  /// ### Parameters
  /// - [field]: the field to inspect.
  ///
  /// ### Returns
  /// The first type argument, or `null` when the field has none or its
  /// declaration cannot be read as a [FieldDeclaration].
  ///
  /// ### Notes
  /// Any failure, including a declaration that is not a [FieldDeclaration] or
  /// a missing link, is swallowed and reported as `null`.
  ///
  /// ### See Also
  /// - [_resolveTarget]
  /// {@endtemplate}
  Type? _genericTarget(Field field) {
    try {
      final link = (field.getDeclaration() as FieldDeclaration).getLinkDeclaration();
      final args = link.getTypeArguments();
      if (args.isEmpty) {
        return null;
      }

      return args.first.getType();
    } catch (_) {
      return null;
    }
  }

  @override
  List<Object?> equalizedProperties() => [_namingStrategy];
}