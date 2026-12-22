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

/// 🗃 **JetLeaf Relational SQL Abstractions**
///
/// {@template jetleaf_data_sql_sql_library}
/// The engine-neutral SQL contract layer: the abstract [SqlDialect] built on
/// [DatabaseDialect], the [SqlTypeMapper] for column/type conversion, the
/// [SqlParameterStyle] placeholder conventions, and the shared rendering,
/// DDL/DML, join and contributor building blocks that the PostgreSQL,
/// MySQL/MariaDB and SQLite dialects extend.
///
/// It also re-exports the small part of `package:jetleaf_data` that SQL code
/// needs - [DatabaseDialect] and [RenderedQuery] - plus the [Migration],
/// [MigrationOperations] and [SqlMigration] contracts, without pulling
/// document/NoSQL symbols into scope.
///
/// ### Exported groups
/// - `package:jetleaf_data/jetleaf_data.dart` (shown: [DatabaseDialect],
///   [RenderedQuery]) - the base dialect contract and the rendered statement
///   value type.
/// - `src/dialect/base/sql_dialect.dart` - [SqlDialect] and
///   [SqlParameterStyle].
/// - `src/dialect/base/sql_type_mapper.dart` - [SqlTypeMapper].
/// - `package:jetleaf_data/migration.dart` (shown: [Migration],
///   [MigrationOperations], [SqlMigration]) - the migration contracts SQL
///   code builds on.
/// - `src/dialect/sql/*` - the SQL-layer dialect implementation, joins and
///   join plans, DDL/DML support, query rendering, render context and dialect
///   contributor.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data_sql/sql.dart';
///
/// // Program against the contract; the package ships PostgreSQL, MySQL and
/// // SQLite implementations.
/// void describe(SqlDialect dialect) {
///   final style = dialect.getParameterStyle();
///   print('$style placeholders for ${dialect.getName()}');
/// }
/// ```
///
/// ### See Also
/// - [SqlDialect]
/// - [SqlTypeMapper]
/// - [SqlParameterStyle]
/// {@endtemplate}
library;

// Core contracts that remain in jetleaf_data.
export 'package:jetleaf_data/jetleaf_data.dart'
    show DatabaseDialect, RenderedQuery;
export './src/dialect/base/sql_dialect.dart';
export './src/dialect/base/sql_type_mapper.dart';
export 'package:jetleaf_data/migration.dart'
    show Migration, MigrationOperations, SqlMigration;

// SQL layer owned by this package.
export './src/dialect/sql/abstract_sql_dialect.dart';
export './src/dialect/sql/join.dart';
export './src/dialect/sql/join_plan.dart';
export './src/dialect/sql/sql_ddl_support.dart';
export './src/dialect/sql/sql_dml_support.dart';
export './src/dialect/sql/sql_query_rendering.dart';
export './src/dialect/sql/sql_render_context.dart';
export './src/dialect/sql/sql_dialect_contributor.dart';
