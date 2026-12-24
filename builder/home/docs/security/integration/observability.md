---
title: Auditing, logging and metrics
description: Turn authentication and authorization outcomes into logs, audit events and metrics without leaking credentials.
---

# Auditing, logging and metrics

Every authentication and authorization decision has two lives: the decision
itself, and the record you keep of it. This page shows how to turn Jetleaf
security outcomes into log lines, audit events and metrics that answer who did
what, when and why, without copying a credential into any of them.

## Authentication events

An authentication attempt ends in a success or a failure, and Jetleaf reports
both as events. `AuthenticationEvent` is the sealed base type. It carries the
`Authentication` object that produced the event, so an observer can read the
principal, authorities and details without running the authentication pipeline
again.

`AuthenticationSuccessEvent` is the success case. `AuthenticationFailureEvent`
is the failure base, with specialized subtypes for bad credentials, disabled,
locked, expired and credentials-expired accounts. A listener on the base type
receives every failure; a listener on one subtype receives only that reason.

`ProviderManager` publishes through an `AuthenticationEventPublisher`.
`BusAuthenticationEventPublisher` forwards to the application event bus and
narrows the failure exception to the matching subtype;
`NoOpAuthenticationEventPublisher` discards everything. The security
auto-configuration registers the bus publisher, so a manager that injects it
publishes to the bus and a `@EventListener()` method in a pod receives the
events.

Events are not enforcement. The manager discards anything a publisher throws,
and a listener cannot turn a failed attempt into a success or the reverse. Keep
listeners short, because they run inline with the authentication flow, and never
make a decision depend on one.

```dart title="lib/audit/authentication_audit_listener.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf/logging.dart';
import 'package:jetleaf_security/authentication.dart';

import 'audit_correlation.dart';
import 'authentication_audit_formatter.dart';

@Service()
class AuthenticationAuditListener {
  static final Log _log = LogFactory.getLog('authentication.audit');

  AuthenticationAuditListener(this._formatter);

  final AuthenticationAuditFormatter _formatter;

  @EventListener()
  void onSuccess(AuthenticationSuccessEvent event) => _log.info(
        _formatter.format(event, AuditCorrelation.current ?? 'none'),
      );

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) => _log.info(
        _formatter.format(event, AuditCorrelation.current ?? 'none'),
      );
}
```

The listener records the same fields for both outcomes. The formatter and the
correlation helper are defined in the next section.

## What to log and what never to log

An audit line is a set of named fields, not a serialized object. Record the
fields that let someone reconstruct the decision, and nothing that lets them
replay it.

| Field | Record | Why |
| --- | --- | --- |
| Outcome | `success` or `failure` | The first thing every query filters on. |
| Principal | `authentication.obtainName()` | Ties the event to an identity. |
| Correlation id | request id or trace id | Joins this line to the rest of the request. |
| Failure reason | `exception.runtimeType` | Bounded, stable and safe. |
| Authorities | sorted authority names | Explains what the principal held. |
| Timestamp | `event.getTimestamp()` in UTC | Orders events across hosts. |
| ACL target | object type and identifier | Names what was protected. |
| Permission | `permission.obtainName()` | Names what was asked for. |

Never record:

- Anything from `obtainCredentials()`, including passwords, client secrets and
  API keys.
- The `Authorization` header, cookies, session identifiers or CSRF tokens.
- Compact JWTs, OAuth2 access or refresh tokens, SAML responses or CAS tickets.
- The `toString()` of a token, an event, a request or a response.
- `exception.message` until you know it cannot echo user input.
- Request or response bodies, or full header maps.
- Personal data you do not need in order to answer an audit question.

:::warning
A failure event carries the attempted token. `ProviderManager` erases
credentials before publishing, but a token can be built by hand with its secret
still attached. Treat every event as sensitive and never serialize its
authentication object.
:::

### Correlation ids

A correlation id turns separate lines into one story: the request that
authenticated, the ACL check it triggered and the denial it received all carry
the same value. Accept one from the edge when a proxy or client supplies it,
generate one when it does not, and put it on the request so the response and
every later log line can repeat it.

`AuditCorrelation` below is application code, not part of Jetleaf. It carries
the id across asynchronous work with a `Zone`, the same mechanism
`SecurityContextHolder` uses for the current authentication.

```dart title="lib/audit/audit_correlation.dart"
import 'dart:async';

/// Application code, not part of Jetleaf: carries one correlation id across
/// the asynchronous work of a request.
abstract final class AuditCorrelation {
  static const Symbol _key = #auditCorrelationId;

  static String? get current => Zone.current[_key] as String?;

  static R run<R>(String id, R Function() body) =>
      runZoned(body, zoneValues: {_key: id});
}
```

Bind it at the start of the security chain. The filter reads or creates the id,
writes it to the request and the response, and runs the rest of the chain inside
the correlation:

```dart title="lib/audit/request_id_filter.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'audit_correlation.dart';

final class RequestIdFilter extends SecurityFilter {
  RequestIdFilter();

  @override
  int get order => SecurityFilterOrders.REQUEST_FIREWALL + 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) {
    final id = request.getHeaders().getFirst('X-Request-Id') ??
        DateTime.now().microsecondsSinceEpoch.toString();
    request.setAttribute('requestId', id);
    response.getHeaders().set('X-Request-Id', id);
    return AuditCorrelation.run(id, () => chain.next(request, response));
  }
}
```

Register it with `addFilter`, which respects the filter's own order, so it runs
just after the request firewall:

```dart title="lib/audit/audit_chain_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'request_id_filter.dart';

@Configuration()
class AuditChainConfiguration {
  @Pod()
  SecurityFilterChain auditChain() => (HttpSecurity()
        ..addFilter(RequestIdFilter())
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

[Filter ordering](../jetleaf-web-security/filter-ordering.md) covers the
anchors and the slots each built-in filter occupies.

### Formatting the line

One application service keeps the field list, and therefore the redaction
rules, in a single place. It reads only the principal name, authority names, the
exception type and the timestamp.

```dart title="lib/audit/authentication_audit_formatter.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class AuthenticationAuditFormatter {
  const AuthenticationAuditFormatter();

  Map<String, Object?> fields(
    AuthenticationEvent event,
    String correlationId,
  ) {
    final authentication = event.authentication;
    final authorities = authentication.obtainAuthorities()
        .map((authority) => authority.obtainAuthority())
        .toList()
      ..sort();
    final reason = switch (event) {
      AuthenticationFailureEvent(:final exception) =>
        exception.runtimeType.toString(),
      _ => 'none',
    };

    return {
      'correlationId': correlationId,
      'outcome': event is AuthenticationSuccessEvent ? 'success' : 'failure',
      'principal': authentication.obtainName(),
      'authorities': authorities,
      'reason': reason,
      'at': event.getTimestamp().toUtc().toIso8601String(),
    };
  }

  String format(AuthenticationEvent event, String correlationId) {
    final values = fields(event, correlationId);
    return values.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join(' ');
  }
}
```

The method returns a map as well as a line, so the same allowlist feeds a log
sink and a durable audit store.

## ACL auditing

An ACL decision concerns one object, one SID and one permission. The ACL layer
reports a decision only when the matching entry asks for it, through the
`auditSuccess` and `auditFailure` flags on `AclEntry`. Both default to `false`,
and the default `AclAuditor` is `NoOpAclAuditor`, so auditing is opt-in twice.

| Kind | Produced by | Meaning |
| --- | --- | --- |
| `grant` | Admin edit | An entry was added or re-granted. |
| `revoke` | Admin edit | An entry was removed or denied. |
| `accessGranted` | Permission check | A matching entry granted access and asked for success auditing. |
| `accessDenied` | Permission check | A matching entry denied access and asked for failure auditing. |

`AclAuditEvent` carries the kind, the `objectIdentity`, the `sid` and the
`permission`. It has no timestamp on purpose, so it is deterministic and
comparable in tests; read the clock when you record it. A deny wins over a grant
within one ACL, so a denied check reports only entries whose `auditFailure`
flag is set.

:::caution
An ACL audit event is not an access log. Only entries with an audit flag
produce one, so a missing event means "not requested", not "allowed". Do not
build an alert that treats silence as a grant.
:::

The auditor is a plain pod. The evaluator and the admin service each receive it
through their own constructor, so replacing the default pod is not enough on its
own: pass the auditor when you build them.

```dart title="lib/audit/logging_acl_auditor.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf/logging.dart';
import 'package:jetleaf_security/authorization.dart';

import 'audit_correlation.dart';

@Component()
class LoggingAclAuditor implements AclAuditor {
  static final Log _log = LogFactory.getLog('acl.audit');

  @override
  void record(AclAuditEvent event) {
    try {
      _log.info(
        'correlation=${AuditCorrelation.current ?? 'none'} '
        'kind=${event.kind.name} '
        'type=${event.objectIdentity.obtainType()} '
        'id=${event.objectIdentity.obtainIdentifier()} '
        'sid=${event.sid.obtainValue()} '
        'permission=${event.permission.obtainName()}',
      );
    } catch (_) {
      // The evaluator does not guard this call: auditing must never change
      // the authorization decision.
    }
  }
}
```

```dart title="lib/audit/acl_audit_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';

@Configuration()
class AclAuditConfiguration {
  @Pod()
  PermissionEvaluator permissionEvaluator(
    AclService acls,
    AclAuditor auditor,
  ) =>
      AclPermissionEvaluator(aclService: acls, auditor: auditor);

  @Pod()
  AclAdminService aclAdminService(AclService acls, AclAuditor auditor) =>
      DefaultAclAdminService(aclService: acls, auditor: auditor);
}
```

Turn the flags on for the entries that matter: pass `auditSuccess: true` or
`auditFailure: true` when you build an `AclEntry` or call `AclAdminService`.
Auditing a grant is useful; auditing every read on a hot object is not.

## Metrics that matter

Logs answer who; metrics answer how many. Keep a small set of counters with
bounded labels:

| Metric | Source | Use |
| --- | --- | --- |
| `authentication.success` | `AuthenticationSuccessEvent` | Baseline traffic. |
| `authentication.failure.<type>` | `AuthenticationFailureEvent` | Separates wrong credentials from account state. |
| `acl.accessGranted` / `acl.accessDenied` | `AclAuditEvent` | ACL decisions by outcome. |
| `acl.grant` / `acl.revoke` | `AclAuditEvent` | Administrative churn. |

Do not label by principal, session id, token, IP address or user agent. Those
values are unbounded, they multiply the series count, and they are personal
data. Put the identity in the log line, where it belongs, and aggregate the
metric.

The registry below is application code; Jetleaf does not ship an authentication
counter. It consumes the events from the previous sections, and it implements
`AclAuditor` so the same registry can receive ACL decisions. Register either
this auditor or the logging one, or write one auditor that forwards to both.

```dart title="lib/audit/security_metrics.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';

@Service()
class SecurityMetrics implements AclAuditor {
  final Map<String, int> _counters = {};

  @EventListener()
  void onAuthenticationSuccess(AuthenticationSuccessEvent event) {
    _increment('authentication.success');
  }

  @EventListener()
  void onAuthenticationFailure(AuthenticationFailureEvent event) {
    _increment('authentication.failure.${event.exception.runtimeType}');
  }

  @override
  void record(AclAuditEvent event) {
    _increment('acl.${event.kind.name}');
  }

  int count(String name) => _counters[name] ?? 0;

  Map<String, int> snapshot() => Map<String, int>.unmodifiable(_counters);

  void _increment(String name) {
    _counters[name] = (_counters[name] ?? 0) + 1;
  }
}
```

The map is a process-local buffer, not durable storage. Export it on a schedule,
or replace it with your metrics client, and keep the export off the
authentication path.

## Alerting

Alert on rates and states that need a person, not on every failure. A wrong
password is normal; a spike of them is not. Useful signals:

- The failure ratio over a window, with a minimum volume so one failed login
  does not page anyone.
- A spike in one reason. `LockedException` and `DisabledException` often mean
  the account needs an operator, not the user.
- A spike in `acl.accessDenied`, which can be a permission regression or a
  probe.
- Many distinct principals failing from one address, which suggests credential
  stuffing. Aggregate that in the metrics backend, not with an address label in
  the process.
- No successful authentications while attempts continue, which points at an
  outage or a broken key.
- A gap in audit events, which means the sink or the auditor is failing.

Account-state failures are cheap to detect at the source, because the event
subtype already says what to do:

```dart title="lib/audit/authentication_alert_listener.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf/logging.dart';
import 'package:jetleaf_security/authentication.dart';

import 'audit_correlation.dart';

@Service()
class AuthenticationAlertListener {
  static final Log _log = LogFactory.getLog('authentication.alert');

  @EventListener()
  void onFailure(AuthenticationFailureEvent event) {
    final action = switch (event) {
      AuthenticationFailureLockedEvent() => 'unlock-account',
      AuthenticationFailureDisabledEvent() => 'review-account',
      AuthenticationFailureExpiredEvent() => 'renew-account',
      AuthenticationFailureCredentialsExpiredEvent() =>
        'prompt-password-change',
      _ => null,
    };
    if (action == null) return;

    _log.warn(
      'correlation=${AuditCorrelation.current ?? 'none'} '
      'principal=${event.authentication.obtainName()} '
      'reason=${event.exception.runtimeType} action=$action',
    );
  }
}
```

Rate-based rules belong where the counters live, because a process-local map
resets on restart and has no window. Route the alert to a runbook, and keep
tokens, headers and exception messages out of the alert payload; the
correlation id is enough to find the matching log line.

## A privacy checklist

An audit record is personal data with a security purpose. Before you ship a
sink, check each item:

- [ ] The field list is an allowlist, reviewed by someone who knows the domain.
- [ ] No credential, token, header, cookie, session id, assertion or ticket can
      reach the sink.
- [ ] Exception messages are excluded unless proven not to echo input.
- [ ] Principal names, addresses and user agents are minimized, masked or
      pseudonymized where the full value is not needed.
- [ ] Metric labels are bounded and free of personal data.
- [ ] Records have a retention period, a deletion procedure and restricted read
      access.
- [ ] The sink is encrypted in transit and at rest, and its credentials are not
      in the same log.
- [ ] The correlation id is not a secret and is not derived from one.
- [ ] Timestamps are UTC and come from one clock source.
- [ ] A test feeds a token-bearing event through the export and asserts the
      secret is absent.

Make the safe shape the only shape the sink accepts:

```dart title="lib/audit/audit_record_writer.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

import 'authentication_audit_formatter.dart';

/// Application code, not part of Jetleaf: the destination of audit records.
abstract interface class AuditSink {
  Future<void> write(Map<String, Object?> fields);
}

@Service()
class AuditRecordWriter {
  AuditRecordWriter(this._formatter, this._sink);

  final AuthenticationAuditFormatter _formatter;
  final AuditSink _sink;

  Future<void> write(AuthenticationEvent event, String correlationId) =>
      _sink.write(_formatter.fields(event, correlationId));
}
```

The writer takes an event, but it can only hand the sink the fields the
formatter produces. A new field has to pass the formatter's allowlist first.

For the event family and its publishers, see
[Authentication events and auditing](../jetleaf-security/authentication-events.md).
For ACL entries and evaluator wiring, see
[Domain-object ACLs](../jetleaf-security/acl.md). For how denials become 401 and
403 responses, see
[Exception translation](../jetleaf-web-security/exception-translation.md), and
for the token fields that must stay out of storage, see
[Sessions, cookies and tokens](../concepts/sessions-cookies-and-tokens.md).
