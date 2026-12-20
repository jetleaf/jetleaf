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

import '../annotation/id.dart';
import '../annotation/value_generation.dart';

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
  final Class<Object>? _valueGeneratorClass;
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
  /// | `isVersion` | `false` | Optimistic-lock version field. |
  /// | `isCreatedDate` | `false` | Creation timestamp field. |
  /// | `isLastModifiedDate` | `false` | Last-modification timestamp field. |
  /// | `isCreatedBy` | `false` | Creator principal field. |
  /// | `isLastModifiedBy` | `false` | Last-modifier principal field. |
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
        _isLastModifiedBy = isLastModifiedBy;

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

  /// Returns the custom value generator class declared through
  /// `@ValueGenerationType`, or `null`.
  Class<Object>? getValueGeneratorClass() => _valueGeneratorClass;

  /// Returns when the custom value generator runs, or `null`.
  GenerationEvent? getValueGenerationEvent() => _valueGenerationEvent;

  /// Returns `true` if a custom value generator is declared.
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
  ];
}