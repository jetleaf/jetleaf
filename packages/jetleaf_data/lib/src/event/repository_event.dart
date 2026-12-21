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

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';

import '../core/definition/repository_method_definition.dart';

/// {@template jetleaf_repository_event}
/// The base of repository-related application events.
///
/// It extends [ApplicationEvent], so instances flow through Jetleaf's event
/// bus like any other application event, and it fixes the source type to
/// [RepositoryMethodDefinition]: the event always describes which repository it came
/// from.
///
/// ### Contract and invariants
/// - [getSource] returns the repository definition.
/// - The package name is always `PackageNames.DATA`.
/// - The timestamp may be supplied or generated lazily on read.
/// - It is abstract: only concrete subtypes such as
///   [InterceptedRepositoryMethodEvent] are published.
///
/// ### Listening
/// Subscribe to this base type to observe every repository event, or to a
/// subtype for one kind:
/// ```dart
/// @EventListener(EventType<RepositoryEvent>())
/// void onRepositoryEvent(RepositoryEvent event) {
///   print(event.getSource());
/// }
/// ```
///
/// ### See Also
/// - [InterceptedRepositoryMethodEvent]
/// - [RepositoryMethodDefinition]
/// {@endtemplate}
abstract class RepositoryEvent extends ApplicationEvent {
  /// {@template jetleaf_repository_event_class_handle}
  /// Reflective class descriptor for [RepositoryEvent].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<RepositoryEvent> CLASS = Class<RepositoryEvent>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_event_constructor}
  /// Creates a repository event.
  ///
  /// ### Parameters
  /// - [source]: the repository definition that produced the event; it is the
  ///   event source.
  /// - [timestamp]: when it occurred; optional, and generated on read when
  ///   omitted.
  /// {@endtemplate}
  const RepositoryEvent(RepositoryMethodDefinition super.source, super.timestamp);

  @override
  String getPackageName() => PackageNames.DATA;
}

/// {@template jetleaf_intercepted_repository_method_event}
/// Published when a repository method call is intercepted.
///
/// It carries the [MethodInvocation] so a listener can inspect the target, the
/// method and the arguments. The repository method interceptor publishes it
/// before the method executes.
///
/// ### Usage Example
/// ```dart
/// final event = InterceptedRepositoryMethodEvent(myRepoDef, invocation, DateTime.now());
/// final invocation = event.getInvocation();
/// ```
/// {@endtemplate}
@Generic(InterceptedRepositoryMethodEvent)
final class InterceptedRepositoryMethodEvent<T> extends RepositoryEvent {
  /// Reflective class descriptor for [InterceptedRepositoryMethodEvent].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<InterceptedRepositoryMethodEvent> CLASS = Class<InterceptedRepositoryMethodEvent>(null, PackageNames.DATA);

  /// The intercepted method invocation.
  ///
  /// It exposes the target object, the reflected method and the bound
  /// arguments, and is typed to the invocation's result type [T].
  final MethodInvocation<T> _invocation;

  /// {@template jetleaf_intercepted_repository_method_event_constructor}
  /// Creates an intercepted-method event.
  ///
  /// The event is published by the repository method interceptor before the
  /// intercepted method runs, so listeners see the call even when it later
  /// throws.
  ///
  /// ### Parameters
  /// - [source]: the repository definition that declares the method; it is
  ///   the event source.
  /// - [invocation]: the intercepted call, exposed later through
  ///   [getInvocation].
  /// - [timestamp]: when the event occurred; optional, and generated on read
  ///   when omitted.
  /// {@endtemplate}
  const InterceptedRepositoryMethodEvent(super.source, this._invocation, super.timestamp);

  /// Returns the [MethodInvocation] associated with this intercepted event.
  ///
  /// ### Returns
  /// The invocation supplied at construction.
  ///
  /// ### Example
  /// ```dart
  /// final method = event.getInvocation().getMethod();
  /// ```
  MethodInvocation<T> getInvocation() => _invocation;
}