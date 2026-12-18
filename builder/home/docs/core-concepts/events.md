---
title: Events
description: Publish and listen to application events with @EventListener, EventType, and custom ApplicationEvent classes.
---

# Application events

Jetleaf includes a lightweight, decoupled event bus. Components publish events to the application context and listeners receive them by type. Framework lifecycle changes, repository operations, retries, and hot reloads are all delivered as events.

## Defining an event

Extend `ApplicationEvent`:

```dart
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

```dart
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

```dart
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

```dart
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

```dart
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

```dart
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

```dart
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

## Events and hot reload

`HotReloadEvent` carries a `HotReloadDelta` describing modified classes and assets. See [Hot reload](./hot-reload.md) for the coordination APIs.

## Next steps

- [Lifecycle](./lifecycle.md) — framework phases that emit these events.
- [Hot reload](./hot-reload.md)
- [Retry](../ecosystem/retry.md) — retry event and listeners.
