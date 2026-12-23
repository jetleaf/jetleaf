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

/// 🪶 **Jetleaf SQLite Data Support**
///
/// {@template jetleaf_data_sql_sqlite_library}
/// The SQLite adapter: re-exports `sql.dart` plus the SQLite dialect, its type
/// mapper and its dialect contributor. Use it when configuring an embedded or
/// in-memory SQLite data source so your application only imports the SQLite
/// types and the shared SQL abstractions.
///
/// ### Exported groups
/// - `sql.dart` - the shared SQL contracts and renderers.
/// - `src/dialect/sqlite/sqlite_dialect.dart` - [SqliteDialect], the SQLite
///   DDL/DML renderer.
/// - `src/dialect/sqlite/sqlite_type_mapper.dart` - [SqliteTypeMapper], which
///   maps Dart values to SQLite column types.
/// - `src/dialect/sqlite/sqlite_dialect_contributor.dart` -
///   [SqlSqliteDialectContributor], which registers the dialect.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_sql/sqlite.dart';
///
/// const dialect = SqliteDialect();
/// // `metadata` is the entity's EntityMetadata<dynamic>:
/// // final ddl = dialect.buildCreateTableQuery(metadata);
/// ```
///
/// ### See Also
/// - [SqliteDialect]
/// - [SqliteTypeMapper]
/// {@endtemplate}
library;

export './sql.dart';
export './src/dialect/sqlite/sqlite_dialect.dart';
export './src/dialect/sqlite/sqlite_type_mapper.dart';
export './src/dialect/sqlite/sqlite_dialect_contributor.dart';