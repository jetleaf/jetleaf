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
import 'package:jetleaf_data_sql/sqlite.dart';

/// {@template jetleaf_sqlite_driver_dialect_contributor}
/// [DialectContributor] for SQLite supplied by the SQLite driver package.
///
/// It registers [SqliteDialect] under `sqlite`, matches connection URLs that
/// contain `sqlite` or `:memory:` or that use the `file:` scheme, and records
/// this package with [DataPackageNames] under `data_sqlite_driver`.
///
/// `jetleaf_data_sql` already ships a contributor for the same dialect. This
/// one exists so an application that depends only on the driver can still
/// install the SQLite dialect by adding a single contributor, and registering it
/// again simply replaces the factory with an equivalent one.
///
/// ### Usage Example
/// ```dart
/// final registry = DefaultDialectRegistry();
/// registry.registerContributor(const SqliteDriverDialectContributor());
/// ```
///
/// ### See Also
/// - [SqliteDialect]
/// - [DataPackageNames]
/// - `DialectContributor`
/// {@endtemplate}
final class SqliteDriverDialectContributor implements DialectContributor {
  /// {@template jetleaf_sqlite_driver_dialect_contributor_constructor}
  /// Creates the stateless contributor.
  ///
  /// It keeps no state, so a single `const` instance can be shared.
  /// {@endtemplate}
  const SqliteDriverDialectContributor();

  @override
  String getName() => 'sqlite';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    DataPackageNames.register('data_sqlite_driver', 'jetleaf_data_sqlite_driver');
    registry.register('sqlite', SqliteDialect.new);
    registry.registerUrlPattern(RegExp(r'sqlite|:memory:|^file:', caseSensitive: false), 'sqlite');
  }
}
