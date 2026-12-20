---
title: Events
description: Publish and listen to application events with @EventListener, EventType, and custom ApplicationEvent classes.
---

# Application events

Jetleaf includes a lightweight, decoupled event bus. Components publish events to the application context and listeners receive them by type. Framework lifecycle changes, repository operations, retries, and hot reloads are all delivered as events.

## How delivery works

Listener methods annotated with `@EventListener` are discovered at startup by `EventListenerMethodProcessor`, which scans pod definitions, reflects over their methods and wraps each one in an adapter. Pods that implement `ApplicationEventListener` are registered directly. Each listener declares the event type it handles, either from its method parameter or from `EventType<T>`.

On publish, the bus invokes every listener whose type accepts the event, one at a time and awaited:

- Direct `ApplicationEventListener` objects are sorted with `AnnotationAwareOrderComparator`.
- `@EventListener` methods are wrapped in `ApplicationEventMethodAdapter`, whose order is fixed at `LOWEST_PRECEDENCE`; `@Order` on the declaring class does not change it.
- The adapter invokes the method but does not await its result. An `async` listener method is therefore fire-and-forget, and its failure does not reach the publisher. An interface listener's `Future` is awaited, and its exception does reach the publisher.

There is no asynchronous delivery mode and no event queue: `onEvent` runs listeners inline before returning.

A listener registered both as a mapped listener and through the bus can be invoked twice.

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

`ApplicationEvent` stores the event `source` and an optional `timestamp`. If no timestamp is supplied, `getTimestamp()` returns the current time on each call. Context-specific events extend `ApplicationContextEvent`, whose `getSource()` returns the `ApplicationContext`.

## Publishing events

Inject the application context and call `publishEvent`, or inject the event bus and call `onEvent`:

```dart title="lib/checkout_service.dart"
@Service()
class CheckoutService {
  final ApplicationContext _context;

  CheckoutService(this._context);

  Future<void> placeOrder(String orderId, double total) async {
    // ... process payment ...
    await _context.publishEvent(OrderPlacedEvent(orderId, total, this));
  }
}
```

`ApplicationEventBus` has no `publishEvent`; its method is `onEvent(ApplicationEvent)`. The bus also exposes `addApplicationListener({listener, podName})`, `removeApplicationListener`, `removeApplicationListeners` and `removeAllListeners`.

Listeners run before the publish call returns. There is no deferral to the end of the current operation.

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

The parameter type determines what the listener receives. Subscribe to several event types with separate methods.

### Built-in events

| Event | Raised when |
| --- | --- |
| `ContextSetupEvent` | Setup finished: singletons are instantiated and the lifecycle processor has run. |
| `ContextReadyEvent` | The context is ready. |
| `ContextStartedEvent` | The context is started. |
| `ContextStoppedEvent` | The context is stopped (`context.stop()`). |
| `ContextClosedEvent` | The context is closing. |
| `CompletedInitializationEvent` | All singletons are initialized. |
| `StartupEvent` | Startup completed; carries a `StartupTracker`. |
| `ExitCodeEvent` | The application exit code is being determined. |
| `AvailabilityEvent` | Readiness or liveness changes. |
| `HotReloadEvent` / `HotRestartEvent` | Development hot reload or restart; each carries a delta. |
| `RepositoryEvent` | Repository operations emit entity events (data module). |
| `RetryEvent` | Retry attempts and exhaustion (retry module). |

`ContextFailedEvent` and `ContextRestartedEvent` are defined, but nothing in the framework currently publishes them. There is no `ContextRefreshedEvent`.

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
  Future<void> onApplicationEvent(OrderPlacedEvent event) async {
    // update read model
  }
}
```

`onApplicationEvent` returns `Future<void>`, and `supportsEventOf(event)` can narrow which events are accepted (it defaults to `event is E`).

## Ordering listeners

`@Order(n)` only affects listeners registered as objects that the comparator sees, such as `ApplicationEventListener` implementations. It has no effect on `@EventListener` methods, whose adapter order is fixed.

If ordering between annotated listeners matters, make them interface listeners (and implement `Ordered` or use `PriorityOrdered`), or move the coordination into one listener.

## Synchronous handling

All delivery is synchronous in the publisher's flow. Keep listener work short. For long-running reactions, hand work to a scheduled task or an executor rather than blocking the publisher.

An exception from an awaited listener propagates to the publisher and aborts the remaining dispatch. Decide deliberately whether failures should roll back the publishing operation; when they should not, catch and log inside the listener.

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
| The publisher throws | An awaited listener threw | Catch and log inside the listener |
| An async listener's error is lost | The adapter does not await it | Handle errors inside the method |
| Listener order is wrong | `@Order` does not apply to `@EventListener` methods | Use an interface listener with `getOrder()` |
| The event is handled twice | Registered as both a mapped listener and a bus listener | Register once |
| The request is slow | Long synchronous listener | Hand the work to an executor or scheduler |
| The event is lost after a crash | The bus is in-process | Use a broker or an outbox |
