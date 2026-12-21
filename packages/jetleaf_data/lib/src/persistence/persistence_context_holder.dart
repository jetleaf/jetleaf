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

import './context/persistence_context.dart';

/// {@template jetleaf_persistence_context_holder}
/// Zone-scoped holder for the active [PersistenceContext].
///
/// Bind a context with [run] so every repository call in the zone shares the
/// same identity map, entity states and pending work. A zone value is used
/// instead of a global so concurrent requests, each in its own zone, never see
/// each other's unit of work.
///
/// ### Behavior
/// - [getCurrent] reads the context bound to the current zone, or `null` when
///   none is bound.
/// - [run] and [runSync] fork a child zone, bind the context for its whole
///   lifetime and restore the previous value when it returns.
///
/// ### Example
/// ```dart
/// await PersistenceContextHolder.run(context, () async {
///   await userRepository.save(user);
/// });
/// ```
///
/// ### See Also
/// - [UnitOfWork]
/// {@endtemplate}
final class PersistenceContextHolder {
  /// {@template jetleaf_persistence_context_holder_class}
  /// Reflective [Class] descriptor for [PersistenceContextHolder].
  ///
  /// A `Class` handle pairs a runtime type with the package that owns it so
  /// framework code can compare and look up types without `dart:mirrors`.
  ///
  /// ### Notes
  /// The field is a shared singleton; [PackageNames.DATA] marks the type as
  /// part of `jetleaf_data`.
  /// {@endtemplate}
  static final Class<PersistenceContextHolder> CLASS = Class<PersistenceContextHolder>(null, PackageNames.DATA);

  /// {@template jetleaf_persistence_context_holder_key}
  /// Zone-value key under which the active context is stored.
  ///
  /// A private `Symbol` is used so no other code can accidentally read or
  /// overwrite the binding. [getCurrent], [run] and [runSync] are the only
  /// readers and writers.
  /// {@endtemplate}
  static const Symbol _key = #jetleaf_persistence_context;

  /// {@template jetleaf_persistence_context_holder_constructor}
  /// Prevents instantiation of the holder.
  ///
  /// Every member is static, so an instance would carry no state. The private
  /// constructor stops callers from creating one.
  /// {@endtemplate}
  const PersistenceContextHolder._();

  /// {@template jetleaf_persistence_context_holder_get_current}
  /// Returns the context bound to the current zone, if any.
  ///
  /// Call it inside a repository or service that was invoked from [run] to
  /// reach the ambient unit of work. The cast is safe because only [run] and
  /// [runSync] write the zone value, and they always write a
  /// [ConfigurablePersistenceContext].
  ///
  /// ### Returns
  /// The bound context, or `null` when the current zone has none.
  ///
  /// ### See Also
  /// - [hasActiveContext]
  /// {@endtemplate}
  static ConfigurablePersistenceContext? getCurrent() =>
      Zone.current[_key] as ConfigurablePersistenceContext?;

  /// {@template jetleaf_persistence_context_holder_has_active_context}
  /// Returns `true` when a context is bound to the current zone.
  ///
  /// Shorthand for checking [getCurrent] against `null`; use it when you only
  /// need to know whether a unit of work is active.
  ///
  /// ### Returns
  /// `true` when [getCurrent] is non-`null`, otherwise `false`.
  /// {@endtemplate}
  static bool hasActiveContext() => getCurrent() != null;

  /// {@template jetleaf_persistence_context_holder_run}
  /// Runs [body] in a child zone bound to [context].
  ///
  /// The binding lasts for the duration of [body]. Any asynchronous work it
  /// starts inherits the zone, so repository calls made after an `await` still
  /// resolve the same context. Nested calls restore the outer binding when the
  /// inner zone completes.
  ///
  /// ### Parameters
  /// - [context]: the unit of work to bind.
  /// - [body]: the asynchronous work to run; it receives no arguments and
  ///   reads the context through [getCurrent].
  ///
  /// ### Returns
  /// A future that completes with [body]'s result, or with its error.
  ///
  /// ### Example
  /// ```dart
  /// final user = await PersistenceContextHolder.run(
  ///   context,
  ///   () => userRepository.findById('1'),
  /// );
  /// ```
  ///
  /// ### See Also
  /// - [runSync]
  /// {@endtemplate}
  static Future<T> run<T>(ConfigurablePersistenceContext context, Future<T> Function() body) =>
      Zone.current.fork(zoneValues: {_key: context}).run(body);

  /// {@template jetleaf_persistence_context_holder_run_sync}
  /// Synchronous variant of [run].
  ///
  /// Binds [context] for the duration of [body] and returns its value directly.
  /// Use it for synchronous repository work; asynchronous work started inside
  /// still inherits the zone, but its errors escape the binding.
  ///
  /// ### Parameters
  /// - [context]: the unit of work to bind.
  /// - [body]: the synchronous work to run.
  ///
  /// ### Returns
  /// The value returned by [body].
  ///
  /// ### See Also
  /// - [run]
  /// {@endtemplate}
  static T runSync<T>(ConfigurablePersistenceContext context, T Function() body) =>
      Zone.current.fork(zoneValues: {_key: context}).run(body);
}
