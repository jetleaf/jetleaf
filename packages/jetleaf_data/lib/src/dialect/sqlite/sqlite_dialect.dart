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

import '../../mapping/entity_metadata.dart';
import '../base/sql_dialect.dart';
import './sqlite_type_mapper.dart';

/// {@template jetleaf_sqlite_dialect}
/// SQLite implementation of [SqlDialect] for embedded, in-memory, and Flutter
/// client persistence.
///
/// ### Characteristics
/// - Parameter placeholders: `?` ([SqlParameterStyle.questionMark])
/// - Identifier quoting: `"identifier"`
/// - Auto-increment DDL: `INTEGER PRIMARY KEY AUTOINCREMENT`
///
/// ### Usage Example
/// ```dart
/// const dialect = SqliteDialect();
/// final ddl = dialect.renderCreateTable(userMetadata);
/// ```
/// {@endtemplate}
final class SqliteDialect extends SqlDialect {
  /// Reflective [Class] handle for [SqliteDialect].
  static final Class<SqliteDialect> CLASS = Class<SqliteDialect>(null, PackageNames.DATA);

  /// {@macro jetleaf_sqlite_dialect}
  const SqliteDialect();

  @override
  String getName() => 'sqlite';

  @override
  SqlParameterStyle getParameterStyle() => SqlParameterStyle.questionMark;

  @override
  String buildInspectColumnsQuery(EntityMetadata<dynamic> metadata) => 'PRAGMA table_info(${escapeIdentifier(metadata.getTableName())})';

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