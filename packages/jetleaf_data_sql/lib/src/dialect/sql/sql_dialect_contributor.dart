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

import '../mysql/mysql_dialect_contributor.dart';
import '../postgres/postgres_dialect_contributor.dart';
import '../sqlite/sqlite_dialect_contributor.dart';

/// {@template jetleaf_sql_dialect_contributor}
/// Composite [DialectContributor] that registers every relational engine
/// shipped by `jetleaf_data_sql` (PostgreSQL, MySQL/MariaDB and SQLite).
///
/// Use it when an application wants connection-string based dialect
/// resolution for all SQL engines at once:
/// ```dart
/// final registry = DefaultDialectRegistry.defaults(
///   contributors: [const SqlDialectContributor()],
/// );
/// ```
///
/// It contributes, in order, [SqlPostgresDialectContributor],
/// [SqlMySqlDialectContributor] and [SqlSqliteDialectContributor].
///
/// ### See Also
/// - [DialectContributor]
/// - `DefaultDialectRegistry` in `package:jetleaf_data`
/// {@endtemplate}
final class SqlDialectContributor implements DialectContributor {
  /// {@macro jetleaf_sql_dialect_contributor}
  const SqlDialectContributor();

  @override
  String getName() => 'sql';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    DataPackageNames.register('data_sql', DataPackageNames.DATA_SQL);
    const SqlPostgresDialectContributor().contribute(registry);
    const SqlMySqlDialectContributor().contribute(registry);
    const SqlSqliteDialectContributor().contribute(registry);
  }
}