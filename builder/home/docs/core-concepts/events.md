---
title: Events
description: Publish and listen to application events with @EventListener, EventType, and custom ApplicationEvent classes.
---

# Application events

Jetleaf includes a lightweight, decoupled event bus. Components publish events to the application context and listeners receive them by type. Framework lifecycle changes, repository operations, retries, and hot reloads are all delivered as events.

## How delivery works

Listeners are discovered from generated metadata at startup. Each one declares the event type it handles, either from its method parameter or from `EventType<T>`. The bus keeps them sorted by `@Order` and, on publish, invokes every listener whose type accepts the event.

Delivery is synchronous by default: `publishEvent` awaits the listeners before it returns. An exception thrown by a listener reaches the publisher, so a listener that must not fail the caller has to catch and log.

## Defining an event

Extend `ApplicationEvent`:

```dart title="lib/order_placed_event.dart"
class OrderPlacedEvent extends ApplicationEvent {
  final String orderId;
  final double total;

  OrderPlacedEvent(this.orderId, this.total, [Object? source])
      : super(source ?? Object());

  @override
  String getPackageName() => 'my_app';
}
```

`ApplicationEvent` stores the event `source` and a `timestamp` captured at construction. Context-specific events extend `ApplicationContextEvent`.

## Publishing events

Inject the application context or event bus and call `publishEvent`:

```dart title="lib/checkout_service.dart"
@Service()
class CheckoutService {
  final ApplicationEventBus _events;

  CheckoutService(this._events);

  Future<void> placeOrder(String orderId, double total) async {
    // ... process payment ...
    _events.publishEvent(OrderPlacedEvent(orderId, total, this));
  }
}
```

Events are delivered after the current operation completes; listeners run before `publishEvent` returns for synchronous listeners.

## Listening for events

Annotate a method with `@EventListener()`. The method accepts either zero arguments or a single argument of the event type.

```dart title="lib/order_notifications.dart"
@Service()
class OrderNotifications {
  @EventListener()
  void onOrderPlaced(OrderPlacedEvent event) {
    print('Order ${event.orderId} placed for \$${event.total}');
  }

  @EventListener(EventType<OrderPlacedEvent>())
  void onOrderPlacedTyped(OrderPlacedEvent event) {
    // Equivalent to the listener above; the EventType makes the target explicit.
  }
}
```

The parameter type determines what the listener receives. You can subscribe to multiple event types with separate methods.

### Built-in events

| Event | Raised when |
| --- | --- |
| `ContextSetupEvent` | The context is configured but not yet refreshed. |
| `ContextRefreshedEvent` | Singletons are instantiated and the context is refreshed. |
| `ContextStartedEvent` | The context is started. |
| `ContextStoppedEvent` | The context is stopped. |
| `ContextClosedEvent` | The context is closing. |
| `ContextFailedEvent` | Context startup or refresh fails. |
| `ExitCodeEvent` | Application exit code is being determined. |
| `HotReloadEvent` / `HotRestartEvent` | Development hot reload / restart occurs. |
| `RepositoryEvent` | Repository operations emit entity events (data module). |
| `RetryEvent` | Retry attempts and exhaustion (retry module). |

```dart title="lib/lifecycle_observer.dart"
@Service()
class LifecycleObserver {
  @EventListener(EventType<ContextClosedEvent>())
  void onClosed(ContextClosedEvent event) {
    print('Context closed: ${event.getSource()}');
  }
}
```

### Typed listeners via interface

For infrastructure components, implement `ApplicationEventListener<E>`:

```dart title="lib/order_projection.dart"
@Service()
class OrderProjection implements ApplicationEventListener<OrderPlacedEvent> {
  @override
  void onApplicationEvent(OrderPlacedEvent event) {
    // update read model
  }
}
```

## Ordering listeners

When several listeners react to the same event and order matters, annotate them with `@Order(n)`. Lower values run first.

```dart title="lib/audit_listeners.dart"
@Service()
@Order(10)
class AuditListener {
  @EventListener()
  void onOrder(OrderPlacedEvent event) { /* audit first */ }
}

@Service()
@Order(20)
class LoyaltyPointsListener {
  @EventListener()
  void onOrder(OrderPlacedEvent event) { /* then loyalty */ }
}
```

## Synchronous and asynchronous handling

By default listeners execute in the publisher's flow. Keep listener work short. For long-running reactions, hand work to a scheduled task or an executor rather than blocking the publisher. Application lifecycle listeners that need to run before traffic should stay synchronous and fast.

## Async-safe publication example

```dart title="lib/order_service.dart"
@Service()
class OrderService {
  final ApplicationEventBus _events;

  OrderService(this._events);

  Future<void> ship(Order order) async {
    await _finalizeShipment(order);
    _events.publishEvent(OrderShippedEvent(order.id, this));
  }
}
```

If a listener throws, the exception propagates to the publisher. Decide deliberately whether failures should roll back the publishing operation; when they should not, catch and log inside the listener.

## Designing events

- Name an event for something that already happened: `OrderPlaced`, not `PlaceOrder`.
- Carry the identifiers and data a listener needs, not a mutable entity.
- Several listeners may consume one event. Do not add fields that only one of them cares about.
- In-process events are not durable. If a reaction must survive a crash, write it to a queue or outbox, or use a broker.

## Events and hot reload

`HotReloadEvent` carries a `HotReloadDelta` describing modified classes and assets. See [Hot reload](./hot-reload.md) for the coordination APIs.

## When an event does not arrive

| Symptom | Cause | Fix |
| --- | --- | --- |
| Listener never runs | Stale build, or the parameter type does not match | Run `jl build` and check the type |
| The publisher throws | A listener threw | Catch and log inside the listener |
| Listener order is wrong | No `@Order` | Add it |
| The event is handled twice | Both the annotation and the interface are registered | Keep one |
| The request is slow | Long synchronous listener | Hand the work to an executor or scheduler |
| The event is lost after a crash | The bus is in-process | Use a broker or an outbox |
