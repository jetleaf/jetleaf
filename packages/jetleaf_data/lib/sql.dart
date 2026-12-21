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
/// Provides the base [DatabaseDialect], [RenderedQuery], [SqlDialect],
/// [SqlTypeMapper], [SqlParameterStyle], and SQL [Migration] abstractions for
/// relational SQL engines without pulling document/NoSQL symbols into scope.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/sql.dart';
///
/// final class CockroachDialect extends SqlDialect {
///   // Customize identifier quoting, parameter style, and DDL generation
/// }
/// ```
library;

export './src/dialect/base/database_dialect.dart';
export './src/dialect/base/sql_dialect.dart';
export './src/dialect/base/sql_type_mapper.dart';
export './src/dialect/sql/abstract_sql_dialect.dart';
export './src/dialect/sql/join.dart';
export './src/dialect/sql/join_plan.dart';
export './src/dialect/sql/sql_ddl_support.dart';
export './src/dialect/sql/sql_dml_support.dart';
export './src/dialect/sql/sql_query_rendering.dart';
export './src/dialect/sql/sql_render_context.dart';
export './src/migration/core/migration.dart';