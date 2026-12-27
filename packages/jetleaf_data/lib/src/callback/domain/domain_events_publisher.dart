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
  /// {@template jetleaf_domain_event_method_class}
  /// Reflective [Class] handle for [DomainEventMethod].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DomainEventMethod> CLASS = Class<DomainEventMethod>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_domain_event_method_name}
  /// The reflected method name.
  ///
  /// It is returned by [getName] and is the only property used for equality.
  /// {@endtemplate}
  final String _name;

  /// {@template jetleaf_domain_event_method_invoker}
  /// The closure that invokes the method on an aggregate.
  ///
  /// It is captured from the reflected method at discovery time, so [invoke]
  /// needs no reflection at dispatch time.
  /// {@endtemplate}
  final Object? Function(Object aggregate) _invoker;

  /// {@macro jetleaf_domain_event_method}
  ///
  /// ### Parameters
  /// - [name]: the method name, used for diagnostics and equality.
  /// - [invoker]: invokes the method on an aggregate and returns its result.
  DomainEventMethod(this._name, this._invoker);

  /// {@template jetleaf_domain_event_method_get_name}
  /// Returns the reflected method name.
  ///
  /// The name is kept for diagnostics and for equality: two
  /// [DomainEventMethod]s are equal when their names match, regardless of the
  /// invoker.
  /// {@endtemplate}
  String getName() => _name;

  /// {@template jetleaf_domain_event_method_invoke}
  /// Invokes the method on [aggregate].
  ///
  /// ### Parameters
  /// - [aggregate]: the aggregate that owns the method.
  ///
  /// ### Returns
  /// Whatever the method returned; the publisher accepts an `ApplicationEvent`,
  /// an [Iterable] of them, or `null`.
  ///
  /// ### Notes
  /// The invoker is the reflected method itself, so the call runs with the
  /// aggregate as receiver and any error the method throws propagates.
  /// {@endtemplate}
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
  /// {@template jetleaf_domain_events_metadata_class}
  /// Reflective [Class] handle for [DomainEventsMetadata].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DomainEventsMetadata> CLASS = Class<DomainEventsMetadata>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_domain_events_metadata_events}
  /// Methods annotated with [DomainEvents].
  ///
  /// They are the event suppliers, stored unmodifiable and in discovery order.
  /// {@endtemplate}
  final List<DomainEventMethod> _events;

  /// {@template jetleaf_domain_events_metadata_after_publication}
  /// Methods annotated with [AfterDomainEventPublication].
  ///
  /// They run after every event was published, stored unmodifiable and in
  /// discovery order.
  /// {@endtemplate}
  final List<DomainEventMethod> _afterPublication;

  /// {@macro jetleaf_domain_events_metadata}
  ///
  /// ### Parameters
  /// - [events]: event-supplier methods, in discovery order.
  /// - [afterPublication]: post-publication methods, in discovery order.
  ///
  /// ### Notes
  /// The iterables are copied into unmodifiable lists, so later changes to
  /// them do not affect the metadata.
  DomainEventsMetadata({
    Iterable<DomainEventMethod> events = const [],
    Iterable<DomainEventMethod> afterPublication = const [],
  }) : _events = List.unmodifiable(events),
       _afterPublication = List.unmodifiable(afterPublication);

  /// {@template jetleaf_domain_events_metadata_get_events}
  /// Returns the methods annotated with [DomainEvents].
  ///
  /// The list is unmodifiable, so callers can iterate it but not change what
  /// the publisher will run.
  /// {@endtemplate}
  List<DomainEventMethod> getEvents() => _events;

  /// {@template jetleaf_domain_events_metadata_get_after_publication}
  /// Returns the methods annotated with [AfterDomainEventPublication].
  ///
  /// The list is unmodifiable, so callers can iterate it but not change what
  /// the publisher will run.
  /// {@endtemplate}
  List<DomainEventMethod> getAfterPublication() => _afterPublication;

  /// {@template jetleaf_domain_events_metadata_is_empty}
  /// Reports whether the aggregate has no domain-event methods at all.
  ///
  /// It checks both lists, so it is `true` only when neither [DomainEvents]
  /// nor [AfterDomainEventPublication] methods were discovered.
  /// {@endtemplate}
  bool isEmpty() => _events.isEmpty && _afterPublication.isEmpty;

  @override
  List<Object?> equalizedProperties() => [_events, _afterPublication];
}

/// {@template jetleaf_domain_events_metadata_resolver}
/// Resolves the domain-event metadata of an aggregate.
///
/// A resolver receives an aggregate instance and returns the
/// [DomainEventsMetadata] describing which of its methods supply events and
/// which run after publication. [DefaultDomainEventsPublisher] uses one so
/// discovery can be replaced, for tests or for aggregates whose metadata is
/// precomputed.
///
/// ### Parameters
/// - [aggregate]: the aggregate to inspect.
///
/// ### Returns
/// The metadata for [aggregate]; return an empty [DomainEventsMetadata] when
/// it has no domain-event methods.
///
/// ### See Also
/// - [DomainEventsMetadata]
/// - [DefaultDomainEventsPublisher]
/// {@endtemplate}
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
  /// {@template jetleaf_domain_events_publisher_class}
  /// Reflective [Class] handle for [DomainEventsPublisher].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DomainEventsPublisher> CLASS = Class<DomainEventsPublisher>(null, PackageNames.DATA);

  /// {@template jetleaf_domain_events_publisher_publish}
  /// Publishes every pending event of [aggregate].
  ///
  /// Implementations invoke the aggregate's [DomainEvents] methods, forward
  /// each returned event to the event bus, then run the
  /// [AfterDomainEventPublication] methods so the aggregate can clear its
  /// pending events.
  ///
  /// ### Parameters
  /// - [aggregate]: the aggregate whose annotated methods supply events.
  ///
  /// ### Returns
  /// A future that completes after all events were published and all
  /// post-publication hooks ran.
  ///
  /// ### Notes
  /// Event methods may be asynchronous; an implementation awaits the value
  /// they return before moving on.
  /// {@endtemplate}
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
  /// {@template jetleaf_default_domain_events_publisher_class}
  /// Reflective [Class] handle for [DefaultDomainEventsPublisher].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<DefaultDomainEventsPublisher> CLASS = Class<DefaultDomainEventsPublisher>(null, PackageNames.DATA);

  /// {@template jetleaf_default_domain_events_publisher_event_bus}
  /// The bus that receives published events.
  ///
  /// Every `ApplicationEvent` produced by a [DomainEvents] method is forwarded
  /// to it one at a time, so listeners finish before the next event is sent.
  /// {@endtemplate}
  final ApplicationEventBus _eventBus;

  /// {@template jetleaf_default_domain_events_publisher_metadata_resolver}
  /// Resolves the aggregate's annotated methods.
  ///
  /// It is [_reflectMetadata] unless a resolver was passed to the
  /// constructor. Replacing it lets tests supply fixed metadata and lets
  /// callers reuse precomputed discovery instead of walking the type on every
  /// publish.
  /// {@endtemplate}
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

  /// {@template jetleaf_default_domain_events_publisher_publish_result}
  /// Publishes one method result, flattening iterables recursively.
  ///
  /// A `null` result is ignored, an `ApplicationEvent` is sent to the bus, and
  /// an [Iterable] is walked element by element, nested iterables included.
  /// Any other value is rejected.
  ///
  /// ### Parameters
  /// - [aggregate]: the aggregate the event came from; used in the error message.
  /// - [result]: the value returned by a [DomainEvents] method.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [result] is neither `null`, an
  /// `ApplicationEvent` nor an [Iterable].
  /// {@endtemplate}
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

  /// {@template jetleaf_default_domain_events_publisher_reflect_metadata}
  /// Discovers annotated methods through the materialized reflection registry.
  ///
  /// It resolves the aggregate's [Class], walks its methods and puts each one
  /// in the event list when it carries [DomainEvents] or in the
  /// post-publication list when it carries [AfterDomainEventPublication]. A
  /// method carrying both annotations is treated as an event supplier,
  /// because the check is an `if`/`else if`. Discovery order is the order of
  /// [Class.getMethods].
  ///
  /// ### Parameters
  /// - [aggregate]: the aggregate to inspect.
  ///
  /// ### Returns
  /// The metadata; both lists are empty when nothing is annotated.
  /// {@endtemplate}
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