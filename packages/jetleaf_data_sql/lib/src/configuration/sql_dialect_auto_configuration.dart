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

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';

import 'package:jetleaf_data/jetleaf_data.dart' show DialectContributor;

import '../dialect/sql/sql_dialect_contributor.dart';

/// {@template jetleaf_sql_dialect_auto_configuration}
/// Auto-configuration that exposes the relational [DialectContributor]s as
/// pods.
///
/// `jetleaf_data` owns the generic `DialectContributorConfigurer`, which
/// collects every [DialectContributor] pod and applies it to the
/// application's `ConfigurableDialectRegistry`. This configuration registers
/// the SQL package's composite [SqlDialectContributor], so depending on
/// `jetleaf_data_sql` is enough to make PostgreSQL, MySQL/MariaDB and SQLite
/// resolve by name or connection URL.
///
/// ### See Also
/// - [SqlDialectContributor]
/// - `DialectContributorConfigurer` in `package:jetleaf_data`
/// {@endtemplate}
@AutoConfiguration()
@Named(SqlDialectAutoConfiguration.NAME)
final class SqlDialectAutoConfiguration {
  /// {@template jetleaf_sql_dialect_auto_configuration_class}
  /// Reflective [Class] handle for [SqlDialectAutoConfiguration].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped to
  /// [PackageNames.DATA] like the rest of the data family.
  /// {@endtemplate}
  static final Class<SqlDialectAutoConfiguration> CLASS =
      Class<SqlDialectAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_sql_dialect_auto_configuration_name}
  /// The pod name of this configuration, `"jetleaf.data.sql.dialect.configuration"`.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.sql.dialect.configuration';

  /// {@template jetleaf_sql_dialect_auto_configuration_contributor_pod_name}
  /// The pod name of the composite SQL [DialectContributor],
  /// `"jetleaf.data.sqlDialectContributor"`.
  ///
  /// The generic dialect-contributor configurer in `jetleaf_data` resolves
  /// contributors as a map keyed by pod name, so this name is the key for the
  /// SQL package's composite contributor.
  /// {@endtemplate}
  static const String SQL_DIALECT_CONTRIBUTOR_POD_NAME =
      'jetleaf.data.sqlDialectContributor';

  /// {@macro jetleaf_sql_dialect_auto_configuration}
  const SqlDialectAutoConfiguration();

  /// {@template jetleaf_sql_dialect_auto_configuration_sql_dialect_contributor}
  /// Registers the composite relational [DialectContributor] as a pod.
  ///
  /// The contributor registers PostgreSQL, MySQL/MariaDB and SQLite (with
  /// their aliases and URL patterns) when the generic configurer applies it.
  ///
  /// ### Returns
  /// A `const` [SqlDialectContributor]; it keeps no per-instance state.
  ///
  /// ### Behavior
  /// Skipped when the application already defines a [SqlDialectContributor].
  /// The pod is named [SQL_DIALECT_CONTRIBUTOR_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: SQL_DIALECT_CONTRIBUTOR_POD_NAME)
  @ConditionalOnMissingPod(values: [SqlDialectContributor])
  DialectContributor sqlDialectContributor() => const SqlDialectContributor();
}
