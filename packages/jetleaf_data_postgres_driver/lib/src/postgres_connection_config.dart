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
import 'package:jetleaf_data/driver.dart';

/// {@template jetleaf_postgres_ssl_mode}
/// TLS policy used when a PostgreSQL connection is opened.
///
/// The values mirror the three modes the `postgres` wire driver understands.
/// They are redeclared here instead of reusing the driver enum so the
/// configuration type stays independent of the raw client API, which is what
/// lets the connection layer be faked in tests.
///
/// ### See Also
/// - [PostgresConnectionConfig]
/// {@endtemplate}
enum PostgresSslMode {
  /// {@template jetleaf_postgres_ssl_mode_disable}
  /// No TLS is negotiated; the socket is plaintext and a password may travel
  /// unencrypted.
  ///
  /// Suitable only for a trusted network or a local socket.
  /// {@endtemplate}
  disable,

  /// {@template jetleaf_postgres_ssl_mode_require}
  /// TLS is always negotiated but the server certificate is not verified.
  ///
  /// It encrypts traffic yet accepts any certificate, so it does not protect
  /// against a man-in-the-middle. Prefer [verifyFull] when a proper certificate
  /// chain is available.
  /// {@endtemplate}
  require,

  /// {@template jetleaf_postgres_ssl_mode_verify_full}
  /// TLS is always negotiated and the server certificate and host name are
  /// verified.
  ///
  /// The strictest mode and the one to use in production.
  /// {@endtemplate}
  verifyFull,
}

/// {@template jetleaf_postgres_connection_config}
/// Immutable description of one PostgreSQL endpoint and the pool that fronts
/// it.
///
/// It bundles everything a connection needs to be opened - host, port,
/// database, credentials, TLS policy, application name and connect timeout -
/// with the sizing policy used when the endpoint is put behind a Jetleaf 
/// connection pool. One instance can configure a `PostgresConnectionFactory`,
/// a `PostgresConnectionPoolFactory` or both.
///
/// Instances are value objects: two configurations with the same settings are
/// equal and hash alike, and [copyWith] returns a modified copy without
/// touching the receiver.
///
/// ### Contract and invariants
/// - [getHost], [getDatabase] and [getUsername] are never blank.
/// - [getPassword] is `null` when no password is configured, which is normal
///   for trust or peer authentication.
/// - The pool settings satisfy `0 <= getMinIdle() <= getMaxConnections()`.
///
/// ### Example
/// ```dart
/// const config = PostgresConnectionConfig(
///   host: 'db.internal',
///   database: 'orders',
///   username: 'orders_app',
///   password: 'secret',
///   sslMode: PostgresSslMode.verifyFull,
/// );
/// final factory = PostgresConnectionFactory(config);
/// final connection = await factory.getConnection();
/// ```
///
/// ### See Also
/// - [PostgresSslMode]
/// - [PoolConfiguration]
/// {@endtemplate}
@ConfigurationProperty(prefix: PostgresConnectionConfig.PREFIX)
final class PostgresConnectionConfig with EqualsAndHashCode {
  /// {@template jetleaf_postgres_connection_config_class}
  /// Reflective [Class] handle for [PostgresConnectionConfig].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor. The handle is scoped to
  /// [PackageNames.DATA] like the rest of the data family, so the runtime
  /// registry can identify the type without importing it.
  ///
  /// ### See Also
  /// - [PostgresConnectionConfig]
  /// {@endtemplate}
  static final Class<PostgresConnectionConfig> CLASS = Class<PostgresConnectionConfig>(null, PackageNames.DATA);

  /// {@template jetleaf_postgres_connection_config_prefix}
  /// Configuration prefix, `jetleaf.data.postgres`.
  ///
  /// Every bindable field is `jetleaf.data.postgres.<kebab-case field name>`,
  /// for example [host] is `jetleaf.data.postgres.host` and [sslMode] is
  /// `jetleaf.data.postgres.ssl-mode`. It is also the value of the
  /// [ConfigurationProperty] annotation.
  /// {@endtemplate}
  static const String PREFIX = 'jetleaf.data.postgres';

  /// {@template jetleaf_postgres_connection_config_host_field}
  /// Server host name or IP address. Read through [getHost].
  /// {@endtemplate}
  final String host;

  /// {@template jetleaf_postgres_connection_config_port_field}
  /// TCP port of the server. Read through [getPort].
  /// {@endtemplate}
  final int port;

  /// {@template jetleaf_postgres_connection_config_database_field}
  /// Name of the database to connect to. Read through [getDatabase].
  /// {@endtemplate}
  final String database;

  /// {@template jetleaf_postgres_connection_config_username_field}
  /// Authenticating role. Read through [getUsername].
  /// {@endtemplate}
  final String username;

  /// {@template jetleaf_postgres_connection_config_password_field}
  /// Password for [username], or `null` for passwordless authentication.
  /// Read through [getPassword].
  /// {@endtemplate}
  final String? password;

  /// {@template jetleaf_postgres_connection_config_ssl_mode_field}
  /// TLS policy of the connection. Read through [getSslMode].
  /// {@endtemplate}
  final PostgresSslMode sslMode;

  /// {@template jetleaf_postgres_connection_config_application_name_field}
  /// Name reported to the server in `pg_stat_activity`, or `null`. Read through
  /// [getApplicationName].
  /// {@endtemplate}
  final String? applicationName;

  /// {@template jetleaf_postgres_connection_config_connect_timeout_field}
  /// Upper bound on opening the socket and completing startup. Read through
  /// [getConnectTimeout].
  /// {@endtemplate}
  final Duration connectTimeout;

  /// {@template jetleaf_postgres_connection_config_max_connections_field}
  /// Pool ceiling on physical connections. Read through [getMaxConnections].
  /// {@endtemplate}
  final int maxConnections;

  /// {@template jetleaf_postgres_connection_config_min_idle_field}
  /// Pool target for warm idle connections. Read through [getMinIdle].
  /// {@endtemplate}
  final int minIdle;

  /// {@template jetleaf_postgres_connection_config_connection_timeout_field}
  /// Maximum wait for a pool lease. Read through [getConnectionTimeout].
  /// {@endtemplate}
  final Duration connectionTimeout;

  /// {@template jetleaf_postgres_connection_config_idle_timeout_field}
  /// Idle age after which a pooled connection is evicted. Read through
  /// [getIdleTimeout].
  /// {@endtemplate}
  final Duration idleTimeout;

  /// {@template jetleaf_postgres_connection_config_max_lifetime_field}
  /// Maximum lifetime of a pooled physical connection. Read through
  /// [getMaxLifetime].
  /// {@endtemplate}
  final Duration maxLifetime;

  /// {@template jetleaf_postgres_connection_config_constructor}
  /// Creates a configuration, taking a sensible default for every omitted
  /// setting.
  ///
  /// ### Parameters
  /// - [host]: server host name (default `localhost`).
  /// - [port]: server port (default `5432`).
  /// - [database]: database name (default `postgres`).
  /// - [username]: authenticating role (default `postgres`).
  /// - [password]: password, or `null` for passwordless authentication
  ///   (default `null`).
  /// - [sslMode]: TLS policy (default [PostgresSslMode.disable]).
  /// - [applicationName]: name shown in `pg_stat_activity` (default
  ///   `jetleaf`).
  /// - [connectTimeout]: connect budget (default 15 seconds).
  /// - [maxConnections]: pool ceiling (default `10`).
  /// - [minIdle]: warm idle target (default `0`).
  /// - [connectionTimeout]: pool checkout wait (default 30 seconds).
  /// - [idleTimeout]: idle eviction age (default 10 minutes).
  /// - [maxLifetime]: physical connection lifetime (default 30 minutes).
  ///
  /// ### Throws
  /// An [AssertionError] in checked mode when [port] is outside `1..65535`,
  /// when [maxConnections] is not positive, or when [minIdle] is outside
  /// `0..maxConnections`.
  ///
  /// ### See Also
  /// - [copyWith]
  /// - [toPoolConfiguration]
  /// {@endtemplate}
  const PostgresConnectionConfig({
    this.host = 'localhost',
    this.port = 5432,
    this.database = 'postgres',
    this.username = 'postgres',
    this.password,
    this.sslMode = PostgresSslMode.disable,
    this.applicationName = 'jetleaf',
    this.connectTimeout = const Duration(seconds: 15),
    this.maxConnections = 10,
    this.minIdle = 0,
    this.connectionTimeout = const Duration(seconds: 30),
    this.idleTimeout = const Duration(minutes: 10),
    this.maxLifetime = const Duration(minutes: 30),
  })  : assert(host != '', 'host must not be empty'),
        assert(port > 0 && port <= 65535, 'port must be between 1 and 65535'),
        assert(database != '', 'database must not be empty'),
        assert(username != '', 'username must not be empty'),
        assert(maxConnections > 0, 'maxConnections must be positive'),
        assert(minIdle >= 0 && minIdle <= maxConnections, 'minIdle must be between 0 and maxConnections');

  /// {@template jetleaf_postgres_connection_config_get_host}
  /// Returns the server host name or IP address.
  ///
  /// It is passed verbatim to the driver endpoint, so a Unix socket path is
  /// accepted when the driver supports it.
  ///
  /// ### Returns
  /// The configured host, never blank.
  /// {@endtemplate}
  String getHost() => host;

  /// {@template jetleaf_postgres_connection_config_get_port}
  /// Returns the TCP port of the server.
  ///
  /// ### Returns
  /// The configured port, `5432` by default.
  /// {@endtemplate}
  int getPort() => port;

  /// {@template jetleaf_postgres_connection_config_get_database}
  /// Returns the database name the connection targets.
  ///
  /// ### Returns
  /// The configured database, never blank.
  /// {@endtemplate}
  String getDatabase() => database;

  /// {@template jetleaf_postgres_connection_config_get_username}
  /// Returns the role used to authenticate.
  ///
  /// ### Returns
  /// The configured user name, never blank.
  /// {@endtemplate}
  String getUsername() => username;

  /// {@template jetleaf_postgres_connection_config_get_password}
  /// Returns the password supplied to the server, if any.
  ///
  /// ### Returns
  /// The configured password, or `null` when authentication does not need
  /// one.
  /// {@endtemplate}
  String? getPassword() => password;

  /// {@template jetleaf_postgres_connection_config_get_ssl_mode}
  /// Returns the TLS policy applied when the connection is opened.
  ///
  /// ### Returns
  /// One of [PostgresSslMode]; [PostgresSslMode.disable] by default.
  /// {@endtemplate}
  PostgresSslMode getSslMode() => sslMode;

  /// {@template jetleaf_postgres_connection_config_get_application_name}
  /// Returns the name reported to the server for this application.
  ///
  /// ### Returns
  /// The configured name, `jetleaf` by default, or `null` to let the server
  /// use its default.
  /// {@endtemplate}
  String? getApplicationName() => applicationName;

  /// {@template jetleaf_postgres_connection_config_get_connect_timeout}
  /// Returns the budget for opening the connection.
  ///
  /// It covers the socket connect, TLS negotiation and startup handshake, and
  /// is forwarded to the driver's connection settings.
  ///
  /// ### Returns
  /// The configured timeout, 15 seconds by default.
  /// {@endtemplate}
  Duration getConnectTimeout() => connectTimeout;

  /// {@template jetleaf_postgres_connection_config_get_max_connections}
  /// Returns the maximum number of physical connections the pool may open.
  ///
  /// ### Returns
  /// The configured ceiling, `10` by default.
  /// {@endtemplate}
  int getMaxConnections() => maxConnections;

  /// {@template jetleaf_postgres_connection_config_get_min_idle}
  /// Returns how many idle connections the pool tries to keep warm.
  ///
  /// ### Returns
  /// The configured target, `0` by default.
  /// {@endtemplate}
  int getMinIdle() => minIdle;

  /// {@template jetleaf_postgres_connection_config_get_connection_timeout}
  /// Returns how long a checkout may wait for a free connection.
  ///
  /// ### Returns
  /// The configured wait, 30 seconds by default.
  /// {@endtemplate}
  Duration getConnectionTimeout() => connectionTimeout;

  /// {@template jetleaf_postgres_connection_config_get_idle_timeout}
  /// Returns how long a pooled connection may sit idle before eviction.
  ///
  /// ### Returns
  /// The configured age, 10 minutes by default.
  /// {@endtemplate}
  Duration getIdleTimeout() => idleTimeout;

  /// {@template jetleaf_postgres_connection_config_get_max_lifetime}
  /// Returns the maximum lifetime of a pooled physical connection.
  ///
  /// ### Returns
  /// The configured lifetime, 30 minutes by default.
  /// {@endtemplate}
  Duration getMaxLifetime() => maxLifetime;

  /// {@template jetleaf_postgres_connection_config_copy_with}
  /// Returns a copy with the supplied settings replaced.
  ///
  /// Every parameter is optional and `null` keeps the current value, so one
  /// setting can be changed without repeating the rest. Passwords cannot be
  /// cleared through this method; build a new configuration for that.
  ///
  /// ### Parameters
  /// - [host], [port], [database], [username], [password], [sslMode],
  ///   [applicationName], [connectTimeout], [maxConnections], [minIdle],
  ///   [connectionTimeout], [idleTimeout], [maxLifetime]: replacement values;
  ///   `null` keeps the existing one.
  ///
  /// ### Returns
  /// A new configuration; never the receiver.
  /// {@endtemplate}
  PostgresConnectionConfig copyWith({
    String? host,
    int? port,
    String? database,
    String? username,
    String? password,
    PostgresSslMode? sslMode,
    String? applicationName,
    Duration? connectTimeout,
    int? maxConnections,
    int? minIdle,
    Duration? connectionTimeout,
    Duration? idleTimeout,
    Duration? maxLifetime,
  }) => PostgresConnectionConfig(
    host: host ?? this.host,
    port: port ?? this.port,
    database: database ?? this.database,
    username: username ?? this.username,
    password: password ?? this.password,
    sslMode: sslMode ?? this.sslMode,
    applicationName: applicationName ?? this.applicationName,
    connectTimeout: connectTimeout ?? this.connectTimeout,
    maxConnections: maxConnections ?? this.maxConnections,
    minIdle: minIdle ?? this.minIdle,
    connectionTimeout: connectionTimeout ?? this.connectionTimeout,
    idleTimeout: idleTimeout ?? this.idleTimeout,
    maxLifetime: maxLifetime ?? this.maxLifetime,
  );

  /// {@template jetleaf_postgres_connection_config_to_pool_configuration}
  /// Projects the pool-related settings onto a [PoolConfiguration].
  ///
  /// Only the sizing and timing fields are carried over; the endpoint and
  /// credentials are not part of a pool configuration. The resulting object is
  /// what `PostgresConnectionPoolFactory` uses when its caller does not supply
  /// one explicitly.
  ///
  /// ### Returns
  /// A new [PoolConfiguration] with this configuration's pool values and the
  /// framework default validation query.
  ///
  /// ### See Also
  /// - [PoolConfiguration]
  /// {@endtemplate}
  PoolConfiguration toPoolConfiguration() => PoolConfiguration(
    maxConnections: maxConnections,
    minIdle: minIdle,
    connectionTimeout: connectionTimeout,
    idleTimeout: idleTimeout,
    maxLifetime: maxLifetime,
  );

  @override
  List<Object?> equalizedProperties() => [
    host,
    port,
    database,
    username,
    password,
    sslMode,
    applicationName,
    connectTimeout,
    maxConnections,
    minIdle,
    connectionTimeout,
    idleTimeout,
    maxLifetime,
  ];
}
