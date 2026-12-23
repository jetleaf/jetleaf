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

/// {@template jetleaf_mongo_driver_connection_config}
/// Immutable connection settings used to open a MongoDB database through
/// `mongo_dart`.
///
/// The configuration keeps the pieces that a driver needs to build a
/// connection string: the base [getUri] (which may already name a database),
/// an optional [getDatabaseName] override, an optional [getAuthSource], the
/// number of connections a pool may open ([getPoolSize]) and how long a
/// connect attempt may take ([getConnectTimeout]).
///
/// It does not open anything. `MongoConnectionFactory` reads it to create and
/// open a `Db`, and `MongoConnectionPoolFactory` reads it to seed a pool
/// configuration, so the same value can describe a single connection and the
/// pool around it.
///
/// ### Contract and invariants
/// - [getUri] is non-empty and starts with `mongodb://` or `mongodb+srv://`.
/// - [getPoolSize] is positive and [getConnectTimeout] is greater than zero.
/// - Instances are values: two configurations with the same five settings are
///   equal and share a hash code.
/// - [resolveUri] is pure; it never mutates the instance.
///
/// ### Usage Example
/// ```dart
/// final config = MongoConnectionConfig(
///   uri: 'mongodb://localhost:27017',
///   databaseName: 'shop',
///   authSource: 'admin',
/// );
/// print(config.resolveUri()); // mongodb://localhost:27017/shop?authSource=admin
/// ```
///
/// ### See Also
/// - `MongoConnectionFactory`
/// - `MongoConnectionPoolFactory`
/// {@endtemplate}
@ConfigurationProperty(prefix: MongoConnectionConfig.PREFIX)
final class MongoConnectionConfig with EqualsAndHashCode {
  /// {@template jetleaf_mongo_driver_connection_config_class}
  /// Reflective [Class] handle for [MongoConnectionConfig].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor. It carries
  /// [PackageNames.DATA] so the pod and reflection registries can look the
  /// type up by name without importing this file.
  /// {@endtemplate}
  static final Class<MongoConnectionConfig> CLASS = Class<MongoConnectionConfig>(null, PackageNames.DATA);

  /// {@template jetleaf_mongo_driver_connection_config_prefix}
  /// Configuration prefix, `jetleaf.data.mongo`.
  ///
  /// Every bindable field is `jetleaf.data.mongo.<kebab-case field name>`, for
  /// example [uri] is `jetleaf.data.mongo.uri` and [databaseName] is
  /// `jetleaf.data.mongo.database-name`. It is also the value of the
  /// [ConfigurationProperty] annotation.
  /// {@endtemplate}
  static const String PREFIX = 'jetleaf.data.mongo';

  /// {@template jetleaf_mongo_driver_connection_config_uri}
  /// The base MongoDB connection string given to the constructor.
  ///
  /// It may include credentials, one or more hosts, a database path and query
  /// options. [resolveUri] starts from it and applies the overrides, while
  /// [getUri] returns it unchanged.
  /// {@endtemplate}
  final String uri;

  /// {@template jetleaf_mongo_driver_connection_config_database_name}
  /// Optional database override, or `null` when the URI's own path is used.
  ///
  /// When set, [resolveUri] replaces the database path of the URI with it.
  /// Empty or blank values are normalized to `null`.
  /// {@endtemplate}
  final String? databaseName;

  /// {@template jetleaf_mongo_driver_connection_config_pool_size}
  /// Maximum number of connections a pool built from this configuration may
  /// open.
  ///
  /// It is read by `MongoConnectionFactory.getMaxConnections` and used as the
  /// default `PoolConfiguration.maxConnections` by
  /// `MongoConnectionPoolFactory`.
  /// {@endtemplate}
  final int poolSize;

  /// {@template jetleaf_mongo_driver_connection_config_connect_timeout}
  /// Maximum time a connect attempt or a pool checkout may wait.
  ///
  /// The driver itself does not enforce it while opening a socket; it is
  /// forwarded to the pool as `PoolConfiguration.connectionTimeout`, which
  /// bounds how long a caller waits for a lease.
  /// {@endtemplate}
  final Duration connectTimeout;

  /// {@template jetleaf_mongo_driver_connection_config_auth_source}
  /// Optional authentication database, or `null` to use the server default.
  ///
  /// When set, [resolveUri] writes it as the `authSource` query parameter,
  /// replacing an existing value. Empty or blank values are normalized to
  /// `null`.
  /// {@endtemplate}
  final String? authSource;

  /// {@template jetleaf_mongo_driver_connection_config_constructor}
  /// Creates a MongoDB connection configuration.
  ///
  /// ### Parameters
  /// - [uri]: the base connection string. It must start with `mongodb://` or
  ///   `mongodb+srv://`; surrounding whitespace is trimmed.
  /// - [databaseName]: optional database override; blank becomes `null`.
  /// - [poolSize]: maximum connections in a pool. Defaults to `10`.
  /// - [connectTimeout]: maximum connect or checkout wait. Defaults to
  ///   `30s`.
  /// - [authSource]: optional authentication database; blank becomes `null`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [uri] is empty or does not use a MongoDB
  /// scheme, when [databaseName] contains `/`, when [poolSize] is not
  /// positive, or when [connectTimeout] is not positive.
  /// {@endtemplate}
  MongoConnectionConfig({
    required String uri,
    String? databaseName,
    this.poolSize = 10,
    this.connectTimeout = const Duration(seconds: 30),
    String? authSource,
  })  : uri = uri.trim(),
        databaseName = _trimToNull(databaseName),
        authSource = _trimToNull(authSource) {
    if (this.uri.isEmpty) {
      throw IllegalArgumentException('MongoDB URI must not be empty');
    }
    if (!this.uri.startsWith('mongodb://') && !this.uri.startsWith('mongodb+srv://')) {
      throw IllegalArgumentException('MongoDB URI must start with "mongodb://" or "mongodb+srv://": ${this.uri}');
    }
    if (this.databaseName != null && this.databaseName!.contains('/')) {
      throw IllegalArgumentException('MongoDB database name must not contain "/": ${this.databaseName}');
    }
    if (poolSize <= 0) {
      throw IllegalArgumentException('MongoDB pool size must be positive: $poolSize');
    }
    if (connectTimeout <= Duration.zero) {
      throw IllegalArgumentException('MongoDB connect timeout must be positive: $connectTimeout');
    }
  }

  /// {@template jetleaf_mongo_driver_connection_config_trim_to_null}
  /// Trims an optional string and maps blank input to `null`.
  ///
  /// Used for [getDatabaseName] and [getAuthSource] so an empty environment
  /// variable behaves like an absent one, including for equality.
  /// {@endtemplate}
  static String? _trimToNull(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// {@template jetleaf_mongo_driver_connection_config_get_uri}
  /// Returns the base connection string, unchanged.
  ///
  /// Use [resolveUri] when the database and authentication overrides should be
  /// applied.
  /// {@endtemplate}
  String getUri() => uri;

  /// {@template jetleaf_mongo_driver_connection_config_get_database_name}
  /// Returns the database override, or `null` when the URI path is used.
  /// {@endtemplate}
  String? getDatabaseName() => databaseName;

  /// {@template jetleaf_mongo_driver_connection_config_get_pool_size}
  /// Returns the maximum number of connections a pool may open.
  /// {@endtemplate}
  int getPoolSize() => poolSize;

  /// {@template jetleaf_mongo_driver_connection_config_get_connect_timeout}
  /// Returns the maximum connect or pool-checkout wait.
  /// {@endtemplate}
  Duration getConnectTimeout() => connectTimeout;

  /// {@template jetleaf_mongo_driver_connection_config_get_auth_source}
  /// Returns the authentication database, or `null` for the server default.
  /// {@endtemplate}
  String? getAuthSource() => authSource;

  /// {@template jetleaf_mongo_driver_connection_config_resolve_uri}
  /// Builds the effective connection string passed to `mongo_dart`.
  ///
  /// The URI is edited as text rather than parsed with `Uri.parse`, because
  /// MongoDB replica-set URIs list several comma-separated hosts and Dart's
  /// URI parser rejects them. When [getDatabaseName] is set it replaces the
  /// path that follows the authority; when [getAuthSource] is set it is
  /// written as the `authSource` query parameter, replacing an existing value
  /// and preserving every other parameter. Without overrides the original
  /// string is returned.
  ///
  /// ### Returns
  /// A connection string acceptable to `Db.create`.
  ///
  /// ### Example
  /// ```dart
  /// final config = MongoConnectionConfig(
  ///   uri: 'mongodb://h1:27017,h2:27017/db?retryWrites=true',
  ///   databaseName: 'shop',
  ///   authSource: 'admin',
  /// );
  /// print(config.resolveUri());
  /// // mongodb://h1:27017,h2:27017/shop?retryWrites=true&authSource=admin
  /// ```
  /// {@endtemplate}
  String resolveUri() {
    var base = uri;
    var query = '';

    final queryIndex = base.indexOf('?');
    if (queryIndex >= 0) {
      query = base.substring(queryIndex + 1);
      base = base.substring(0, queryIndex);
    }

    final databaseOverride = databaseName;
    if (databaseOverride != null) {
      final schemeIndex = base.indexOf('://');
      final authorityStart = schemeIndex < 0 ? 0 : schemeIndex + 3;
      final pathIndex = base.indexOf('/', authorityStart);
      final authority = pathIndex < 0 ? base : base.substring(0, pathIndex);
      base = '$authority/$databaseOverride';
    }

    final authSourceOverride = authSource;
    if (authSourceOverride != null) {
      final pairs = query.isEmpty ? <String>[] : query.split('&');
      final encodedKey = Uri.encodeQueryComponent('authSource');
      final encodedValue = Uri.encodeQueryComponent(authSourceOverride);
      var replaced = false;

      for (var index = 0; index < pairs.length; index++) {
        final pair = pairs[index];
        final separator = pair.indexOf('=');
        final key = separator < 0 ? pair : pair.substring(0, separator);
        if (Uri.decodeQueryComponent(key) == 'authSource') {
          pairs[index] = '$encodedKey=$encodedValue';
          replaced = true;
          break;
        }
      }

      if (!replaced) {
        pairs.add('$encodedKey=$encodedValue');
      }
      query = pairs.join('&');
    }

    return query.isEmpty ? base : '$base?$query';
  }

  /// {@template jetleaf_mongo_driver_connection_config_copy_with}
  /// Returns a copy with the supplied settings replaced.
  ///
  /// A `null` argument keeps the current value, so one setting can be changed
  /// without repeating the others. Because `null` means "keep", the optional
  /// database name and auth source cannot be cleared with this method;
  /// construct a new configuration for that.
  ///
  /// ### Returns
  /// A new instance; the receiver is unchanged.
  /// {@endtemplate}
  MongoConnectionConfig copyWith({
    String? uri,
    String? databaseName,
    int? poolSize,
    Duration? connectTimeout,
    String? authSource,
  }) => MongoConnectionConfig(
    uri: uri ?? this.uri,
    databaseName: databaseName ?? this.databaseName,
    poolSize: poolSize ?? this.poolSize,
    connectTimeout: connectTimeout ?? this.connectTimeout,
    authSource: authSource ?? this.authSource,
  );

  @override
  List<Object?> equalizedProperties() => [
    uri,
    databaseName,
    poolSize,
    connectTimeout,
    authSource,
  ];
}
