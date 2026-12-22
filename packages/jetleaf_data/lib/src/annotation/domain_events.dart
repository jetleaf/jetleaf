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
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_domain_events_annotation}
/// Marks a method on a domain aggregate as a **domain-event supplier**.
///
/// The annotated method is inspected after an aggregate is persisted or
/// otherwise published by the data layer. It must take no arguments and may
/// return:
/// - a single `ApplicationEvent`,
/// - an [Iterable] of `ApplicationEvent`s,
/// - `null` when nothing happened.
///
/// `DomainEventsPublisher` invokes the method, publishes every returned event
/// through the application event bus and then invokes the methods annotated
/// with [AfterDomainEventPublication], which is the usual place to clear the
/// aggregate's pending-event list.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class Order {
///   final List<OrderPlacedEvent> _events = [];
///
///   void place() => _events.add(OrderPlacedEvent(this));
///
///   @DomainEvents()
///   List<OrderPlacedEvent> domainEvents() => List.of(_events);
///
///   @AfterDomainEventPublication()
///   void clearDomainEvents() => _events.clear();
/// }
/// ```
///
/// ### See Also
/// - [AfterDomainEventPublication]
/// - `DomainEventsPublisher`
/// {@endtemplate}
@Target({TargetKind.method})
final class DomainEvents extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_domain_events_class}
  /// Reflective [Class] handle for [DomainEvents].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DomainEvents> CLASS = Class<DomainEvents>(
    null,
    PackageNames.DATA,
  );

  /// {@macro jetleaf_domain_events_annotation}
  const DomainEvents();

  @override
  Type get annotationType => DomainEvents;

  @override
  List<Object?> equalizedProperties() => [DomainEvents];
}

/// {@template jetleaf_after_domain_event_publication_annotation}
/// Marks a method that runs **after domain events have been published**.
///
/// `DomainEventsPublisher` invokes these methods once every event returned by
/// the [DomainEvents] methods has been handed to the application event bus.
/// The hook runs even when publication fails, so it is safe to use it to clear
/// pending events and avoid republishing them on the next save.
///
/// The annotated method must take no arguments. Its return value is ignored,
/// although a returned [Future] is awaited.
///
/// ### Usage Example
/// ```dart
/// @AfterDomainEventPublication()
/// void clearDomainEvents() => _events.clear();
/// ```
///
/// ### See Also
/// - [DomainEvents]
/// - `DomainEventsPublisher`
/// {@endtemplate}
@Target({TargetKind.method})
final class AfterDomainEventPublication extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_after_domain_event_publication_class}
  /// Reflective [Class] handle for [AfterDomainEventPublication].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<AfterDomainEventPublication> CLASS = Class<AfterDomainEventPublication>(null, PackageNames.DATA);

  /// {@macro jetleaf_after_domain_event_publication_annotation}
  const AfterDomainEventPublication();

  @override
  Type get annotationType => AfterDomainEventPublication;

  @override
  List<Object?> equalizedProperties() => [AfterDomainEventPublication];
}