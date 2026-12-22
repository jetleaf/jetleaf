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
import 'package:meta/meta.dart';

import 'package:jetleaf_data/jetleaf_data.dart';

/// {@template jetleaf_sql_type_mapper}
/// Abstract base class mapping Dart entity attributes and [ColumnMetadata]
/// descriptors to relational SQL DDL column types and bindable column values.
///
/// It is the SQL half of the type-mapping story: a [SqlDialect] returns one
/// from `getTypeMapper`, DDL generation calls [getColumnType] to render a
/// column's type, and row mappers call [toColumnValue] and [fromColumnValue]
/// when binding and reading values.
///
/// Most engines subclass it only to change a few type names: the dispatch in
/// [getColumnType] is written once and each branch is an overridable hook.
///
/// ### Contract and invariants
/// - `null` values pass through [toColumnValue] and [fromColumnValue]
///   unchanged.
/// - [getColumnType] never returns `null`; unmapped Dart types fall back to
///   [getDefaultType].
/// - Every type hook returns a DDL fragment, not a full column definition.
///
/// ### See Also
/// - [SqlDialect]
/// - [ColumnMetadata]
/// - [TypeConverterRegistry]
/// - [DocumentTypeMapper]
/// {@endtemplate}
abstract class SqlTypeMapper with EqualsAndHashCode implements TypeMapper {
  /// {@template jetleaf_sql_type_mapper_class}
  /// Reflective [Class] handle for [SqlTypeMapper].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor: a value naming a Dart
  /// type and its package. It identifies this mapper type in the materialized
  /// runtime registry, so `Class<SqlTypeMapper>()` comparisons and lookups work
  /// without mirrors.
  ///
  /// ### See Also
  /// - [SqlTypeMapper]
  /// {@endtemplate}
  static final Class<SqlTypeMapper> CLASS = Class<SqlTypeMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_sql_type_mapper_converters_field}
  /// The [TypeConverterRegistry] used for value conversions.
  ///
  /// It is supplied to the constructor and falls back to
  /// [TypeConverterRegistry.instance] when omitted, so a mapper created without
  /// arguments shares the process-wide default converter chain. [getConverters]
  /// exposes it and [toColumnValue] and [fromColumnValue] read it; it is never
  /// reassigned after construction.
  ///
  /// ### See Also
  /// - [getConverters]
  /// - [toColumnValue]
  /// - [fromColumnValue]
  /// {@endtemplate}
  final TypeConverterRegistry _converters;

  /// {@template jetleaf_sql_type_mapper_constructor}
  /// Creates a SQL type mapper backed by [converters].
  ///
  /// ### Parameters
  /// - [converters]: the converter registry to use. When omitted or `null`,
  ///   [TypeConverterRegistry.instance] (the shared default chain) is used.
  ///
  /// ### Notes
  /// The registry is stored as-is; converters registered on it later remain
  /// visible to this mapper.
  ///
  /// ### Example
  /// ```dart
  /// final mapper = MySqlTypeMapper();
  /// final varchar = mapper.getStringType(255);
  /// ```
  /// {@endtemplate}
  SqlTypeMapper([TypeConverterRegistry? converters])
      : _converters = converters ?? TypeConverterRegistry.instance;

  /// {@template jetleaf_sql_type_mapper_get_converters}
  /// Returns the [TypeConverterRegistry] backing value conversions.
  ///
  /// ### Returns
  /// The registry passed to the constructor, or
  /// [TypeConverterRegistry.instance] when none was supplied. It is never
  /// `null`.
  ///
  /// ### See Also
  /// - [toColumnValue]
  /// - [fromColumnValue]
  /// {@endtemplate}
  TypeConverterRegistry getConverters() => _converters;

  /// {@template jetleaf_sql_type_mapper_get_column_type}
  /// Returns the SQL DDL type fragment for [column] (e.g. `'VARCHAR(255)'`,
  /// `'BIGINT'`, `'BOOLEAN'`).
  ///
  /// ### Parameters
  /// - [column]: the mapped column descriptor; its field type, length,
  ///   precision, scale and version flag select the branch.
  ///
  /// ### Returns
  /// A non-null DDL type fragment. The dispatch is:
  /// - a version column (`isVersion`) → [getVersionColumnType];
  /// - [String] → [getStringType] with the declared length;
  /// - [int] → [getIntegerType];
  /// - [double] or [num] → [getDecimalType] when a precision is declared,
  ///   otherwise [getFloatingPointType];
  /// - [bool] → [getBooleanType];
  /// - [DateTime] → [getDateTimeType];
  /// - a collection ([_isCollection]) → [getJsonType];
  /// - anything else → [getDefaultType].
  ///
  /// ### Behavior
  /// This is a template method: subclasses normally override the hooks rather
  /// than the dispatch, so an engine only supplies the type names that differ.
  ///
  /// ### See Also
  /// - [columnType]
  /// {@endtemplate}
  String getColumnType(ColumnMetadata column) {
    if (column.isVersion()) {
      return getVersionColumnType();
    }

    final type = column.getFieldType();
    if (column.isLob()) {
      return type == String ? getClobType() : getBlobType();
    }
    if (type == GeoPoint || type == GeoPolygon || column.isSpatial()) {
      return getGeometryType();
    }

    if (type == String) {
      return getStringType(column.getLength());
    }

    if (type == int) {
      return getIntegerType();
    }

    if (type == double || type == num) {
      final precision = column.getPrecision();
      return precision != null ? getDecimalType(precision, column.getScale()) : getFloatingPointType();
    }

    if (type == bool) {
      return getBooleanType();
    }

    if (type == DateTime) {
      return getDateTimeType();
    }
    
    if (_isCollection(type)) {
      return getJsonType();
    }

    return getDefaultType();
  }

  /// {@template jetleaf_sql_type_mapper_is_collection}
  /// Returns `true` when [type] denotes a collection that should be stored as
  /// JSON/text.
  ///
  /// ### Parameters
  /// - [type]: a Dart runtime type.
  ///
  /// ### Returns
  /// `true` for [List], [Map], [Set] and for types whose name starts with
  /// `List<`, `Map<` or `Set<` (generic instantiations).
  ///
  /// ### Behavior
  /// The check for generic types is textual: it inspects `type.toString()`,
  /// because Dart runtime types do not expose their type arguments directly.
  /// A custom collection type whose `toString()` does not match those prefixes
  /// falls through to [getDefaultType].
  ///
  /// ### See Also
  /// - [getJsonType]
  /// {@endtemplate}
  bool _isCollection(Type type) {
    final name = type.toString();
    return type == List ||
      type == Map ||
      type == Set ||
      name.startsWith('List<') ||
      name.startsWith('Map<') ||
      name.startsWith('Set<');
  }

  /// {@template jetleaf_sql_type_mapper_get_integer_type}
  /// Returns the SQL type for integer columns.
  ///
  /// ### Returns
  /// `'BIGINT'` by default. Engines that use a different integer type
  /// (`INTEGER`, `NUMBER`, ...) override it.
  ///
  /// ### See Also
  /// - [getColumnType]
  /// {@endtemplate}
  @protected
  String getIntegerType() => 'BIGINT';

  /// {@template jetleaf_sql_type_mapper_get_boolean_type}
  /// Returns the SQL type for boolean columns.
  ///
  /// ### Returns
  /// `'BOOLEAN'` by default. Engines that store booleans as a numeric or
  /// single-character type override it.
  ///
  /// ### See Also
  /// - [getColumnType]
  /// {@endtemplate}
  @protected
  String getBooleanType() => 'BOOLEAN';

  /// {@template jetleaf_sql_type_mapper_get_decimal_type}
  /// Returns the SQL type for fixed-precision decimals.
  ///
  /// ### Parameters
  /// - [precision]: total number of significant digits.
  /// - [scale]: digits after the decimal point, or `null` to use the engine's
  ///   default scale.
  ///
  /// ### Returns
  /// `NUMERIC(precision)` or `NUMERIC(precision, scale)`. Engines with a
  /// different decimal type name override it.
  ///
  /// ### See Also
  /// - [getFloatingPointType]
  /// {@endtemplate}
  @protected
  String getDecimalType(int precision, int? scale) => 'NUMERIC($precision${scale != null ? ', $scale' : ''})';

  /// {@template jetleaf_sql_type_mapper_get_json_type}
  /// Returns the SQL type for JSON/collection columns.
  ///
  /// ### Returns
  /// [getLargeTextType] by default, because a serialized collection fits in a
  /// text column. Engines with a native JSON type override it.
  ///
  /// ### See Also
  /// - [getColumnType]
  /// - [getLargeTextType]
  /// {@endtemplate}
  @protected
  String getJsonType() => getLargeTextType();

  /// {@template jetleaf_sql_type_mapper_get_clob_type}
  /// Returns the type used for a `@Lob` text column.
  ///
  /// ### Returns
  /// [getLargeTextType] by default. Override for engines with a dedicated
  /// character large-object type.
  ///
  /// ### See Also
  /// - [getColumnType]
  /// - [getBlobType]
  /// {@endtemplate}
  @protected
  String getClobType() => getLargeTextType();

  /// {@template jetleaf_sql_type_mapper_get_blob_type}
  /// Returns the type used for a `@Lob` non-text column.
  ///
  /// ### Returns
  /// `'BLOB'` by default. PostgreSQL overrides it with `BYTEA`.
  ///
  /// ### See Also
  /// - [getColumnType]
  /// - [getClobType]
  /// {@endtemplate}
  @protected
  String getBlobType() => 'BLOB';

  /// {@template jetleaf_sql_type_mapper_get_geometry_type}
  /// Returns the SQL type used for geometry columns.
  ///
  /// ### Returns
  /// `'TEXT'` by default, because GeoJSON is stored as text on engines
  /// without a native spatial type. PostgreSQL overrides it with a PostGIS
  /// geometry type and MySQL with `GEOMETRY`.
  ///
  /// ### See Also
  /// - [getColumnType]
  /// {@endtemplate}
  @protected
  String getGeometryType() => 'TEXT';

  /// {@template jetleaf_sql_type_mapper_get_default_type}
  /// Returns the fallback type for unmapped Dart types.
  ///
  /// ### Returns
  /// `'VARCHAR(255)'` by default. It is the last branch of [getColumnType],
  /// reached when no dedicated hook matches the field type.
  ///
  /// ### See Also
  /// - [getColumnType]
  /// {@endtemplate}
  @protected
  String getDefaultType() => 'VARCHAR(255)';

  /// {@template jetleaf_sql_type_mapper_column_type}
  /// Alias for [getColumnType].
  ///
  /// ### Parameters
  /// - [column]: the column descriptor.
  ///
  /// ### Returns
  /// The same DDL fragment as [getColumnType].
  /// {@endtemplate}
  String columnType(ColumnMetadata column) => getColumnType(column);

  /// {@template jetleaf_sql_type_mapper_get_version_column_type}
  /// Returns the SQL DDL type used for optimistic lock `@DataVersion` columns.
  ///
  /// ### Returns
  /// `'BIGINT'` by default. [getColumnType] selects it whenever
  /// [ColumnMetadata.isVersion] is true, before looking at the Dart field type.
  ///
  /// ### See Also
  /// - [ColumnMetadata.isVersion]
  /// {@endtemplate}
  @protected
  String getVersionColumnType() => 'BIGINT';

  /// {@template jetleaf_sql_type_mapper_get_auto_increment_column_type}
  /// Returns the SQL DDL type used for auto-increment primary key columns.
  ///
  /// ### Returns
  /// An engine-specific fragment such as `'BIGSERIAL'` or
  /// `'INTEGER AUTOINCREMENT'`. It is abstract because every engine spells
  /// generated identifiers differently.
  ///
  /// ### See Also
  /// - [ColumnMetadata.isGenerated]
  /// - [ColumnMetadata.isDatabaseGenerated]
  /// {@endtemplate}
  String getAutoIncrementColumnType();

  /// {@template jetleaf_sql_type_mapper_get_floating_point_type}
  /// Returns the SQL DDL type used for floating-point numbers.
  ///
  /// ### Returns
  /// An engine-specific fragment such as `'DOUBLE PRECISION'` or `'DOUBLE'`.
  /// [getColumnType] uses it for [double] and [num] fields without a declared
  /// precision.
  ///
  /// ### See Also
  /// - [getDecimalType]
  /// {@endtemplate}
  @protected
  String getFloatingPointType();

  /// {@template jetleaf_sql_type_mapper_get_date_time_type}
  /// Returns the SQL DDL type used for `DateTime` columns.
  ///
  /// ### Returns
  /// An engine-specific fragment such as `'TIMESTAMP'` or `'DATETIME'`.
  ///
  /// ### See Also
  /// - [getColumnType]
  /// {@endtemplate}
  @protected
  String getDateTimeType();

  /// {@template jetleaf_sql_type_mapper_get_large_text_type}
  /// Returns the SQL DDL type used for unbounded text columns.
  ///
  /// ### Returns
  /// An engine-specific fragment such as `'TEXT'` or `'CLOB'`. It is also the
  /// fallback of [getStringType] when no length is declared, and the default of
  /// [getJsonType].
  ///
  /// ### See Also
  /// - [getStringType]
  /// {@endtemplate}
  @protected
  String getLargeTextType();

  /// {@template jetleaf_sql_type_mapper_get_string_type}
  /// Returns the SQL DDL type for variable-length strings of [length], falling
  /// back to [getLargeTextType] when [length] is `null`.
  ///
  /// ### Parameters
  /// - [length]: the declared maximum length, or `null`.
  ///
  /// ### Returns
  /// `VARCHAR(length)` when [length] is non-null, otherwise
  /// [getLargeTextType].
  ///
  /// ### See Also
  /// - [getColumnType]
  /// {@endtemplate}
  String getStringType(int? length) => length != null ? 'VARCHAR($length)' : getLargeTextType();

  /// {@template jetleaf_sql_type_mapper_to_column_value}
  /// Converts an entity attribute [value] to its SQL column value.
  ///
  /// ### Parameters
  /// - [value]: the attribute value; may be `null`.
  /// - [column]: the mapped column descriptor.
  ///
  /// ### Returns
  /// `null` for a `null` [value]; otherwise
  /// `_converters.toColumn(value, value.runtimeType)`.
  ///
  /// ### Behavior
  /// The registry converter is selected by the runtime type of [value];
  /// [column] is carried for the caller's context but its declared type is not
  /// used here. Use [fromColumnValue] for the reverse direction.
  ///
  /// ### See Also
  /// - [fromColumnValue]
  /// {@endtemplate}
  Object? toColumnValue(Object? value, ColumnMetadata column) {
    if (value == null) return null;
    return _converters.toColumn(value, value.runtimeType);
  }

  /// {@template jetleaf_sql_type_mapper_from_column_value}
  /// Converts a raw SQL column [value] back to the declared attribute type of
  /// [column].
  ///
  /// ### Parameters
  /// - [value]: the raw driver value; may be `null`.
  /// - [column]: the mapped column descriptor whose
  ///   [ColumnMetadata.getFieldType] is the target type.
  ///
  /// ### Returns
  /// `null` for a `null` [value]; otherwise
  /// `_converters.fromColumn(value, column.getFieldType())`.
  ///
  /// ### Behavior
  /// Unlike [toColumnValue], the target type comes from [column], so a stored
  /// integer can come back as a declared enum or [DateTime].
  ///
  /// ### See Also
  /// - [toColumnValue]
  /// {@endtemplate}
  Object? fromColumnValue(Object? value, ColumnMetadata column) {
    if (value == null) return null;
    return _converters.fromColumn(value, column.getFieldType());
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, _converters];
}