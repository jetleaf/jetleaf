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

import 'package:jetleaf_data/jetleaf_data.dart';
import '../base/sql_dialect.dart';
import '../sql/abstract_sql_dialect.dart';
import './sqlite_type_mapper.dart';

/// {@template jetleaf_sqlite_dialect}
/// SQLite implementation of [SqlDialect] for embedded, in-memory, and Flutter
/// client persistence.
///
/// It supplies the engine-specific switches and SQL fragments that the shared
/// [AbstractSqlDialect] implementation cannot infer: the placeholder style,
/// quoting, `RETURNING` and index-idempotency support, the absence of
/// `ALTER COLUMN`, the inline primary-key form of auto-increment, the unbounded
/// `LIMIT` literal, the type mapper, and SQLite's `PRAGMA` introspection
/// queries. The generic query rendering, DML and DDL logic lives in
/// [AbstractSqlDialect]; this class only overrides the parts that differ for
/// SQLite.
///
/// A dialect is a stateless descriptor: instances are immutable, cheap to
/// create and usually registered once as a pod so repositories and schema
/// tooling can share it.
///
/// ### Characteristics
/// - Parameter placeholders: `?` ([SqlParameterStyle.questionMark])
/// - Identifier quoting: `"identifier"`
/// - Auto-increment DDL: `INTEGER PRIMARY KEY AUTOINCREMENT`
///
/// ### Contract and invariants
/// - [getName] returns `'sqlite'`, the canonical registry key.
/// - Identifiers are wrapped in double quotes and embedded quotes are
///   doubled.
/// - [supportsAlterColumn] returns `false`, so schema changes that would
///   alter a column in place are not available; callers must recreate the
///   table instead.
/// - [hasInlineAutoIncrementPrimaryKey] returns `true` because SQLite declares
///   the primary key inside the column type.
/// - [getUnboundedLimitLiteral] returns `'-1'`, which SQLite treats as no
///   limit.
///
/// ### Example
/// ```dart
/// const dialect = SqliteDialect();
/// final ddl = dialect.buildCreateTableQuery(metadata);
/// ```
///
/// ### See Also
/// - [SqlDialect]
/// - [AbstractSqlDialect]
/// - [SqliteTypeMapper]
/// {@endtemplate}
final class SqliteDialect extends AbstractSqlDialect {
  /// {@template jetleaf_sqlite_dialect_class}
  /// Reflective [Class] handle for [SqliteDialect].
  ///
  /// [Class] is Jetleaf's runtime type descriptor. The handle records the
  /// represented type and the `PackageNames.DATA` package marker so the pod
  /// and class-scanning infrastructure can identify and register this dialect
  /// reflectively. The dialect never reads it.
  ///
  /// ### Notes
  /// - The first constructor argument is `null`, which lets [Class] fall back
  ///   to the current protection domain.
  /// - It is a `static final` singleton shared by every [SqliteDialect]
  ///   instance.
  /// {@endtemplate}
  static final Class<SqliteDialect> CLASS = Class<SqliteDialect>(null, PackageNames.DATA);

  /// {@template jetleaf_sqlite_dialect_constructor}
  /// Creates a SQLite dialect, optionally backed by a metadata registry.
  ///
  /// ### Parameters
  /// - `metadataRegistry`: an optional `EntityMetadataRegistry` used to
  ///   resolve related entity metadata while rendering statements. When
  ///   omitted, the dialect falls back to the shared runtime registry.
  ///
  /// ### Returns
  /// An immutable [SqliteDialect] instance.
  ///
  /// ### Example
  /// ```dart
  /// const dialect = SqliteDialect();
  /// ```
  /// {@endtemplate}
  const SqliteDialect([super.metadataRegistry]);

  @override
  String getName() => 'sqlite';

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.questionMark;

  @override
  String buildInspectColumnsQuery(EntityMetadata<dynamic> metadata) => 'PRAGMA table_info(${escapeIdentifier(metadata.getTableName())})';

  @override
  String buildInspectIndexesQuery(EntityMetadata<dynamic> metadata) => 'PRAGMA index_list(${escapeIdentifier(metadata.getTableName())})';

  @override
  bool supportsReturning() => true;

  @override
  bool supportsCreateIndexIfNotExists() => true;

  @override
  bool supportsAlterColumn() => false;

  @override
  bool hasInlineAutoIncrementPrimaryKey() => true;

  @override
  String getUnboundedLimitLiteral() => '-1';

  @override
  SqliteTypeMapper getTypeMapper() => SqliteTypeMapper();
}