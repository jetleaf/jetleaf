import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  NextLinks,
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

const orderCode = `
@Service()
@Order(10)
class AuditListener {
  @EventListener()
  void onOrder(OrderPlacedEvent event) {
    // runs first
  }
}

@Service()
class LifecycleObserver {
  @EventListener(EventType<ContextClosedEvent>())
  void onClosed(ContextClosedEvent event) {
    print('Closing: \${event.getSource()}');
  }
}
`;


const registerCode = `
Future<void> addApplicationListener({
  ApplicationEventListener<ApplicationEvent>? listener,
  String? podName,
}) async {
  if (listener != null && podName != null) {
    final previous = _mappedListeners[podName];
    if (previous != null) {
      _listeners.remove(previous);
    }
    _mappedListeners.add(podName, listener);
  } else if (listener != null) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
  } else if (podName != null && _podFactory != null) {
    try {
      final pod = await _podFactory.getSingleton(podName);
      if (pod is ApplicationEventListener) {
        final previous = _mappedListeners[podName];
        if (previous != null) {
          _listeners.remove(previous);
        }
        _mappedListeners.add(podName, pod);
      }
    } catch (_) {}
  }

  for (final entry in _mappedListeners.entries) {
    if (!_listeners.contains(entry.value)) {
      _listeners.add(entry.value);
    }
  }

  AnnotationAwareOrderComparator.sort(_listeners);
}
`;

const dispatchCode = `
Future<void> onEvent(ApplicationEvent event) async {
  for (final listener in _listeners) {
    if (listener.supportsEventOf(event)) {
      await listener.onApplicationEvent(event);
    }
  }

  for (final listener in _mappedListeners.values) {
    if (listener.supportsEventOf(event)) {
      await listener.onApplicationEvent(event);
    }
  }
}
`;

const capabilities = [
  ['Typed by parameter', 'The listener method parameter decides which events it receives.'],
  ['EventType<T>', 'Makes the target type explicit when the parameter alone is not enough.'],
  ['Interface listeners', 'ApplicationEventListener<E> for infrastructure that cannot use annotations.'],
  ['Ordered delivery', '@Order(n) sequences listeners. Lower values run first.'],
  ['Context events', 'Startup, ready, closed and failed are delivered like any other event.'],
  ['Synchronous by default', 'Listeners run in the publisher flow. Keep them short.'],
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
      <line x1="160" y1="150" x2="320" y2="150" className={styles.edge} />
      <text x="240" y="140" textAnchor="middle" className={styles.edgeLabel}>
        publishEvent
      </text>
      {listeners.map((listener) => (
        <line
          key={listener.label}
          x1="560"
          y1="150"
          x2="690"
          y2={listener.y}
          className={styles.edge}
        />
      ))}

      <rect x="10" y="120" width="150" height="60" className={styles.node} />
      <text x="85" y="155" textAnchor="middle" className={styles.nodeText}>
        Publisher
      </text>

      <rect x="320" y="120" width="240" height="60" className={styles.bus} />
      <text x="440" y="155" textAnchor="middle" className={styles.busText}>
        ApplicationEventBus
      </text>

      {listeners.map((listener) => (
        <g key={listener.label}>
          <rect
            x="690"
            y={listener.y - 25}
            width="200"
            height="50"
            className={styles.node}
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
      description="Jetleaf's built-in application event bus: publish events, listen by type, order listeners and react to context lifecycle events."
      heading="Events are part of the container."
      lead="Jetleaf ships an in-process event bus. Components publish events to the application context, and listeners receive them by type. No additional package is needed."
    >
      <div className={styles.band}>
        <h2 className={styles.bandHeading}>One event, many reactions.</h2>
        <p className={styles.bandText}>
          A publisher sends an event object to the bus. The bus delivers it to
          every listener registered for that type, in the publisher's flow by
          default.
        </p>
        <EventFlow />
      </div>

      <div className={styles.split}>
        <div>
          <h2 className={styles.sectionHeading}>Publish</h2>
          <p className={styles.sectionText}>
            Inject <code>ApplicationEventBus</code> and call{' '}
            <code>publishEvent</code>. The event carries its source and a
            timestamp captured at construction.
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
            makes the target explicit. Interface listeners use the same bus.
          </p>
        </div>
      </div>

      <div className={styles.capSection}>
        <h2 className={styles.sectionHeading}>What the bus gives you</h2>
        <p className={styles.sectionText}>
          Everything here comes from <code>jetleaf_core</code>. There is no
          package to add and no broker to run.
        </p>
        <div className={styles.capGrid}>
          {capabilities.map(([title, text]) => (
            <div key={title} className={styles.capItem}>
              <h3 className={styles.capTitle}>{title}</h3>
              <p className={styles.capText}>{text}</p>
            </div>
          ))}
        </div>
      </div>


      <div className={styles.busSection}>
        <div className={styles.busGrid}>
          <div>
            <h2 className={styles.sectionHeading}>Inside the bus</h2>
            <p className={styles.sectionText}>
              <code>SimpleApplicationEventBus</code> is small enough to read in
              one sitting. Two collections hold listeners, an order comparator
              sorts them, and <code>onEvent</code> dispatches by type.
            </p>
            <ol className={styles.busSteps}>
              <li>
                <strong>Register</strong>
                A listener can be passed directly, resolved from a pod name, or
                both. Pod-backed listeners come from the
                ConfigurableListablePodFactory.
              </li>
              <li>
                <strong>Order</strong>
                Every add and remove re-sorts the direct list with
                AnnotationAwareOrderComparator, so @Order and annotation metadata
                decide the sequence.
              </li>
              <li>
                <strong>Dispatch</strong>
                onEvent walks the listeners in order, checks supportsEventOf, and
                awaits onApplicationEvent. Listeners run one after another, and an
                exception reaches the publisher.
              </li>
              <li>
                <strong>One path per listener</strong>
                Pod-mapped listeners are also mirrored into the direct list, and
                dispatch visits both collections. Register a listener through one
                path if it must run once.
              </li>
            </ol>
          </div>
          <div className={styles.busCode}>
            <CodeWindow code={registerCode} filename="simple_application_event_bus.dart" />
            <CodeWindow code={dispatchCode} filename="simple_application_event_bus.dart" />
          </div>
        </div>
      </div>

      <div className={styles.split}>
        <div>
          <h2 className={styles.sectionHeading}>Order and lifecycle</h2>
          <p className={styles.sectionText}>
            <code>@Order(n)</code> decides the sequence when several listeners
            react to one event. Context events such as{' '}
            <code>ContextClosedEvent</code> arrive through the same mechanism,
            so reacting to startup or shutdown needs no special API.
          </p>
        </div>
        <CodeWindow code={orderCode} filename="lib/listeners.dart" />
      </div>

      <div className={styles.lastSection}>
        <NextLinks
          links={[
            { label: 'Application events reference', to: '/docs/core-concepts/events' },
            { label: 'Lifecycle', to: '/docs/core-concepts/lifecycle' },
            { label: 'Scheduling', to: '/docs/ecosystem/scheduling' },
          ]}
        />
      </div>
    </MarketingPage>
  );
}
