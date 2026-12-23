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

import 'package:jetleaf_data_sql/mysql.dart';
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

/// {@template example_dialect_entry}
/// A [SqlDialect] paired with the display name used by the example.
///
/// The dialect itself only knows its canonical registry key
/// ([SqlDialect.getName]); the label adds the human spelling (`PostgreSQL`,
/// `MySQL / MariaDB`, `SQLite`) shown in section headers.
///
/// ### See Also
/// - [exampleDialects]
/// {@endtemplate}
final class DialectEntry {
  /// {@template example_dialect_entry_label}
  /// Human-readable engine name printed in the example.
  /// {@endtemplate}
  final String label;

  /// {@template example_dialect_entry_dialect}
  /// The stateless dialect used to render statements.
  /// {@endtemplate}
  final SqlDialect dialect;

  /// {@macro example_dialect_entry}
  const DialectEntry(this.label, this.dialect);
}

/// {@template example_dialects}
/// The three relational dialects shipped by `jetleaf_data_sql`.
///
/// They are rendered side by side so the differences caused by parameter
/// style, identifier quoting and type mapping are visible on the same input.
/// {@endtemplate}
const List<DialectEntry> exampleDialects = [
  DialectEntry('PostgreSQL', PostgreSqlDialect()),
  DialectEntry('MySQL / MariaDB', MySqlDialect()),
  DialectEntry('SQLite', SqliteDialect()),
];
