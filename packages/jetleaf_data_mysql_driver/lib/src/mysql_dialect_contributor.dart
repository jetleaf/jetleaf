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
import 'package:jetleaf_data_sql/mysql.dart';

/// {@template jetleaf_mysql_driver_dialect_contributor}
/// [DialectContributor] that registers the MySQL/MariaDB dialect for this
/// driver.
///
/// It registers [MySqlDialect] under `mysql` and `mariadb`, adds a URL pattern
/// matching `mysql` or `mariadb` connection strings, and records the driver
/// package name with [DataPackageNames].
///
/// `jetleaf_data_sql` already ships a MySQL contributor that its
/// auto-configuration installs. This one exists for applications that use the
/// driver without the SQL auto-configuration, or that build an isolated
/// registry. Registering both is harmless: dialect names are replaced and URL
/// patterns are appended, so the only cost is a duplicate pattern.
///
/// ### Usage Example
/// ```dart
/// final registry = DefaultDialectRegistry();
/// const MySqlDriverDialectContributor().contribute(registry);
/// final dialect = registry.getDialect('mysql');
/// ```
///
/// ### See Also
/// - [DialectContributor]
/// - [MySqlDialect]
/// - [ConfigurableDialectRegistry]
/// {@endtemplate}
final class MySqlDriverDialectContributor implements DialectContributor {
  /// {@template jetleaf_mysql_driver_dialect_contributor_class}
  /// Reflective [Class] handle for [MySqlDriverDialectContributor].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; registries use it to find contributors without
  /// mirrors.
  /// {@endtemplate}
  static final Class<MySqlDriverDialectContributor> CLASS = Class<MySqlDriverDialectContributor>(null, PackageNames.DATA);

  /// {@template jetleaf_mysql_driver_dialect_contributor_constructor}
  /// Creates the contributor.
  ///
  /// It is stateless and `const`, so one instance can be shared.
  /// {@endtemplate}
  const MySqlDriverDialectContributor();

  @override
  String getName() => 'mysql';

  @override
  void contribute(ConfigurableDialectRegistry registry) {
    DataPackageNames.register('data_mysql_driver', 'jetleaf_data_mysql_driver');
    registry.register('mysql', MySqlDialect.new);
    registry.register('mariadb', MySqlDialect.new);
    registry.registerUrlPattern(
      RegExp('mysql|mariadb', caseSensitive: false),
      'mysql',
    );
  }
}
