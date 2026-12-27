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

import 'dart:async';

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';

import '../../../annotation.dart';
import '../../event/repository_event.dart';
import '../definition/repository_method_definition.dart';
import '../zone/zone_repository_invocation_holder.dart';

/// {@template jetleaf_repository_method_interceptor}
/// Intercepts repository method executions.
///
/// It applies to classes annotated with [Repository] and contributes two
/// things around a call:
/// - before execution, it publishes [InterceptedRepositoryMethodEvent] on the
///   application event bus;
/// - around execution, it binds the [MethodInvocation] into
///   [ZoneRepositoryInvocationHolder] so `Repository.query()` and the default
///   executor can inspect the reflected method and arguments for derived and
///   `@Query` methods.
///
/// ### Contract and invariants
/// - It must not change the invocation's result; it only observes and binds.
/// - It must be reentrant: a nested repository call gets its own zone binding.
/// - It is abstract; a concrete subclass supplies both lookups.
///
/// ### See Also
/// - [InterceptedRepositoryMethodEvent]
/// - [ZoneRepositoryInvocationHolder]
/// - [RepositoryMethodDefinition]
/// {@endtemplate}
abstract class RepositoryMethodInterceptor implements MethodInterceptor, MethodBeforeInterceptor, AroundMethodInterceptor {
  /// {@template jetleaf_repository_method_interceptor_class}
  /// Reflective class descriptor for [RepositoryMethodInterceptor].
  ///
  /// A [Class] is Jetleaf's mirror-free type handle: it names a type together
  /// with the package it belongs to ([PackageNames.DATA]) so the runtime can
  /// resolve it through the materialized type registry without `dart:mirrors`.
  /// The descriptor is exposed as a static field so code can compare against
  /// `RepositoryMethodInterceptor.CLASS` or use it as a stable key when
  /// registering interceptors.
  /// {@endtemplate}
  static final Class<RepositoryMethodInterceptor> CLASS = Class<RepositoryMethodInterceptor>(null, PackageNames.DATA);

  @override
  bool canIntercept(Method method) => method.getDeclaringClass().hasDirectAnnotation<Repository>();

  @override
  FutureOr<void> beforeInvocation<T>(MethodInvocation<T> invocation) async {
    final definition = getDefinition(invocation.getMethod());
    if (definition == null) {
      return;
    }

    final eventBus = getEventBus();
    await eventBus.onEvent(InterceptedRepositoryMethodEvent(definition, invocation, DateTime.now()));
  }

  @override
  Future<T?> aroundInvocation<T>(MethodInvocation<T> invocation) async {
    return ZoneRepositoryInvocationHolder.runWithInvocation(
      invocation,
      () async => await invocation.proceed(),
    );
  }

  /// {@template jetleaf_repository_method_interceptor_get_definition}
  /// Resolves the [RepositoryMethodDefinition] that describes [method].
  ///
  /// A definition is the metadata of an intercepted repository method: the
  /// reflected [Method], its [RepositoryType] classification and whether it is
  /// an internal framework method. [beforeInvocation] calls this for every
  /// intercepted call and returns early when the result is `null`, so a `null`
  /// here means "this method is not a known repository operation" and no
  /// [InterceptedRepositoryMethodEvent] is published.
  ///
  /// Implementations typically look the method up in a registry keyed by the
  /// declaring class, method name and parameter signature; the abstract
  /// repository context in this package does exactly that.
  ///
  /// ### Parameters
  /// - [method]: the reflected method carried by the intercepted invocation.
  ///
  /// ### Returns
  /// The matching definition, or `null` when the method has not been
  /// registered.
  ///
  /// ### See Also
  /// - [RepositoryMethodDefinition]
  /// - [DataRepositoryMethodDefinition]
  /// - [RepositoryType]
  /// {@endtemplate}
  RepositoryMethodDefinition? getDefinition(Method method);

  /// {@template jetleaf_repository_method_interceptor_get_event_bus}
  /// Returns the [ApplicationEventBus] used to publish repository events.
  ///
  /// [beforeInvocation] awaits `getEventBus().onEvent(...)` to broadcast an
  /// [InterceptedRepositoryMethodEvent] before the intercepted method runs.
  /// That lets listeners (auditing, metrics, tracing) observe repository calls
  /// without altering their result.
  ///
  /// ### Returns
  /// The event bus of the enclosing application context. Implementations
  /// should return the same instance on every call.
  ///
  /// ### See Also
  /// - [ApplicationEventBus]
  /// - [InterceptedRepositoryMethodEvent]
  /// {@endtemplate}
  ApplicationEventBus getEventBus();
}