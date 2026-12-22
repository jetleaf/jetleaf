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

import '../base/sql_type_mapper.dart';

/// {@template jetleaf_mysql_type_mapper}
/// MySQL and MariaDB implementation of [SqlTypeMapper].
///
/// [SqlTypeMapper] maps Dart field types and `ColumnMetadata` descriptors to
/// SQL DDL column types. This subclass overrides only the type names where
/// MySQL differs from the base defaults; everything else, such as string,
/// integer, decimal and version-column handling, is inherited.
///
/// The mapper is stateless apart from the converter registry it shares with
/// the base class, so creating one per dialect call is cheap.
///
/// ### Type mapping
/// | Dart type | MySQL column type |
/// | --- | --- |
/// | `String` with a length | `VARCHAR(n)` |
/// | `String` without a length | `TEXT` |
/// | `int` | `BIGINT` |
/// | `double` / `num` | `DOUBLE`, or `NUMERIC(p, s)` when precision is set |
/// | `bool` | `TINYINT(1)` |
/// | `DateTime` | `DATETIME(6)` |
/// | `List` / `Map` / `Set` | `JSON` |
/// | Auto-increment `@Id` | `BIGINT AUTO_INCREMENT` |
///
/// ### See Also
/// - [SqlTypeMapper]
/// - `MySqlDialect`
/// {@endtemplate}
final class MySqlTypeMapper extends SqlTypeMapper {
  /// {@template jetleaf_mysql_type_mapper_class}
  /// Reflective [Class] handle for [MySqlTypeMapper].
  ///
  /// [Class] is JetLeaf's runtime type descriptor. The handle records the
  /// represented type and the `PackageNames.DATA` package marker so the pod
  /// and class-scanning infrastructure can identify and register this mapper
  /// reflectively. The mapper itself never reads it.
  ///
  /// ### Notes
  /// - The first constructor argument is `null`, which lets [Class] fall back
  ///   to the current protection domain.
  /// - It is a `static final` singleton shared by every [MySqlTypeMapper]
  ///   instance.
  /// {@endtemplate}
  static final Class<MySqlTypeMapper> CLASS = Class<MySqlTypeMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_mysql_type_mapper_constructor}
  /// Creates a MySQL type mapper.
  ///
  /// ### Parameters
  /// - `converters`: an optional `TypeConverterRegistry` used to convert
  ///   values between entity attributes and column values. When omitted, the
  ///   shared default registry is used.
  ///
  /// ### Returns
  /// A [MySqlTypeMapper] ready to be returned by `MySqlDialect.getTypeMapper`.
  ///
  /// ### Example
  /// ```dart
  /// final mapper = MySqlTypeMapper();
  /// final columnType = mapper.getColumnType(column);
  /// ```
  /// {@endtemplate}
  MySqlTypeMapper([super.converters]);



  @override
  String getBooleanType() => 'TINYINT(1)';

  @override
  String getJsonType() => 'JSON';

  @override
  String getGeometryType() => 'GEOMETRY';

  @override
  String getAutoIncrementColumnType() => 'BIGINT AUTO_INCREMENT';

  @override
  String getFloatingPointType() => 'DOUBLE';

  @override
  String getDateTimeType() => 'DATETIME(6)';

  @override
  String getLargeTextType() => 'TEXT';
}