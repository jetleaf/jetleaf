import React from 'react';
import DomainPage from '@site/src/components/DomainPage';

const listenerCode = `
class OrderPlacedEvent extends ApplicationEvent {
  final String orderId;

  OrderPlacedEvent(this.orderId) : super(orderId);
}

@Service()
class OrderProjection {
  final ProjectionStore _store;

  OrderProjection(this._store);

  @EventListener()
  Future<void> onOrderPlaced(OrderPlacedEvent event) async {
    await _store.apply(event.orderId);
  }
}
`;

export default function EventDriven() {
  return (
    <DomainPage
      title="Event-driven"
      description="Use Jetleaf's in-process application events and Dart broker clients for event-driven architectures."
      heading="Events inside the container, brokers outside it."
      lead="Jetleaf has an in-process event bus with typed listeners. For durable messaging between services, use the Dart broker clients."
      intro={[
        'Application events are part of the core. ApplicationEventBus publishes events, @EventListener methods receive them, and context events such as startup and shutdown use the same mechanism. That covers decoupling inside one process and reacting to lifecycle changes.',
        'Events that must survive a restart or cross a service boundary belong in a broker. Dart has clients for MQTT, RabbitMQ, Kafka, NATS and Redis. Jetleaf does not hide them: register a client as a pod and consume the stream in a service.',
      ]}
      code={listenerCode}
      codeFilename="lib/order_projection.dart"
      jetleaf={[
        'ApplicationEventBus and typed application events',
        '@EventListener with async handlers and ordering',
        'Context events for startup, readiness and shutdown',
        'Scheduling for polling and outbox-style jobs',
        'Retry around a handler that talks to a broker',
        'AOT-generated listener metadata',
      ]}
      packages={[
        { name: 'mqtt_client', desc: 'MQTT client for server and browser, over TCP, TLS or WebSockets.' },
        { name: 'dart_amqp', desc: 'AMQP 0-9-1 client for RabbitMQ exchanges and queues.' },
        { name: 'kafka', desc: 'Kafka client built on pure Dart IO.' },
        { name: 'nats', desc: 'NATS client for lightweight publish/subscribe and request/reply.' },
        { name: 'redis', desc: 'Redis client, including pub/sub channels.' },
        { name: 'stream_transform', desc: 'Operators for debouncing, throttling and merging event streams.' },
        { name: 'event_bus', desc: 'A small stream-based event bus for decoupling in-app components.' },
      ]}
      limits="Durable delivery, consumer groups and exactly-once semantics belong to the broker, not Jetleaf. Pick a broker and learn its guarantees before relying on them."
      docs={[
        { label: 'Application events', to: '/docs/core-concepts/events' },
        { label: 'Scheduling', to: '/docs/ecosystem/scheduling' },
        { label: 'Platform: microservices', to: '/platform/microservices' },
      ]}
    />
  );
}
