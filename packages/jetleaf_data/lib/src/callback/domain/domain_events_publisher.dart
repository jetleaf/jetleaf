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
import 'package:jetleaf_core/lang.dart';

import '../../annotation/domain_events.dart';

/// {@template jetleaf_domain_event_method}
/// One aggregate method participating in domain-event publication.
///
/// It pairs the method [getName] with an [invoke] closure, so the publisher can
/// call the method without depending on the reflection layer at dispatch time.
/// Instances are produced by the default metadata resolver, and tests can build
/// them directly.
///
/// ### See Also
/// - [DomainEventsMetadata]
/// - [DomainEventsPublisher]
/// {@endtemplate}
final class DomainEventMethod with EqualsAndHashCode {
  /// Reflective [Class] handle for [DomainEventMethod].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<DomainEventMethod> CLASS = Class<DomainEventMethod>(
    null,
    PackageNames.DATA,
  );

  /// The reflected method name.
  final String _name;

  /// The closure that invokes the method on an aggregate.
  final Object? Function(Object aggregate) _invoker;

  /// {@macro jetleaf_domain_event_method}
  ///
  /// ### Parameters
  /// - [name]: the method name, used for diagnostics and equality.
  /// - [invoker]: invokes the method on an aggregate and returns its result.
  DomainEventMethod(this._name, this._invoker);

  /// Returns the reflected method name.
  String getName() => _name;

  /// Invokes the method on [aggregate].
  ///
  /// ### Parameters
  /// - [aggregate]: the aggregate that owns the method.
  ///
  /// ### Returns
  /// Whatever the method returned; the publisher accepts an `ApplicationEvent`,
  /// an [Iterable] of them, or `null`.
  Object? invoke(Object aggregate) => _invoker(aggregate);

  @override
  List<Object?> equalizedProperties() => [_name];
}

/// {@template jetleaf_domain_events_metadata}
/// The domain-event surface discovered on one aggregate.
///
/// It separates methods annotated with [DomainEvents] from methods annotated
/// with [AfterDomainEventPublication], because the publisher runs the first
/// group before the second. Both lists are unmodifiable and keep discovery
/// order.
///
/// ### See Also
/// - [DomainEventMethod]
/// - [DomainEventsPublisher]
/// {@endtemplate}
final class DomainEventsMetadata with EqualsAndHashCode {
  /// Reflective [Class] handle for [DomainEventsMetadata].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<DomainEventsMetadata> CLASS = Class<DomainEventsMetadata>(
    null,
    PackageNames.DATA,
  );

  /// Methods annotated with [DomainEvents].
  final List<DomainEventMethod> _events;

  /// Methods annotated with [AfterDomainEventPublication].
  final List<DomainEventMethod> _afterPublication;

  /// {@macro jetleaf_domain_events_metadata}
  ///
  /// ### Parameters
  /// - [events]: event-supplier methods, in discovery order.
  /// - [afterPublication]: post-publication methods, in discovery order.
  DomainEventsMetadata({
    Iterable<DomainEventMethod> events = const [],
    Iterable<DomainEventMethod> afterPublication = const [],
  }) : _events = List.unmodifiable(events),
       _afterPublication = List.unmodifiable(afterPublication);

  /// Returns the methods annotated with [DomainEvents].
  List<DomainEventMethod> getEvents() => _events;

  /// Returns the methods annotated with [AfterDomainEventPublication].
  List<DomainEventMethod> getAfterPublication() => _afterPublication;

  /// Reports whether the aggregate has no domain-event methods at all.
  bool isEmpty() => _events.isEmpty && _afterPublication.isEmpty;

  @override
  List<Object?> equalizedProperties() => [_events, _afterPublication];
}

/// Resolves the domain-event metadata of an aggregate.
typedef DomainEventsMetadataResolver = DomainEventsMetadata Function(Object aggregate);

/// {@template jetleaf_domain_events_publisher}
/// Publishes the domain events accumulated on an aggregate.
///
/// Implementations invoke the aggregate's [DomainEvents] methods, forward every
/// returned `ApplicationEvent` to the [ApplicationEventBus], and finally run the
/// [AfterDomainEventPublication] methods so the aggregate can clear its pending
/// events.
///
/// ### Contract and invariants
/// - Events are published in discovery order, and within one method in the
///   order returned by the aggregate.
/// - Post-publication hooks run even when publication fails.
/// - A method result may be one event, an [Iterable] of events, or `null`.
///
/// ### See Also
/// - [DefaultDomainEventsPublisher]
/// - [DomainEvents]
/// - [AfterDomainEventPublication]
/// {@endtemplate}
abstract interface class DomainEventsPublisher {
  /// Reflective [Class] handle for [DomainEventsPublisher].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<DomainEventsPublisher> CLASS = Class<DomainEventsPublisher>(null, PackageNames.DATA);

  /// Publishes every pending event of [aggregate].
  ///
  /// ### Parameters
  /// - [aggregate]: the aggregate whose annotated methods supply events.
  ///
  /// ### Returns
  /// A future that completes after all events were published and all
  /// post-publication hooks ran.
  Future<void> publish(Object aggregate);
}

/// {@template jetleaf_default_domain_events_publisher}
/// Default [DomainEventsPublisher].
///
/// By default it discovers methods through Jetleaf reflection: it resolves the
/// aggregate's [Class], walks its methods and records those carrying
/// [DomainEvents] or [AfterDomainEventPublication]. A custom
/// [DomainEventsMetadataResolver] can replace discovery, which is useful for
/// tests or for aggregates whose metadata is precomputed.
///
/// ### Publishing rules
/// - A [DomainEvents] method may return one `ApplicationEvent`, an [Iterable]
///   of them, or `null`.
/// - Any other result raises [IllegalArgumentException].
/// - [AfterDomainEventPublication] methods run in a `finally` block, so they
///   also run when an event listener or a supplier throws.
///
/// ### Usage Example
/// ```dart
/// final publisher = DefaultDomainEventsPublisher(eventBus);
/// await publisher.publish(order);
/// ```
///
/// ### See Also
/// - [DomainEventsPublisher]
/// - [DomainEventsMetadata]
/// {@endtemplate}
final class DefaultDomainEventsPublisher implements DomainEventsPublisher {
  /// Reflective [Class] handle for [DefaultDomainEventsPublisher].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  static final Class<DefaultDomainEventsPublisher> CLASS = Class<DefaultDomainEventsPublisher>(null, PackageNames.DATA);

  /// The bus that receives published events.
  final ApplicationEventBus _eventBus;

  /// Resolves the aggregate's annotated methods.
  final DomainEventsMetadataResolver _metadataResolver;

  /// {@macro jetleaf_default_domain_events_publisher}
  ///
  /// ### Parameters
  /// - [eventBus]: the bus used to publish events.
  /// - [metadataResolver]: optional discovery override; defaults to reflection.
  DefaultDomainEventsPublisher(
    ApplicationEventBus eventBus, {
    DomainEventsMetadataResolver? metadataResolver,
  }) : _eventBus = eventBus,
       _metadataResolver = metadataResolver ?? _reflectMetadata;

  @override
  Future<void> publish(Object aggregate) async {
    final metadata = _metadataResolver(aggregate);

    try {
      for (final method in metadata.getEvents()) {
        final result = await Future.sync(() => method.invoke(aggregate));
        await _publishResult(aggregate, result);
      }
    } finally {
      for (final method in metadata.getAfterPublication()) {
        await Future.sync(() => method.invoke(aggregate));
      }
    }
  }

  /// Publishes one method result, flattening iterables recursively.
  Future<void> _publishResult(Object aggregate, Object? result) async {
    if (result == null) {
      return;
    }

    if (result is ApplicationEvent) {
      await _eventBus.onEvent(result);
      return;
    }

    if (result is Iterable) {
      for (final event in result) {
        await _publishResult(aggregate, event);
      }
      return;
    }

    throw IllegalArgumentException(
      'A @DomainEvents method on ${aggregate.runtimeType} must return an '
      'ApplicationEvent, an Iterable of ApplicationEvents, or null, but '
      'returned ${result.runtimeType}',
    );
  }

  /// Discovers annotated methods through the materialized reflection registry.
  static DomainEventsMetadata _reflectMetadata(Object aggregate) {
    final events = <DomainEventMethod>[];
    final afterPublication = <DomainEventMethod>[];

    for (final method in Class.forObject(aggregate).getMethods()) {
      if (method.hasDirectAnnotation<DomainEvents>()) {
        events.add(DomainEventMethod(method.getName(), method.invoke));
      } else if (method.hasDirectAnnotation<AfterDomainEventPublication>()) {
        afterPublication.add(DomainEventMethod(method.getName(), method.invoke));
      }
    }

    return DomainEventsMetadata(
      events: events,
      afterPublication: afterPublication,
    );
  }
}
