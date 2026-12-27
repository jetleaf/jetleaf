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

/// {@template jetleaf_sqlite_connection_config}
/// Immutable description of how a SQLite connection is opened and pooled.
///
/// One instance carries everything a [`SqliteDatabaseClient`] and a
/// `SqliteConnectionFactory` need: the database location, whether it is
/// read-only, whether foreign-key enforcement is on, how long a lock waits,
/// and how large a pool over the database may grow. It is a value object, so
/// two configurations with the same settings are equal and can be used as pod
/// keys or cache keys.
///
/// A path of [`inMemoryPath`] selects a private in-memory database. Because
/// every call to `sqlite3.openInMemory` creates a *separate* database, the
/// default for an in-memory configuration is to share a single physical
/// connection ([shouldReuseInMemoryConnection]) unless you explicitly opt out.
///
/// ### Usage Example
/// ```dart
/// // A private in-memory database for tests.
/// final memory = SqliteConnectionConfig.inMemory();
///
/// // A file-backed database with foreign keys and a 2 second lock wait.
/// final file = SqliteConnectionConfig.file(
///   '/tmp/app.sqlite',
///   busyTimeout: const Duration(seconds: 2),
///   maxConnections: 8,
/// );
/// ```
///
/// ### Contract and invariants
/// - Instances are immutable and compare by every field through
///   [EqualsAndHashCode].
/// - A path is never blank and a pool size is always positive.
/// - [`minIdle`] never exceeds [`maxConnections`].
///
/// ### See Also
/// - `SqliteDatabaseClient`
/// - `SqliteConnectionFactory`
/// - `SqliteConnectionPoolFactory`
/// {@endtemplate}
final class SqliteConnectionConfig with EqualsAndHashCode {
  /// {@template jetleaf_sqlite_connection_config_class}
  /// Reflective [Class] handle for [SqliteConnectionConfig].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor; the pod and reflection
  /// registries use it to look the type up by name at runtime. It carries no
  /// instance and is scoped to [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<SqliteConnectionConfig> CLASS = Class<SqliteConnectionConfig>(null, PackageNames.DATA);

  /// {@template jetleaf_sqlite_connection_config_in_memory_path}
  /// The special path that selects a private in-memory database, `:memory:`.
  ///
  /// It is the default path of the constructor and the value [isInMemory]
  /// checks for.
  /// {@endtemplate}
  static const String inMemoryPath = ':memory:';

  /// {@template jetleaf_sqlite_connection_config_path}
  /// Database location: a filesystem path or [inMemoryPath].
  ///
  /// Read through [getPath]. It is passed to `sqlite3.open` for files and
  /// ignored in favour of `sqlite3.openInMemory` when it is [inMemoryPath].
  /// {@endtemplate}
  final String _path;

  /// {@template jetleaf_sqlite_connection_config_read_only}
  /// Whether the connection is opened read-only.
  ///
  /// A file database is opened with `OpenMode.readOnly`, which makes SQLite
  /// itself reject writes. Read through [isReadOnly].
  /// {@endtemplate}
  final bool _readOnly;

  /// {@template jetleaf_sqlite_connection_config_foreign_keys}
  /// Whether `PRAGMA foreign_keys` is enabled on every connection.
  ///
  /// SQLite disables foreign-key enforcement by default; a data driver almost
  /// always wants it on. Read through [isForeignKeysEnabled].
  /// {@endtemplate}
  final bool _foreignKeys;

  /// {@template jetleaf_sqlite_connection_config_busy_timeout}
  /// How long SQLite waits for a locked database before failing.
  ///
  /// Applied as `PRAGMA busy_timeout = <milliseconds>`. A zero duration means
  /// "fail immediately". Read through [getBusyTimeout].
  /// {@endtemplate}
  final Duration _busyTimeout;

  /// {@template jetleaf_sqlite_connection_config_max_connections}
  /// Upper bound on physical connections when the database is pooled.
  ///
  /// Read through [getMaxConnections] and handed to `PoolConfiguration` by
  /// the pool factory. For a shared in-memory database the effective value is
  /// clamped to one because a single handle backs every lease.
  /// {@endtemplate}
  final int _maxConnections;

  /// {@template jetleaf_sqlite_connection_config_min_idle}
  /// Number of idle connections a pool over this database keeps warm.
  ///
  /// Read through [getMinIdle]; must not exceed [getMaxConnections].
  /// {@endtemplate}
  final int _minIdle;

  /// {@template jetleaf_sqlite_connection_config_reuse_in_memory}
  /// Whether an in-memory database is served by one shared connection.
  ///
  /// Defaults to `true`. Turning it off makes every checkout open a fresh
  /// `:memory:` database, which is almost never what you want because the
  /// databases do not see each other's data. Read through
  /// [shouldReuseInMemoryConnection].
  /// {@endtemplate}
  final bool _reuseInMemoryConnection;

  /// {@template jetleaf_sqlite_connection_config_constructor}
  /// Creates a configuration, validating every field eagerly.
  ///
  /// ### Parameters
  /// - [path]: the database file or [inMemoryPath]. Defaults to
  ///   [inMemoryPath].
  /// - [readOnly]: open the database read-only. Defaults to `false`.
  /// - [foreignKeys]: enable foreign-key enforcement. Defaults to `true`.
  /// - [busyTimeout]: lock wait before failing. Defaults to five seconds.
  /// - [maxConnections]: pool ceiling. Defaults to `4`.
  /// - [minIdle]: warm idle connections. Defaults to `0`.
  /// - [reuseInMemoryConnection]: share one handle for an in-memory database.
  ///   Defaults to `true`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [path] is blank, [busyTimeout] is
  /// negative, [maxConnections] is not positive, [minIdle] is negative or
  /// greater than [maxConnections].
  ///
  /// ### See Also
  /// - [SqliteConnectionConfig.inMemory]
  /// - [SqliteConnectionConfig.file]
  /// {@endtemplate}
  SqliteConnectionConfig({
    String path = inMemoryPath,
    bool readOnly = false,
    bool foreignKeys = true,
    Duration busyTimeout = const Duration(seconds: 5),
    int maxConnections = 4,
    int minIdle = 0,
    bool reuseInMemoryConnection = true,
  })  : _path = _validatePath(path),
        _readOnly = readOnly,
        _foreignKeys = foreignKeys,
        _busyTimeout = _validateBusyTimeout(busyTimeout),
        _maxConnections = _validateMaxConnections(maxConnections),
        _minIdle = _validateMinIdle(minIdle, maxConnections),
        _reuseInMemoryConnection = reuseInMemoryConnection;

  /// {@template jetleaf_sqlite_connection_config_in_memory_factory}
  /// Creates a configuration for a private in-memory database.
  ///
  /// The database lives only as long as its connection, so the defaults suit
  /// tests and short-lived work: one shared connection, no warm idle ones.
  ///
  /// ### Parameters
  /// - [readOnly], [foreignKeys], [busyTimeout], [maxConnections], [minIdle],
  ///   [reuseInMemoryConnection]: forwarded to the main constructor.
  ///
  /// ### Returns
  /// A configuration whose path is [inMemoryPath].
  ///
  /// ### See Also
  /// - [SqliteConnectionConfig.file]
  /// {@endtemplate}
  factory SqliteConnectionConfig.inMemory({
    bool readOnly = false,
    bool foreignKeys = true,
    Duration busyTimeout = const Duration(seconds: 5),
    int maxConnections = 1,
    int minIdle = 0,
    bool reuseInMemoryConnection = true,
  }) => SqliteConnectionConfig(
    path: inMemoryPath,
    readOnly: readOnly,
    foreignKeys: foreignKeys,
    busyTimeout: busyTimeout,
    maxConnections: maxConnections,
    minIdle: minIdle,
    reuseInMemoryConnection: reuseInMemoryConnection,
  );

  /// {@template jetleaf_sqlite_connection_config_file_factory}
  /// Creates a configuration for a file-backed database.
  ///
  /// Unlike the in-memory factory, separate checkouts open independent handles
  /// onto the same file, so pooling is meaningful and [maxConnections]
  /// defaults to `4`.
  ///
  /// ### Parameters
  /// - [path]: the database file; it is created when missing unless
  ///   [readOnly] is set.
  /// - [readOnly], [foreignKeys], [busyTimeout], [maxConnections], [minIdle],
  ///   [reuseInMemoryConnection]: forwarded to the main constructor.
  ///
  /// ### Returns
  /// A file-backed configuration.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [path] is blank or the numeric limits are
  /// invalid.
  ///
  /// ### See Also
  /// - [SqliteConnectionConfig.inMemory]
  /// {@endtemplate}
  factory SqliteConnectionConfig.file(
    String path, {
    bool readOnly = false,
    bool foreignKeys = true,
    Duration busyTimeout = const Duration(seconds: 5),
    int maxConnections = 4,
    int minIdle = 0,
    bool reuseInMemoryConnection = true,
  }) => SqliteConnectionConfig(
    path: path,
    readOnly: readOnly,
    foreignKeys: foreignKeys,
    busyTimeout: busyTimeout,
    maxConnections: maxConnections,
    minIdle: minIdle,
    reuseInMemoryConnection: reuseInMemoryConnection,
  );

  /// {@template jetleaf_sqlite_connection_config_get_path}
  /// Returns the configured database location.
  ///
  /// It is either a filesystem path or [inMemoryPath]; use [isInMemory] to
  /// tell them apart instead of comparing strings yourself.
  /// {@endtemplate}
  String getPath() => _path;

  /// {@template jetleaf_sqlite_connection_config_is_in_memory}
  /// Reports whether this configuration targets an in-memory database.
  ///
  /// ### Returns
  /// `true` when [getPath] equals [inMemoryPath].
  /// {@endtemplate}
  bool isInMemory() => _path == inMemoryPath;

  /// {@template jetleaf_sqlite_connection_config_is_read_only}
  /// Reports whether the database is opened read-only.
  ///
  /// ### Returns
  /// The configured read-only flag.
  /// {@endtemplate}
  bool isReadOnly() => _readOnly;

  /// {@template jetleaf_sqlite_connection_config_is_foreign_keys_enabled}
  /// Reports whether foreign-key enforcement is enabled.
  ///
  /// ### Returns
  /// The configured foreign-key flag.
  /// {@endtemplate}
  bool isForeignKeysEnabled() => _foreignKeys;

  /// {@template jetleaf_sqlite_connection_config_get_busy_timeout}
  /// Returns the lock wait applied as `PRAGMA busy_timeout`.
  ///
  /// ### Returns
  /// A non-negative duration; zero means fail immediately on a locked
  /// database.
  /// {@endtemplate}
  Duration getBusyTimeout() => _busyTimeout;

  /// {@template jetleaf_sqlite_connection_config_get_max_connections}
  /// Returns the configured pool ceiling.
  ///
  /// ### Returns
  /// A positive connection count.
  /// {@endtemplate}
  int getMaxConnections() => _maxConnections;

  /// {@template jetleaf_sqlite_connection_config_get_min_idle}
  /// Returns the configured number of warm idle connections.
  ///
  /// ### Returns
  /// A value between `0` and [getMaxConnections].
  /// {@endtemplate}
  int getMinIdle() => _minIdle;

  /// {@template jetleaf_sqlite_connection_config_should_reuse_in_memory}
  /// Reports whether an in-memory database is served by one shared handle.
  ///
  /// ### Returns
  /// The configured reuse flag; it only matters when [isInMemory] is `true`.
  /// {@endtemplate}
  bool shouldReuseInMemoryConnection() => _reuseInMemoryConnection;

  /// {@template jetleaf_sqlite_connection_config_copy_with}
  /// Returns a copy with selected fields replaced.
  ///
  /// Every parameter is optional and `null` keeps the current value, so one
  /// setting can be changed without restating the rest. The receiver is left
  /// untouched.
  ///
  /// ### Parameters
  /// - [path], [readOnly], [foreignKeys], [busyTimeout], [maxConnections],
  ///   [minIdle], [reuseInMemoryConnection]: replacement values; `null` keeps
  ///   the existing one.
  ///
  /// ### Returns
  /// A new validated configuration.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when the resulting combination is invalid,
  /// for example a [minIdle] larger than the new [maxConnections].
  /// {@endtemplate}
  SqliteConnectionConfig copyWith({
    String? path,
    bool? readOnly,
    bool? foreignKeys,
    Duration? busyTimeout,
    int? maxConnections,
    int? minIdle,
    bool? reuseInMemoryConnection,
  }) => SqliteConnectionConfig(
    path: path ?? _path,
    readOnly: readOnly ?? _readOnly,
    foreignKeys: foreignKeys ?? _foreignKeys,
    busyTimeout: busyTimeout ?? _busyTimeout,
    maxConnections: maxConnections ?? _maxConnections,
    minIdle: minIdle ?? _minIdle,
    reuseInMemoryConnection: reuseInMemoryConnection ?? _reuseInMemoryConnection,
  );

  @override
  List<Object?> equalizedProperties() => [
    _path,
    _readOnly,
    _foreignKeys,
    _busyTimeout,
    _maxConnections,
    _minIdle,
    _reuseInMemoryConnection,
  ];

  /// {@template jetleaf_sqlite_connection_config_validate_path}
  /// Validates and trims a database path.
  ///
  /// ### Parameters
  /// - [path]: the candidate path.
  ///
  /// ### Returns
  /// The trimmed path.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [path] is blank.
  /// {@endtemplate}
  static String _validatePath(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      throw IllegalArgumentException('SQLite database path must not be empty');
    }
    return trimmed;
  }

  /// {@template jetleaf_sqlite_connection_config_validate_busy_timeout}
  /// Validates a busy timeout.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [timeout] is negative.
  /// {@endtemplate}
  static Duration _validateBusyTimeout(Duration timeout) {
    if (timeout.isNegative) {
      throw IllegalArgumentException('SQLite busy timeout must not be negative: $timeout');
    }
    return timeout;
  }

  /// {@template jetleaf_sqlite_connection_config_validate_max_connections}
  /// Validates a pool ceiling.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [maxConnections] is not positive.
  /// {@endtemplate}
  static int _validateMaxConnections(int maxConnections) {
    if (maxConnections <= 0) {
      throw IllegalArgumentException('SQLite max connections must be positive: $maxConnections');
    }
    return maxConnections;
  }

  /// {@template jetleaf_sqlite_connection_config_validate_min_idle}
  /// Validates a warm-idle count against the pool ceiling.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [minIdle] is negative or exceeds
  /// [maxConnections].
  /// {@endtemplate}
  static int _validateMinIdle(int minIdle, int maxConnections) {
    if (minIdle < 0) {
      throw IllegalArgumentException('SQLite min idle must not be negative: $minIdle');
    }
    if (minIdle > maxConnections) {
      throw IllegalArgumentException('SQLite min idle ($minIdle) must not exceed max connections ($maxConnections)');
    }
    return minIdle;
  }
}
