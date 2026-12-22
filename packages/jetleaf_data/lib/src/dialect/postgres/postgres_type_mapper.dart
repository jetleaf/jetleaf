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

/// {@template jetleaf_postgres_type_mapper}
/// PostgreSQL implementation of [SqlTypeMapper].
///
/// [SqlTypeMapper] maps Dart field types and `ColumnMetadata` descriptors to
/// SQL DDL column types. This subclass overrides only the type names where
/// PostgreSQL differs from the base defaults; string, integer, decimal,
/// boolean and version-column handling are inherited.
///
/// The mapper is stateless apart from the converter registry it shares with
/// the base class, so creating one per dialect call is cheap.
///
/// ### Type mapping
/// | Dart type | PostgreSQL column type |
/// | --- | --- |
/// | `String` with a length | `VARCHAR(n)` |
/// | `String` without a length | `TEXT` |
/// | `int` | `BIGINT` |
/// | `double` / `num` | `DOUBLE PRECISION`, or `NUMERIC(p, s)` when precision is set |
/// | `bool` | `BOOLEAN` |
/// | `DateTime` | `TIMESTAMP WITH TIME ZONE` |
/// | `List` / `Map` / `Set` | `JSONB` |
/// | Auto-increment `@Id` | `BIGSERIAL` |
///
/// ### Notes
/// The table describes the types this mapper and its base class actually
/// return. Enum and `@DataVersion` columns are not special-cased here beyond
/// the base version-column type.
///
/// ### See Also
/// - [SqlTypeMapper]
/// - `PostgreSqlDialect`
/// {@endtemplate}
final class PostgresTypeMapper extends SqlTypeMapper {
  /// {@template jetleaf_postgres_type_mapper_class}
  /// Reflective [Class] handle for [PostgresTypeMapper].
  ///
  /// [Class] is JetLeaf's runtime type descriptor. The handle records the
  /// represented type and the `PackageNames.DATA` package marker so the pod
  /// and class-scanning infrastructure can identify and register this mapper
  /// reflectively. The mapper never reads it.
  ///
  /// ### Notes
  /// - The first constructor argument is `null`, which lets [Class] fall back
  ///   to the current protection domain.
  /// - It is a `static final` singleton shared by every [PostgresTypeMapper]
  ///   instance.
  /// {@endtemplate}
  static final Class<PostgresTypeMapper> CLASS = Class<PostgresTypeMapper>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_type_mapper_constructor}
  /// Creates a PostgreSQL type mapper.
  ///
  /// ### Parameters
  /// - `converters`: an optional `TypeConverterRegistry` used to convert
  ///   values between entity attributes and column values. When omitted, the
  ///   shared default registry is used.
  ///
  /// ### Returns
  /// A [PostgresTypeMapper] ready to be returned by
  /// `PostgreSqlDialect.getTypeMapper`.
  ///
  /// ### Example
  /// ```dart
  /// final mapper = PostgresTypeMapper();
  /// final columnType = mapper.getColumnType(column);
  /// ```
  /// {@endtemplate}
  PostgresTypeMapper([super.converters]);

  @override
  String getJsonType() => 'JSONB';

  @override
  String getBlobType() => 'BYTEA';

  @override
  String getGeometryType() => 'geometry(Geometry, 4326)';

  @override
  String getAutoIncrementColumnType() => 'BIGSERIAL';

  @override
  String getFloatingPointType() => 'DOUBLE PRECISION';

  @override
  String getDateTimeType() => 'TIMESTAMP WITH TIME ZONE';

  @override
  String getLargeTextType() => 'TEXT';
}