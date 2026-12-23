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

import 'package:jetleaf_core/lang.dart';

import 'package:jetleaf_data/jetleaf_data.dart';

import '../dialect/mysql/mysql_dialect_contributor.dart';
import '../dialect/postgres/postgres_dialect_contributor.dart';
import '../dialect/sqlite/sqlite_dialect_contributor.dart';

/// {@template jetleaf_sql_dialect_configurer}
/// [DataConfigurer] that registers every relational dialect shipped by
/// `jetleaf_data_sql`.
///
/// It contributes `PostgreSqlDialect`, `MySqlDialect` and `SqliteDialect` (with
/// their aliases and URL patterns) to the application's
/// [ConfigurableDialectRegistry]. This is how the SQL package plugs its engines
/// into `DialectRegistry` without `jetleaf_data` or `jetleaf_core` knowing
/// about them.
///
/// The SQL auto-configuration registers the dialect contributors as pods, so
/// an application that depends on `jetleaf_data_sql` gets the dialects
/// automatically. This configurer remains available for explicit, manual
/// wiring (for example in a test or a custom context). An application may also
/// register its own [DataConfigurer] alongside it; the repository context runs
/// every configurer against the same registry.
///
/// ### See Also
/// - [DataConfigurer]
/// - [ConfigurableDialectRegistry]
/// {@endtemplate}
final class SqlDialectConfigurer extends DataConfigurer {
  /// {@template jetleaf_sql_dialect_configurer_class}
  /// Reflective [Class] handle for [SqlDialectConfigurer].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<SqlDialectConfigurer> CLASS = Class<SqlDialectConfigurer>(null, PackageNames.DATA);

  /// {@macro jetleaf_sql_dialect_configurer}
  const SqlDialectConfigurer();

  @override
  void configureDialects(ConfigurableDialectRegistry registry) {
    const SqlPostgresDialectContributor().contribute(registry);
    const SqlMySqlDialectContributor().contribute(registry);
    const SqlSqliteDialectContributor().contribute(registry);
  }
}