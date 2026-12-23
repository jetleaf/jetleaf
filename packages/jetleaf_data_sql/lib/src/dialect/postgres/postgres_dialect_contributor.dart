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

import '../postgres/postgres_dialect.dart';

/// {@template jetleaf_sql_postgres_dialect_contributor}
/// [DialectContributor] for PostgreSQL and CockroachDB.
///
/// Registers the PostgreSQL dialect under `postgresql` and its `postgres`
/// alias, and matches connection URLs that contain `postgres`.
///
/// Add it to a registry's contributor list (or rely on
/// `SqlDialectContributor`) when connection-string based dialect resolution is
/// needed.
///
/// ### See Also
/// - `SqlDialectContributor`
/// - [PostgreSqlDialect]
/// {@endtemplate}
final class SqlPostgresDialectContributor implements DialectContributor {
  /// {@macro jetleaf_sql_postgres_dialect_contributor}
  const SqlPostgresDialectContributor();

  @override
  String getName() => 'postgresql';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    registry.register('postgresql', PostgreSqlDialect.new);
    registry.register('postgres', PostgreSqlDialect.new);
    registry.registerUrlPattern(RegExp('postgres', caseSensitive: false), 'postgresql');
  }
}