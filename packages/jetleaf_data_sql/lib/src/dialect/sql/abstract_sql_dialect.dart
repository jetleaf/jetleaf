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

import './sql_ddl_support.dart';
import './sql_dml_support.dart';
import './sql_query_rendering.dart';
import '../base/sql_dialect.dart';

/// {@template jetleaf_abstract_sql_dialect}
/// Base implementation of a relational [SqlDialect] assembled from the three
/// SQL capability mixins: [SqlQueryRendering] for statement rendering,
/// [SqlDmlSupport] for `INSERT`/`UPDATE`/`DELETE`, and [SqlDdlSupport] for
/// schema DDL.
///
/// Concrete engines such as PostgreSQL, MySQL or SQLite extend this class and
/// override only the switches and statements that differ from the shared
/// behaviour, for example the placeholder style, `RETURNING` support or the
/// pagination literal. Everything else is inherited from the mixins, so a new
/// engine starts from a complete dialect and overrides very little.
///
/// ### Contract and invariants
/// - A concrete engine must still implement the abstract members of
///   [SqlDialect], such as [SqlDialect.getTypeMapper] and
///   [SqlDialect.getParameterStyle].
/// - Members are linearized in the order [SqlQueryRendering], [SqlDmlSupport],
///   [SqlDdlSupport]; when two mixins declare the same member, the later one
///   wins.
///
/// ### See Also
/// - [SqlDialect]
/// - [SqlQueryRendering]
/// - [SqlDmlSupport]
/// - [SqlDdlSupport]
/// {@endtemplate}
abstract class AbstractSqlDialect extends SqlDialect with SqlQueryRendering, SqlDmlSupport, SqlDdlSupport {
  /// {@template jetleaf_abstract_sql_dialect_constructor}
  /// Creates a SQL dialect, optionally with a registry used to resolve the
  /// entities behind relationship paths and implicit joins.
  ///
  /// The [metadataRegistry] is forwarded to [SqlDialect]'s constructor and is
  /// later read through [SqlDialect.getMetadataRegistry] while planning joins.
  /// When it is omitted, join planning cannot resolve target entities by type.
  ///
  /// ### Parameters
  /// - [metadataRegistry]: the registry of known entity metadata, or `null`
  ///   when the dialect does not need to resolve entities by type.
  ///
  /// ### Example
  /// ```dart
  /// final dialect = MySqlDialect(registry);
  /// ```
  /// {@endtemplate}
  const AbstractSqlDialect([super.metadataRegistry]);
}