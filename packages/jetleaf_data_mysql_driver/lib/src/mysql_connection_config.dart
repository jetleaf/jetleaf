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
import 'package:jetleaf_data/driver.dart' show PoolConfiguration;
import 'package:mysql1/mysql1.dart' show CharacterSet;

/// {@template jetleaf_mysql_connection_config}
/// Immutable connection and pool settings for a MySQL or MariaDB data source.
///
/// One instance describes everything the driver needs to open a physical
/// connection and everything a pool needs to size and recycle it: the server
/// address and credentials, TLS and timeout behaviour, the protocol character
/// set and the pool policy. It is a value object, so two configs with the same
/// settings are equal and a config can be cached or shared safely.
///
/// The driver converts the connection half into `mysql1` settings internally;
/// [getPoolConfiguration] exposes the pool half as the framework's
/// [PoolConfiguration]. Nothing here opens a connection.
///
/// ### Defaults
/// | Setting | Default |
/// | --- | --- |
/// | host | `localhost` |
/// | port | `3306` |
/// | database, username, password | `null` |
/// | secure | `false` |
/// | timeout | 30 seconds |
/// | character set | `utf8mb4_general_ci` |
/// | pool max connections | `10` |
/// | pool min idle | `0` |
/// | pool connection timeout | 30 seconds |
/// | pool idle timeout | 10 minutes |
/// | pool max lifetime | 30 minutes |
///
/// ### Usage Example
/// ```dart
/// const config = MySqlConnectionConfig(
///   host: 'db.internal',
///   database: 'app',
///   username: 'app',
///   password: 'secret',
///   poolMaxConnections: 20,
/// );
/// final poolConfig = config.getPoolConfiguration();
/// ```
///
/// ### See Also
/// - [PoolConfiguration]
/// - `MySqlDatabaseClient`
/// {@endtemplate}
@ConfigurationProperty(prefix: MySqlConnectionConfig.PREFIX)
final class MySqlConnectionConfig with EqualsAndHashCode {
  /// {@template jetleaf_mysql_connection_config_class}
  /// Reflective [Class] handle for [MySqlConnectionConfig].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor. The handle records the
  /// represented type and the [PackageNames.DATA] marker so the pod registry
  /// can identify the configuration reflectively; the config never reads it.
  /// {@endtemplate}
  static final Class<MySqlConnectionConfig> CLASS = Class<MySqlConnectionConfig>(null, PackageNames.DATA);

  /// {@template jetleaf_mysql_connection_config_prefix}
  /// Configuration prefix, `jetleaf.data.mysql`.
  ///
  /// Every bindable field is `jetleaf.data.mysql.<kebab-case field name>`, for
  /// example [host] is `jetleaf.data.mysql.host` and [poolMaxConnections] is
  /// `jetleaf.data.mysql.pool-max-connections`. It is also the value of the
  /// [ConfigurationProperty] annotation.
  /// {@endtemplate}
  static const String PREFIX = 'jetleaf.data.mysql';

  /// {@template jetleaf_mysql_connection_config_host}
  /// Server host name or IP address.
  ///
  /// Passed unchanged to the driver's connection settings. Read through
  /// [getHost].
  /// {@endtemplate}
  final String host;

  /// {@template jetleaf_mysql_connection_config_port}
  /// TCP port of the MySQL server.
  ///
  /// Defaults to `3306`, the MySQL/MariaDB port. Read through [getPort].
  /// {@endtemplate}
  final int port;

  /// {@template jetleaf_mysql_connection_config_database}
  /// Default schema to select after connecting, or `null` for none.
  ///
  /// When it is `null` the connection opens without a current database and
  /// statements must qualify their tables. Read through [getDatabase].
  /// {@endtemplate}
  final String? database;

  /// {@template jetleaf_mysql_connection_config_username}
  /// Login user, or `null` to let the server apply its anonymous account.
  ///
  /// Read through [getUsername].
  /// {@endtemplate}
  final String? username;

  /// {@template jetleaf_mysql_connection_config_password}
  /// Login password, or `null` when the account has none.
  ///
  /// Read through [getPassword]. It is part of value equality, so two configs
  /// differing only in password are different.
  /// {@endtemplate}
  final String? password;

  /// {@template jetleaf_mysql_connection_config_secure}
  /// Whether to connect over TLS.
  ///
  /// When `true` the driver requires the server to accept TLS; it never falls
  /// back to plaintext. Read through [isSecure].
  /// {@endtemplate}
  final bool secure;

  /// {@template jetleaf_mysql_connection_config_timeout}
  /// Connect and per-operation timeout.
  ///
  /// The driver applies it both to opening the socket and to reading a
  /// response. Read through [getTimeout].
  /// {@endtemplate}
  final Duration timeout;

  /// {@template jetleaf_mysql_connection_config_character_set}
  /// Protocol collation id used for the connection.
  ///
  /// The driver only accepts UTF-8 collations because it escapes parameters
  /// assuming an ASCII-transparent character set. Defaults to
  /// [CharacterSet.UTF8MB4]. Read through [getCharacterSet].
  /// {@endtemplate}
  final int characterSet;

  /// {@template jetleaf_mysql_connection_config_pool_max_connections}
  /// Maximum physical connections the pool may keep open.
  ///
  /// Read through [getPoolMaxConnections] and copied into
  /// [getPoolConfiguration].
  /// {@endtemplate}
  final int poolMaxConnections;

  /// {@template jetleaf_mysql_connection_config_pool_min_idle}
  /// Idle connections the pool tries to keep warm.
  ///
  /// Read through [getPoolMinIdle] and copied into [getPoolConfiguration].
  /// {@endtemplate}
  final int poolMinIdle;

  /// {@template jetleaf_mysql_connection_config_pool_connection_timeout}
  /// Maximum time a caller waits for a pooled connection.
  ///
  /// Read through [getPoolConnectionTimeout] and copied into
  /// [getPoolConfiguration].
  /// {@endtemplate}
  final Duration poolConnectionTimeout;

  /// {@template jetleaf_mysql_connection_config_pool_idle_timeout}
  /// How long a pooled connection may sit idle before eviction.
  ///
  /// Read through [getPoolIdleTimeout] and copied into
  /// [getPoolConfiguration].
  /// {@endtemplate}
  final Duration poolIdleTimeout;

  /// {@template jetleaf_mysql_connection_config_pool_max_lifetime}
  /// Maximum lifetime of a pooled physical connection.
  ///
  /// Read through [getPoolMaxLifetime] and copied into
  /// [getPoolConfiguration].
  /// {@endtemplate}
  final Duration poolMaxLifetime;

  /// {@template jetleaf_mysql_connection_config_constructor}
  /// Creates a configuration, taking the documented default for every omitted
  /// setting.
  ///
  /// ### Parameters
  /// - [host]: server address. Defaults to `localhost`.
  /// - [port]: server port. Defaults to `3306`.
  /// - [database]: default schema, or `null`.
  /// - [username]: login user, or `null`.
  /// - [password]: login password, or `null`.
  /// - [secure]: require TLS. Defaults to `false`.
  /// - [timeout]: connect and operation timeout. Defaults to 30 seconds.
  /// - [characterSet]: protocol collation id. Defaults to
  ///   [CharacterSet.UTF8MB4].
  /// - [poolMaxConnections]: pool ceiling. Defaults to `10`.
  /// - [poolMinIdle]: warm idle connections. Defaults to `0`.
  /// - [poolConnectionTimeout]: checkout wait. Defaults to 30 seconds.
  /// - [poolIdleTimeout]: idle eviction age. Defaults to 10 minutes.
  /// - [poolMaxLifetime]: connection lifetime. Defaults to 30 minutes.
  ///
  /// ### Throws
  /// An [AssertionError] in checked mode when [port] is not in `1..65535`,
  /// when a pool count is negative, or when [poolMinIdle] exceeds
  /// [poolMaxConnections]. Durations are not validated here; the pool treats a
  /// non-positive timeout as "no limit".
  /// {@endtemplate}
  const MySqlConnectionConfig({
    this.host = 'localhost',
    this.port = 3306,
    this.database,
    this.username,
    this.password,
    this.secure = false,
    this.timeout = const Duration(seconds: 30),
    this.characterSet = CharacterSet.UTF8MB4,
    this.poolMaxConnections = 10,
    this.poolMinIdle = 0,
    this.poolConnectionTimeout = const Duration(seconds: 30),
    this.poolIdleTimeout = const Duration(minutes: 10),
    this.poolMaxLifetime = const Duration(minutes: 30),
  }) : assert(port > 0 && port <= 65535, 'port must be between 1 and 65535'),
       assert(poolMaxConnections > 0, 'poolMaxConnections must be positive'),
       assert(poolMinIdle >= 0, 'poolMinIdle must not be negative'),
       assert(
         poolMinIdle <= poolMaxConnections,
         'poolMinIdle must not exceed poolMaxConnections',
       );

  /// {@template jetleaf_mysql_connection_config_from_environment}
  /// Builds a configuration from `MYSQL_*` environment entries.
  ///
  /// It reads the variables below and falls back to the constructor defaults
  /// when one is absent. Values are parsed eagerly; a malformed number raises
  /// [IllegalArgumentException] instead of silently using the default.
  ///
  /// | Variable | Setting |
  /// | --- | --- |
  /// | `MYSQL_HOST` | host |
  /// | `MYSQL_PORT` | port |
  /// | `MYSQL_DATABASE` | database |
  /// | `MYSQL_USER` | username |
  /// | `MYSQL_PASSWORD` | password |
  /// | `MYSQL_SECURE` | secure (`true`/`false`) |
  /// | `MYSQL_TIMEOUT_SECONDS` | timeout |
  /// | `MYSQL_CHARACTER_SET` | character set |
  /// | `MYSQL_POOL_MAX_CONNECTIONS` | pool max connections |
  /// | `MYSQL_POOL_MIN_IDLE` | pool min idle |
  /// | `MYSQL_POOL_CONNECTION_TIMEOUT_SECONDS` | pool connection timeout |
  /// | `MYSQL_POOL_IDLE_TIMEOUT_SECONDS` | pool idle timeout |
  /// | `MYSQL_POOL_MAX_LIFETIME_SECONDS` | pool max lifetime |
  ///
  /// ### Parameters
  /// - [environment]: the variable map, usually `Platform.environment`.
  ///
  /// ### Returns
  /// A configuration combining the present variables with the defaults.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when a numeric or boolean variable is not
  /// parseable.
  /// {@endtemplate}
  factory MySqlConnectionConfig.fromEnvironment(
    Map<String, String> environment,
  ) {
    final secure = _read(environment, 'MYSQL_SECURE');
    return MySqlConnectionConfig(
      host: _read(environment, 'MYSQL_HOST') ?? 'localhost',
      port: _readInt(environment, 'MYSQL_PORT', 3306),
      database: _read(environment, 'MYSQL_DATABASE'),
      username: _read(environment, 'MYSQL_USER'),
      password: _read(environment, 'MYSQL_PASSWORD'),
      secure: secure == null ? false : _readBool(secure, 'MYSQL_SECURE'),
      timeout: Duration(
        seconds: _readInt(environment, 'MYSQL_TIMEOUT_SECONDS', 30),
      ),
      characterSet: _readInt(
        environment,
        'MYSQL_CHARACTER_SET',
        CharacterSet.UTF8MB4,
      ),
      poolMaxConnections: _readInt(
        environment,
        'MYSQL_POOL_MAX_CONNECTIONS',
        10,
      ),
      poolMinIdle: _readInt(environment, 'MYSQL_POOL_MIN_IDLE', 0),
      poolConnectionTimeout: Duration(
        seconds: _readInt(
          environment,
          'MYSQL_POOL_CONNECTION_TIMEOUT_SECONDS',
          30,
        ),
      ),
      poolIdleTimeout: Duration(
        seconds: _readInt(environment, 'MYSQL_POOL_IDLE_TIMEOUT_SECONDS', 600),
      ),
      poolMaxLifetime: Duration(
        seconds: _readInt(environment, 'MYSQL_POOL_MAX_LIFETIME_SECONDS', 1800),
      ),
    );
  }

  /// {@template jetleaf_mysql_connection_config_get_host}
  /// Returns the server host name or address.
  ///
  /// ### Returns
  /// The configured host; `localhost` by default.
  /// {@endtemplate}
  String getHost() => host;

  /// {@template jetleaf_mysql_connection_config_get_port}
  /// Returns the server TCP port.
  ///
  /// ### Returns
  /// The configured port; `3306` by default.
  /// {@endtemplate}
  int getPort() => port;

  /// {@template jetleaf_mysql_connection_config_get_database}
  /// Returns the default schema, or `null`.
  ///
  /// ### Returns
  /// The configured database; `null` when the connection has no default
  /// schema.
  /// {@endtemplate}
  String? getDatabase() => database;

  /// {@template jetleaf_mysql_connection_config_get_username}
  /// Returns the login user, or `null`.
  ///
  /// ### Returns
  /// The configured user name.
  /// {@endtemplate}
  String? getUsername() => username;

  /// {@template jetleaf_mysql_connection_config_get_password}
  /// Returns the login password, or `null`.
  ///
  /// ### Returns
  /// The configured password.
  /// {@endtemplate}
  String? getPassword() => password;

  /// {@template jetleaf_mysql_connection_config_is_secure}
  /// Reports whether the connection must use TLS.
  ///
  /// ### Returns
  /// `true` when TLS is required; `false` by default.
  /// {@endtemplate}
  bool isSecure() => secure;

  /// {@template jetleaf_mysql_connection_config_get_timeout}
  /// Returns the connect and operation timeout.
  ///
  /// ### Returns
  /// The configured timeout; 30 seconds by default.
  /// {@endtemplate}
  Duration getTimeout() => timeout;

  /// {@template jetleaf_mysql_connection_config_get_character_set}
  /// Returns the protocol collation id.
  ///
  /// ### Returns
  /// The configured character set; [CharacterSet.UTF8MB4] by default.
  /// {@endtemplate}
  int getCharacterSet() => characterSet;

  /// {@template jetleaf_mysql_connection_config_get_pool_max_connections}
  /// Returns the pool's physical connection ceiling.
  ///
  /// ### Returns
  /// The configured maximum; `10` by default.
  /// {@endtemplate}
  int getPoolMaxConnections() => poolMaxConnections;

  /// {@template jetleaf_mysql_connection_config_get_pool_min_idle}
  /// Returns the number of idle connections the pool keeps warm.
  ///
  /// ### Returns
  /// The configured minimum; `0` by default.
  /// {@endtemplate}
  int getPoolMinIdle() => poolMinIdle;

  /// {@template jetleaf_mysql_connection_config_get_pool_connection_timeout}
  /// Returns the maximum wait for a pooled connection.
  ///
  /// ### Returns
  /// The configured timeout; 30 seconds by default.
  /// {@endtemplate}
  Duration getPoolConnectionTimeout() => poolConnectionTimeout;

  /// {@template jetleaf_mysql_connection_config_get_pool_idle_timeout}
  /// Returns the idle eviction age.
  ///
  /// ### Returns
  /// The configured idle timeout; 10 minutes by default.
  /// {@endtemplate}
  Duration getPoolIdleTimeout() => poolIdleTimeout;

  /// {@template jetleaf_mysql_connection_config_get_pool_max_lifetime}
  /// Returns the maximum lifetime of a pooled connection.
  ///
  /// ### Returns
  /// The configured lifetime; 30 minutes by default.
  /// {@endtemplate}
  Duration getPoolMaxLifetime() => poolMaxLifetime;

  /// {@template jetleaf_mysql_connection_config_get_pool_configuration}
  /// Returns the pool half of this configuration as a [PoolConfiguration].
  ///
  /// It copies the five pool settings and leaves the validation settings at
  /// their framework defaults (`SELECT 1` as the probe, validation on
  /// checkout enabled). Use it when creating a `ConnectionPool` for this data
  /// source.
  ///
  /// ### Returns
  /// A new [PoolConfiguration]; never the receiver.
  /// {@endtemplate}
  PoolConfiguration getPoolConfiguration() => PoolConfiguration(
    maxConnections: poolMaxConnections,
    minIdle: poolMinIdle,
    connectionTimeout: poolConnectionTimeout,
    idleTimeout: poolIdleTimeout,
    maxLifetime: poolMaxLifetime,
  );

  /// {@template jetleaf_mysql_connection_config_copy_with}
  /// Returns a copy with the supplied settings replaced.
  ///
  /// Omitted arguments keep their current value. Because `null` means "keep",
  /// this method cannot clear [getDatabase], [getUsername] or [getPassword];
  /// build a new instance for that.
  ///
  /// ### Parameters
  /// - [host], [port], [database], [username], [password], [secure],
  ///   [timeout], [characterSet], [poolMaxConnections], [poolMinIdle],
  ///   [poolConnectionTimeout], [poolIdleTimeout], [poolMaxLifetime]: the
  ///   replacement values; `null` keeps the existing one.
  ///
  /// ### Returns
  /// A new configuration; never the receiver.
  /// {@endtemplate}
  MySqlConnectionConfig copyWith({
    String? host,
    int? port,
    String? database,
    String? username,
    String? password,
    bool? secure,
    Duration? timeout,
    int? characterSet,
    int? poolMaxConnections,
    int? poolMinIdle,
    Duration? poolConnectionTimeout,
    Duration? poolIdleTimeout,
    Duration? poolMaxLifetime,
  }) => MySqlConnectionConfig(
    host: host ?? this.host,
    port: port ?? this.port,
    database: database ?? this.database,
    username: username ?? this.username,
    password: password ?? this.password,
    secure: secure ?? this.secure,
    timeout: timeout ?? this.timeout,
    characterSet: characterSet ?? this.characterSet,
    poolMaxConnections: poolMaxConnections ?? this.poolMaxConnections,
    poolMinIdle: poolMinIdle ?? this.poolMinIdle,
    poolConnectionTimeout: poolConnectionTimeout ?? this.poolConnectionTimeout,
    poolIdleTimeout: poolIdleTimeout ?? this.poolIdleTimeout,
    poolMaxLifetime: poolMaxLifetime ?? this.poolMaxLifetime,
  );

  @override
  List<Object?> equalizedProperties() => [
    host,
    port,
    database,
    username,
    password,
    secure,
    timeout,
    characterSet,
    poolMaxConnections,
    poolMinIdle,
    poolConnectionTimeout,
    poolIdleTimeout,
    poolMaxLifetime,
  ];

  /// {@template jetleaf_mysql_connection_config_read}
  /// Looks up [key] and treats a blank value as absent.
  ///
  /// ### Parameters
  /// - [environment]: the variable map.
  /// - [key]: the variable name.
  ///
  /// ### Returns
  /// The trimmed value, or `null` when the key is missing or blank.
  /// {@endtemplate}
  static String? _read(Map<String, String> environment, String key) {
    final value = environment[key]?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  /// {@template jetleaf_mysql_connection_config_read_int}
  /// Reads an integer variable, falling back to [fallback] when absent.
  ///
  /// ### Parameters
  /// - [environment]: the variable map.
  /// - [key]: the variable name.
  /// - [fallback]: the value used when the key is missing or blank.
  ///
  /// ### Returns
  /// The parsed integer.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the value is present but not an integer.
  /// {@endtemplate}
  static int _readInt(
    Map<String, String> environment,
    String key,
    int fallback,
  ) {
    final value = _read(environment, key);
    if (value == null) return fallback;
    final parsed = int.tryParse(value);
    if (parsed == null) {
      throw IllegalArgumentException('Environment variable "$key" must be an integer, got "$value"');
    }
    return parsed;
  }

  /// {@template jetleaf_mysql_connection_config_read_bool}
  /// Parses a boolean variable.
  ///
  /// `true`, `1`, `yes` and `on` are true (case-insensitively); `false`, `0`,
  /// `no` and `off` are false.
  ///
  /// ### Parameters
  /// - [value]: the raw value.
  /// - [key]: the variable name, used in the error message.
  ///
  /// ### Returns
  /// The parsed boolean.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for any other value.
  /// {@endtemplate}
  static bool _readBool(String value, String key) {
    switch (value.toLowerCase()) {
      case 'true':
      case '1':
      case 'yes':
      case 'on':
        return true;
      case 'false':
      case '0':
      case 'no':
      case 'off':
        return false;
      default:
        throw IllegalArgumentException('Environment variable "$key" must be a boolean, got "$value"');
    }
  }
}
