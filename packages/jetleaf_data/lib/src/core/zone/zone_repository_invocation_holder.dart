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

import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_zone_repository_invocation_holder}
/// Zone-local holder for the currently intercepted repository
/// [MethodInvocation].
///
/// When a method on a `@Repository`-annotated class is intercepted, its
/// [MethodInvocation] is bound into a child [Zone] by [runWithInvocation].
/// Helper methods on `Repository` (`query`, `queryList`, `queryIterable`) and
/// the default executor then read it back through [getCurrent] to discover the
/// executing method, its annotations and its arguments, and to derive or run
/// the matching query.
///
/// ### Why a Zone
/// A zone value follows asynchronous control flow: it survives `await`, is
/// inherited by nested zones, and disappears when the callback completes. That
/// gives each invocation its own binding without threading it through every
/// call signature.
///
/// ### Contract and invariants
/// - Outside a [runWithInvocation] callback, [getCurrent] returns `null`.
/// - Nested calls shadow rather than overwrite the outer value.
/// - Nothing is stored on the class itself; all state lives in the zone.
///
/// ### See Also
/// - [getCurrent]
/// - [hasActiveInvocation]
/// - [runWithInvocation]
/// {@endtemplate}
final class ZoneRepositoryInvocationHolder {
  /// {@template jetleaf_zone_repository_invocation_holder_class}
  /// Reflective class descriptor for [ZoneRepositoryInvocationHolder].
  ///
  /// A [Class] is Jetleaf's mirror-free type handle: it names a type together
  /// with the package it belongs to ([PackageNames.DATA]) so the runtime can
  /// resolve it through the materialized type registry without `dart:mirrors`.
  /// The descriptor is exposed as a static field so code can compare against
  /// `ZoneRepositoryInvocationHolder.CLASS` or use it as a stable key.
  /// {@endtemplate}
  static final Class<ZoneRepositoryInvocationHolder> CLASS = Class<ZoneRepositoryInvocationHolder>(null, PackageNames.DATA);

  /// {@template jetleaf_zone_repository_invocation_holder_zone_key}
  /// The [Zone] value key under which the active invocation is stored.
  ///
  /// A private [Symbol] is used so no other code can collide with the slot:
  /// [runWithInvocation] writes the invocation under this key in the child
  /// zone and [getCurrent] reads it back from [Zone.current]. Zone values are
  /// inherited by nested zones, so helper methods further down the call stack
  /// still see the same invocation.
  /// {@endtemplate}
  static const Symbol _zoneKey = #jetleaf_zone_repository_invocation;

  /// {@template jetleaf_zone_repository_invocation_holder_constructor}
  /// Prevents instantiation: the holder is a namespace for static helpers.
  ///
  /// All state lives in [Zone] values rather than in an object, so there is
  /// never a reason to create an instance. The private, `const` constructor
  /// keeps the class non-instantiable while allowing it to be `final`.
  /// {@endtemplate}
  const ZoneRepositoryInvocationHolder._();

  /// {@template jetleaf_zone_repository_invocation_holder_get_current}
  /// Returns the [MethodInvocation] bound in the current [Zone].
  ///
  /// Repository executor code calls this to discover which repository method
  /// is executing, then reads its name, annotations and arguments to derive or
  /// run the matching query. Because the lookup goes through [Zone.current],
  /// it only finds an invocation while control is inside a callback started by
  /// [runWithInvocation]; outside one it returns `null`, and callers such as
  /// `DefaultRepositoryExecutor.execute` treat that as "no repository method
  /// to dispatch" and return early.
  ///
  /// ### Returns
  /// The active invocation, or `null` when none is bound in the current zone.
  ///
  /// ### See Also
  /// - [hasActiveInvocation]
  /// - [runWithInvocation]
  /// {@endtemplate}
  static MethodInvocation<dynamic>? getCurrent() => Zone.current[_zoneKey] as MethodInvocation<dynamic>?;

  /// {@template jetleaf_zone_repository_invocation_holder_has_active_invocation}
  /// Whether a repository [MethodInvocation] is active in the current [Zone].
  ///
  /// This is the boolean form of `getCurrent() != null`, for guard clauses
  /// that only need to know whether dispatch is possible and do not need the
  /// invocation itself. It is `true` exactly within the dynamic extent of a
  /// [runWithInvocation] callback, including async continuations scheduled
  /// inside it, and `false` elsewhere.
  ///
  /// ### Returns
  /// `true` when [getCurrent] yields a non-null invocation.
  ///
  /// ### See Also
  /// - [getCurrent]
  /// {@endtemplate}
  static bool hasActiveInvocation() => getCurrent() != null;

  /// {@template jetleaf_zone_repository_invocation_holder_run_with_invocation}
  /// Runs [action] in a child [Zone] where [invocation] is the active
  /// repository method invocation.
  ///
  /// `RepositoryMethodInterceptor.aroundInvocation` calls this to wrap the
  /// actual method execution: the invocation is installed as a zone value,
  /// [action] (which proceeds with the intercepted method) runs inside it, and
  /// any code reached from there can read it back through [getCurrent]. The
  /// binding is scoped to the callback: once [action] completes, the parent
  /// zone and its previous value are restored, so nested or concurrent
  /// invocations do not leak into each other.
  ///
  /// ### Parameters
  /// - [invocation]: the invocation to expose while [action] runs.
  /// - [action]: the work to execute with the invocation bound.
  ///
  /// ### Returns
  /// Whatever [action] returns, including a `Future` when [action] is async;
  /// the zone stays bound until that future completes.
  ///
  /// ### Example
  /// ```dart
  /// final result = await ZoneRepositoryInvocationHolder.runWithInvocation(
  ///   invocation,
  ///   () => invocation.proceed(),
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [getCurrent]
  /// - [hasActiveInvocation]
  /// {@endtemplate}
  static R runWithInvocation<R>(MethodInvocation<dynamic> invocation, R Function() action) {
    return runZoned(action, zoneValues: {_zoneKey: invocation});
  }
}