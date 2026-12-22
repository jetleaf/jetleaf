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
import '../annotation/collection.dart';
import '../annotation/conversion.dart';
import '../annotation/embedded.dart';
import '../annotation/entity.dart';
import '../annotation/inheritance.dart';
import '../annotation/lifecycle.dart';
import '../annotation/named_query.dart';
import '../annotation/soft_delete.dart';
import '../annotation/id.dart';
import '../annotation/index.dart';
import '../annotation/relationships.dart';
import '../annotation/document.dart';
import '../annotation/spatial.dart';
import '../annotation/value_generation.dart';
import '../exception/mapping_exception.dart';
import './column_metadata.dart';
import './entity_metadata.dart';
import './entity_metadata_registry.dart';
import './naming_strategy.dart';
import './relationship_metadata.dart';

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

    // A single-table hierarchy shares the root's table: the subclass adds
    // columns but never owns a separate table.
    final inheritanceRoot = _inheritanceRoot(entityClass);
    final singleTableRoot = inheritanceRoot?.getDirectAnnotation<Inheritance>()?.strategy == InheritanceType.singleTable
        ? inheritanceRoot
        : null;
    final tableOwner = singleTableRoot != null && singleTableRoot != entityClass
        ? singleTableRoot
        : entityClass;
    final rootEntity = tableOwner.getDirectAnnotation<Entity>();
    final table = tableOwner.getDirectAnnotation<Table>();
    final document = tableOwner.getDirectAnnotation<Document>();
    final tableName = table?.name ??
        rootEntity?.tableName ??
        document?.collection ??
        _namingStrategy.classToTableName(tableOwner.getSimpleName());

    final columns = <ColumnMetadata>[];
    final relationships = <RelationshipMetadata>[];
    final indexes = <EntityIndex>[];
    final fields = <String, Field>{};
    String? embeddedIdProperty;
    SoftDelete? fieldSoftDelete;
    String? fieldSoftDeleteName;

    for (final field in _walkFields(entityClass)) {
      final fieldName = field.getName();

      if (field.isStatic() || field.isConst()) {
        continue;
      }

      if (field.hasDirectAnnotation<Transient>()) {
        continue;
      }

      final softDelete = field.getDirectAnnotation<SoftDelete>();
      if (softDelete != null && fieldSoftDelete == null) {
        fieldSoftDelete = softDelete;
        fieldSoftDeleteName = fieldName;
      }

      final relationship = _buildRelationship(field);
      if (relationship != null) {
        relationships.add(relationship);
        // Keep the reflective handle so readAttribute/writeAttribute work on
        // relationship properties (cascade, foreign-key linking, snapshots).
        fields[fieldName] = field;
        continue;
      }

      final embeddedId = field.getDirectAnnotation<EmbeddedId>();
      if (embeddedId != null || field.hasDirectAnnotation<Embedded>()) {
        fields[fieldName] = field;
        _expandEmbedded(
          field,
          prefix: fieldName,
          overrides: _attributeOverrides(field),
          columns: columns,
          fields: fields,
          isEmbeddedId: embeddedId != null,
          visiting: <String>{},
        );
        if (embeddedId != null) {
          embeddedIdProperty = fieldName;
        }
        continue;
      }

      fields[fieldName] = field;
      final column = _buildColumn(field, _namingStrategy);
      columns.add(column);
      _addMongoFieldIndexes(field, column, tableName, indexes);
    }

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

    final compound = entityClass.getDirectAnnotation<CompoundIndex>();
    if (compound != null) {
      indexes.add(
        EntityIndex(
          name: compound.name ?? '${tableName}_compound_${indexes.length}',
          columnList: compound.def,
          unique: compound.unique,
        ),
      );
    }

    if (!columns.any((column) => column.isId())) {
      throw EntityMappingException(
        '$simpleName has no @Id field — every entity must declare an identifier',
        entityType: T,
      );
    }

    final entitySoftDelete = entityClass.getDirectAnnotation<SoftDelete>();
    final softDelete = entitySoftDelete ?? fieldSoftDelete;
    final softDeleteKey = entitySoftDelete != null
        ? entitySoftDelete.column
        : (fieldSoftDeleteName ?? fieldSoftDelete?.column);
    ColumnMetadata? softDeleteColumn;
    if (softDeleteKey != null) {
      for (final column in columns) {
        if (column.getProperty() == softDeleteKey || column.getName() == softDeleteKey) {
          softDeleteColumn = column;
          break;
        }
      }
    }

    final relationshipColumns = <RelationshipColumnMetadata>[
      for (final relationship in relationships)
        if (relationship.getType().isToOne() && relationship.getMappedBy() == null)
          RelationshipColumnMetadata(
            property: relationship.getProperty(),
            targetEntity: relationship.getTargetEntity(),
            joinColumn: relationship.getJoinColumn(),
            nullable: relationship.isOptional(),
          ),
    ];

    String? discriminatorColumn;
    String? discriminatorValue;
    Type? rootEntityType;
    if (inheritanceRoot != null) {
      discriminatorColumn =
          inheritanceRoot.getDirectAnnotation<DiscriminatorColumn>()?.name ?? 'dtype';
      discriminatorValue =
          entityClass.getDirectAnnotation<DiscriminatorValue>()?.value ?? simpleName;
      if (inheritanceRoot != entityClass) {
        rootEntityType = inheritanceRoot.getType();
      }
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
      relationshipColumns: relationshipColumns,
      indexes: indexes,
      fields: fields,
      embeddedIdProperty: embeddedIdProperty,
      inheritanceStrategy: _inheritanceStrategy(entityClass),
      discriminatorColumn: discriminatorColumn,
      discriminatorValue: discriminatorValue,
      rootEntityType: rootEntityType,
      mappedSuperclasses: _mappedSuperclasses(entityClass),
      namedQueries: _namedQueries(entityClass),
      softDeleteColumn: softDeleteColumn,
      softDeleteActiveValue: softDelete?.activeValue,
      softDeleteDeletedValue: softDelete?.deletedValue,
      lifecycleMethods: _lifecycleMethods(entityClass),
      entityListeners: _entityListeners(entityClass),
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
  ColumnMetadata _buildColumn(
    Field field,
    NamingStrategy namingStrategy, {
    String? nameOverride,
    String? propertyOverride,
    bool forceId = false,
    bool isEmbeddedId = false,
  }) {
    final fieldName = field.getName();
    final column = field.getDirectAnnotation<Column>();
    final dbField = field.getDirectAnnotation<DBField>();
    final id = field.getDirectAnnotation<Id>();
    final generatedValue = field.getDirectAnnotation<GeneratedValue>();
    final idGeneratorType = _findIdGeneratorType(field);
    final valueGenerationType = _findValueGenerationType(field);
    final version = field.getDirectAnnotation<DataVersion>();
    final createdDate = field.getDirectAnnotation<CreatedDate>();
    final lastModifiedDate = field.getDirectAnnotation<LastModifiedDate>();
    final createdBy = field.getDirectAnnotation<CreatedBy>();
    final lastModifiedBy = field.getDirectAnnotation<LastModifiedBy>();
    final convert = field.getDirectAnnotation<Convert>();
    final enumerated = field.getDirectAnnotation<Enumerated>();
    final temporal = field.getDirectAnnotation<Temporal>();
    final lob = field.getDirectAnnotation<Lob>();
    final spatial = field.getDirectAnnotation<Spatial>();

    return ColumnMetadata(
      name: nameOverride ?? column?.name ?? dbField?.name ?? namingStrategy.fieldToColumnName(fieldName),
      property: propertyOverride ?? fieldName,
      fieldType: field.getType(),
      nullable: column?.nullable ?? true,
      unique: column?.unique ?? false,
      length: column?.length,
      precision: column?.precision,
      scale: column?.scale,
      columnDefinition: column?.columnDefinition ?? spatial?.columnDefinition,
      insertable: column?.insertable ?? true,
      updatable: column?.updatable ?? true,
      isId: forceId || id != null,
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
      converterClass: convert?.converter.toClass(),
      enumeratedType: enumerated?.value,
      temporalType: temporal?.value,
      isLob: lob != null,
      isEmbeddedId: isEmbeddedId,
      isSpatial: spatial != null,
    );
  }

  /// {@template jetleaf_entity_metadata_builder_add_mongo_field_indexes}
  /// Records MongoDB field-level index annotations as [EntityIndex] entries.
  ///
  /// - `@Indexed` becomes a normal index on the column, carrying `sparse` and
  ///   `expireAfterSeconds` as options.
  /// - `@TextIndexed` becomes a text index entry with its weight option.
  /// - `@GeoSpatialIndexed` becomes a 2dsphere index entry.
  ///
  /// The column specification encodes the index kind after the column name
  /// (`email text`, `location 2dsphere`), which the Mongo dialect understands;
  /// SQL dialects see a normal column and ignore the extra token.
  ///
  /// ### Parameters
  /// - [field]: the mapped field.
  /// - [column]: its resolved column.
  /// - [table]: the entity table or collection.
  /// - [indexes]: the accumulator.
  /// {@endtemplate}
  void _addMongoFieldIndexes(
    Field field,
    ColumnMetadata column,
    String table,
    List<EntityIndex> indexes,
  ) {
    final indexed = field.getDirectAnnotation<Indexed>();
    if (indexed != null) {
      indexes.add(
        EntityIndex(
          name: indexed.name ?? '${table}_${column.getName()}_idx',
          columnList: column.getName(),
          unique: indexed.unique,
          options: {
            if (indexed.sparse) 'sparse': true,
            if (indexed.expireAfterSeconds != null) 'expireAfterSeconds': indexed.expireAfterSeconds,
          },
        ),
      );
    }

    final text = field.getDirectAnnotation<TextIndexed>();
    if (text != null) {
      indexes.add(
        EntityIndex(
          name: '${table}_${column.getName()}_text',
          columnList: '${column.getName()} text',
          options: {'weight': text.getWeight()},
        ),
      );
    }

    final geo = field.getDirectAnnotation<GeoSpatialIndexed>();
    if (geo != null) {
      indexes.add(
        EntityIndex(
          name: '${table}_${column.getName()}_2dsphere',
          columnList: '${column.getName()} 2dsphere',
        ),
      );
    }

    final spatial = field.getDirectAnnotation<Spatial>();
    if (spatial?.indexed ?? false) {
      indexes.add(
        EntityIndex(
          name: '${table}_${column.getName()}_spatial',
          columnList: column.getName(),
          options: {'spatial': true},
        ),
      );
    }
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

  /// {@template jetleaf_entity_metadata_builder_attribute_overrides}
  /// Collects the [AttributeOverride] declarations on [field].
  ///
  /// Both the single [AttributeOverride] annotation and the grouped
  /// [AttributeOverrides] container are read. The single declaration comes
  /// first, then the grouped ones in their declared order.
  ///
  /// ### Parameters
  /// - [field]: the field whose annotations are inspected.
  ///
  /// ### Returns
  /// A mutable list of overrides; empty when the field declares none.
  ///
  /// ### See Also
  /// - [_findAttributeOverride]
  /// - [_expandEmbedded]
  /// {@endtemplate}
  List<AttributeOverride> _attributeOverrides(Field field) {
    final overrides = <AttributeOverride>[];

    final single = field.getDirectAnnotation<AttributeOverride>();
    if (single != null) overrides.add(single);

    final grouped = field.getDirectAnnotation<AttributeOverrides>();
    if (grouped != null) overrides.addAll(grouped.overrides);

    return overrides;
  }

  /// {@template jetleaf_entity_metadata_builder_find_attribute_override}
  /// Finds the override matching [nestedName] or [path].
  ///
  /// The most specific (last declared) override wins, so nested declarations
  /// take precedence over outer ones.
  ///
  /// ### Parameters
  /// - [overrides]: the accumulated overrides, outermost first.
  /// - [nestedName]: the field's simple name.
  /// - [path]: the field's dotted property path.
  ///
  /// ### Returns
  /// The matching override, or `null` when none applies.
  ///
  /// ### Behavior
  /// The list is scanned in reverse. An override matches when its name equals
  /// [nestedName] or [path], or when [path] ends with `.<name>`.
  /// {@endtemplate}
  AttributeOverride? _findAttributeOverride(
    List<AttributeOverride> overrides,
    String nestedName,
    String path,
  ) {
    for (final override in overrides.reversed) {
      if (override.name == nestedName || override.name == path || path.endsWith('.${override.name}')) {
        return override;
      }
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_builder_expand_embedded}
  /// Expands the fields of an embeddable [field] into concrete columns.
  ///
  /// Each nested attribute becomes a column whose property is the dotted path
  /// (`address.city`) and whose name defaults to the underscore-joined path
  /// (`address_city`). Overrides rename individual columns; nested embeddables
  /// are expanded recursively and [visiting] stops a self-referential type.
  ///
  /// ### Parameters
  /// - [field]: the embeddable field to expand.
  /// - [prefix]: the dotted path of the enclosing object.
  /// - [overrides]: attribute overrides inherited from outer levels.
  /// - [columns]: the output list that receives one column per nested
  ///   attribute.
  /// - [fields]: the output map from dotted path to the nested field.
  /// - [isEmbeddedId]: whether the whole object is an embedded identifier.
  /// - [visiting]: the types currently being expanded, used for cycle
  ///   detection.
  ///
  /// ### Behavior
  /// Static and const fields and fields annotated `@Transient` are skipped.
  /// The type is added to [visiting] on entry and removed on exit, so a type
  /// that appears again in its own subtree is not expanded twice.
  ///
  /// ### See Also
  /// - [_attributeOverrides]
  /// - [_findAttributeOverride]
  /// - [_buildColumn]
  /// {@endtemplate}
  void _expandEmbedded(
    Field field, {
    required String prefix,
    required List<AttributeOverride> overrides,
    required List<ColumnMetadata> columns,
    required Map<String, Field> fields,
    required bool isEmbeddedId,
    required Set<String> visiting,
  }) {
    final type = field.getType();
    final typeKey = type.toString();
    if (!visiting.add(typeKey)) {
      return;
    }

    final embeddedClass = _classForType(type);
    for (final nested in _walkFields(embeddedClass)) {
      if (nested.isStatic() || nested.isConst()) continue;
      if (nested.hasDirectAnnotation<Transient>()) continue;

      final nestedName = nested.getName();
      final path = '$prefix.$nestedName';
      final nestedOverrides = [...overrides, ..._attributeOverrides(nested)];
      final nestedEmbeddedId = isEmbeddedId || nested.getDirectAnnotation<EmbeddedId>() != null;

      if (nested.hasDirectAnnotation<Embedded>() || nested.getDirectAnnotation<EmbeddedId>() != null) {
        fields[path] = nested;
        _expandEmbedded(
          nested,
          prefix: path,
          overrides: nestedOverrides,
          columns: columns,
          fields: fields,
          isEmbeddedId: nestedEmbeddedId,
          visiting: visiting,
        );
        continue;
      }

      final override = _findAttributeOverride(nestedOverrides, nestedName, path);
      final column = override?.column ?? nested.getDirectAnnotation<Column>();
      final name = column?.name ?? _namingStrategy.fieldToColumnName('${prefix.replaceAll('.', '_')}_$nestedName');

      fields[path] = nested;
      columns.add(
        _buildColumn(
          nested,
          _namingStrategy,
          nameOverride: name,
          propertyOverride: path,
          forceId: nestedEmbeddedId,
          isEmbeddedId: nestedEmbeddedId,
        ),
      );
    }

    visiting.remove(typeKey);
  }

  /// {@template jetleaf_entity_metadata_builder_class_for_type}
  /// Resolves the reflective class for [type], tolerating nullable spellings.
  ///
  /// [Class.forType] is tried first. When it fails - for example for a
  /// nullable spelling such as `Address?` that reflection cannot resolve -
  /// the fallback strips every `?`, trims the name and resolves it with
  /// [Class.forName].
  ///
  /// ### Parameters
  /// - [type]: the runtime type to describe.
  ///
  /// ### Returns
  /// The reflective [Class] for the type. It is never `null`.
  ///
  /// ### Throws
  /// Propagates the error raised by [Class.forName] when the fallback name is
  /// not a known class either.
  /// {@endtemplate}
  Class<dynamic> _classForType(Type type) {
    try {
      return Class.forType<dynamic>(type);
    } on Object {
      final name = type.toString().replaceAll('?', '').trim();
      return Class.forName<dynamic>(name);
    }
  }

  /// {@template jetleaf_entity_metadata_builder_named_queries}
  /// Collects named queries declared on [entityClass] (directly or inherited).
  ///
  /// The walk starts at [entityClass] and follows superclasses until `Object`.
  /// On each class it reads [NamedQuery] and [NamedQueries] and stores them by
  /// query name.
  ///
  /// ### Parameters
  /// - [entityClass]: the class whose hierarchy is scanned.
  ///
  /// ### Returns
  /// A map from query name to query text; empty when none are declared.
  ///
  /// ### Notes
  /// Because ancestors are visited after the class itself, an ancestor
  /// declaration with the same name overwrites the subclass one. Method
  /// queries are not included; only annotations are read.
  /// {@endtemplate}
  Map<String, String> _namedQueries<T>(Class<T> entityClass) {
    final queries = <String, String>{};
    Class? current = entityClass;

    while (current != null && current.getSimpleName() != 'Object') {
      final single = current.getDirectAnnotation<NamedQuery>();
      if (single != null) queries[single.name] = single.query;

      final grouped = current.getDirectAnnotation<NamedQueries>();
      if (grouped != null) {
        for (final query in grouped.queries) {
          queries[query.name] = query.query;
        }
      }

      current = current.getSuperClass();
    }

    return queries;
  }

  /// {@template jetleaf_entity_metadata_builder_inheritance_strategy}
  /// Returns the first `@Inheritance` strategy found in the hierarchy.
  ///
  /// The search starts at [entityClass] and moves up through superclasses, so
  /// the nearest declaration wins.
  ///
  /// ### Parameters
  /// - [entityClass]: the class whose hierarchy is scanned.
  ///
  /// ### Returns
  /// The declared [InheritanceType], or `null` when no class in the hierarchy
  /// carries [Inheritance].
  /// {@endtemplate}
  InheritanceType? _inheritanceStrategy<T>(Class<T> entityClass) {
    Class? current = entityClass;
    while (current != null && current.getSimpleName() != 'Object') {
      final inheritance = current.getDirectAnnotation<Inheritance>();
      if (inheritance != null) return inheritance.strategy;
      current = current.getSuperClass();
    }
    return null;
  }

  /// {@template jetleaf_entity_metadata_builder_inheritance_root}
  /// Returns the nearest ancestor (or [entityClass] itself) that declares
  /// `@Inheritance` and is an `@Entity`.
  ///
  /// Subclasses of that root share its hierarchy strategy. Returns `null` when
  /// no inheritance root is declared.
  ///
  /// ### Parameters
  /// - [entityClass]: the class whose hierarchy is scanned.
  ///
  /// ### Returns
  /// The most derived class that both carries `@Inheritance` and is an
  /// `@Entity`, or `null` when none qualifies.
  ///
  /// ### Behavior
  /// The walk continues past a match up to `Object`, so the last matching
  /// ancestor encountered (the least derived) overwrites earlier ones.
  /// {@endtemplate}
  Class? _inheritanceRoot<T>(Class<T> entityClass) {
    Class? root;
    Class? current = entityClass;
    while (current != null && current.getSimpleName() != 'Object') {
      final inheritance = current.getDirectAnnotation<Inheritance>();
      if (inheritance != null && current.hasDirectAnnotation<Entity>()) {
        root = current;
      }
      current = current.getSuperClass();
    }
    return root;
  }

  /// {@template jetleaf_entity_metadata_builder_mapped_superclasses}
  /// Returns the simple names of mapped superclasses above [entityClass].
  ///
  /// Only superclasses annotated with [MappedSuperclass] are kept. The walk
  /// starts at the direct superclass, so [entityClass] itself is never
  /// included.
  ///
  /// ### Parameters
  /// - [entityClass]: the class whose ancestors are scanned.
  ///
  /// ### Returns
  /// The simple class names ordered from the nearest superclass upwards;
  /// empty when none is a mapped superclass.
  /// {@endtemplate}
  List<String> _mappedSuperclasses<T>(Class<T> entityClass) {
    final names = <String>[];
    Class? current = entityClass.getSuperClass();
    while (current != null && current.getSimpleName() != 'Object') {
      if (current.hasDirectAnnotation<MappedSuperclass>()) {
        names.add(current.getSimpleName());
      }
      current = current.getSuperClass();
    }
    return names;
  }

  /// {@template jetleaf_entity_metadata_builder_lifecycle_methods}
  /// Collects lifecycle callback methods declared on [entityClass].
  ///
  /// Each method is classified with [_lifecycleEventOf] and grouped under its
  /// event. A method name is processed once: when overloads share a name, the
  /// first one returned by [Class.getMethods] wins.
  ///
  /// ### Parameters
  /// - [entityClass]: the class whose methods are inspected.
  ///
  /// ### Returns
  /// A map from event to the callback methods in discovery order. Events with
  /// no callback are absent.
  ///
  /// ### See Also
  /// - [_lifecycleEventOf]
  /// - [LifecycleEvent]
  /// {@endtemplate}
  Map<LifecycleEvent, List<Method>> _lifecycleMethods<T>(Class<T> entityClass) {
    final result = <LifecycleEvent, List<Method>>{};
    final seen = <String>{};

    for (final method in entityClass.getMethods()) {
      if (!seen.add(method.getName())) continue;
      final event = _lifecycleEventOf(method);
      if (event != null) {
        result.putIfAbsent(event, () => []).add(method);
      }
    }

    return result;
  }

  /// {@template jetleaf_entity_metadata_builder_lifecycle_event_of}
  /// Returns the lifecycle event annotated on [method], or `null`.
  ///
  /// Annotations are checked in a fixed order - `@PrePersist`, `@PostPersist`,
  /// `@PreUpdate`, `@PostUpdate`, `@PreRemove`, `@PostRemove`, `@PostLoad` -
  /// and the first match wins. A method carrying several lifecycle annotations
  /// is therefore classified as the earliest one in that order.
  ///
  /// ### Parameters
  /// - [method]: the callback method to classify.
  ///
  /// ### Returns
  /// The matching [LifecycleEvent], or `null` when the method is not a
  /// lifecycle callback.
  ///
  /// ### See Also
  /// - [_lifecycleMethods]
  /// {@endtemplate}
  LifecycleEvent? _lifecycleEventOf(Method method) {
    if (method.hasDirectAnnotation<PrePersist>()) return LifecycleEvent.prePersist;
    if (method.hasDirectAnnotation<PostPersist>()) return LifecycleEvent.postPersist;
    if (method.hasDirectAnnotation<PreUpdate>()) return LifecycleEvent.preUpdate;
    if (method.hasDirectAnnotation<PostUpdate>()) return LifecycleEvent.postUpdate;
    if (method.hasDirectAnnotation<PreRemove>()) return LifecycleEvent.preRemove;
    if (method.hasDirectAnnotation<PostRemove>()) return LifecycleEvent.postRemove;
    if (method.hasDirectAnnotation<PostLoad>()) return LifecycleEvent.postLoad;
    return null;
  }

  /// {@template jetleaf_entity_metadata_builder_entity_listeners}
  /// Resolves the `@EntityListeners` classes of [entityClass].
  ///
  /// Only the direct [EntityListeners] annotation is read; listeners declared
  /// on a superclass are not inherited. Each declared listener is converted to
  /// its reflective [Class] with `toClass`.
  ///
  /// ### Parameters
  /// - [entityClass]: the class whose listeners are resolved.
  ///
  /// ### Returns
  /// The listener classes in declaration order, or a const empty list when the
  /// annotation is absent.
  /// {@endtemplate}
  List<Class<Object>> _entityListeners<T>(Class<T> entityClass) {
    final annotation = entityClass.getDirectAnnotation<EntityListeners>();
    if (annotation == null) return const [];

    return [
      for (final listener in annotation.listeners) listener.toClass(),
    ];
  }

  /// {@template jetleaf_entity_metadata_builder_build_relationship}
  /// Builds the [RelationshipMetadata] for [field], or returns `null` when the
  /// field carries no relationship annotation.
  ///
  /// Annotations are checked in a fixed order: `@ElementCollection`, then
  /// `@OneToOne`, `@OneToMany`, `@ManyToOne`, and finally `@ManyToMany`. The
  /// first match wins, so a field carrying several relationship annotations is
  /// mapped as the earliest one in that order. Each branch copies the
  /// annotation's `mappedBy`, `joinColumn`, `cascade` and `fetch`; to-one
  /// associations also copy `optional`, many-to-many copies `joinTable` and
  /// `inverseJoinColumn`, and element collections copy the `@CollectionTable`
  /// name/join column plus any `@MappedCollection` key.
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

    final elementCollection = field.getDirectAnnotation<ElementCollection>();
    if (elementCollection != null) {
      final collectionTable = field.getDirectAnnotation<CollectionTable>();
      final mappedCollection = field.getDirectAnnotation<MappedCollection>();
      final arguments = _genericArguments(field);
      final isMap = fieldType == Map || fieldType.toString().startsWith('Map<');
      final keyType = isMap && arguments.isNotEmpty ? arguments.first : null;
      final targetType = isMap
          ? (arguments.length > 1 ? arguments[1] : fieldType)
          : (arguments.isNotEmpty ? arguments.first : fieldType);

      return RelationshipMetadata(
        property: fieldName,
        fieldType: fieldType,
        type: RelationshipType.oneToMany,
        targetEntity: targetType,
        joinColumn: collectionTable?.joinColumn,
        joinTable: collectionTable?.name,
        isElementCollection: true,
        collectionTable: collectionTable?.name,
        valueColumn: collectionTable?.valueColumn,
        mappedCollection: mappedCollection?.name,
        mapKeyType: keyType,
      );
    }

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
        orphanRemoval: oneToMany.orphanRemoval,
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
        orphanRemoval: manyToMany.orphanRemoval,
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
    final args = _genericArguments(field);
    return args.isEmpty ? null : args.first;
  }

  /// {@template jetleaf_entity_metadata_builder_generic_arguments}
  /// Returns the generic type arguments of [field]'s declared type.
  ///
  /// The reflective link keeps them in declaration order, so `Map<K, V>`
  /// yields `[K, V]` and `List<E>` yields `[E]`. An empty list means the type
  /// is not generic or its arguments could not be resolved.
  ///
  /// ### Parameters
  /// - [field]: the field whose declared type is inspected.
  ///
  /// ### Returns
  /// The resolved type arguments, or a const empty list when the declaration
  /// is not a [FieldDeclaration], the link is missing, or any reflection step
  /// fails.
  ///
  /// ### See Also
  /// - [_genericTarget]
  /// - [_buildRelationship]
  /// {@endtemplate}
  List<Type> _genericArguments(Field field) {
    try {
      final link = (field.getDeclaration() as FieldDeclaration).getLinkDeclaration();
      return [for (final arg in link.getTypeArguments()) arg.getType()];
    } catch (_) {
      return const [];
    }
  }

  @override
  List<Object?> equalizedProperties() => [_namingStrategy];
}