import React, { useEffect, useState } from 'react';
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

const capabilities = [
  ['Typed by parameter', 'The listener method parameter decides which events it receives.', 'type'],
  ['EventType<T>', 'Makes the target type explicit when the parameter alone is not enough.', 'eventType'],
  ['Interface listeners', 'ApplicationEventListener<E> for infrastructure that cannot use annotations.', 'interface'],
  ['Ordered delivery', '@Order(n) sequences listeners. Lower values run first.', 'order'],
  ['Context events', 'Startup, ready, closed and failed are delivered like any other event.', 'context'],
  ['Synchronous by default', 'Listeners run in the publisher flow. Keep them short.', 'sync'],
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

      <rect x="320" y="120" width="240" height="60" className={`${styles.bus} ${styles.busPulse}`} />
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





const busSteps = [
  {
    label: 'Register',
    title: 'Listeners join an ordered list.',
    text: 'A listener instance is added directly. A pod name is resolved from the pod factory and mapped to that name, so the same listener is not registered twice by accident.',
    code: "await bus.addApplicationListener(podName: 'orderProjection');",
  },
  {
    label: 'Sort',
    title: 'Order is applied after every change.',
    text: 'Registration and removal both re-sort the list with AnnotationAwareOrderComparator. @Order and annotation metadata decide who runs first.',
    code: 'AnnotationAwareOrderComparator.sort(_listeners);',
  },
  {
    label: 'Match',
    title: 'Each listener decides if it cares.',
    text: 'When an event is published, the bus asks every listener supportsEventOf(event). The listener decides from the event type.',
    code: 'if (listener.supportsEventOf(event)) { ... }',
  },
  {
    label: 'Dispatch',
    title: 'Matching listeners are awaited in order.',
    text: 'Dispatch is sequential. One listener finishes before the next starts, and an exception propagates to the publisher.',
    code: 'await listener.onApplicationEvent(event);',
  },
];

function BusSteps() {
  const [active, setActive] = useState(0);
  const reduced =
    typeof window !== 'undefined' &&
    window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  useEffect(() => {
    if (reduced) return;
    const timer = setTimeout(() => {
      setActive((current) => (current + 1) % busSteps.length);
    }, 3200);
    return () => clearTimeout(timer);
  }, [active, reduced]);

  const step = busSteps[active];

  return (
    <div className={styles.stepper}>
      <div className={styles.stepperRail} role="tablist" aria-label="How the event bus works">
        {busSteps.map((item, index) => (
          <button
            key={item.label}
            type="button"
            role="tab"
            aria-selected={index === active}
            className={
              index === active ? `${styles.step} ${styles.stepActive}` : styles.step
            }
            onClick={() => setActive(index)}
          >
            <span className={styles.stepNumber}>
              {String(index + 1).padStart(2, '0')}
            </span>
            <span className={styles.stepLabel}>{item.label}</span>
            {index === active && <span className={styles.stepProgress} />}
          </button>
        ))}
      </div>
      <div key={active} className={styles.stepPanel}>
        <h3 className={styles.stepTitle}>{step.title}</h3>
        <p className={styles.stepText}>{step.text}</p>
        <code className={styles.stepCode}>{step.code}</code>
      </div>
    </div>
  );
}

function LifecycleArt() {
  const events = [
    'ContextSetupEvent',
    'ContextRefreshedEvent',
    'ContextStartedEvent',
    'ContextStoppedEvent',
    'ContextClosedEvent',
  ];

  return (
    <div className={styles.lifecycleArt}>
      {events.map((event) => (
        <div key={event} className={styles.lifecycleRow}>
          <span className={styles.lifecycleDot} />
          <span>{event}</span>
        </div>
      ))}
      <div className={styles.lifecycleFail}>ContextFailedEvent</div>
    </div>
  );
}

function CapabilityIcon({ kind }: { kind: string }) {
  const paths: Record<string, React.ReactNode> = {
    type: <path d="M4 6h16M7 12h10M10 18h4" />,
    eventType: <path d="M8 5 L3 12 L8 19 M16 5 L21 12 L16 19" />,
    interface: (
      <>
        <circle cx="9" cy="12" r="5" />
        <circle cx="15" cy="12" r="5" />
      </>
    ),
    order: <path d="M4 6h8M4 12h13M4 18h18" />,
    context: (
      <>
        <circle cx="12" cy="12" r="8" />
        <circle cx="12" cy="12" r="3" />
      </>
    ),
    sync: <path d="M4 12h15M14 6l6 6-6 6" />,
  };

  return (
    <svg
      className={styles.capIcon}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.6"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {paths[kind]}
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
          {capabilities.map(([title, text, kind]) => (
            <div key={title} className={styles.capItem}>
              <CapabilityIcon kind={kind} />
              <h3 className={styles.capTitle}>{title}</h3>
              <p className={styles.capText}>{text}</p>
            </div>
          ))}
        </div>
      </div>


      <div className={styles.stageSection}>
        <h2 className={styles.stageHeading}>
          Four steps from publish to listener.
        </h2>
        <p className={styles.stageText}>
          The same sequence runs for every event. Pick a step to read it, or let
          it play.
        </p>
        <BusSteps />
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
          <LifecycleArt />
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
