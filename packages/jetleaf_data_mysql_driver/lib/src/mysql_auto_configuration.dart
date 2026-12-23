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
import 'package:jetleaf_data/driver.dart';
import 'package:jetleaf_data/jetleaf_data.dart' show DataPackageNames;

import './mysql_connection_config.dart';
import './mysql_connection_factory.dart';

/// {@template jetleaf_mysql_auto_configuration}
/// Auto-configuration pod for the MySQL/MariaDB driver.
///
/// It reads the `jetleaf.data.mysql.*` application properties into a
/// [MySqlConnectionConfig] and exposes a [ConnectionFactory] that opens MySQL
/// connections. The framework's `DataAutoConfiguration` then derives its
/// database client, template and transaction manager from that factory, so an
/// application only has to supply the properties.
///
/// ### Registered pods
/// | Pod | Type | Backs off when |
/// | --- | --- | --- |
/// | `jetleaf.data.mysqlConnectionConfig` | [MySqlConnectionConfig] | one already exists |
/// | `jetleaf.data.mysqlConnectionFactory` | [ConnectionFactory] | one already exists |
///
/// ### Properties
/// `jetleaf.data.mysql.host`, `.port`, `.database`, `.username`, `.password`,
/// `.secure`, `.timeout`, `.character-set`, `.pool-max-connections`,
/// `.pool-min-idle`, `.pool-connection-timeout`, `.pool-idle-timeout` and
/// `.pool-max-lifetime`. Every one has a default, so no property is required.
/// Durations accept `500ms`, `30s`, `10m`, `2h`, `1d`, the clock form `1:30`
/// or `1:30:45.500`, or a bare number of seconds.
///
/// Creating the configuration also registers the driver package name with
/// [DataPackageNames].
///
/// ### Notes
/// The class deliberately has no class-level `@ConditionalOn...` annotation so
/// the AOT registry can always see it; the conditions live on the pod methods.
///
/// ### See Also
/// - [MySqlConnectionConfig]
/// - [MySqlConnectionFactory]
/// - `DataAutoConfiguration`
/// {@endtemplate}
@AutoConfiguration()
@Named(MySqlAutoConfiguration.NAME)
final class MySqlAutoConfiguration {
  /// {@template jetleaf_mysql_auto_configuration_constructor}
  /// Creates the auto-configuration.
  ///
  /// Construction registers `data_mysql_driver` → `jetleaf_data_mysql_driver`
  /// with [DataPackageNames]. Registration is idempotent, so creating the
  /// configuration more than once is harmless.
  /// {@endtemplate}
  MySqlAutoConfiguration() {
    DataPackageNames.register('data_mysql_driver', 'jetleaf_data_mysql_driver');
  }

  /// {@template jetleaf_mysql_auto_configuration_class}
  /// Reflective [Class] handle for [MySqlAutoConfiguration].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor carrying
  /// [PackageNames.DATA]; the pod registry uses it to identify this
  /// configuration without mirrors.
  /// {@endtemplate}
  static final Class<MySqlAutoConfiguration> CLASS = Class<MySqlAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_mysql_auto_configuration_name}
  /// The pod name of this configuration, `"jetleaf.data.mysql.configuration"`.
  ///
  /// Assigned with `@Named`; other configurations can use it to look this one
  /// up or replace it.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.mysql.configuration';

  /// {@template jetleaf_mysql_auto_configuration_connection_config_pod_name}
  /// Pod name of the [MySqlConnectionConfig], `"jetleaf.data.mysqlConnectionConfig"`.
  ///
  /// Use it to look up or override the connection settings by name.
  /// {@endtemplate}
  static const String CONNECTION_CONFIG_POD_NAME = 'jetleaf.data.mysqlConnectionConfig';

  /// {@template jetleaf_mysql_auto_configuration_connection_factory_pod_name}
  /// Pod name of the [ConnectionFactory], `"jetleaf.data.mysqlConnectionFactory"`.
  ///
  /// Use it to look up or override the factory by name.
  /// {@endtemplate}
  static const String CONNECTION_FACTORY_POD_NAME = 'jetleaf.data.mysqlConnectionFactory';

  /// {@template jetleaf_mysql_auto_configuration_connection_config}
  /// Registers the MySQL connection settings read from
  /// `jetleaf.data.mysql.*` properties.
  ///
  /// Empty database, user or password properties become `null`, so the driver
  /// opens without them. Integer properties are converted by the framework's
  /// conversion service; durations are duration strings such as `30s` or
  /// `10m`.
  ///
  /// ### Returns
  /// A [MySqlConnectionConfig] with the documented defaults.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when a duration property is malformed.
  ///
  /// ### Behavior
  /// Skipped when a [MySqlConnectionConfig] pod already exists, so an
  /// application can supply its own. The pod is named
  /// [CONNECTION_CONFIG_POD_NAME].
  ///
  /// ### See Also
  /// - [MySqlConnectionConfig]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CONNECTION_CONFIG_POD_NAME)
  @ConditionalOnMissingPod(values: [MySqlConnectionConfig])
  MySqlConnectionConfig mySqlConnectionConfig(
    @Value('#{jetleaf.data.mysql.host:localhost}') String host,
    @Value('#{jetleaf.data.mysql.port:3306}') int port,
    @Value('#{jetleaf.data.mysql.database:}') String database,
    @Value('#{jetleaf.data.mysql.username:}') String username,
    @Value('#{jetleaf.data.mysql.password:}') String password,
    @Value('#{jetleaf.data.mysql.secure:false}') bool secure,
    @Value('#{jetleaf.data.mysql.timeout:30s}') String timeout,
    @Value('#{jetleaf.data.mysql.character-set:45}') int characterSet,
    @Value('#{jetleaf.data.mysql.pool-max-connections:10}') int poolMaxConnections,
    @Value('#{jetleaf.data.mysql.pool-min-idle:0}') int poolMinIdle,
    @Value('#{jetleaf.data.mysql.pool-connection-timeout:30s}')
    String poolConnectionTimeout,
    @Value('#{jetleaf.data.mysql.pool-idle-timeout:10m}') String poolIdleTimeout,
    @Value('#{jetleaf.data.mysql.pool-max-lifetime:30m}') String poolMaxLifetime,
  ) => MySqlConnectionConfig(
    host: host,
    port: port,
    database: database.isEmpty ? null : database,
    username: username.isEmpty ? null : username,
    password: password.isEmpty ? null : password,
    secure: secure,
    timeout: _parseDuration(timeout, 'jetleaf.data.mysql.timeout'),
    characterSet: characterSet,
    poolMaxConnections: poolMaxConnections,
    poolMinIdle: poolMinIdle,
    poolConnectionTimeout: _parseDuration(poolConnectionTimeout, 'jetleaf.data.mysql.pool-connection-timeout'),
    poolIdleTimeout: _parseDuration(poolIdleTimeout, 'jetleaf.data.mysql.pool-idle-timeout'),
    poolMaxLifetime: _parseDuration(poolMaxLifetime, 'jetleaf.data.mysql.pool-max-lifetime'),
  );

  /// {@template jetleaf_mysql_auto_configuration_connection_factory}
  /// Registers the [ConnectionFactory] that opens MySQL connections.
  ///
  /// ### Parameters
  /// - [configuration]: the settings registered by [mySqlConnectionConfig] or
  ///   supplied by the application.
  ///
  /// ### Returns
  /// A [MySqlConnectionFactory] over [configuration].
  ///
  /// ### Behavior
  /// Skipped when a [ConnectionFactory] pod already exists, and not created at
  /// all without a [MySqlConnectionConfig] pod. The pod is named
  /// [CONNECTION_FACTORY_POD_NAME].
  ///
  /// ### See Also
  /// - [MySqlConnectionFactory]
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: CONNECTION_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionFactory])
  @ConditionalOnPod([MySqlConnectionConfig])
  ConnectionFactory mySqlConnectionFactory(
    MySqlConnectionConfig configuration,
  ) => MySqlConnectionFactory(configuration);
}

/// Parses a duration setting such as `500ms`, `30s`, `10m`, `2h`, `1d`, the
/// clock form `1:30` or `1:30:45.500`, or a bare number of seconds.
///
/// ### Parameters
/// - [value]: the raw property value.
/// - [key]: the canonical property key, used in the error message.
///
/// ### Throws
/// [IllegalArgumentException] when [value] is not a duration. A malformed
/// value never falls back to a default.
Duration _parseDuration(String value, String key) {
  final raw = value.trim();
  if (raw.isEmpty) {
    throw IllegalArgumentException('Property "$key" must be a duration, got an empty value');
  }

  final simple = RegExp(r'^(-?\d+(?:\.\d+)?)\s*(ms|s|m|h|d)?$', caseSensitive: false).firstMatch(raw);
  if (simple != null) {
    final amount = double.parse(simple.group(1)!);
    final millis = switch ((simple.group(2) ?? 's').toLowerCase()) {
      'ms' => amount,
      's' => amount * Duration.millisecondsPerSecond,
      'm' => amount * Duration.millisecondsPerMinute,
      'h' => amount * Duration.millisecondsPerHour,
      'd' => amount * Duration.millisecondsPerDay,
      _ => throw IllegalArgumentException('Property "$key" must be a duration, got "$value"'),
    };
    return Duration(milliseconds: millis.round());
  }

  final parts = raw.split(':');
  if (parts.length == 2 || parts.length == 3) {
    final hours = parts.length == 3 ? int.tryParse(parts[0]) : 0;
    final minutes = int.tryParse(parts.length == 3 ? parts[1] : parts[0]);
    final seconds = double.tryParse(parts.last);
    if (hours != null && minutes != null && seconds != null) {
      return Duration(
        hours: hours,
        minutes: minutes,
        milliseconds: (seconds * Duration.millisecondsPerSecond).round(),
      );
    }
  }

  throw IllegalArgumentException(
    'Property "$key" must be a duration such as "30s", "10m" or "1:30", got "$value"',
  );
}
