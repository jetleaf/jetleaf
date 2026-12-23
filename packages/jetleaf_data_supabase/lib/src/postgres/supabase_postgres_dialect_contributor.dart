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
import 'package:jetleaf_data_sql/postgres.dart';

import '../supabase_package_names.dart';

/// {@template jetleaf_supabase_postgres_dialect_contributor}
/// [DialectContributor] for Supabase's Postgres engine.
///
/// Supabase runs stock PostgreSQL, so the contributor registers
/// [PostgreSqlDialect] rather than a new dialect. It adds the `supabase` name
/// and URL pattern so a Supabase connection string resolves without the caller
/// naming `postgresql`, and it records this package in [DataPackageNames].
///
/// ### Registered names
/// | Name | Dialect |
/// | --- | --- |
/// | `postgresql` | [PostgreSqlDialect] |
/// | `postgres` | [PostgreSqlDialect] |
/// | `supabase` | [PostgreSqlDialect] |
///
/// ### Example
/// ```dart
/// final registry = DefaultDialectRegistry.defaults(
///   contributors: [const SupabasePostgresDialectContributor()],
/// );
/// final dialect = registry.getDialectForUrl('postgresql://db.ref.supabase.co:5432/postgres');
/// ```
///
/// ### See Also
/// - [SqlPostgresDialectContributor]
/// - [SupabasePostgresDataConfigurer]
/// {@endtemplate}
final class SupabasePostgresDialectContributor implements DialectContributor {
  /// {@template jetleaf_supabase_postgres_dialect_contributor_class}
  /// Reflective [Class] handle for [SupabasePostgresDialectContributor].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; it identifies the contributor to the container and
  /// reflection utilities.
  ///
  /// ### See Also
  /// - [SupabasePostgresDialectContributor]
  /// {@endtemplate}
  static final Class<SupabasePostgresDialectContributor> CLASS = Class<SupabasePostgresDialectContributor>(null, PackageNames.DATA);

  /// {@template jetleaf_supabase_postgres_dialect_contributor_constructor}
  /// Creates the contributor.
  ///
  /// The class is stateless, so a single `const` instance can be shared.
  /// {@endtemplate}
  const SupabasePostgresDialectContributor();

  @override
  String getName() => 'supabase-postgres';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    DataPackageNames.register(
      SupabasePackageNames.KEY,
      SupabasePackageNames.PACKAGE,
    );
    registry.register('postgresql', PostgreSqlDialect.new);
    registry.register('postgres', PostgreSqlDialect.new);
    registry.register('supabase', PostgreSqlDialect.new);
    registry.registerUrlPattern(
      RegExp('supabase', caseSensitive: false),
      'postgresql',
    );
    registry.registerUrlPattern(
      RegExp('postgres', caseSensitive: false),
      'postgresql',
    );
  }
}
