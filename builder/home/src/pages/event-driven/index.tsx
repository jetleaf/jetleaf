import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

const defineCode = `
class OrderPlacedEvent extends ApplicationEvent {
  final String orderId;
  final double total;

  OrderPlacedEvent(this.orderId, this.total, [Object? source])
      : super(source ?? Object());

  @override
  String getPackageName() => 'my_app';
}
`;

const publishCode = `
@Service()
class CheckoutService {
  final ApplicationEventBus _events;

  CheckoutService(this._events);

  Future<void> placeOrder(String orderId, double total) async {
    _events.publishEvent(OrderPlacedEvent(orderId, total, this));
  }
}
`;

const listenCode = `
@Service()
class OrderNotifications {
  @EventListener()
  void onOrderPlaced(OrderPlacedEvent event) {
    print('Order \${event.orderId} placed for \${event.total}');
  }

  @EventListener(EventType<OrderPlacedEvent>())
  void onOrderPlacedTyped(OrderPlacedEvent event) {
    // Same listener, target type made explicit.
  }
}
`;

const interfaceCode = `
@Service()
class OrderProjection implements ApplicationEventListener<OrderPlacedEvent> {
  @override
  void onApplicationEvent(OrderPlacedEvent event) {
    // update the read model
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

export default function EventDriven() {
  return (
    <MarketingPage
      title="Event-driven"
      description="Publish and listen to application events with Jetleaf's built-in event bus: ApplicationEvent, @EventListener, EventType and typed listeners."
      heading="Events are part of the container."
      lead="Jetleaf ships an in-process event bus. Components publish events to the application context, and listeners receive them by type. No additional package is needed."
    >
      <PageSection title="Define an event">
        <p>
          Extend <code>ApplicationEvent</code>. The base class stores the source
          and a timestamp captured at construction. A concrete event also names
          its package through <code>getPackageName</code>.
        </p>
        <CodeWindow code={defineCode} filename="lib/order_placed_event.dart" />
      </PageSection>

      <PageSection title="Publish it">
        <p>
          Inject the <code>ApplicationEventBus</code> and call{' '}
          <code>publishEvent</code>. For synchronous listeners, the listeners run
          before <code>publishEvent</code> returns.
        </p>
        <CodeWindow code={publishCode} filename="lib/checkout_service.dart" />
      </PageSection>

      <PageSection title="Listen for it">
        <p>
          Annotate a method with <code>@EventListener()</code>. The method takes
          either no arguments or one argument of the event type. Use{' '}
          <code>EventType&lt;T&gt;()</code> when you want the target type to be
          explicit. Infrastructure components can implement{' '}
          <code>ApplicationEventListener&lt;E&gt;</code> instead.
        </p>
        <CodeWindow code={listenCode} filename="lib/order_notifications.dart" />
        <CodeWindow code={interfaceCode} filename="lib/order_projection.dart" />
      </PageSection>

      <PageSection title="Ordering and lifecycle">
        <p>
          When several listeners react to the same event, <code>@Order(n)</code>{' '}
          decides the sequence. Lower values run first. Context events such as{' '}
          <code>ContextClosedEvent</code> use the same listener mechanism, so a
          service can react to startup or shutdown without a special API.
        </p>
        <CodeWindow code={orderCode} filename="lib/listeners.dart" />
      </PageSection>

      <PageSection title="Keep listeners short">
        <p>
          Listeners run in the publisher's flow by default. Do quick work there,
          and hand long reactions to a scheduled task or an executor. If a
          listener throws, the exception reaches the publisher, so decide
          deliberately whether that should roll back the operation. Catch and
          log inside the listener when it should not.
        </p>
        <NextLinks
          links={[
            { label: 'Application events reference', to: '/docs/core-concepts/events' },
            { label: 'Lifecycle', to: '/docs/core-concepts/lifecycle' },
            { label: 'Scheduling', to: '/docs/ecosystem/scheduling' },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
