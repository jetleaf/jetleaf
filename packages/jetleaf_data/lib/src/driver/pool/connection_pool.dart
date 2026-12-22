// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import './connection_factory.dart';

/// {@template jetleaf_pool_configuration}
/// Immutable configuration settings for a [ConnectionPool].
///
/// One instance describes the whole policy of a pool: how many connections it
/// may open, how long a checkout may wait, when idle or old connections are
/// retired, and how connections are validated. The pool reads it on every
/// checkout, so replacing it through [ConfigurableConnectionPool] changes
/// behavior without recreating the pool.
///
/// Values are copied into the instance; [copyWith] returns a modified copy and
/// the original is never mutated. Instances compare by value.
///
/// ### Settings
/// - [getMaxConnections] - maximum concurrent physical connections (default: `10`).
/// - [getMinIdle] - idle connections the pool tries to keep (default: `0`).
/// - [getConnectionTimeout] - maximum wait when checking out from an exhausted
///   pool (default: `30s`).
/// - [getIdleTimeout] - how long a connection may stay idle before eviction
///   (default: `10min`).
/// - [getMaxLifetime] - how long a physical connection may live (default: `30min`).
/// - [getLeakDetectionThreshold] - lease age that triggers a leak warning;
///   `Duration.zero` disables it (default: `Duration.zero`).
/// - [shouldValidateOnCheckout] - whether idle connections are validated before
///   checkout (default: `true`).
/// - [getValidationQuery] - probe query for SQL validation (default: `'SELECT 1'`).
///
/// ### Notes
/// A timeout or lifetime of `Duration.zero` (or less) disables that limit: the
/// pool only applies positive durations.
///
/// ### See Also
/// - [ConnectionPool]
/// - [ConfigurableConnectionPool]
/// {@endtemplate}
final class PoolConfiguration with EqualsAndHashCode {
  /// {@template jetleaf_pool_configuration_class}
  /// Reflective [Class] handle for [PoolConfiguration].
  ///
  /// A [Class] is a materialized type descriptor used by the pod and
  /// reflection registries to look the type up by name at runtime. This handle
  /// has no instance and belongs to the data package.
  /// {@endtemplate}
  static final Class<PoolConfiguration> CLASS = Class<PoolConfiguration>(null, PackageNames.DATA);

  /// {@template jetleaf_pool_configuration_max_connections_field}
  /// Hard ceiling on physical connections the pool may keep open, counting
  /// leased, idle and in-flight connections.
  ///
  /// The pool reserves capacity synchronously before opening a connection, so
  /// concurrent checkouts never exceed it. Read through [getMaxConnections].
  /// {@endtemplate}
  final int _maxConnections;
  /// {@template jetleaf_pool_configuration_min_idle_field}
  /// Number of idle connections the pool tries to keep warm.
  ///
  /// The pool tops up to this value during validation, bounded by
  /// [getMaxConnections]. `0` keeps no connections warm. Read through
  /// [getMinIdle].
  /// {@endtemplate}
  final int _minIdle;
  /// {@template jetleaf_pool_configuration_connection_timeout_field}
  /// Maximum time a caller waits for a lease when the pool is exhausted.
  ///
  /// Once it elapses, the waiter is cancelled and fails with a
  /// connection-acquisition error. Read through [getConnectionTimeout].
  /// {@endtemplate}
  final Duration _connectionTimeout;
  /// {@template jetleaf_pool_configuration_idle_timeout_field}
  /// Maximum time a connection may sit idle before it is evicted.
  ///
  /// Checked against the moment the connection was last returned. A
  /// non-positive value disables idle eviction. Read through [getIdleTimeout].
  /// {@endtemplate}
  final Duration _idleTimeout;
  /// {@template jetleaf_pool_configuration_max_lifetime_field}
  /// Maximum total lifetime of a physical connection, measured from creation.
  ///
  /// A connection older than this is retired even if it is busy when returned.
  /// A non-positive value disables the limit. Read through [getMaxLifetime].
  /// {@endtemplate}
  final Duration _maxLifetime;
  /// {@template jetleaf_pool_configuration_leak_detection_threshold_field}
  /// Lease age after which a checked-out connection is reported as a possible
  /// leak.
  ///
  /// `Duration.zero` (the default) disables detection. Read through
  /// [getLeakDetectionThreshold].
  /// {@endtemplate}
  final Duration _leakDetectionThreshold;
  /// {@template jetleaf_pool_configuration_validate_on_checkout_field}
  /// Whether an idle connection is validated before it is handed out.
  ///
  /// When `true`, the pool probes the connection and discards it on failure
  /// instead of returning a broken lease. Read through
  /// [shouldValidateOnCheckout].
  /// {@endtemplate}
  final bool _validateOnCheckout;
  /// {@template jetleaf_pool_configuration_validation_query_field}
  /// Statement used to probe a connection during validation.
  ///
  /// For SQL clients it is executed as a cheap query; document clients ignore
  /// it. Read through [getValidationQuery].
  /// {@endtemplate}
  final String _validationQuery;

  /// {@template jetleaf_pool_configuration_constructor}
  /// Creates a configuration, taking the pool defaults for every omitted
  /// setting.
  ///
  /// ### Parameters
  /// - [maxConnections]: ceiling on physical connections (default `10`).
  /// - [minIdle]: idle connections to keep warm (default `0`).
  /// - [connectionTimeout]: maximum checkout wait (default `30s`).
  /// - [idleTimeout]: idle eviction age (default `10min`).
  /// - [maxLifetime]: physical connection lifetime (default `30min`).
  /// - [leakDetectionThreshold]: leak warning age; `Duration.zero` disables it
  ///   (default `Duration.zero`).
  /// - [validateOnCheckout]: validate idle connections before checkout
  ///   (default `true`).
  /// - [validationQuery]: probe statement (default `'SELECT 1'`).
  ///
  /// The constructor validates only through asserts: `maxConnections` must be
  /// positive and `minIdle` must be between `0` and `maxConnections`. Because
  /// asserts are debug-only, release builds still accept nonsensical values.
  /// {@endtemplate}
  const PoolConfiguration({
    int maxConnections = 10,
    int minIdle = 0,
    Duration connectionTimeout = const Duration(seconds: 30),
    Duration idleTimeout = const Duration(minutes: 10),
    Duration maxLifetime = const Duration(minutes: 30),
    Duration leakDetectionThreshold = Duration.zero,
    bool validateOnCheckout = true,
    String validationQuery = 'SELECT 1',
  })  : assert(maxConnections > 0, 'maxConnections must be positive'),
        assert(minIdle >= 0, 'minIdle must not be negative'),
        assert(minIdle <= maxConnections, 'minIdle must not exceed maxConnections'),
        _maxConnections = maxConnections,
        _minIdle = minIdle,
        _connectionTimeout = connectionTimeout,
        _idleTimeout = idleTimeout,
        _maxLifetime = maxLifetime,
        _leakDetectionThreshold = leakDetectionThreshold,
        _validateOnCheckout = validateOnCheckout,
        _validationQuery = validationQuery;

  /// {@template jetleaf_pool_configuration_get_max_connections}
  /// Returns the maximum number of physical connections the pool may open.
  ///
  /// It counts every connection the pool holds, leased, idle or being opened,
  /// and is the value the pool checks before reserving capacity. A saved
  /// configuration can be inspected with it without knowing the field layout.
  ///
  /// ### Returns
  /// The configured ceiling; the default is `10`.
  /// {@endtemplate}
  int getMaxConnections() => _maxConnections;

  /// {@template jetleaf_pool_configuration_get_min_idle}
  /// Returns the number of idle connections the pool tries to keep.
  ///
  /// It is a target, not a guarantee: the pool only opens connections for it
  /// during validation and only while below [getMaxConnections].
  ///
  /// ### Returns
  /// The configured floor; the default is `0`.
  /// {@endtemplate}
  int getMinIdle() => _minIdle;

  /// {@template jetleaf_pool_configuration_get_connection_timeout}
  /// Returns the maximum wait duration before a connection checkout times out.
  ///
  /// A caller queued for a lease fails once this elapses, which makes it the
  /// backpressure knob of the pool.
  ///
  /// ### Returns
  /// The configured timeout; the default is `30s`.
  /// {@endtemplate}
  Duration getConnectionTimeout() => _connectionTimeout;

  /// {@template jetleaf_pool_configuration_get_idle_timeout}
  /// Returns how long an idle connection may live before being evicted.
  ///
  /// The age is measured from the last time the connection was returned to
  /// the pool. A non-positive value disables eviction.
  ///
  /// ### Returns
  /// The configured idle timeout; the default is `10min`.
  /// {@endtemplate}
  Duration getIdleTimeout() => _idleTimeout;

  /// {@template jetleaf_pool_configuration_get_max_lifetime}
  /// Returns how long a physical connection may live before being retired.
  ///
  /// The age is measured from creation, so a busy connection is retired as
  /// soon as it is returned, not while it is leased. A non-positive value
  /// disables the limit.
  ///
  /// ### Returns
  /// The configured lifetime; the default is `30min`.
  /// {@endtemplate}
  Duration getMaxLifetime() => _maxLifetime;

  /// {@template jetleaf_pool_configuration_get_leak_detection_threshold}
  /// Returns the lease age after which a connection is reported as leaked
  /// (`Duration.zero` disables detection).
  ///
  /// Detection only logs a warning with the lease's creation stack trace; it
  /// never closes the connection. That makes it a diagnostic aid, not a
  /// reclamation policy.
  ///
  /// ### Returns
  /// The configured threshold; the default is `Duration.zero`.
  /// {@endtemplate}
  Duration getLeakDetectionThreshold() => _leakDetectionThreshold;

  /// {@template jetleaf_pool_configuration_should_validate_on_checkout}
  /// Returns `true` if idle connections are validated prior to checkout.
  ///
  /// With validation on, a broken idle connection is discarded and the pool
  /// continues with the next candidate instead of handing out a failing
  /// lease. It trades a probe query per checkout for reliability.
  ///
  /// ### Returns
  /// The configured flag; the default is `true`.
  /// {@endtemplate}
  bool shouldValidateOnCheckout() => _validateOnCheckout;

  /// {@template jetleaf_pool_configuration_get_validation_query}
  /// Returns the SQL probe query used to validate idle connections.
  ///
  /// It is passed to `DatabaseClient.isValid`, which executes it against SQL
  /// clients and ignores it for document clients.
  ///
  /// ### Returns
  /// The configured statement; the default is `'SELECT 1'`.
  /// {@endtemplate}
  String getValidationQuery() => _validationQuery;

  /// {@template jetleaf_pool_configuration_copy_with}
  /// Returns a new [PoolConfiguration] with updated settings.
  ///
  /// Every parameter is optional and `null` means "keep the current value", so
  /// a single setting can be changed without respecifying the others. The
  /// receiver is left untouched, which is what makes the type safe to share.
  ///
  /// ### Parameters
  /// - [maxConnections], [minIdle], [connectionTimeout], [idleTimeout],
  ///   [maxLifetime], [leakDetectionThreshold], [validateOnCheckout],
  ///   [validationQuery]: the replacement values; `null` keeps the existing
  ///   one.
  ///
  /// ### Returns
  /// A new instance; never the receiver.
  ///
  /// ### Example
  /// ```dart
  /// const base = PoolConfiguration();
  /// final larger = base.copyWith(maxConnections: 20);
  /// print(larger.getMaxConnections()); // 20
  /// print(base.getMaxConnections());   // 10
  /// ```
  /// {@endtemplate}
  PoolConfiguration copyWith({
    int? maxConnections,
    int? minIdle,
    Duration? connectionTimeout,
    Duration? idleTimeout,
    Duration? maxLifetime,
    Duration? leakDetectionThreshold,
    bool? validateOnCheckout,
    String? validationQuery,
  }) => PoolConfiguration(
    maxConnections: maxConnections ?? _maxConnections,
    minIdle: minIdle ?? _minIdle,
    connectionTimeout: connectionTimeout ?? _connectionTimeout,
    idleTimeout: idleTimeout ?? _idleTimeout,
    maxLifetime: maxLifetime ?? _maxLifetime,
    leakDetectionThreshold: leakDetectionThreshold ?? _leakDetectionThreshold,
    validateOnCheckout: validateOnCheckout ?? _validateOnCheckout,
    validationQuery: validationQuery ?? _validationQuery,
  );

  @override
  List<Object?> equalizedProperties() => [
    _maxConnections,
    _minIdle,
    _connectionTimeout,
    _idleTimeout,
    _maxLifetime,
    _leakDetectionThreshold,
    _validateOnCheckout,
    _validationQuery,
  ];
}

/// {@template jetleaf_connection_pool}
/// Contract for a bounded, introspectable database [ConnectionFactory] pool.
///
/// It adds sizing and observability to a factory: how many connections the pool
/// may open, how many are leased or idle, whether it is closed, and a way to
/// validate the idle ones. Callers that only need connections use it as a
/// [ConnectionFactory]; callers that tune or monitor it use the extra methods.
///
/// ### Contract and invariants
/// - [getLiveCount] equals [getActiveCount] plus [getIdleCount]; connections
///   being opened are not counted until they become idle or active.
/// - Under a fixed configuration, [getActiveCount] never exceeds
///   [getMaxConnections]. Lowering the limit at runtime does not close
///   existing leases, so the counts may briefly exceed it afterwards.
/// - After [ConnectionFactory.close], [isClosed] is `true` and checkouts fail.
///
/// ### Example
/// ```dart
/// void inspect(ConnectionPool pool) {
///   print(pool.getMaxConnections());
///   print('${pool.getActiveCount()} active, ${pool.getIdleCount()} idle');
/// }
/// ```
///
/// ### See Also
/// - [ConfigurableConnectionPool]
/// - [PoolConfiguration]
/// - [ConnectionFactory]
/// {@endtemplate}
abstract interface class ConnectionPool implements ConnectionFactory {
  /// {@template jetleaf_connection_pool_class}
  /// Reflective [Class] handle for [ConnectionPool].
  ///
  /// A [Class] is a materialized type descriptor used by the pod and
  /// reflection registries to look the type up by name at runtime. This handle
  /// has no instance and belongs to the data package.
  /// {@endtemplate}
  static final Class<ConnectionPool> CLASS = Class<ConnectionPool>(null, PackageNames.DATA);

  @override
  int getMaxConnections();

  /// {@template jetleaf_connection_pool_get_active_count}
  /// Returns the number of connections currently leased out to callers.
  ///
  /// A connection is active from the moment it is handed to a caller until
  /// its lease is closed. Monitoring it together with [getIdleCount] shows how
  /// close the pool is to [getMaxConnections].
  ///
  /// ### Returns
  /// The count of open leases; `0` for a fresh or fully idle pool.
  /// {@endtemplate}
  int getActiveCount();

  /// {@template jetleaf_connection_pool_get_idle_count}
  /// Returns the number of connections currently sitting idle in the pool.
  ///
  /// Idle connections are open but unleased: they are kept for fast reuse and
  /// are evicted when they exceed the idle timeout or maximum lifetime.
  ///
  /// ### Returns
  /// The count of idle connections; never negative.
  /// {@endtemplate}
  int getIdleCount();

  /// {@template jetleaf_connection_pool_get_live_count}
  /// Returns the total number of live physical connections
  /// (`getActiveCount() + getIdleCount()`).
  ///
  /// Connections that are still being opened are excluded, so the value can
  /// briefly be lower than the capacity actually reserved.
  ///
  /// ### Returns
  /// The sum of active and idle connections.
  /// {@endtemplate}
  int getLiveCount();

  /// {@template jetleaf_connection_pool_is_closed}
  /// Returns `true` if this pool has been closed.
  ///
  /// A closed pool has released its connections and rejects new checkouts;
  /// the flag never returns to `false`.
  ///
  /// ### Returns
  /// The terminal closed state.
  /// {@endtemplate}
  bool isClosed();

  /// {@template jetleaf_connection_pool_validate}
  /// Validates all currently idle connections, discarding any unhealthy ones.
  ///
  /// Each idle connection is probed with [PoolConfiguration.getValidationQuery];
  /// a failed probe retires the connection. Afterwards the pool tries to
  /// restore [PoolConfiguration.getMinIdle] warm connections. Call it
  /// periodically or before a burst of work, not on every checkout.
  ///
  /// ### Returns
  /// `true` if all idle connections passed validation, or `false` if the
  /// pool is closed or at least one broken connection was evicted.
  ///
  /// ### See Also
  /// - [PoolConfiguration.shouldValidateOnCheckout]
  /// {@endtemplate}
  Future<bool> validate();
}

/// {@template jetleaf_configurable_connection_pool}
/// Configurable extension of [ConnectionPool] allowing runtime adjustment of
/// pool sizing, checkout timeouts, and validation behavior.
///
/// The setters mutate the active [PoolConfiguration] of a live pool; they do
/// not reopen connections already in use. Changes apply to subsequent
/// checkouts, so a pool can be retuned under load without being recreated.
///
/// ### See Also
/// - [ConnectionPool]
/// - [PoolConfiguration]
/// {@endtemplate}
abstract interface class ConfigurableConnectionPool implements ConnectionPool {
  /// {@template jetleaf_configurable_connection_pool_class}
  /// Reflective [Class] handle for [ConfigurableConnectionPool].
  ///
  /// A [Class] is a materialized type descriptor used by the pod and
  /// reflection registries to look the type up by name at runtime. This handle
  /// has no instance and belongs to the data package.
  /// {@endtemplate}
  static final Class<ConfigurableConnectionPool> CLASS = Class<ConfigurableConnectionPool>(null, PackageNames.DATA);

  /// {@template jetleaf_configurable_connection_pool_get_configuration}
  /// Returns the active [PoolConfiguration].
  ///
  /// The returned object is an immutable snapshot: changing it has no effect
  /// on the pool. Use the setters, or [setConfiguration], to apply changes.
  ///
  /// ### Returns
  /// The configuration currently used for checkouts and eviction.
  /// {@endtemplate}
  PoolConfiguration getConfiguration();

  /// {@template jetleaf_configurable_connection_pool_set_configuration}
  /// Replaces the active [PoolConfiguration].
  ///
  /// The whole policy is swapped at once, which is useful when applying a
  /// configuration loaded from properties. Existing leases are unaffected;
  /// later checkouts and evictions use the new values.
  ///
  /// ### Parameters
  /// - [configuration]: the complete new policy.
  /// {@endtemplate}
  void setConfiguration(PoolConfiguration configuration);

  /// {@template jetleaf_configurable_connection_pool_set_max_connections}
  /// Sets the maximum number of connections allowed in the pool.
  ///
  /// Lowering the limit does not close connections that are already open; it
  /// only prevents opening new ones until usage drops below the new ceiling.
  ///
  /// ### Parameters
  /// - [maxConnections]: the new ceiling.
  /// {@endtemplate}
  void setMaxConnections(int maxConnections);

  /// {@template jetleaf_configurable_connection_pool_set_connection_timeout}
  /// Sets the maximum duration to wait when checking out a connection.
  ///
  /// It only affects callers that start waiting after the change.
  ///
  /// ### Parameters
  /// - [timeout]: the new checkout timeout.
  /// {@endtemplate}
  void setConnectionTimeout(Duration timeout);

  /// {@template jetleaf_configurable_connection_pool_set_validate_on_checkout}
  /// Sets whether idle connections should be validated before checkout.
  ///
  /// Disabling it removes a probe per checkout at the cost of possibly
  /// handing out a stale connection.
  ///
  /// ### Parameters
  /// - [validateOnCheckout]: `true` to validate, `false` to skip.
  /// {@endtemplate}
  void setValidateOnCheckout(bool validateOnCheckout);
}