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
import '../base/sql_type_mapper.dart';


/// {@template jetleaf_sqlite_type_mapper}
/// SQLite implementation of [SqlTypeMapper] based on SQLite type affinities.
///
/// SQLite stores values in a small set of storage classes (NULL, INTEGER,
/// REAL, TEXT, BLOB) and applies type affinity to declared column types
/// rather than enforcing a strict type. This mapper therefore collapses many
/// Dart types onto a few declared types and lets the values themselves carry
/// the richer type.
///
/// [SqlTypeMapper] maps Dart field types and `ColumnMetadata` descriptors to
/// SQL DDL column types. This subclass overrides only the type names where
/// SQLite differs from the base defaults.
///
/// ### Type mapping
/// | Dart type | SQLite column type |
/// | --- | --- |
/// | `String` | `TEXT` (the length is ignored) |
/// | `int` | `INTEGER` |
/// | `bool` | `INTEGER` |
/// | `double` / `num` | `REAL` |
/// | `DateTime` | `TEXT` |
/// | `List` / `Map` / `Set` | `TEXT` |
/// | Unmapped types | `TEXT` |
/// | Auto-increment `@Id` | `INTEGER PRIMARY KEY AUTOINCREMENT` |
/// | `@DataVersion` column | `INTEGER` |
///
/// ### Notes
/// Because `bool`, `DateTime` and collections all become `TEXT` or
/// `INTEGER`, the converter registry is what restores the Dart type on read.
///
/// ### See Also
/// - [SqlTypeMapper]
/// - `SqliteDialect`
/// {@endtemplate}
final class SqliteTypeMapper extends SqlTypeMapper {
  /// {@template jetleaf_sqlite_type_mapper_class}
  /// Reflective [Class] handle for [SqliteTypeMapper].
  ///
  /// [Class] is Jetleaf's runtime type descriptor. The handle records the
  /// represented type and the `PackageNames.DATA` package marker so the pod
  /// and class-scanning infrastructure can identify and register this mapper
  /// reflectively. The mapper never reads it.
  ///
  /// ### Notes
  /// - The first constructor argument is `null`, which lets [Class] fall back
  ///   to the current protection domain.
  /// - It is a `static final` singleton shared by every [SqliteTypeMapper]
  ///   instance.
  /// {@endtemplate}
  static final Class<SqliteTypeMapper> CLASS = Class<SqliteTypeMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_sqlite_type_mapper_constructor}
  /// Creates a SQLite type mapper.
  ///
  /// ### Parameters
  /// - `converters`: an optional `TypeConverterRegistry` used to convert
  ///   values between entity attributes and column values. When omitted, the
  ///   shared default registry is used.
  ///
  /// ### Returns
  /// A [SqliteTypeMapper] ready to be returned by `SqliteDialect.getTypeMapper`.
  ///
  /// ### Example
  /// ```dart
  /// final mapper = SqliteTypeMapper();
  /// final columnType = mapper.getColumnType(column);
  /// ```
  /// {@endtemplate}
  SqliteTypeMapper([super.converters]);

  @override
  String getStringType(int? length) => 'TEXT';

  @override
  String getIntegerType() => 'INTEGER';

  @override
  String getBooleanType() => 'INTEGER';

  @override
  String getJsonType() => 'TEXT';

  @override
  String getDefaultType() => 'TEXT';

  @override
  String getAutoIncrementColumnType() => 'INTEGER PRIMARY KEY AUTOINCREMENT';

  @override
  String getFloatingPointType() => 'REAL';

  // The base class defaults version columns to BIGINT, which SQLite does not
  // have as a storage class; INTEGER is the matching affinity and keeps the
  // optimistic-lock counter comparable.
  @override
  String getVersionColumnType() => 'INTEGER';

  @override
  String getDateTimeType() => 'TEXT';

  @override
  String getLargeTextType() => 'TEXT';
}