// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import '../exception/mapping_exception.dart';
import '../geo/geometry.dart';
import './type_converter.dart';

/// {@template jetleaf_bool_converter}
/// [TypeConverter] mapping Dart [bool] attributes to `1`/`0` integer values
/// and restoring them from `bool`, `int` or `String`.
///
/// Writing is strict: `true` becomes `1`, every other non-null value becomes
/// `0`. Reading accepts more shapes because drivers differ:
/// - `bool` is returned as is,
/// - `int` is `true` when it is non-zero,
/// - `String` is `true` for `'true'`, `'1'`, `'t'` and `'yes'`
///   (the words are matched case-insensitively),
/// - any other non-null type raises [EntityMappingException].
///
/// The default registry registers it for fields declared as [bool].
///
/// ### See Also
/// - [TypeConverter]
/// - [BaseTypeConverter]
/// {@endtemplate}
final class BoolConverter extends BaseTypeConverter {
  /// {@template jetleaf_bool_converter_class}
  /// Reflective [Class] handle for [BoolConverter].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration, built
  /// here from a `null` source and the `jetleaf_data` package name.
  ///
  /// ### See Also
  /// - [BoolConverter]
  /// {@endtemplate}
  static final Class<BoolConverter> CLASS = Class<BoolConverter>(null, PackageNames.DATA);

  /// {@template jetleaf_bool_converter_constructor}
  /// Creates a const, stateless boolean converter.
  ///
  /// It holds no configuration, so one instance can be shared everywhere.
  /// {@endtemplate}
  const BoolConverter();

  @override
  bool canConvertToColumn(Type attributeType) => attributeType == bool;

  @override
  Object? toColumn(Object? value) {
    if (value == null) return null;
    return value == true ? 1 : 0;
  }

  @override
  Object? fromColumn(Object? value, Type attributeType) {
    return switch (value) {
      null => null,
      bool b => b,
      int i => i != 0,
      String s => s.toLowerCase() == 'true' ||
          s == '1' ||
          s.toLowerCase() == 't' ||
          s.toLowerCase() == 'yes',
      _ => throw EntityMappingException('Cannot map value $value (${value.runtimeType}) to bool'),
    };
  }
}

/// {@template jetleaf_date_time_converter}
/// [TypeConverter] mapping Dart [DateTime] attributes to UTC ISO-8601 strings
/// and restoring them from [DateTime], epoch milliseconds [int] or ISO-8601
/// [String].
///
/// Writing normalizes to UTC before formatting, so the stored text is
/// timezone-stable; a non-[DateTime] non-null value raises
/// [EntityMappingException]. Reading converts back to local time:
/// - a [DateTime] is converted with `toLocal()`,
/// - an [int] is treated as epoch milliseconds in UTC and then localized,
/// - an empty [String] becomes `null`,
/// - a non-empty [String] is parsed by `_parse` (ISO-8601 first, then epoch
///   milliseconds),
/// - any other type raises [EntityMappingException].
///
/// The default registry registers it for fields declared as [DateTime].
///
/// ### See Also
/// - [TypeConverter]
/// - [BaseTypeConverter]
/// {@endtemplate}
final class DateTimeConverter extends BaseTypeConverter {
  /// {@template jetleaf_date_time_converter_class}
  /// Reflective [Class] handle for [DateTimeConverter].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration, built
  /// here from a `null` source and the `jetleaf_data` package name.
  ///
  /// ### See Also
  /// - [DateTimeConverter]
  /// {@endtemplate}
  static final Class<DateTimeConverter> CLASS = Class<DateTimeConverter>(null, PackageNames.DATA);

  /// {@template jetleaf_date_time_converter_constructor}
  /// Creates a const, stateless date-time converter.
  ///
  /// It holds no configuration, so one instance can be shared everywhere.
  /// {@endtemplate}
  const DateTimeConverter();

  @override
  bool canConvertToColumn(Type attributeType) => attributeType == DateTime;

  @override
  Object? toColumn(Object? value) {
    if (value == null) return null;
    if (value is! DateTime) {
      throw EntityMappingException('DateTimeConverter can only write DateTime, got ${value.runtimeType}');
    }
    return value.toUtc().toIso8601String();
  }

  @override
  Object? fromColumn(Object? value, Type attributeType) {
    return switch (value) {
      null => null,
      DateTime dt => dt.toLocal(),
      int millis =>
        DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal(),
      String s when s.isEmpty => null,
      String s => _parse(s),
      _ => throw EntityMappingException('Cannot map value $value (${value.runtimeType}) to DateTime'),
    };
  }

  /// {@template jetleaf_date_time_converter_parse}
  /// Parses [value] into a local [DateTime].
  ///
  /// Tries [DateTime.tryParse] first (ISO-8601 and the other formats Dart
  /// accepts), then falls back to interpreting the text as epoch milliseconds
  /// in UTC and converting to local time.
  ///
  /// ### Parameters
  /// - [value]: the textual representation to parse.
  ///
  /// ### Returns
  /// The parsed date in local time.
  ///
  /// ### Throws
  /// [EntityMappingException] when the text is neither a valid date string nor
  /// an integer number of milliseconds.
  /// {@endtemplate}
  static DateTime _parse(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed;

    final millis = int.tryParse(value);
    if (millis != null) {
      return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal();
    }

    throw EntityMappingException('Cannot parse "$value" as a DateTime');
  }
}

/// {@template jetleaf_enum_converter}
/// [TypeConverter] mapping Dart [Enum] values to their constant name [String]
/// and restoring them through Jetleaf's materialized reflection registry.
///
/// Writing rejects non-enum non-null values with [EntityMappingException].
/// Reading is deliberately tolerant: a value already of the target type is
/// returned unchanged; otherwise the value's `toString()` is treated as a
/// constant name and resolved by [MaterializedLibrary.resolveEnumValue],
/// [MaterializedLibrary.constructByName] or [Class.getEnumValues].
///
/// Enum support is discovered reflectively and cached per [Type] in
/// `_enumCache`, so an enum must have been registered (for example by the build
/// tooling) before it can be converted.
///
/// ### See Also
/// - [TypeConverter]
/// - [BaseTypeConverter]
/// {@endtemplate}
final class EnumConverter extends BaseTypeConverter {
  /// {@template jetleaf_enum_converter_class}
  /// Reflective [Class] handle for [EnumConverter].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration, built
  /// here from a `null` source and the `jetleaf_data` package name.
  ///
  /// ### See Also
  /// - [EnumConverter]
  /// {@endtemplate}
  static final Class<EnumConverter> CLASS = Class<EnumConverter>(null, PackageNames.DATA);

  /// {@template jetleaf_enum_converter_enum_cache}
  /// Memoized answer to "is this [Type] an enum?".
  ///
  /// Reflection is comparatively expensive and the same field types are
  /// checked repeatedly, so `_isEnumType` stores its result here. The cache is
  /// process-wide and never invalidated; it assumes enum declarations do not
  /// change at runtime.
  /// {@endtemplate}
  static final Map<Type, bool> _enumCache = <Type, bool>{};

  /// {@template jetleaf_enum_converter_constructor}
  /// Creates a const, stateless enum converter.
  ///
  /// The only mutable state it touches is the static `_enumCache`, which is
  /// shared by every instance.
  /// {@endtemplate}
  const EnumConverter();

  @override
  bool canConvertToColumn(Type attributeType) => _isEnumType(attributeType);

  @override
  Object? toColumn(Object? value) {
    if (value == null) return null;
    if (value is! Enum) {
      throw EntityMappingException('EnumConverter can only write Enum, got ${value.runtimeType}');
    }
    return value.name;
  }

  @override
  Object? fromColumn(Object? value, Type attributeType) {
    if (value == null) return null;
    if (value.runtimeType == attributeType) return value;

    final name = value.toString();
    final directResolved = MaterializedLibrary.resolveEnumValue('$attributeType.$name') ??
      MaterializedLibrary.constructByName('$attributeType.$name');
    if (directResolved != null) {
      return directResolved;
    }

    try {
      final classRef = Class.forName<Enum>(attributeType.toString());
      for (final entry in classRef.getEnumValues()) {
        if (entry.getName() == name) {
          return entry.getValue();
        }
      }
    } on Object {
      // Fall through to descriptive mapping exception.
    }

    throw EntityMappingException('Cannot map "$name" to enum $attributeType — ensure the enum is registered with `jl build`');
  }

  /// {@template jetleaf_enum_converter_is_enum_type}
  /// Reports whether [type] is an enum type, consulting [Class] once per type.
  ///
  /// [Enum] itself counts as an enum. Any other type is looked up in
  /// `_enumCache`, which delegates to `_checkEnum` on a miss and stores the
  /// answer for later calls.
  ///
  /// ### Parameters
  /// - [type]: the declared attribute type.
  ///
  /// ### Returns
  /// `true` when [type] is [Enum] or reflection reports an enum declaration;
  /// otherwise `false`.
  /// {@endtemplate}
  static bool _isEnumType(Type type) {
    if (type == Enum) return true;
    return _enumCache.putIfAbsent(type, () => _checkEnum(type));
  }

  /// {@template jetleaf_enum_converter_check_enum}
  /// Resolves [type] reflectively and asks whether it is an enum.
  ///
  /// Wraps [Class.forName] in a `try` so an unregistered or otherwise
  /// unresolvable type is reported as `false` instead of throwing during a
  /// capability check.
  ///
  /// ### Parameters
  /// - [type]: the declared attribute type.
  ///
  /// ### Returns
  /// `true` when reflection reports an enum declaration; otherwise `false`.
  /// {@endtemplate}
  static bool _checkEnum(Type type) {
    try {
      return Class.forName<Enum>(type.toString()).isEnum();
    } catch (_) {
      return false;
    }
  }
}

/// {@template jetleaf_geometry_converter}
/// [TypeConverter] storing geometry values as GeoJSON text.
///
/// Works for [GeoPoint] and [GeoPolygon]: writing encodes the value with
/// [Geometry.toGeoJsonString], reading accepts a JSON string or a decoded map
/// and reconstructs the geometry declared by the attribute type.
///
/// ### See Also
/// - [Geometry]
/// - [geometryFromJson]
/// {@endtemplate}
final class GeometryConverter extends BaseTypeConverter {
  /// {@template jetleaf_geometry_converter_class}
  /// Reflective [Class] handle for [GeometryConverter].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration, built
  /// here from a `null` source and the `jetleaf_data` package name. Framework
  /// code uses it to identify the converter without a hard-coded string.
  ///
  /// ### See Also
  /// - [GeometryConverter]
  /// {@endtemplate}
  static final Class<GeometryConverter> CLASS = Class<GeometryConverter>(null, PackageNames.DATA);

  /// {@template jetleaf_geometry_converter_constructor}
  /// Creates a const, stateless geometry converter.
  ///
  /// It holds no configuration, so one instance can be shared everywhere.
  /// {@endtemplate}
  const GeometryConverter();

  @override
  bool canConvertToColumn(Type attributeType) =>
      attributeType == GeoPoint || attributeType == GeoPolygon;

  @override
  Object? toColumn(Object? value) =>
      value is Geometry ? value.toGeoJsonString() : value;

  @override
  Object? fromColumn(Object? value, Type attributeType) {
    if (value == null) return null;
    return geometryFromJson(value, attributeType);
  }
}

/// {@template jetleaf_identity_converter}
/// Fallback [TypeConverter] that passes values through unchanged.
///
/// It claims every type (`canConvertToColumn` always returns `true`) and
/// returns its input from both directions. Because the default registry
/// appends it last, it only runs when no specialized converter matched, which
/// keeps unconverted values intact instead of failing.
///
/// ### See Also
/// - [TypeConverter]
/// - [BaseTypeConverter]
/// {@endtemplate}
final class IdentityConverter extends BaseTypeConverter {
  /// {@template jetleaf_identity_converter_class}
  /// Reflective [Class] handle for [IdentityConverter].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration, built
  /// here from a `null` source and the `jetleaf_data` package name.
  ///
  /// ### See Also
  /// - [IdentityConverter]
  /// {@endtemplate}
  static final Class<IdentityConverter> CLASS = Class<IdentityConverter>(null, PackageNames.DATA);

  /// {@template jetleaf_identity_converter_constructor}
  /// Creates a const, stateless identity converter.
  ///
  /// It holds no configuration, so one instance can be shared everywhere.
  /// {@endtemplate}
  const IdentityConverter();

  @override
  bool canConvertToColumn(Type attributeType) => true;

  @override
  Object? toColumn(Object? value) => value;

  @override
  Object? fromColumn(Object? value, Type attributeType) => value;
}

/// {@template jetleaf_number_converter}
/// [TypeConverter] normalizing numeric driver values into the declared field
/// type.
///
/// It claims [int], [double] and [num] fields. Writing is a pass-through;
/// reading coerces:
/// - a [num] is converted to [int] (truncating a [double]) or to [double] when
///   the declared type requires it, otherwise returned as is,
/// - a [String] is parsed with the matching `tryParse`,
/// - any other type raises [EntityMappingException].
///
/// Parsing returns `null` when the text is not a valid number for the declared
/// type, so a malformed string is not an error here.
///
/// ### See Also
/// - [TypeConverter]
/// - [BaseTypeConverter]
/// {@endtemplate}
final class NumberConverter extends BaseTypeConverter {
  /// {@template jetleaf_number_converter_class}
  /// Reflective [Class] handle for [NumberConverter].
  ///
  /// [Class] is Jetleaf's runtime type descriptor for a declaration, built
  /// here from a `null` source and the `jetleaf_data` package name.
  ///
  /// ### See Also
  /// - [NumberConverter]
  /// {@endtemplate}
  static final Class<NumberConverter> CLASS = Class<NumberConverter>(null, PackageNames.DATA);

  /// {@template jetleaf_number_converter_constructor}
  /// Creates a const, stateless number converter.
  ///
  /// It holds no configuration, so one instance can be shared everywhere.
  /// {@endtemplate}
  const NumberConverter();

  @override
  bool canConvertToColumn(Type attributeType) => attributeType == int || attributeType == double || attributeType == num;

  @override
  Object? toColumn(Object? value) => value;

  @override
  Object? fromColumn(Object? value, Type attributeType) {
    if (value == null) return null;

    if (value is num) {
      if (attributeType == int && value is double) return value.toInt();
      if (attributeType == double && value is int) return value.toDouble();
      return value;
    }

    if (value is String) {
      if (attributeType == int) {
        return int.tryParse(value) ?? double.tryParse(value)?.toInt();
      }
      if (attributeType == double) {
        return double.tryParse(value);
      }
      return num.tryParse(value);
    }

    throw EntityMappingException('Cannot map value $value (${value.runtimeType}) to $attributeType');
  }
}