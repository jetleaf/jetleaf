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
import 'package:jetleaf_data/jetleaf_data.dart';

import './sqlite_connection_config.dart';
import './sqlite_connection_factory.dart';
import './sqlite_connection_pool_factory.dart';

/// {@template jetleaf_sqlite_auto_configuration}
/// Auto-configuration pod for the SQLite driver.
///
/// It is kept separate from the data configuration in `jetleaf_data` so an
/// application that does not use SQLite never loads the driver wiring. Every
/// pod method is conditional, and the whole class is discovered through
/// `resources/meta_config/resource_configure.yaml`.
///
/// The configuration registers:
/// - a [ConnectionFactory] when a [SqliteConnectionConfig] pod exists and no
///   connection factory is defined yet;
/// - a [ConnectionPoolFactory] under the same conditions.
///
/// [SqliteConnectionConfig] is the activation signal rather than a dialect
/// type: an application opts into SQLite by declaring its configuration, which
/// avoids depending on how a dialect pod happens to be typed. Creating the
/// configuration also registers the package name with [DataPackageNames].
///
/// ### Usage Example
/// ```dart
/// @Configuration()
/// class DataConfig {
///   @Pod()
///   SqliteConnectionConfig sqliteConfig() =>
///       SqliteConnectionConfig.file('app.sqlite');
/// }
/// ```
///
/// ### See Also
/// - [SqliteConnectionConfig]
/// - [SqliteConnectionFactory]
/// - [SqliteConnectionPoolFactory]
/// {@endtemplate}
@AutoConfiguration()
@Named(SqliteAutoConfiguration.NAME)
final class SqliteAutoConfiguration {
  /// {@template jetleaf_sqlite_auto_configuration_constructor}
  /// Creates the SQLite auto-configuration.
  ///
  /// Construction registers the driver package name with [DataPackageNames]
  /// as a side effect. Registration is idempotent, so creating the
  /// configuration more than once is harmless.
  ///
  /// ### Behavior
  /// Runs `DataPackageNames.register('data_sqlite_driver',
  /// 'jetleaf_data_sqlite_driver')`. It creates no pods; the pod methods are
  /// evaluated by the container afterwards.
  /// {@endtemplate}
  SqliteAutoConfiguration() {
    DataPackageNames.register('data_sqlite_driver', 'jetleaf_data_sqlite_driver');
  }

  /// {@template jetleaf_sqlite_auto_configuration_class}
  /// Reflective [Class] handle for [SqliteAutoConfiguration].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor; the pod registry uses
  /// it to identify this configuration without mirrors.
  /// {@endtemplate}
  static final Class<SqliteAutoConfiguration> CLASS = Class<SqliteAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_sqlite_auto_configuration_name}
  /// The pod name of this configuration, `"jetleaf.data.sqlite.configuration"`.
  /// {@endtemplate}
  static const String NAME = "jetleaf.data.sqlite.configuration";

  /// {@template jetleaf_sqlite_auto_configuration_connection_factory_pod_name}
  /// Pod name of the [ConnectionFactory] registered by
  /// [sqliteConnectionFactory], `"jetleaf.data.sqliteConnectionFactory"`.
  /// {@endtemplate}
  static const String CONNECTION_FACTORY_POD_NAME = "jetleaf.data.sqliteConnectionFactory";

  /// {@template jetleaf_sqlite_auto_configuration_connection_pool_factory_pod_name}
  /// Pod name of the [ConnectionPoolFactory] registered by
  /// [sqliteConnectionPoolFactory], `"jetleaf.data.sqliteConnectionPoolFactory"`.
  /// {@endtemplate}
  static const String CONNECTION_POOL_FACTORY_POD_NAME = "jetleaf.data.sqliteConnectionPoolFactory";

  /// {@template jetleaf_sqlite_auto_configuration_connection_factory}
  /// Registers a [SqliteConnectionFactory] when SQLite is configured.
  ///
  /// The pod is skipped when the application already defines a
  /// [ConnectionFactory] or when no [SqliteConnectionConfig] pod is present.
  ///
  /// ### Parameters
  /// - [config]: the SQLite connection configuration.
  ///
  /// ### Returns
  /// A [SqliteConnectionFactory] over [config].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CONNECTION_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionFactory])
  @ConditionalOnPod([SqliteConnectionConfig])
  ConnectionFactory sqliteConnectionFactory(SqliteConnectionConfig config) =>
      SqliteConnectionFactory(config);

  /// {@template jetleaf_sqlite_auto_configuration_connection_pool_factory}
  /// Registers a [SqliteConnectionPoolFactory] when SQLite is configured.
  ///
  /// The pod is skipped when the application already defines a
  /// [ConnectionPoolFactory] or when no [SqliteConnectionConfig] pod is
  /// present.
  ///
  /// ### Parameters
  /// - [config]: the SQLite connection configuration.
  ///
  /// ### Returns
  /// A [SqliteConnectionPoolFactory] over [config].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CONNECTION_POOL_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionPoolFactory])
  @ConditionalOnPod([SqliteConnectionConfig])
  ConnectionPoolFactory sqliteConnectionPoolFactory(SqliteConnectionConfig config) =>
      SqliteConnectionPoolFactory(config);
}
