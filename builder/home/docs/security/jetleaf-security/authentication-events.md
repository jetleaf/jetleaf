---
title: Authentication events and auditing
description: Publish and listen to authentication outcomes without changing the authentication result.
---

# Authentication events and auditing

An authentication event reports what an authentication attempt did: it
succeeded, or it failed and for what reason. Events are observability, not
control. A publisher or a listener never decides whether a caller is
authenticated, and an error in either one is not allowed to change the outcome.

This page covers the event family, the two shipped publishers, how to listen
from a pod, and what an audit or metrics listener may safely record. It is for
application code that tracks sign-ins, exports counters, or writes an audit
trail.

## The event family

`AuthenticationEvent` is the sealed base type. It extends `ApplicationEvent`
and carries the `Authentication` object whose processing produced the event, so
an observer can read the principal, authorities, and details without running
the authentication pipeline again.

| Event | Meaning | Extra data |
| --- | --- | --- |
| `AuthenticationSuccessEvent` | Credentials were verified and a trusted token was produced. | `authentication` |
| `AuthenticationFailureEvent` | Authentication did not complete. | `authentication`, `exception` |
| `AuthenticationFailureBadCredentialsEvent` | The credentials were rejected, or the username was unknown. | `authentication`, `exception` |
| `AuthenticationFailureDisabledEvent` | The account exists but is disabled. | `authentication`, `exception` |
| `AuthenticationFailureLockedEvent` | The account is locked. | `authentication`, `exception` |
| `AuthenticationFailureExpiredEvent` | The account itself has expired. | `authentication`, `exception` |
| `AuthenticationFailureCredentialsExpiredEvent` | The account is valid but its credentials expired. | `authentication`, `exception` |

The specialized types extend `AuthenticationFailureEvent`, not
`AuthenticationEvent` directly. A listener for the failure base type therefore
receives every failure, while a listener for one subtype receives only that
reason.

Because the base type is sealed, you can switch over an event exhaustively with
two cases: success and failure.

```dart title="lib/authentication_event_summary.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class AuthenticationEventSummary {
  String summarize(AuthenticationEvent event) => switch (event) {
        AuthenticationSuccessEvent(:final authentication) =>
          'success ${authentication.obtainName()}',
        AuthenticationFailureEvent(
          :final authentication,
          :final exception,
        ) =>
          'failure ${authentication.obtainName()} ${exception.runtimeType}',
      };
}
```

The event instance is immutable. The `authentication` reference is fixed when
the event is constructed, so a listener cannot swap the token, but it can still
mutate the token it points at. Treat the carried authentication as read-only.

## Publishers

`AuthenticationEventPublisher` is the seam between an authentication manager
and whatever observes the result. It has two methods:

```dart
void publishAuthenticationSuccess(Authentication authentication);
void publishAuthenticationFailure(
  Authentication authentication,
  AuthenticationException exception,
);
```

`ProviderManager` calls the success method once for an attempt that produced a
trusted result, and the failure method when the attempt is rejected. A result
that came from a parent manager is not announced again, because the parent
already published its own event. The manager wraps both calls and discards
exceptions from the publisher, so a broken audit sink cannot turn a successful
login into a failure or replace the real exception.

Implementations should be safe to call from concurrent requests and should
handle their own delivery errors. The manager guards the call, but it should
not be the only guard.

### NoOpAuthenticationEventPublisher

`NoOpAuthenticationEventPublisher` is the default publisher of
`ProviderManager` when the `eventPublisher` argument is omitted. It is
stateless, has a `const` constructor, and both methods do nothing.

```dart title="lib/quiet_authentication_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class QuietAuthenticationConfig {
  @Pod()
  AuthenticationEventPublisher authenticationEventPublisher() =>
      const NoOpAuthenticationEventPublisher();
}
```

Registering this pod opts out of event publication even when the security
auto-configuration is active. The post-processor removes the framework default
when an application pod of the same contract exists.

:::note
The `ProviderManager` constructor falls back to the no-op publisher, but
`SecurityAutoConfiguration` separately registers a
`BusAuthenticationEventPublisher` pod under
`jetleaf.security.authenticationEventPublisher`. A manager that injects the pod
publishes to the event bus even though the constructor's own fallback is the
no-op. The two defaults apply at different layers.
:::

### BusAuthenticationEventPublisher

`BusAuthenticationEventPublisher` forwards each outcome to Jetleaf's
`ApplicationEventBus`. It implements `ApplicationEventBusAware`, so the
container supplies the bus through `setApplicationEventBus` when the publisher
is created as a pod. Delivery is fire-and-forget: the publishing methods are
synchronous and do not wait for listeners, and errors from the bus are
swallowed.

The publisher also narrows a failure exception to the most specific event type.
The mapping is covered in the next section.

In an auto-configured application the publisher pod already exists. Inject it
where the manager is built:

```dart title="lib/authentication_manager_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class AuthenticationManagerConfig {
  @Pod()
  AuthenticationManager authenticationManager(
    DaoAuthenticationProvider provider,
    AuthenticationEventPublisher eventPublisher,
  ) =>
      ProviderManager([provider], eventPublisher: eventPublisher);
}
```

If you declare the publisher yourself, the equivalent pod is
`BusAuthenticationEventPublisher()`. Leaving the declaration to
auto-configuration keeps one publisher for the whole application.

## Specialized failure events

`BusAuthenticationEventPublisher` maps the exception that rejected the attempt
to the matching failure event. The mapping mirrors the exception hierarchy.

| Exception | Published event |
| --- | --- |
| `BadCredentialsException` | `AuthenticationFailureBadCredentialsEvent` |
| `UsernameNotFoundException` | `AuthenticationFailureBadCredentialsEvent` |
| `DisabledException` | `AuthenticationFailureDisabledEvent` |
| `LockedException` | `AuthenticationFailureLockedEvent` |
| `AccountExpiredException` | `AuthenticationFailureExpiredEvent` |
| `CredentialsExpiredException` | `AuthenticationFailureCredentialsExpiredEvent` |
| Any other `AuthenticationException` | `AuthenticationFailureEvent` |

An unknown username is reported as bad credentials because providers mask it
that way by default. If you disable masking, `UsernameNotFoundException` still
maps to the same event, so a listener cannot use the event type to tell the two
apart. See [Authentication exceptions](./exceptions.md) for the exception
hierarchy itself.

A service can turn the event subtype into a stable reason string:

```dart title="lib/authentication_failure_reason.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class AuthenticationFailureReason {
  String of(AuthenticationFailureEvent event) => switch (event) {
        AuthenticationFailureBadCredentialsEvent() => 'bad-credentials',
        AuthenticationFailureDisabledEvent() => 'disabled',
        AuthenticationFailureLockedEvent() => 'locked',
        AuthenticationFailureExpiredEvent() => 'account-expired',
        AuthenticationFailureCredentialsExpiredEvent() =>
          'credentials-expired',
        AuthenticationFailureEvent() => 'other',
      };
}
```

Keep the base case last. New event types in a later version fall through to it
instead of breaking the switch.

## Listening from a pod

A pod receives events through methods annotated with `@EventListener()`. The
container discovers the methods at startup and registers an adapter for each
one. The parameter type selects the events: a parameter of type
`AuthenticationFailureEvent` also accepts its specialized subtypes.

```dart title="lib/authentication_listener.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class AuthenticationListener {
  final List<String> auditTrail = [];

  @EventListener()
  void onSuccess(AuthenticationSuccessEvent event) {
    auditTrail.add('success ${event.authentication.obtainName()}');
  }

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) {
    auditTrail.add(
      'failure ${event.authentication.obtainName()} '
      '${event.exception.runtimeType}',
    );
  }
}
```

The list is illustrative. An audit listener in production forwards each entry
to a log, a durable store, or a metrics backend instead of keeping it in memory.

Two delivery details matter for listeners:

- Listeners run inline in the publisher's flow. Keep them short and hand slow
  work to an executor or a queue.
- `@Order` does not affect `@EventListener` methods. If ordering matters,
  implement `ApplicationEventListener` instead, or coordinate inside one
  listener.

An `@EventListener` method may also take no arguments. The annotation's
optional `EventType<T>` makes the target explicit when the parameter type alone
is not enough.

## What never to log

The failure event carries the attempted token, and the token can hold the very
secret that was presented. `ProviderManager` erases credentials before
publishing, but a publisher can be called by other code, and an event can be
constructed by hand with a token that still holds its credentials. Treat every
event as sensitive.

:::warning
Never log credentials or compact tokens. That includes passwords, the
`Authorization` header, a compact JWT, OAuth2 access or refresh tokens, SAML
responses, CAS tickets, and session identifiers. Erasure reduces the risk; it
does not make the object safe to serialize.
:::

| Never record | Safe to record |
| --- | --- |
| `authentication.obtainCredentials()` | `authentication.obtainName()` |
| The raw request header or cookie | `authentication.obtainAuthorities()` strings |
| `event.exception.message` when it may echo input | `event.exception.runtimeType` |
| The full event or token via `toString()` | The event type and `event.getTimestamp()` |
| The event source when it is the token | A success or failure flag |

Format an entry from explicit fields instead of dumping the object:

```dart title="lib/authentication_log_entry.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class AuthenticationLogEntry {
  String format(
    Authentication authentication,
    AuthenticationException error,
  ) {
    final authorities = authentication
        .obtainAuthorities()
        .map((authority) => authority.obtainAuthority())
        .toList()
      ..sort();
    final credential =
        authentication.obtainCredentials() == null ? 'none' : 'present';

    return 'principal=${authentication.obtainName()} '
        'authorities=$authorities credentials=$credential '
        'error=${error.runtimeType}';
  }
}
```

Recording whether a credential was present is enough to debug a flow. The value
itself belongs nowhere in a log.

## Auditing and metrics

Events give you the raw material for both an audit trail and counters. Useful
aggregations include:

- Successful and failed attempts, split by failure event type.
- Failures per principal or per remote address, to spot guessing.
- Account-state failures (`disabled`, `locked`, `expired`), which often need an
  operator rather than the user.
- Time between attempt and success, using the event timestamp.

Events are in-process and not durable. If an audit record must survive a crash,
write it to an external sink inside the listener. The listener still must not
throw in a way that changes the authentication result.

A metrics listener keeps counters keyed by outcome:

```dart title="lib/authentication_metrics.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class AuthenticationMetrics {
  final Map<String, int> _counters = {};

  @EventListener()
  void onSuccess(AuthenticationSuccessEvent event) {
    _increment('authentication.success');
  }

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) {
    _increment('authentication.failure.${event.exception.runtimeType}');
  }

  int count(String name) => _counters[name] ?? 0;

  void _increment(String name) {
    _counters[name] = (_counters[name] ?? 0) + 1;
  }
}
```

Export the map to your metrics system on a schedule, or replace the map with a
counter client. Keep the keys bounded: the exception type is a small set,
while a principal name or an address is not.

For how the manager produces these events, see
[Authentication managers and providers](./managers-and-providers.md). For the
token fields that must stay out of logs, see
[Authentication, tokens and trust](./authentication-model.md) and
[Sessions, cookies, and tokens](../concepts/sessions-cookies-and-tokens.md).
