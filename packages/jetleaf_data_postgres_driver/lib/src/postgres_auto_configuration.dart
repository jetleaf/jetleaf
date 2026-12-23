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
import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_data/driver.dart';
import 'package:jetleaf_data/jetleaf_data.dart' show DataPackageNames;

import './postgres_connection_config.dart';
import './postgres_connection_factory.dart';
import './postgres_connection_pool_factory.dart';
import './postgres_database_client.dart';

/// {@template jetleaf_postgres_auto_configuration}
/// Auto-configuration pod for the PostgreSQL driver.
///
/// It wires the driver's connection configuration, connection factory and pool
/// factory, and adds a template when a [DatabaseClient] is available. Every pod
/// method carries its own condition, so an application that supplies one of the
/// types keeps its own definition and applications that do not target
/// PostgreSQL never open a connection.
///
/// Constructing the configuration registers this package with
/// [DataPackageNames] under the `data_postgres_driver` key, so the Jetleaf Data
/// family can resolve the package name without an edit to `jetleaf_data`.
///
/// ### Registered pods
/// - [PostgresConnectionConfig] read from the environment.
/// - [ConnectionFactory] backed by [PostgresConnectionFactory].
/// - [ConnectionPoolFactory] backed by [PostgresConnectionPoolFactory].
/// - [DatabaseTemplate] over an available [DatabaseClient].
/// - An optional standalone [PostgresDatabaseClient] for applications that do
///   not use a pooled client.
///
/// ### Configuration properties
/// | Key | Default |
/// | --- | --- |
/// | `jetleaf.data.postgres.host` | `localhost` |
/// | `jetleaf.data.postgres.port` | `5432` |
/// | `jetleaf.data.postgres.database` | `postgres` |
/// | `jetleaf.data.postgres.username` | `postgres` |
/// | `jetleaf.data.postgres.password` | none |
/// | `jetleaf.data.postgres.ssl-mode` | `disable` |
/// | `jetleaf.data.postgres.application-name` | `jetleaf` |
/// | `jetleaf.data.postgres.connect-timeout` | `15s` |
/// | `jetleaf.data.postgres.max-connections` | `10` |
/// | `jetleaf.data.postgres.min-idle` | `0` |
/// | `jetleaf.data.postgres.connection-timeout` | `30s` |
/// | `jetleaf.data.postgres.idle-timeout` | `10m` |
/// | `jetleaf.data.postgres.max-lifetime` | `30m` |
///
/// Durations accept `500ms`, `30s`, `10m`, `2h`, `1d`, the clock form `1:30`
/// or `1:30:45.500`, or a bare number of seconds.
///
/// ### See Also
/// - [PostgresConnectionConfig]
/// - [PostgresConnectionFactory]
/// - [PostgresConnectionPoolFactory]
/// {@endtemplate}
@AutoConfiguration()
@Named(PostgresAutoConfiguration.NAME)
final class PostgresAutoConfiguration {
  /// {@template jetleaf_postgres_auto_configuration_class}
  /// Reflective [Class] handle for [PostgresAutoConfiguration].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA] like the rest of the data family.
  ///
  /// ### See Also
  /// - [PostgresAutoConfiguration]
  /// {@endtemplate}
  static final Class<PostgresAutoConfiguration> CLASS = Class<PostgresAutoConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_auto_configuration_name}
  /// Name of this configuration pod, `jetleaf.data.postgres.configuration`.
  /// {@endtemplate}
  static const String NAME = 'jetleaf.data.postgres.configuration';

  /// {@template jetleaf_postgres_auto_configuration_config_pod_name}
  /// Pod name of the [PostgresConnectionConfig] registered by
  /// [postgresConnectionConfig], `jetleaf.data.postgres.connectionConfig`.
  /// {@endtemplate}
  static const String POSTGRES_CONNECTION_CONFIG_POD_NAME = 'jetleaf.data.postgres.connectionConfig';

  /// {@template jetleaf_postgres_auto_configuration_connection_factory_pod_name}
  /// Pod name of the [ConnectionFactory] registered by
  /// [postgresConnectionFactory], `jetleaf.data.postgres.connectionFactory`.
  /// {@endtemplate}
  static const String POSTGRES_CONNECTION_FACTORY_POD_NAME = 'jetleaf.data.postgres.connectionFactory';

  /// {@template jetleaf_postgres_auto_configuration_pool_factory_pod_name}
  /// Pod name of the [ConnectionPoolFactory] registered by
  /// [postgresConnectionPoolFactory],
  /// `jetleaf.data.postgres.connectionPoolFactory`.
  /// {@endtemplate}
  static const String POSTGRES_CONNECTION_POOL_FACTORY_POD_NAME = 'jetleaf.data.postgres.connectionPoolFactory';

  /// {@template jetleaf_postgres_auto_configuration_template_pod_name}
  /// Pod name of the [DatabaseTemplate] registered by
  /// [postgresDatabaseTemplate], `jetleaf.data.postgres.databaseTemplate`.
  /// {@endtemplate}
  static const String POSTGRES_DATABASE_TEMPLATE_POD_NAME = 'jetleaf.data.postgres.databaseTemplate';

  /// {@template jetleaf_postgres_auto_configuration_client_pod_name}
  /// Pod name of the standalone [PostgresDatabaseClient] registered by
  /// [postgresDatabaseClient], `jetleaf.data.postgres.databaseClient`.
  /// {@endtemplate}
  static const String POSTGRES_DATABASE_CLIENT_POD_NAME = 'jetleaf.data.postgres.databaseClient';

  /// {@template jetleaf_postgres_auto_configuration_constructor}
  /// Creates the auto-configuration and registers the package name.
  ///
  /// ### Behavior
  /// - Calls `DataPackageNames.register('data_postgres_driver',
  ///   'jetleaf_data_postgres_driver')`.
  /// - Registers no pods by itself; the container evaluates the `@Pod`
  ///   methods after instantiation.
  ///
  /// The registration is idempotent, so constructing the configuration more
  /// than once is harmless.
  /// {@endtemplate}
  PostgresAutoConfiguration() {
    DataPackageNames.register('data_postgres_driver', 'jetleaf_data_postgres_driver');
  }

  /// {@template jetleaf_postgres_auto_configuration_connection_config}
  /// Registers the [PostgresConnectionConfig] read from [environment].
  ///
  /// ### Parameters
  /// - [environment]: property source for the `jetleaf.data.postgres.*` keys.
  ///
  /// ### Returns
  /// A configuration with the documented defaults for every missing key.
  ///
  /// ### Behavior
  /// Skipped when a [PostgresConnectionConfig] pod already exists. The pod is
  /// named [POSTGRES_CONNECTION_CONFIG_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGRES_CONNECTION_CONFIG_POD_NAME)
  @ConditionalOnMissingPod(values: [PostgresConnectionConfig])
  PostgresConnectionConfig postgresConnectionConfig(Environment environment) => _readConfig(environment);

  /// {@template jetleaf_postgres_auto_configuration_connection_factory}
  /// Registers a [ConnectionFactory] for PostgreSQL.
  ///
  /// ### Parameters
  /// - [config]: the endpoint the factory connects to.
  ///
  /// ### Returns
  /// A [PostgresConnectionFactory] over [config].
  ///
  /// ### Behavior
  /// Skipped when a [ConnectionFactory] pod already exists, and not created
  /// when no [PostgresConnectionConfig] pod is present. The pod is named
  /// [POSTGRES_CONNECTION_FACTORY_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGRES_CONNECTION_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionFactory])
  @ConditionalOnPod([PostgresConnectionConfig])
  PostgresConnectionFactory postgresConnectionFactory(PostgresConnectionConfig config) =>
      PostgresConnectionFactory(config);

  /// {@template jetleaf_postgres_auto_configuration_pool_factory}
  /// Registers a [ConnectionPoolFactory] for PostgreSQL.
  ///
  /// ### Parameters
  /// - [config]: the source of the default pool sizing and timeouts.
  ///
  /// ### Returns
  /// A [PostgresConnectionPoolFactory] over [config].
  ///
  /// ### Behavior
  /// Skipped when a [ConnectionPoolFactory] pod already exists, and not
  /// created when no [PostgresConnectionConfig] pod is present. The pod is
  /// named [POSTGRES_CONNECTION_POOL_FACTORY_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGRES_CONNECTION_POOL_FACTORY_POD_NAME)
  @ConditionalOnMissingPod(values: [ConnectionPoolFactory])
  @ConditionalOnPod([PostgresConnectionConfig])
  PostgresConnectionPoolFactory postgresConnectionPoolFactory(PostgresConnectionConfig config) =>
      PostgresConnectionPoolFactory(config);

  /// {@template jetleaf_postgres_auto_configuration_database_template}
  /// Registers a [DatabaseTemplate] over the available [DatabaseClient].
  ///
  /// ### Parameters
  /// - [client]: the client the template runs statements with.
  ///
  /// ### Returns
  /// A [DatabaseTemplate] wrapping [client].
  ///
  /// ### Behavior
  /// Skipped when a [DatabaseTemplate] pod already exists, and not created
  /// when no [DatabaseClient] pod is present. The pod is named
  /// [POSTGRES_DATABASE_TEMPLATE_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGRES_DATABASE_TEMPLATE_POD_NAME)
  @ConditionalOnMissingPod(values: [DatabaseTemplate])
  @ConditionalOnPod([DatabaseClient])
  DatabaseTemplate postgresDatabaseTemplate(DatabaseClient client) => DatabaseTemplate(client);

  /// {@template jetleaf_postgres_auto_configuration_database_client}
  /// Registers a standalone [PostgresDatabaseClient] when one is requested.
  ///
  /// It is a prototype-scoped, single-connection client for applications that
  /// do not use a pooled client. Because a singleton client would shadow the
  /// pooled one produced from [ConnectionFactory], it is only created when
  /// `jetleaf.data.postgres.standalone-client` is `true` and no
  /// [DatabaseClient] pod exists yet.
  ///
  /// ### Parameters
  /// - [config]: the endpoint the client connects to.
  ///
  /// ### Returns
  /// A lazily connecting [PostgresDatabaseClient].
  ///
  /// ### Behavior
  /// Skipped unless the standalone-client property is enabled, when a
  /// [DatabaseClient] pod already exists, or when no
  /// [PostgresConnectionConfig] pod is present. The pod is named
  /// [POSTGRES_DATABASE_CLIENT_POD_NAME].
  /// {@endtemplate}
  @Role(DesignRole.INFRASTRUCTURE)
  @Pod(value: POSTGRES_DATABASE_CLIENT_POD_NAME)
  @Scope('prototype')
  @ConditionalOnProperty(
    prefix: 'jetleaf.data.postgres',
    names: ['standalone-client'],
    havingValue: 'true',
  )
  @ConditionalOnMissingPod(values: [DatabaseClient])
  @ConditionalOnPod([PostgresConnectionConfig])
  PostgresDatabaseClient postgresDatabaseClient(PostgresConnectionConfig config) =>
      PostgresDatabaseClient(config);
}

/// {@template jetleaf_read_postgres_config}
/// Builds a [PostgresConnectionConfig] from the `jetleaf.data.postgres.*`
/// properties of [environment].
///
/// Every key is optional. An integer that cannot be parsed is ignored and the
/// default is used. A duration that cannot be parsed raises
/// [IllegalArgumentException] instead of silently using the default.
/// {@endtemplate}
PostgresConnectionConfig _readConfig(Environment environment) {
  const prefix = 'jetleaf.data.postgres';

  String? read(String key) => environment.getProperty('$prefix.$key');

  int readInt(String key, int fallback) {
    final raw = read(key);
    if (raw == null) return fallback;
    return int.tryParse(raw.trim()) ?? fallback;
  }

  Duration readDuration(String key, Duration fallback) {
    final raw = read(key);
    if (raw == null) return fallback;
    return _parseDuration(raw, '$prefix.$key');
  }

  PostgresSslMode readSslMode() {
    final raw = read('ssl-mode')?.trim().toLowerCase();
    for (final mode in PostgresSslMode.values) {
      if (mode.name.toLowerCase() == raw) return mode;
    }
    return PostgresSslMode.disable;
  }

  return PostgresConnectionConfig(
    host: read('host') ?? 'localhost',
    port: readInt('port', 5432),
    database: read('database') ?? 'postgres',
    username: read('username') ?? 'postgres',
    password: read('password'),
    sslMode: readSslMode(),
    applicationName: read('application-name') ?? 'jetleaf',
    connectTimeout: readDuration('connect-timeout', const Duration(seconds: 15)),
    maxConnections: readInt('max-connections', 10),
    minIdle: readInt('min-idle', 0),
    connectionTimeout: readDuration('connection-timeout', const Duration(seconds: 30)),
    idleTimeout: readDuration('idle-timeout', const Duration(minutes: 10)),
    maxLifetime: readDuration('max-lifetime', const Duration(minutes: 30)),
  );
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
