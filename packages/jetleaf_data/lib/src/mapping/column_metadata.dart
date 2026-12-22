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

import '../annotation/conversion.dart';
import '../annotation/id.dart';
import '../annotation/value_generation.dart';
import '../exception/mapping_exception.dart';
import './type_converter.dart';
import './type_converter_registry.dart';

/// {@template jetleaf_data_column_metadata}
/// Immutable reflective descriptor for one mapped **relational column** or
/// **document property key** of an `@Entity`.
///
/// A `ColumnMetadata` is the per-field unit of an entity's mapping.
/// `EntityMetadataBuilder` creates one for every persistent field it walks,
/// combining the declared Dart field with the `@Column`, `@Id`,
/// `@GeneratedValue`, `@IdGeneratorType`, `@DataVersion`, `@CreatedDate`,
/// `@LastModifiedDate`, `@CreatedBy` and `@LastModifiedBy` annotations and the
/// active naming strategy. Dialects then read it to render DDL, plan
/// statements and convert values; the identifier generation layer reads it to
/// produce primary keys.
///
/// The descriptor keeps the Dart-side [getProperty] and the storage-side
/// [getName] side by side, so a mapper always knows both the field to reflect
/// and the column or document key to address.
///
/// ### Contract and invariants
/// - Instances are immutable: every value is fixed by the constructor.
/// - [isDatabaseGenerated] implies [isGenerated], but not the reverse. A key
///   produced by the framework (UUID, snowflake or a custom generator) is
///   generated without being database generated.
/// - [getGenerationStrategy] is non-null only when `@GeneratedValue` was
///   declared. A column driven solely by a custom `@IdGeneratorType` has a
///   generator class but no strategy.
/// - [isId], [isVersion] and the auditing flags are independent; a field may
///   carry several roles at once if several annotations are present.
///
/// ### See Also
/// - `EntityMetadata`
/// - `RelationshipMetadata`
/// - [GenerationStrategy]
/// - `Column`
/// {@endtemplate}
final class ColumnMetadata with EqualsAndHashCode {
  /// {@template jetleaf_data_column_metadata_class}
  /// Reflective [Class] descriptor for [ColumnMetadata].
  ///
  /// A [Class] is JetLeaf's runtime mirror of a Dart type: it exposes the
  /// declaration, fields, annotations and generic arguments of the type it
  /// represents. This handle is created without an explicit protection domain
  /// (the current one is used) and is tagged with [PackageNames.DATA] so the
  /// reflection and metadata registries can locate it. Consumers use it when
  /// they need to treat [ColumnMetadata] as a type rather than an instance,
  /// for example to inspect its annotations or to key a registry.
  /// {@endtemplate}
  static final Class<ColumnMetadata> CLASS = Class<ColumnMetadata>(null, PackageNames.DATA);

  /// {@template jetleaf_data_column_metadata_field_name}
  /// Physical column or document key this descriptor maps to.
  ///
  /// Comes from `@Column.name` when it is set, otherwise from the active
  /// naming strategy applied to the Dart field name. It is what statements
  /// address in the database, and it differs from [_property] whenever the
  /// storage name is not the field name. Read through [getName].
  /// {@endtemplate}
  final String _name;
  /// {@template jetleaf_data_column_metadata_field_property}
  /// Dart field name on the entity class.
  ///
  /// This is the name used to reflect the field and to bind named parameters.
  /// It stays stable even when a naming strategy renames the storage column.
  /// Read through [getProperty].
  /// {@endtemplate}
  final String _property;
  /// {@template jetleaf_data_column_metadata_field_type}
  /// Declared Dart [Type] of the field.
  ///
  /// Type mappers use it to choose a column type and to convert values
  /// between the Dart representation and the driver representation. It is the
  /// declared type, not the runtime type of a particular value. Read through
  /// [getFieldType].
  /// {@endtemplate}
  final Type _fieldType;
  /// {@template jetleaf_data_column_metadata_field_nullable}
  /// Whether the column accepts `NULL`.
  ///
  /// Defaults to `true` and is overridden by `@Column(nullable: ...)`. It
  /// feeds DDL nullability and validation. Read through [isNullable].
  /// {@endtemplate}
  final bool _nullable;
  /// {@template jetleaf_data_column_metadata_field_unique}
  /// Whether the column carries a `UNIQUE` constraint.
  ///
  /// Defaults to `false` and is overridden by `@Column(unique: ...)`. Read
  /// through [isUnique].
  /// {@endtemplate}
  final bool _unique;
  /// {@template jetleaf_data_column_metadata_field_length}
  /// Declared maximum length for string or binary columns.
  ///
  /// Taken from `@Column(length: ...)`; `null` when the annotation does not
  /// specify one, which lets the type mapper fall back to its default. Read
  /// through [getLength].
  /// {@endtemplate}
  final int? _length;
  /// {@template jetleaf_data_column_metadata_field_precision}
  /// Numeric precision taken from `@Column(precision: ...)`.
  ///
  /// `null` when unspecified, in which case the type mapper applies its own
  /// default. Read through [getPrecision].
  /// {@endtemplate}
  final int? _precision;
  /// {@template jetleaf_data_column_metadata_field_scale}
  /// Numeric scale taken from `@Column(scale: ...)`.
  ///
  /// `null` when unspecified, in which case the type mapper applies its own
  /// default. Read through [getScale].
  /// {@endtemplate}
  final int? _scale;
  /// {@template jetleaf_data_column_metadata_field_column_definition}
  /// Raw column type definition that overrides the mapped type.
  ///
  /// When set, DDL builders use this string verbatim instead of deriving a
  /// type from [_fieldType]. `null` means no override. Read through
  /// [getColumnDefinition].
  /// {@endtemplate}
  final String? _columnDefinition;
  /// {@template jetleaf_data_column_metadata_field_insertable}
  /// Whether the column is written by `INSERT` statements.
  ///
  /// Defaults to `true`, overridden by `@Column(insertable: ...)`. A generated
  /// key or a read-only column is commonly marked non-insertable. Read
  /// through [isInsertable].
  /// {@endtemplate}
  final bool _insertable;
  /// {@template jetleaf_data_column_metadata_field_updatable}
  /// Whether the column is written by `UPDATE` statements.
  ///
  /// Defaults to `true`, overridden by `@Column(updatable: ...)`. Immutable
  /// columns such as a primary key are commonly marked non-updatable. Read
  /// through [isUpdatable].
  /// {@endtemplate}
  final bool _updatable;
  /// {@template jetleaf_data_column_metadata_field_is_id}
  /// Whether the field is the entity's primary key (`@Id`).
  ///
  /// Read through [isId]. It is independent of [_isGenerated]: a key can be
  /// assigned by the application without being generated.
  /// {@endtemplate}
  final bool _isId;
  /// {@template jetleaf_data_column_metadata_field_is_generated}
  /// Whether the key value is generated automatically.
  ///
  /// `true` when either `@GeneratedValue` or a custom `@IdGeneratorType`
  /// annotation is present. It says only that generation happens, not who
  /// performs it; combine it with [_generationStrategy] or
  /// [_identifierGeneratorClass]. Read through [isGenerated].
  /// {@endtemplate}
  final bool _isGenerated;
  /// {@template jetleaf_data_column_metadata_field_generation_strategy}
  /// Strategy declared by `@GeneratedValue`, if any.
  ///
  /// `null` when the field has no `@GeneratedValue`, including when it is
  /// generated only by a custom identifier generator. Read through
  /// [getGenerationStrategy].
  /// {@endtemplate}
  final GenerationStrategy? _generationStrategy;
  /// {@template jetleaf_data_column_metadata_field_identifier_generator_class}
  /// Custom identifier generator declared through `@IdGeneratorType`.
  ///
  /// Holds the [Class] of the generator implementation; `null` when no custom
  /// generator is declared. The generation layer instantiates it and calls it
  /// before an insert. Read through [getIdentifierGeneratorClass] or test it
  /// with [hasIdentifierGenerator].
  /// {@endtemplate}
  final Class<Object>? _identifierGeneratorClass;
  /// {@template jetleaf_data_column_metadata_field_value_generator_class}
  /// Custom value generator declared through `@ValueGenerationType`.
  ///
  /// Holds the [Class] of the generator implementation; `null` when no custom
  /// generator is declared. Read through [getValueGeneratorClass] or test it
  /// with [hasValueGenerator], and pair it with [_valueGenerationEvent] to
  /// know when it runs.
  /// {@endtemplate}
  final Class<Object>? _valueGeneratorClass;
  /// {@template jetleaf_data_column_metadata_field_value_generation_event}
  /// Event at which the custom value generator runs.
  ///
  /// Non-null only when [_valueGeneratorClass] is set; `null` otherwise. Read
  /// through [getValueGenerationEvent] to decide whether the generator applies
  /// before an insert or before an update.
  /// {@endtemplate}
  final GenerationEvent? _valueGenerationEvent;
  /// {@template jetleaf_data_column_metadata_field_is_version}
  /// Whether the field is the optimistic-lock version (`@DataVersion`).
  ///
  /// Read through [isVersion].
  /// {@endtemplate}
  final bool _isVersion;
  /// {@template jetleaf_data_column_metadata_field_is_created_date}
  /// Whether the field stores the creation timestamp (`@CreatedDate`).
  ///
  /// Read through [isCreatedDate].
  /// {@endtemplate}
  final bool _isCreatedDate;
  /// {@template jetleaf_data_column_metadata_field_is_last_modified_date}
  /// Whether the field stores the last-modification timestamp
  /// (`@LastModifiedDate`).
  ///
  /// Read through [isLastModifiedDate].
  /// {@endtemplate}
  final bool _isLastModifiedDate;
  /// {@template jetleaf_data_column_metadata_field_is_created_by}
  /// Whether the field stores the creator principal (`@CreatedBy`).
  ///
  /// Read through [isCreatedBy].
  /// {@endtemplate}
  final bool _isCreatedBy;
  /// {@template jetleaf_data_column_metadata_field_is_last_modified_by}
  /// Whether the field stores the last-modifier principal
  /// (`@LastModifiedBy`).
  ///
  /// Read through [isLastModifiedBy].
  /// {@endtemplate}
  final bool _isLastModifiedBy;
  
  /// {@template jetleaf_data_column_metadata_field_converter_class}
  /// Field-level converter declared by `@Convert(converter: ...)`.
  ///
  /// When set it takes precedence over the global `TypeConverterRegistry` for
  /// this column. Read through [getConverterClass].
  /// {@endtemplate}
  final Class<Object>? _converterClass;

  /// {@template jetleaf_data_column_metadata_field_enumerated_type}
  /// Storage representation declared by `@Enumerated(...)`.
  ///
  /// `null` when the field is not annotated, in which case the registry's enum
  /// converter decides. Read through [getEnumeratedType].
  /// {@endtemplate}
  final EnumType? _enumeratedType;

  /// {@template jetleaf_data_column_metadata_field_temporal_type}
  /// Significant portion declared by `@Temporal(...)`.
  ///
  /// `null` when the field is not annotated. Read through [getTemporalType].
  /// {@endtemplate}
  final TemporalType? _temporalType;

  /// {@template jetleaf_data_column_metadata_field_is_lob}
  /// Whether the column was declared as a large object with `@Lob`.
  ///
  /// Read through [isLob].
  /// {@endtemplate}
  final bool _isLob;

  /// {@template jetleaf_data_column_metadata_field_is_embedded_id}
  /// Whether this column belongs to an `@EmbeddedId` composite key.
  ///
  /// Such a column is an id column, but `EntityMetadata.getIdColumn()` skips it
  /// because there is no single id column. Read through [isEmbeddedId].
  /// {@endtemplate}
  final bool _isEmbeddedId;

  /// {@template jetleaf_data_column_metadata_field_is_spatial}
  /// Whether this column is a spatial geometry type.
  ///
  /// Set by `@Spatial` or inferred from a geometry field type. Read through
  /// [isSpatial] by the SQL type mappers.
  /// {@endtemplate}
  final bool _isSpatial;

  /// {@template jetleaf_data_column_metadata_constructor}
  /// Creates an immutable column descriptor.
  ///
  /// The constructor is `const` and every argument is named. Most code does
  /// not call it directly: `EntityMetadataBuilder` builds instances from a
  /// reflected field and its annotations. Construct it yourself only in tests
  /// or tooling that synthesizes mapping information.
  ///
  /// ### Parameters
  /// | Parameter | Default | Meaning |
  /// | --- | --- | --- |
  /// | `name` | required | Physical column or document key. |
  /// | `property` | required | Dart field name. |
  /// | `fieldType` | required | Declared Dart type of the field. |
  /// | `nullable` | `true` | Whether `NULL` is allowed. |
  /// | `unique` | `false` | Whether a `UNIQUE` constraint applies. |
  /// | `length` | `null` | Maximum string/binary length. |
  /// | `precision` | `null` | Numeric precision. |
  /// | `scale` | `null` | Numeric scale. |
  /// | `columnDefinition` | `null` | Raw type definition override. |
  /// | `insertable` | `true` | Whether `INSERT` writes the column. |
  /// | `updatable` | `true` | Whether `UPDATE` writes the column. |
  /// | `isId` | `false` | Whether the field is the primary key. |
  /// | `isGenerated` | `false` | Whether the value is generated. |
  /// | `generationStrategy` | `null` | Strategy declared by `@GeneratedValue`. |
  /// | `identifierGeneratorClass` | `null` | Custom generator class. |
  /// | `valueGeneratorClass` | `null` | Custom value generator class. |
  /// | `valueGenerationEvent` | `null` | Event at which the value generator runs. |
  /// | `isVersion` | `false` | Optimistic-lock version field. |
  /// | `isCreatedDate` | `false` | Creation timestamp field. |
  /// | `isLastModifiedDate` | `false` | Last-modification timestamp field. |
  /// | `isCreatedBy` | `false` | Creator principal field. |
  /// | `isLastModifiedBy` | `false` | Last-modifier principal field. |
  /// | `converterClass` | `null` | Field-level attribute converter class. |
  /// | `enumeratedType` | `null` | Enum storage representation from `@Enumerated`. |
  /// | `temporalType` | `null` | Significant portion from `@Temporal`. |
  /// | `isLob` | `false` | Large-object column. |
  /// | `isEmbeddedId` | `false` | Column of an `@EmbeddedId` key. |
  /// | `isSpatial` | `false` | Spatial geometry column. |
  ///
  /// ### Example
  /// ```dart
  /// const column = ColumnMetadata(
  ///   name: 'user_name',
  ///   property: 'userName',
  ///   fieldType: String,
  ///   length: 120,
  /// );
  /// ```
  /// {@endtemplate}
  const ColumnMetadata({
    required String name,
    required String property,
    required Type fieldType,
    bool nullable = true,
    bool unique = false,
    int? length,
    int? precision,
    int? scale,
    String? columnDefinition,
    bool insertable = true,
    bool updatable = true,
    bool isId = false,
    bool isGenerated = false,
    GenerationStrategy? generationStrategy,
    Class<Object>? identifierGeneratorClass,
    Class<Object>? valueGeneratorClass,
    GenerationEvent? valueGenerationEvent,
    bool isVersion = false,
    bool isCreatedDate = false,
    bool isLastModifiedDate = false,
    bool isCreatedBy = false,
    bool isLastModifiedBy = false,
    Class<Object>? converterClass,
    EnumType? enumeratedType,
    TemporalType? temporalType,
    bool isLob = false,
    bool isEmbeddedId = false,
    bool isSpatial = false,
  })  : _name = name,
        _property = property,
        _fieldType = fieldType,
        _nullable = nullable,
        _unique = unique,
        _length = length,
        _precision = precision,
        _scale = scale,
        _columnDefinition = columnDefinition,
        _insertable = insertable,
        _updatable = updatable,
        _isId = isId,
        _isGenerated = isGenerated,
        _generationStrategy = generationStrategy,
        _identifierGeneratorClass = identifierGeneratorClass,
        _valueGeneratorClass = valueGeneratorClass,
        _valueGenerationEvent = valueGenerationEvent,
        _isVersion = isVersion,
        _isCreatedDate = isCreatedDate,
        _isLastModifiedDate = isLastModifiedDate,
        _isCreatedBy = isCreatedBy,
        _isLastModifiedBy = isLastModifiedBy,
        _converterClass = converterClass,
        _enumeratedType = enumeratedType,
        _temporalType = temporalType,
        _isLob = isLob,
        _isEmbeddedId = isEmbeddedId,
        _isSpatial = isSpatial;

  /// {@template jetleaf_data_column_metadata_get_name}
  /// Returns the physical column name or document key.
  ///
  /// This is the storage-side address of the field, as opposed to the Dart
  /// name returned by [getProperty]. DDL builders, statement builders and
  /// document path resolution use it to name columns and keys.
  ///
  /// ### Returns
  /// The name fixed at construction, never `null`.
  /// {@endtemplate}
  String getName() => _name;

  /// {@template jetleaf_data_column_metadata_get_property}
  /// Returns the Dart field name on the entity class.
  ///
  /// Used to reflect the field and to bind named parameters. It is the
  /// counterpart of [getName]: the same mapping seen from the Dart side.
  ///
  /// ### Returns
  /// The property name fixed at construction, never `null`.
  /// {@endtemplate}
  String getProperty() => _property;

  /// {@template jetleaf_data_column_metadata_get_field_type}
  /// Returns the declared Dart [Type] of the field.
  ///
  /// Type mappers compare it against the value to map to choose a column type
  /// and to convert values in both directions.
  ///
  /// ### Returns
  /// The declared type, which may be a nullable or collection type.
  /// {@endtemplate}
  Type getFieldType() => _fieldType;

  /// {@template jetleaf_data_column_metadata_is_nullable}
  /// Whether the column accepts `NULL`.
  ///
  /// ### Returns
  /// `true` unless `@Column(nullable: false)` or the constructor said
  /// otherwise.
  /// {@endtemplate}
  bool isNullable() => _nullable;

  /// {@template jetleaf_data_column_metadata_is_unique}
  /// Whether the column carries a `UNIQUE` constraint.
  ///
  /// ### Returns
  /// `true` only when declared, either through `@Column(unique: true)` or the
  /// constructor.
  /// {@endtemplate}
  bool isUnique() => _unique;

  /// {@template jetleaf_data_column_metadata_get_length}
  /// Returns the maximum string or binary length.
  ///
  /// ### Returns
  /// The declared length, or `null` when neither `@Column` nor the
  /// constructor provided one. A `null` result means the type mapper picks
  /// its own default.
  /// {@endtemplate}
  int? getLength() => _length;

  /// {@template jetleaf_data_column_metadata_get_precision}
  /// Returns the numeric precision for decimal columns.
  ///
  /// ### Returns
  /// The declared precision, or `null` when unspecified.
  /// {@endtemplate}
  int? getPrecision() => _precision;

  /// {@template jetleaf_data_column_metadata_get_scale}
  /// Returns the numeric scale for decimal columns.
  ///
  /// ### Returns
  /// The declared scale, or `null` when unspecified.
  /// {@endtemplate}
  int? getScale() => _scale;

  /// {@template jetleaf_data_column_metadata_get_column_definition}
  /// Returns the raw column type definition override.
  ///
  /// ### Returns
  /// The string declared with `@Column(columnDefinition: ...)`, or `null`
  /// when the type should be derived from [getFieldType].
  /// {@endtemplate}
  String? getColumnDefinition() => _columnDefinition;

  /// {@template jetleaf_data_column_metadata_is_insertable}
  /// Whether the column is written by `INSERT` statements.
  ///
  /// ### Returns
  /// `true` unless marked otherwise, for example for a generated key.
  /// {@endtemplate}
  bool isInsertable() => _insertable;

  /// {@template jetleaf_data_column_metadata_is_updatable}
  /// Whether the column is written by `UPDATE` statements.
  ///
  /// ### Returns
  /// `true` unless marked otherwise, for example for an immutable key.
  /// {@endtemplate}
  bool isUpdatable() => _updatable;

  /// {@template jetleaf_data_column_metadata_is_id}
  /// Whether the field is the entity's primary key.
  ///
  /// ### Returns
  /// `true` when the field carries `@Id`. It does not imply
  /// [isGenerated].
  /// {@endtemplate}
  bool isId() => _isId;

  /// {@template jetleaf_data_column_metadata_is_generated}
  /// Whether the key value is generated automatically.
  ///
  /// ### Returns
  /// `true` when `@GeneratedValue` or a custom `@IdGeneratorType` was
  /// declared. Check [isDatabaseGenerated] to know whether the database or
  /// the framework produces the value.
  /// {@endtemplate}
  bool isGenerated() => _isGenerated;

  /// {@template jetleaf_data_column_metadata_get_generation_strategy}
  /// Returns the strategy declared by `@GeneratedValue`.
  ///
  /// ### Returns
  /// The strategy, or `null` when there is no `@GeneratedValue`, even if
  /// [isGenerated] is `true` because of a custom generator.
  ///
  /// ### See Also
  /// - [GenerationStrategy]
  /// - [isDatabaseGenerated]
  /// {@endtemplate}
  GenerationStrategy? getGenerationStrategy() => _generationStrategy;

  /// {@template jetleaf_data_column_metadata_get_identifier_generator_class}
  /// Returns the custom identifier generator class.
  ///
  /// ### Returns
  /// The [Class] named by `@IdGeneratorType.generator`, or `null` when no
  /// custom generator is declared. Test it with [hasIdentifierGenerator].
  /// {@endtemplate}
  Class<Object>? getIdentifierGeneratorClass() => _identifierGeneratorClass;

  /// {@template jetleaf_data_column_metadata_has_identifier_generator}
  /// Whether a custom identifier generator is declared.
  ///
  /// ### Returns
  /// `true` when [getIdentifierGeneratorClass] is non-null.
  /// {@endtemplate}
  bool hasIdentifierGenerator() => _identifierGeneratorClass != null;

  /// {@template jetleaf_data_column_metadata_get_value_generator_class}
  /// Returns the custom value generator class declared through
  /// `@ValueGenerationType`, or `null`.
  ///
  /// ### Returns
  /// The generator [Class], or `null` when the field has no custom value
  /// generator. Test presence with [hasValueGenerator] before instantiating it.
  ///
  /// ### See Also
  /// - [getValueGenerationEvent]
  /// - [hasValueGenerator]
  /// {@endtemplate}
  Class<Object>? getValueGeneratorClass() => _valueGeneratorClass;

  /// {@template jetleaf_data_column_metadata_get_value_generation_event}
  /// Returns when the custom value generator runs, or `null`.
  ///
  /// ### Returns
  /// The [GenerationEvent] recorded with `@ValueGenerationType`, or `null`
  /// when no custom generator is declared.
  ///
  /// ### See Also
  /// - [getValueGeneratorClass]
  /// {@endtemplate}
  GenerationEvent? getValueGenerationEvent() => _valueGenerationEvent;

  /// {@template jetleaf_data_column_metadata_has_value_generator}
  /// Returns `true` if a custom value generator is declared.
  ///
  /// ### Returns
  /// `true` when [getValueGeneratorClass] is non-null.
  /// {@endtemplate}
  bool hasValueGenerator() => _valueGeneratorClass != null;

  /// {@template jetleaf_data_column_metadata_is_version}
  /// Whether the field is the optimistic-lock version.
  ///
  /// ### Returns
  /// `true` when the field carries `@DataVersion`.
  /// {@endtemplate}
  bool isVersion() => _isVersion;

  /// {@template jetleaf_data_column_metadata_is_created_date}
  /// Whether the field stores the creation timestamp.
  ///
  /// ### Returns
  /// `true` when the field carries `@CreatedDate`.
  /// {@endtemplate}
  bool isCreatedDate() => _isCreatedDate;

  /// {@template jetleaf_data_column_metadata_is_last_modified_date}
  /// Whether the field stores the last-modification timestamp.
  ///
  /// ### Returns
  /// `true` when the field carries `@LastModifiedDate`.
  /// {@endtemplate}
  bool isLastModifiedDate() => _isLastModifiedDate;

  /// {@template jetleaf_data_column_metadata_is_created_by}
  /// Whether the field stores the creator principal.
  ///
  /// ### Returns
  /// `true` when the field carries `@CreatedBy`.
  /// {@endtemplate}
  bool isCreatedBy() => _isCreatedBy;

  /// {@template jetleaf_data_column_metadata_is_last_modified_by}
  /// Whether the field stores the last-modifier principal.
  ///
  /// ### Returns
  /// `true` when the field carries `@LastModifiedBy`.
  /// {@endtemplate}
  bool isLastModifiedBy() => _isLastModifiedBy;

  /// {@template jetleaf_data_column_metadata_get_converter_class}
  /// Returns the field-level converter class declared with `@Convert`, or
  /// `null`.
  ///
  /// ### Returns
  /// The [Class] of the converter, resolved from the annotation's
  /// `ClassType`, or `null` when the field relies on the global registry.
  ///
  /// ### See Also
  /// - [hasConverter]
  /// - [toColumnValue]
  /// {@endtemplate}
  Class<Object>? getConverterClass() => _converterClass;

  /// {@template jetleaf_data_column_metadata_has_converter}
  /// Whether a field-level `@Convert` converter is declared.
  ///
  /// ### Returns
  /// `true` when [getConverterClass] is non-null.
  ///
  /// ### See Also
  /// - [getConverterClass]
  /// - [toColumnValue]
  /// {@endtemplate}
  bool hasConverter() => _converterClass != null;

  /// {@template jetleaf_data_column_metadata_get_enumerated_type}
  /// Returns the `@Enumerated` storage representation, or `null`.
  /// {@endtemplate}
  EnumType? getEnumeratedType() => _enumeratedType;

  /// {@template jetleaf_data_column_metadata_get_temporal_type}
  /// Returns the `@Temporal` significant portion, or `null`.
  /// {@endtemplate}
  TemporalType? getTemporalType() => _temporalType;

  /// {@template jetleaf_data_column_metadata_is_lob}
  /// Whether the column was declared as a large object with `@Lob`.
  /// {@endtemplate}
  bool isLob() => _isLob;

  /// {@template jetleaf_data_column_metadata_is_embedded_id}
  /// Whether this column belongs to an `@EmbeddedId` composite key.
  ///
  /// It is `true` only for columns expanded from an embedded identifier. Such
  /// columns report [isId] `true` but are skipped by
  /// `EntityMetadata.getIdColumn()`.
  /// {@endtemplate}
  bool isEmbeddedId() => _isEmbeddedId;

  /// {@template jetleaf_data_column_metadata_is_spatial}
  /// Returns whether this column stores a spatial geometry.
  ///
  /// ### Returns
  /// `true` when the column was mapped from `@Spatial` or a geometry field
  /// type; otherwise `false`. SQL type mappers use it to pick a spatial column
  /// type.
  ///
  /// ### See Also
  /// - [ColumnMetadata]
  /// {@endtemplate}
  bool isSpatial() => _isSpatial;

  /// {@template jetleaf_data_column_metadata_is_database_generated}
  /// Whether the database engine produces the identifier.
  ///
  /// True only when the value is generated and the strategy is
  /// [GenerationStrategy.autoIncrement] or [GenerationStrategy.identity].
  /// UUID, snowflake and custom-generator keys are produced by the framework
  /// before the insert, so they return `false`.
  ///
  /// ### Returns
  /// `false` when [isGenerated] is `false` or [getGenerationStrategy] is
  /// `null`.
  ///
  /// ### See Also
  /// - [GenerationStrategy.isDatabaseGenerated]
  /// {@endtemplate}
  bool isDatabaseGenerated() =>
      _isGenerated && (_generationStrategy?.isDatabaseGenerated() ?? false);

  @override
  List<Object?> equalizedProperties() => [
    _name,
    _property,
    _fieldType,
    _nullable,
    _unique,
    _length,
    _precision,
    _scale,
    _columnDefinition,
    _insertable,
    _updatable,
    _isId,
    _isGenerated,
    _generationStrategy,
    _identifierGeneratorClass,
    _valueGeneratorClass,
    _valueGenerationEvent,
    _isVersion,
    _isCreatedDate,
    _isLastModifiedDate,
    _isCreatedBy,
    _isLastModifiedBy,
    _converterClass,
    _enumeratedType,
    _temporalType,
    _isLob,
    _isEmbeddedId,
    _isSpatial,
  ];
}
/// {@template jetleaf_data_field_converters_cache}
/// Cache of instantiated field-level `@Convert` converters, keyed by qualified
/// class name.
///
/// A converter class named on a column is instantiated once and reused for
/// every row, so conversion stays cheap and stateless converters are shared.
/// The map lives for the isolate's lifetime and is never cleared; entries are
/// added lazily by the [FieldTypeConversion] helpers.
/// {@endtemplate}
final Map<String, TypeConverter> _fieldConverters = <String, TypeConverter>{};

/// {@template jetleaf_field_type_conversion}
/// Field-aware conversion helpers layered over [TypeConverterRegistry].
///
/// A plain registry converts by declared Dart type only. Entity columns carry
/// more precise instructions - a field-level `@Convert` converter, an
/// `@Enumerated` representation, a `@Temporal` significant portion - and these
/// helpers apply them before falling back to the registry.
///
/// Precedence, highest first:
/// 1. the `@Convert` converter named on the column,
/// 2. the `@Enumerated` representation for enum values,
/// 3. the `@Temporal` significant portion for [DateTime] values,
/// 4. the registry's converter chain.
///
/// ### See Also
/// - [ColumnMetadata]
/// - [TypeConverterRegistry]
/// {@endtemplate}
extension FieldTypeConversion on TypeConverterRegistry {
  /// {@template jetleaf_field_type_conversion_to_column}
  /// Converts an entity [value] to its column representation honoring the
  /// field-level annotations recorded on [column].
  ///
  /// ### Parameters
  /// - [column]: the mapped column that may carry converter instructions.
  /// - [value]: the attribute value; `null` is returned unchanged.
  ///
  /// ### Returns
  /// The converted value, or the original when nothing applies.
  ///
  /// ### Throws
  /// [EntityMappingException] when `@Convert` names a class that is not a
  /// [TypeConverter].
  /// {@endtemplate}
  Object? toColumnValue(ColumnMetadata column, Object? value) {
    if (value == null) return null;

    final converter = _resolveFieldConverter(column);
    if (converter != null) {
      return converter.toColumn(value);
    }

    final enumerated = column.getEnumeratedType();
    if (enumerated != null && value is Enum) {
      return enumerated == EnumType.name ? value.name : value.index;
    }

    final temporal = column.getTemporalType();
    if (temporal != null && value is DateTime) {
      return _temporalToColumn(value, temporal);
    }

    return toColumn(value, column.getFieldType());
  }

  /// {@template jetleaf_field_type_conversion_from_column}
  /// Converts a stored [value] back into the attribute type honoring the
  /// field-level annotations recorded on [column].
  ///
  /// ### Parameters
  /// - [column]: the mapped column that may carry converter instructions.
  /// - [value]: the stored value; `null` is returned unchanged.
  ///
  /// ### Returns
  /// The reconstructed attribute value.
  /// {@endtemplate}
  Object? fromColumnValue(ColumnMetadata column, Object? value) {
    if (value == null) return null;

    final converter = _resolveFieldConverter(column);
    if (converter != null) {
      return converter.fromColumn(value, column.getFieldType());
    }

    final enumerated = column.getEnumeratedType();
    if (enumerated != null) {
      return _enumFromColumn(column.getFieldType(), value, enumerated, this);
    }

    final temporal = column.getTemporalType();
    if (temporal != null) {
      final parsed = _temporalFromColumn(value, temporal);
      if (parsed != null) return parsed;
    }

    return fromColumn(value, column.getFieldType());
  }

  /// {@template jetleaf_field_type_conversion_resolve_field_converter}
  /// Resolves the field-level `@Convert` converter for [column].
  ///
  /// The converter class is looked up in [_fieldConverters] by qualified name
  /// and instantiated once through its no-arg constructor.
  ///
  /// ### Parameters
  /// - [column]: the mapped column that may declare a converter.
  ///
  /// ### Returns
  /// The cached or newly created [TypeConverter], or `null` when the column
  /// declares none.
  ///
  /// ### Throws
  /// [EntityMappingException] when the declared class does not implement
  /// [TypeConverter]. The failed instantiation is not cached, because the
  /// exception escapes before [Map.putIfAbsent] stores a value.
  /// {@endtemplate}
  TypeConverter? _resolveFieldConverter(ColumnMetadata column) {
    final classHandle = column.getConverterClass();
    if (classHandle == null) return null;

    return _fieldConverters.putIfAbsent(classHandle.getQualifiedName(), () {
      final instance = classHandle.newInstance();
      if (instance is! TypeConverter) {
        throw EntityMappingException(
          '${classHandle.getQualifiedName()} is declared with @Convert but does not implement TypeConverter',
        );
      }
      return instance;
    });
  }

  /// {@template jetleaf_field_type_conversion_enum_from_column}
  /// Converts a stored enum [value] back to [attributeType].
  ///
  /// When the stored value already has the attribute type it is returned
  /// unchanged. For [EnumType.ordinal] an integer is mapped through the enum's
  /// declared values, but only when it is within range. Anything else is left
  /// to the [registry].
  ///
  /// ### Parameters
  /// - [attributeType]: the declared enum type of the field.
  /// - [value]: the stored column value.
  /// - [enumerated]: how the enum was stored.
  /// - [registry]: the fallback converter chain.
  ///
  /// ### Returns
  /// The enum value, or the registry's conversion result when no ordinal match
  /// applies.
  /// {@endtemplate}
  Object? _enumFromColumn(Type attributeType, Object value, EnumType enumerated, TypeConverterRegistry registry) {
    if (value.runtimeType == attributeType) return value;

    if (enumerated == EnumType.ordinal && value is int) {
      try {
        final values = _resolveEnumClass(attributeType).getEnumValues().toList(growable: false);
        if (value >= 0 && value < values.length) {
          return values[value].getValue();
        }
      } on Object {
        // Fall through to the registry converter.
      }
    }

    return registry.fromColumn(value, attributeType);
  }

  /// {@template jetleaf_field_type_conversion_resolve_enum_class}
  /// Resolves the reflective class for an enum [attributeType].
  ///
  /// [Class.forType] is tried first; when it fails, the type's string spelling
  /// is resolved with [Class.forName].
  ///
  /// ### Parameters
  /// - [attributeType]: the enum type to describe.
  ///
  /// ### Returns
  /// The reflective [Class] whose enum values can be read.
  /// {@endtemplate}
  Class<dynamic> _resolveEnumClass(Type attributeType) {
    try {
      return Class.forType<dynamic>(attributeType);
    } on Object {
      return Class.forName<dynamic>(attributeType.toString());
    }
  }

  /// {@template jetleaf_field_type_conversion_temporal_to_column}
  /// Converts a [DateTime] to its stored form for [temporal].
  ///
  /// - [TemporalType.date] keeps only the date and writes it as ISO-8601.
  /// - [TemporalType.time] normalizes to 1970-01-01 so only the time part is
  ///   stored.
  /// - [TemporalType.timestamp] converts to UTC first, so the stored instant
  ///   is unambiguous.
  ///
  /// ### Parameters
  /// - [value]: the attribute value.
  /// - [temporal]: the significant portion declared with `@Temporal`.
  ///
  /// ### Returns
  /// The ISO-8601 string for the selected portion.
  /// {@endtemplate}
  Object? _temporalToColumn(DateTime value, TemporalType temporal) {
    switch (temporal) {
      case TemporalType.date:
        return DateTime(value.year, value.month, value.day).toIso8601String();
      case TemporalType.time:
        final normalized = DateTime(1970, 1, 1, value.hour, value.minute, value.second, value.millisecond, value.microsecond);
        return normalized.toIso8601String();
      case TemporalType.timestamp:
        return value.toUtc().toIso8601String();
    }
  }

  /// {@template jetleaf_field_type_conversion_temporal_from_column}
  /// Parses a stored temporal [value] for [temporal].
  ///
  /// Accepts a [DateTime], epoch milliseconds as an [int], or an ISO-8601
  /// [String]. Unparseable input yields `null`. A timestamp is returned as
  /// local time, while date and time keep only their significant portion.
  ///
  /// ### Parameters
  /// - [value]: the stored column value.
  /// - [temporal]: the significant portion declared with `@Temporal`.
  ///
  /// ### Returns
  /// The reconstructed [DateTime], or `null` when the value cannot be parsed.
  /// {@endtemplate}
  Object? _temporalFromColumn(Object value, TemporalType temporal) {
    final parsed = switch (value) {
      DateTime dateTime => dateTime,
      int millis => DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal(),
      String text => DateTime.tryParse(text),
      _ => null,
    };

    if (parsed == null) return null;

    switch (temporal) {
      case TemporalType.date:
        return DateTime(parsed.year, parsed.month, parsed.day);
      case TemporalType.time:
        return DateTime(1970, 1, 1, parsed.hour, parsed.minute, parsed.second, parsed.millisecond, parsed.microsecond);
      case TemporalType.timestamp:
        return parsed;
    }
  }
}