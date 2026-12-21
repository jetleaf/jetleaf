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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tenant_context}
/// Zone-scoped holder for the **ambient tenant identifier**.
///
/// Multi-tenant code needs to know which tenant a unit of work belongs to
/// without threading that value through every method signature. The holder
/// binds the tenant to Dart's [Zone] hierarchy under a private [Symbol], so
/// concurrent requests in the same isolate stay isolated and the value is
/// visible to every `Future` continuation created inside the zone.
///
/// It mirrors `ZoneTransactionHolder`: a namespace of static helpers, not an
/// object you instantiate.
///
/// ### Contract and invariants
/// - [getCurrent] returns the nearest tenant bound in the current zone chain,
///   or `null`.
/// - [run] and [runSync] always fork a zone, even for a `null` tenant; a `null`
///   binding deliberately shadows an outer tenant.
/// - [requireCurrent] throws [IllegalStateException] instead of returning
///   `null`.
///
/// ### Example
/// ```dart
/// await TenantContext.run('acme', () async {
///   print(TenantContext.getCurrent()); // acme
/// });
/// ```
///
/// ### See Also
/// - [TenantResolver]
/// - `TenantAwareDatabaseClient`
/// {@endtemplate}
final class TenantContext {
  /// {@template jetleaf_tenant_context_class}
  /// Reflective [Class] handle for [TenantContext].
  /// {@endtemplate}
  static final Class<TenantContext> CLASS = Class<TenantContext>(null, PackageNames.DATA);

  /// {@template jetleaf_tenant_context_tenant_key}
  /// Zone-value key under which the tenant identifier is stored.
  ///
  /// A private [Symbol] prevents collisions with unrelated zone values and
  /// cannot be forged by name from outside this library.
  /// {@endtemplate}
  static const Symbol _tenantKey = #jetleaf_tenant;

  /// {@template jetleaf_tenant_context_constructor}
  /// Prevents instantiation; all functionality is static.
  ///
  /// The holder is a namespace for zone helpers, so there is no public factory
  /// and no instance state. Subclassing is impossible because the class is
  /// `final`.
  /// {@endtemplate}
  const TenantContext._();

  /// {@template jetleaf_tenant_context_get_current}
  /// Returns the tenant bound to the current zone, or `null`.
  ///
  /// ### Returns
  /// The nearest tenant identifier in the zone chain.
  /// {@endtemplate}
  static String? getCurrent() => Zone.current[_tenantKey] as String?;

  /// {@template jetleaf_tenant_context_require_current}
  /// Returns the current tenant, or throws when none is bound.
  ///
  /// Use it in code that cannot meaningfully run without a tenant, such as a
  /// tenant-scoped repository call.
  ///
  /// ### Returns
  /// The current tenant identifier.
  ///
  /// ### Throws
  /// [IllegalStateException] when [getCurrent] is `null`.
  /// {@endtemplate}
  static String requireCurrent() {
    final tenant = getCurrent();
    if (tenant == null) {
      throw IllegalStateException('No tenant is bound to the current zone');
    }
    return tenant;
  }

  /// {@template jetleaf_tenant_context_has_tenant}
  /// Returns `true` when a tenant is bound to the current zone.
  ///
  /// Equivalent to `getCurrent() != null`; a zone that deliberately bound
  /// `null` counts as having no tenant.
  ///
  /// ### Returns
  /// `true` when [getCurrent] is non-`null`.
  /// {@endtemplate}
  static bool hasTenant() => getCurrent() != null;

  /// {@template jetleaf_tenant_context_run}
  /// Runs [body] in a forked zone bound to [tenantId].
  ///
  /// Passing `null` binds `null`, hiding any outer tenant for the duration of
  /// [body].
  ///
  /// ### Parameters
  /// - [tenantId]: the tenant to expose, or `null` to shadow.
  /// - [body]: asynchronous work to run inside the zone.
  ///
  /// ### Returns
  /// A future completing with [body]'s result or error.
  /// {@endtemplate}
  static Future<T> run<T>(String? tenantId, Future<T> Function() body) =>
      Zone.current.fork(zoneValues: {_tenantKey: tenantId}).run(body);

  /// {@template jetleaf_tenant_context_run_sync}
  /// Synchronous variant of [run].
  ///
  /// ### Parameters
  /// - [tenantId]: the tenant to expose, or `null` to shadow.
  /// - [body]: synchronous work to run inside the zone.
  ///
  /// ### Returns
  /// Whatever [body] returns.
  /// {@endtemplate}
  static T runSync<T>(String? tenantId, T Function() body) =>
      Zone.current.fork(zoneValues: {_tenantKey: tenantId}).run(body);
}
