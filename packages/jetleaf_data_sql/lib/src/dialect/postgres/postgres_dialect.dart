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

import '../sql/abstract_sql_dialect.dart';
import './postgres_type_mapper.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import '../base/sql_dialect.dart';

/// {@template jetleaf_postgres_dialect}
/// PostgreSQL implementation of [SqlDialect].
///
/// It supplies the engine-specific switches and SQL fragments that the shared
/// [AbstractSqlDialect] implementation cannot infer: the dollar-numbered
/// placeholder style, double-quote identifier escaping, `RETURNING` support,
/// index-idempotency support, the unbounded `LIMIT` literal, the type mapper,
/// and PostgreSQL's `information_schema`/`pg_indexes` introspection queries.
/// The generic query rendering, DML and DDL logic lives in
/// [AbstractSqlDialect]; this class only overrides the parts that differ for
/// PostgreSQL.
///
/// A dialect is a stateless descriptor: instances are immutable, cheap to
/// create and usually registered once as a pod so repositories and schema
/// tooling can share it.
///
/// ### Characteristics
/// - Parameter placeholders: `$1, $2, ...` ([SqlParameterStyle.dollarNumbered])
/// - Identifier quoting: `"identifier"`
/// - Auto-increment DDL: `BIGSERIAL`
/// - Supports `INSERT ... RETURNING`
/// - Supports `CREATE INDEX IF NOT EXISTS`
///
/// ### Contract and invariants
/// - [getName] returns `'postgresql'`, the canonical registry key.
/// - Identifiers are wrapped in double quotes and embedded quotes are
///   doubled, so `a"b` becomes `"a""b"`.
/// - [getUnboundedLimitLiteral] returns `'ALL'`, so an offset without a limit
///   renders as the valid `LIMIT ALL OFFSET n`.
///
/// ### Example
/// ```dart
/// const dialect = PostgreSqlDialect();
/// final ddl = dialect.buildCreateTableQuery(metadata);
/// ```
///
/// ### See Also
/// - [SqlDialect]
/// - [AbstractSqlDialect]
/// - [PostgresTypeMapper]
/// {@endtemplate}
final class PostgreSqlDialect extends AbstractSqlDialect {
  /// {@template jetleaf_postgres_dialect_class}
  /// Reflective [Class] handle for [PostgreSqlDialect].
  ///
  /// [Class] is Jetleaf's runtime type descriptor. The handle records the
  /// represented type and the `PackageNames.DATA` package marker so the pod
  /// and class-scanning infrastructure can identify and register this dialect
  /// reflectively. The dialect never reads it.
  ///
  /// ### Notes
  /// - The first constructor argument is `null`, which lets [Class] fall back
  ///   to the current protection domain.
  /// - It is a `static final` singleton shared by every [PostgreSqlDialect]
  ///   instance.
  /// {@endtemplate}
  static final Class<PostgreSqlDialect> CLASS = Class<PostgreSqlDialect>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_dialect_constructor}
  /// Creates a PostgreSQL dialect, optionally backed by a metadata registry.
  ///
  /// ### Parameters
  /// - `metadataRegistry`: an optional `EntityMetadataRegistry` used to
  ///   resolve related entity metadata while rendering statements. When
  ///   omitted, the dialect falls back to the shared runtime registry.
  ///
  /// ### Returns
  /// An immutable [PostgreSqlDialect] instance.
  ///
  /// ### Example
  /// ```dart
  /// const dialect = PostgreSqlDialect();
  /// ```
  /// {@endtemplate}
  const PostgreSqlDialect([super.metadataRegistry]);

  @override
  String getName() => 'postgresql';

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.dollarNumbered;

  @override
  bool supportsReturning() => true;

  @override
  bool supportsCreateIndexIfNotExists() => true;

  @override
  String getUnboundedLimitLiteral() => 'ALL';

  @override
  PostgresTypeMapper getTypeMapper() => PostgresTypeMapper();

  @override
  String buildInspectColumnsQuery(EntityMetadata<dynamic> metadata) {
    final table = escapeStringLiteral(metadata.getTableName());
    return "SELECT column_name, data_type, is_nullable FROM information_schema.columns "
        "WHERE table_name = '$table' AND table_schema = current_schema()";
  }

  @override
  String buildInspectIndexesQuery(EntityMetadata<dynamic> metadata) {
    final table = escapeStringLiteral(metadata.getTableName());
    return "SELECT indexname AS index_name FROM pg_indexes WHERE tablename = '$table' AND schemaname = current_schema()";
  }
}