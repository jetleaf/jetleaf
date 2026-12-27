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

import '../mysql/mysql_dialect.dart';

/// {@template jetleaf_sql_mysql_dialect_contributor}
/// [DialectContributor] for MySQL and MariaDB.
///
/// Registers the MySQL dialect under `mysql` and its `mariadb` alias, and
/// matches connection URLs that contain `mysql` or `mariadb`.
///
/// ### See Also
/// - `SqlDialectContributor`
/// - [MySqlDialect]
/// {@endtemplate}
final class SqlMySqlDialectContributor implements DialectContributor {
  /// {@macro jetleaf_sql_mysql_dialect_contributor}
  const SqlMySqlDialectContributor();

  @override
  String getName() => 'mysql';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    registry.register('mysql', MySqlDialect.new);
    registry.register('mariadb', MySqlDialect.new);
    registry.registerUrlPattern(RegExp('mysql|mariadb', caseSensitive: false), 'mysql');
  }
}