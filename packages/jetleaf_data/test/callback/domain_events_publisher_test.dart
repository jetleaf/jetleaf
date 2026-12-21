import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/callback/domain/domain_events_publisher.dart';
import 'package:test/test.dart';

final class RecordingEventBus extends ApplicationEventBus {
  final List<ApplicationEvent> published = [];

  @override
  Future<void> onEvent(ApplicationEvent event) async {
    published.add(event);
  }
}

final class FailingEventBus extends ApplicationEventBus {
  @override
  Future<void> onEvent(ApplicationEvent event) async {
    throw StateError('event bus unavailable');
  }
}

final class OrderPlacedEvent extends ApplicationEvent {
  final String orderId;

  OrderPlacedEvent(super.source, this.orderId);

  @override
  String getPackageName() => PackageNames.DATA;
}

final class FakeAggregate {
  final List<ApplicationEvent> pending;

  int afterPublicationCount = 0;

  FakeAggregate([Iterable<ApplicationEvent> events = const []])
    : pending = List.of(events);

  Object? releaseEvents() => pending.isEmpty ? null : List.of(pending);

  Object? releaseOneEvent() => pending.isEmpty ? null : pending.first;

  Object? releaseNestedEvents() => pending.isEmpty
      ? null
      : [
          pending.first,
          [pending.last],
        ];

  Object? releaseUnsupported() => 'not an event';

  void clearEvents() {
    afterPublicationCount++;
    pending.clear();
  }
}

DomainEventsMetadata metadataFor(Object aggregate) {
  return DomainEventsMetadata(
    events: [
      DomainEventMethod(
        'releaseEvents',
        (aggregate) => (aggregate as FakeAggregate).releaseEvents(),
      ),
    ],
    afterPublication: [
      DomainEventMethod(
        'clearEvents',
        (aggregate) => (aggregate as FakeAggregate).clearEvents(),
      ),
    ],
  );
}

void main() {
  group('DefaultDomainEventsPublisher', () {
    test(
      'publishes every event in order and then clears the aggregate',
      () async {
        final bus = RecordingEventBus();
        final aggregate = FakeAggregate([
          OrderPlacedEvent('aggregate', 'o-1'),
          OrderPlacedEvent('aggregate', 'o-2'),
        ]);
        final publisher = DefaultDomainEventsPublisher(
          bus,
          metadataResolver: metadataFor,
        );

        await publisher.publish(aggregate);

        expect(
          bus.published.map((event) => (event as OrderPlacedEvent).orderId),
          ['o-1', 'o-2'],
        );
        expect(aggregate.afterPublicationCount, 1);
        expect(aggregate.pending, isEmpty);
      },
    );

    test(
      'runs the after-publication hook when there is nothing to publish',
      () async {
        final bus = RecordingEventBus();
        final aggregate = FakeAggregate();
        final publisher = DefaultDomainEventsPublisher(
          bus,
          metadataResolver: metadataFor,
        );

        await publisher.publish(aggregate);

        expect(bus.published, isEmpty);
        expect(aggregate.afterPublicationCount, 1);
      },
    );

    test('accepts a single event', () async {
      final bus = RecordingEventBus();
      final aggregate = FakeAggregate([OrderPlacedEvent('aggregate', 'o-1')]);
      final publisher = DefaultDomainEventsPublisher(
        bus,
        metadataResolver: (aggregate) => DomainEventsMetadata(
          events: [
            DomainEventMethod(
              'releaseOneEvent',
              (value) => (value as FakeAggregate).releaseOneEvent(),
            ),
          ],
          afterPublication: [
            DomainEventMethod(
              'clearEvents',
              (value) => (value as FakeAggregate).clearEvents(),
            ),
          ],
        ),
      );

      await publisher.publish(aggregate);

      expect(bus.published, hasLength(1));
    });

    test('flattens nested iterables', () async {
      final bus = RecordingEventBus();
      final aggregate = FakeAggregate([
        OrderPlacedEvent('aggregate', 'o-1'),
        OrderPlacedEvent('aggregate', 'o-2'),
      ]);
      final publisher = DefaultDomainEventsPublisher(
        bus,
        metadataResolver: (aggregate) => DomainEventsMetadata(
          events: [
            DomainEventMethod(
              'releaseNestedEvents',
              (value) => (value as FakeAggregate).releaseNestedEvents(),
            ),
          ],
        ),
      );

      await publisher.publish(aggregate);

      expect(
        bus.published.map((event) => (event as OrderPlacedEvent).orderId),
        ['o-1', 'o-2'],
      );
    });

    test('runs after-publication hooks even when the bus fails', () async {
      final aggregate = FakeAggregate([OrderPlacedEvent('aggregate', 'o-1')]);
      final publisher = DefaultDomainEventsPublisher(
        FailingEventBus(),
        metadataResolver: metadataFor,
      );

      await expectLater(publisher.publish(aggregate), throwsStateError);
      expect(aggregate.afterPublicationCount, 1);
    });

    test('rejects results that are not application events', () async {
      final bus = RecordingEventBus();
      final aggregate = FakeAggregate();
      final publisher = DefaultDomainEventsPublisher(
        bus,
        metadataResolver: (aggregate) => DomainEventsMetadata(
          events: [
            DomainEventMethod(
              'releaseUnsupported',
              (value) => (value as FakeAggregate).releaseUnsupported(),
            ),
          ],
          afterPublication: [
            DomainEventMethod(
              'clearEvents',
              (value) => (value as FakeAggregate).clearEvents(),
            ),
          ],
        ),
      );

      await expectLater(
        publisher.publish(aggregate),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(aggregate.afterPublicationCount, 1);
    });

    test('metadata is empty when no methods are declared', () {
      final metadata = DomainEventsMetadata();

      expect(metadata.isEmpty(), isTrue);
      expect(metadata.getEvents(), isEmpty);
      expect(metadata.getAfterPublication(), isEmpty);
      expect(metadata, equals(DomainEventsMetadata()));
    });
  });
}
