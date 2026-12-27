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
import 'package:jetleaf_data/jetleaf_data.dart' show ConfigurableDialectRegistry, DataPackageNames, DialectContributor;
import 'package:jetleaf_data_sql/postgres.dart' as sql;

/// {@template jetleaf_postgres_driver_dialect_contributor}
/// [DialectContributor] for the PostgreSQL driver package.
///
/// It registers the PostgreSQL dialect shipped by `jetleaf_data_sql` and
/// announces this package to the Jetleaf Data family through
/// [DataPackageNames]. The contributor exists so an application that depends
/// on the driver can populate a [ConfigurableDialectRegistry] without importing
/// the SQL package directly.
///
/// Registration is delegated to the SQL package's contributor, which owns the
/// dialect, its `postgres` alias and the URL pattern.
///
/// ### Contract and invariants
/// - [getName] is the stable identifier `postgresql`.
/// - [contribute] registers the dialect names and the URL pattern and is safe
///   to call more than once: names are replaced, not duplicated.
///
/// ### See Also
/// - [DialectContributor]
/// - `SqlPostgresDialectContributor` from `jetleaf_data_sql`
/// {@endtemplate}
final class PostgresDriverDialectContributor implements DialectContributor {
  /// {@template jetleaf_postgres_driver_dialect_contributor_class}
  /// Reflective [Class] handle for [PostgresDriverDialectContributor].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA] like the rest of the data family.
  ///
  /// ### See Also
  /// - [PostgresDriverDialectContributor]
  /// {@endtemplate}
  static final Class<PostgresDriverDialectContributor> CLASS = Class<PostgresDriverDialectContributor>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_driver_dialect_contributor_constructor}
  /// Creates the stateless contributor.
  ///
  /// It holds no state: every call to [contribute] derives its registrations
  /// from the registry argument alone, so one `const` instance can be shared.
  /// {@endtemplate}
  const PostgresDriverDialectContributor();

  @override
  String getName() => 'postgresql';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    DataPackageNames.register('data_postgres_driver', 'jetleaf_data_postgres_driver');
    const sql.SqlPostgresDialectContributor().contribute(registry);
  }
}
