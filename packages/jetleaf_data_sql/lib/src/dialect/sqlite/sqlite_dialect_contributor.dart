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

import 'package:jetleaf_data/jetleaf_data.dart';

import '../sqlite/sqlite_dialect.dart';

/// {@template jetleaf_sql_sqlite_dialect_contributor}
/// [DialectContributor] for SQLite.
///
/// Registers the SQLite dialect under `sqlite` and matches connection URLs
/// that contain `sqlite` or `:memory:`, or that use the `file:` scheme.
///
/// ### See Also
/// - `SqlDialectContributor`
/// - [SqliteDialect]
/// {@endtemplate}
final class SqlSqliteDialectContributor implements DialectContributor {
  /// {@macro jetleaf_sql_sqlite_dialect_contributor}
  const SqlSqliteDialectContributor();

  @override
  String getName() => 'sqlite';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    registry.register('sqlite', SqliteDialect.new);
    registry.registerUrlPattern(RegExp(r'sqlite|:memory:|^file:', caseSensitive: false), 'sqlite');
  }
}