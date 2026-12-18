import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';
import styles from './styles.module.css';

const publishCode = `
class OrderPlacedEvent extends ApplicationEvent {
  final String orderId;

  OrderPlacedEvent(this.orderId, [Object? source])
      : super(source ?? Object());

  @override
  String getPackageName() => 'my_app';
}

@Service()
class CheckoutService {
  final ApplicationEventBus _events;

  CheckoutService(this._events);

  void placeOrder(String orderId) {
    _events.publishEvent(OrderPlacedEvent(orderId, this));
  }
}
`;

const listenCode = `
@Service()
class OrderNotifications {
  @EventListener()
  void onOrderPlaced(OrderPlacedEvent event) {
    print('Order \${event.orderId} placed');
  }

  @EventListener(EventType<OrderPlacedEvent>())
  void onOrderPlacedTyped(OrderPlacedEvent event) {
    // Explicit target type.
  }
}
`;

const packages = [
  ['mqtt_client', 'MQTT client for server and browser, over TCP, TLS or WebSockets.'],
  ['dart_amqp', 'AMQP 0-9-1 client for RabbitMQ exchanges and queues.'],
  ['kafka', 'Kafka client built on pure Dart IO.'],
  ['nats', 'NATS client for lightweight publish/subscribe and request/reply.'],
  ['redis', 'Redis client, including pub/sub channels.'],
  ['stream_transform', 'Operators for debouncing, throttling and merging event streams.'],
];

function EventFlow() {
  const listeners = [
    { label: 'AuditListener', y: 70 },
    { label: 'OrderProjection', y: 150 },
    { label: 'OrderNotifications', y: 230 },
  ];

  return (
    <svg
      className={styles.diagram}
      viewBox="0 0 900 300"
      role="img"
      aria-label="A publisher sends an event to the ApplicationEventBus, which delivers it to three listeners"
    >
      <line
        x1="160"
        y1="150"
        x2="320"
        y2="150"
        pathLength="100"
        className={`${styles.edge} ${styles.edgeFlow}`}
      />
      <text x="240" y="140" textAnchor="middle" className={styles.edgeLabel}>
        publishEvent
      </text>
      {listeners.map((listener, index) => (
        <line
          key={listener.label}
          x1="560"
          y1="150"
          x2="690"
          y2={listener.y}
          pathLength="100"
          className={`${styles.edge} ${styles.edgeFlow}`}
          style={{ animationDelay: `${1.1 + index * 0.7}s` }}
        />
      ))}

      <rect x="10" y="120" width="150" height="60" className={styles.node} />
      <text x="85" y="155" textAnchor="middle" className={styles.nodeText}>
        Publisher
      </text>

      <rect
        x="320"
        y="120"
        width="240"
        height="60"
        className={`${styles.bus} ${styles.busPulse}`}
      />
      <text x="440" y="155" textAnchor="middle" className={styles.busText}>
        ApplicationEventBus
      </text>

      {listeners.map((listener, index) => (
        <g key={listener.label}>
          <rect
            x="690"
            y={listener.y - 25}
            width="200"
            height="50"
            className={`${styles.node} ${styles.listenerPulse}`}
            style={{ animationDelay: `${1.1 + index * 0.7}s` }}
          />
          <text
            x="790"
            y={listener.y + 5}
            textAnchor="middle"
            className={styles.nodeText}
          >
            {listener.label}
          </text>
        </g>
      ))}
    </svg>
  );
}

export default function EventDriven() {
  return (
    <MarketingPage
      title="Event-driven"
      description="Event-driven systems with Jetleaf: the in-process event bus, broker clients for streaming, and integration patterns."
      heading="React to what happens."
      lead="Event-driven systems turn changes into events. Jetleaf handles events inside the application, and Dart packages connect you to brokers for everything that crosses a process boundary."
    >
      <PageSection title="Three shapes of event-driven">
        <CardGrid>
          <Card title="Event-driven microservices">
            Services publish what changed and consume what they need. Jetleaf
            gives each service the container and HTTP layer; a broker carries
            the events between them.
          </Card>
          <Card title="Streaming data">
            A ticker, a sensor or a queue produces a constant flow. Dart Streams
            and packages like stream_transform give you the operators to
            debounce, buffer and merge it.
          </Card>
          <Card title="Integration">
            Connect to a message platform, route by topic, transform the
            payload and hand it to a Jetleaf service.
          </Card>
        </CardGrid>
      </PageSection>

      <div className={styles.band}>
        <h2 className={styles.bandHeading}>Inside one process</h2>
        <p className={styles.bandText}>
          ApplicationEventBus is built into jetleaf_core. Components publish
          events, @EventListener methods receive them by type, and context
          events use the same path. No broker is involved.
        </p>
        <EventFlow />
      </div>

      <div className={styles.split}>
        <div>
          <h2 className={styles.sectionHeading}>Publish</h2>
          <p className={styles.sectionText}>
            Inject <code>ApplicationEventBus</code> and call{' '}
            <code>publishEvent</code>. Synchronous listeners run before the call
            returns.
          </p>
        </div>
        <CodeWindow code={publishCode} filename="lib/checkout_service.dart" />
      </div>

      <div className={`${styles.split} ${styles.splitReverse}`}>
        <CodeWindow code={listenCode} filename="lib/order_notifications.dart" />
        <div>
          <h2 className={styles.sectionHeading}>Listen</h2>
          <p className={styles.sectionText}>
            Annotate a method with <code>@EventListener()</code>. The parameter
            type decides what it receives, and <code>EventType&lt;T&gt;()</code>{' '}
            makes the target explicit.
          </p>
        </div>
      </div>

      <div className={styles.packageSection}>
        <h2 className={styles.sectionHeading}>Across the process boundary</h2>
        <p className={styles.sectionText}>
          The in-process bus does not replace a broker. For events that must
          survive a restart or cross a service, use a Dart client and register it
          as a pod.
        </p>
        <div className={styles.packageList}>
          {packages.map(([name, desc]) => (
            <a
              key={name}
              href={`https://pub.dev/packages/${name}`}
              className={styles.packageItem}
            >
              <span className={styles.packageName}>{name}</span>
              <span className={styles.packageDesc}>{desc}</span>
              <span className={styles.packageArrow} aria-hidden="true">
                ↗
              </span>
            </a>
          ))}
        </div>
      </div>

      <div className={styles.ownershipSection}>
        <h2 className={styles.sectionHeading}>Who owns what</h2>
        <div className={styles.ownershipGrid}>
          <div className={styles.ownershipColumn}>
            <h3 className={styles.ownershipTitle}>Jetleaf</h3>
            <ul className={styles.ownershipList}>
              <li>In-process delivery and typed listeners</li>
              <li>Ordering with @Order</li>
              <li>Context lifecycle events</li>
              <li>Listener invocation in the publisher flow</li>
            </ul>
          </div>
          <div className={styles.ownershipColumn}>
            <h3 className={styles.ownershipTitle}>The broker</h3>
            <ul className={styles.ownershipList}>
              <li>Durability and replay</li>
              <li>Partitions and consumer groups</li>
              <li>Delivery guarantees</li>
              <li>Transport between services</li>
            </ul>
          </div>
        </div>
      </div>

      <div className={styles.lastSection}>
        <NextLinks
          links={[
            { label: 'Application events reference', to: '/docs/core-concepts/events' },
            { label: 'Scheduling', to: '/docs/ecosystem/scheduling' },
            { label: 'Reactive', to: '/reactive' },
          ]}
        />
      </div>
    </MarketingPage>
  );
}
