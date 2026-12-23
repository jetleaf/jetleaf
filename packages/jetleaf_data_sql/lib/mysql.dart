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

/// 🐬 **Jetleaf MySQL / MariaDB Data Support**
///
/// {@template jetleaf_data_sql_mysql_library}
/// The MySQL / MariaDB adapter: re-exports `sql.dart` plus the MySQL dialect,
/// its type mapper and its dialect contributor. Use it when configuring a MySQL
/// or MariaDB data source so your application only imports the MySQL types and
/// the shared SQL abstractions.
///
/// ### Exported groups
/// - `sql.dart` - the shared SQL contracts and renderers.
/// - `src/dialect/mysql/mysql_dialect.dart` - [MySqlDialect], the MySQL /
///   MariaDB DDL/DML renderer.
/// - `src/dialect/mysql/mysql_type_mapper.dart` - [MySqlTypeMapper], which maps
///   Dart values to MySQL column types.
/// - `src/dialect/mysql/mysql_dialect_contributor.dart` -
///   [SqlMySqlDialectContributor], which registers the dialect.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_sql/mysql.dart';
///
/// const dialect = MySqlDialect();
/// // `metadata` is the entity's EntityMetadata<dynamic>:
/// // final ddl = dialect.buildCreateTableQuery(metadata);
/// ```
///
/// ### See Also
/// - [MySqlDialect]
/// - [MySqlTypeMapper]
/// {@endtemplate}
library;

export './sql.dart';
export './src/dialect/mysql/mysql_dialect.dart';
export './src/dialect/mysql/mysql_type_mapper.dart';
export './src/dialect/mysql/mysql_dialect_contributor.dart';