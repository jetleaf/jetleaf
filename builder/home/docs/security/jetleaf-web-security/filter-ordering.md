---
title: Filter ordering
description: The canonical order table, the two order domains, and how custom filters are placed.
---

# Filter ordering

Every filter in a security chain has a numeric position, and the chain sorts by
that position before the first request arrives. This page shows where the
positions come from, why the table holds two unrelated domains, and how to
insert your own filter at a chosen point.

## SecurityFilterOrders

`SecurityFilterOrders` is the single canonical order table for filters inside a
`SecurityFilterChain`. It is declared in
`lib/src/filter/chain/filter_orders.dart` and exported from
`package:jetleaf_web_security/filter.dart`. Each constant is an `int`; lower
values run earlier inside a chain. Neighbouring constants leave gaps, so a
custom filter can be placed with a small offset without colliding with a
built-in one.

Built-in filters read their `order` getter from this class. None declares an
independent numeric literal. The login family also has
`AuthenticationFilterOrders`, kept as a source-compatible alias that forwards
every member to `SecurityFilterOrders`; new code reads `SecurityFilterOrders`
directly. `FilterChainProxy` reads the one external constant, `CHAIN_PROXY`.

```dart title="lib/request_id_filter.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
final class RequestIdFilter extends SecurityFilter {
  static const String ATTRIBUTE = 'requestId';

  @override
  int get order => SecurityFilterOrders.AUTHENTICATION - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    request.setAttribute(ATTRIBUTE, id);
    response.getHeaders().set('X-Request-Id', id);
    await chain.next(request, response);
  }
}
```

`AUTHENTICATION` is `-50`, so this filter has order `-51` and runs immediately
before the authentication filter.

## The two order domains

`SecurityFilterOrders` holds two kinds of value, and different code sorts each
kind. One domain orders filters inside a chain; the other orders the web
filters that the server discovers. They share a class and a name, not a scale.

### Internal chain slots

Every constant except `CHAIN_PROXY` is an internal slot. `SecurityFilterChain`
sorts its filters by `SecurityFilter.order` in its constructor, and equal
orders keep their registration order. A slot therefore only has meaning
relative to other filters in the same chain.

```dart title="lib/api_security_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
final class ApiSecurityConfiguration {
  @Pod()
  SecurityFilterChain apiChain(AuthenticationManager manager) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..authenticationManager(manager)
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

The chain above contains the default filters for its configuration, each at the
slot listed in the table below.

### The external proxy order

`CHAIN_PROXY` is the one value that is not a chain slot. It is the position of
`FilterChainProxy` among the web filters discovered by `FilterManager`, and it
is declared as `Ordered.HIGHEST_PRECEDENCE + 2`, immediately after
`jetleaf_web`'s CORS and CSRF filters. It never appears in `BY_TYPE`.

The two domains are sorted by different code paths: `FilterManager` sorts its
web filter list with `AnnotationAwareOrderComparator`, while a
`SecurityFilterChain` sorts its own list with `SecurityFilter.order`. Nothing
compares those lists, so arithmetic between `CHAIN_PROXY` and an internal slot
such as `AUTHENTICATION` says nothing about execution order. Use `CHAIN_PROXY`
only when you configure a proxy's position among web filters, and an internal
slot only when you place a filter inside a chain.

```dart title="lib/security_pipeline_report.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Service()
final class SecurityPipelineReport {
  final FilterChainProxy _proxy;

  SecurityPipelineReport(this._proxy);

  void printOrders() {
    // External web-filter position of the proxy.
    print('proxy: ${_proxy.order}');
    // Internal slots of each chain's filters.
    for (final chain in _proxy.chains) {
      print(chain.filters.map((filter) => filter.order).toList());
    }
  }
}
```

The proxy also sorts its chains by `SecurityFilterChain.order`. That is a
selection order between chains, separate from both filter domains.

## The full order table

Values are listed from lowest to highest. The filter column names the type
whose `order` getter reads the constant.

| Constant | Value | Filter | Role |
| --- | --- | --- | --- |
| `REQUEST_FIREWALL` | `-110` | `SecurityRequestFirewall` | Rejects ambiguous request targets before anything else reads them. |
| `CORS` | `-100` | `CorsFilter` | Answers preflight requests and adds CORS headers. |
| `RATE_LIMITING` | `-95` | `RateLimitingFilter` | Sheds abusive traffic before credential work. |
| `HEADERS` | `-80` | `SecurityHeadersFilter` | Writes response headers, including on later errors. |
| `CSRF` | `-70` | `CsrfFilter` | Validates the double-submit token before credentials. |
| `SECURITY_CONTEXT_HOLDER` | `-60` | `SecurityContextHolderFilter` | Loads and binds the per-request context. |
| `REQUEST_CACHE_AWARE` | `-59` | `RequestCacheAwareFilter` | Replays a request saved before a challenge. |
| `LOGOUT` | `-58` | `LogoutFilter` | Terminates a matching logout request. |
| `LOGIN_PAGE` | `-57` | `DefaultLoginPageGeneratingFilter` | Renders the generated login page. |
| `FORM_LOGIN` | `-56` | `UsernamePasswordAuthenticationFilter` | Processes a posted user name and password. |
| `EXCEPTION_TRANSLATION` | `-55` | `ExceptionTranslationFilter` | Converts security exceptions into 401 and 403. |
| `BASIC` | `-54` | `BasicAuthenticationFilter` | Processes an `Authorization: Basic` header. |
| `AUTHENTICATION` | `-50` | `AuthenticationFilter` | Extracts and authenticates credentials. |
| `REMEMBER_ME` | `-46` | `RememberMeAuthenticationFilter` | Restores an identity from a cookie. |
| `ANONYMOUS` | `-40` | `AnonymousAuthenticationFilter` | Installs an anonymous principal when none exists. |
| `SESSION_MANAGEMENT` | `-30` | `SessionManagementFilter`, `SessionCreationFilter` | Applies the session policy after a principal exists. |
| `AUTHORIZATION` | `0` | `AuthorizationFilter` | Applies the URL authorization rules. |

The proxy sits outside this table:

| Constant | Value | Filter | Domain |
| --- | --- | --- | --- |
| `CHAIN_PROXY` | `Ordered.HIGHEST_PRECEDENCE + 2` | `FilterChainProxy` | Web filters discovered by `FilterManager`. |

`SESSION_MANAGEMENT` is a slot but not an anchor: both session filters read it,
and neither appears in `BY_TYPE`. The same is true of `CHAIN_PROXY`, which
belongs to the external domain.

```dart title="lib/order_table_reporter.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Service()
final class OrderTableReporter {
  @PostConstruct()
  void report() {
    final entries = SecurityFilterOrders.BY_TYPE.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    for (final entry in entries) {
      print('${entry.value.toString().padLeft(4)} ${entry.key}');
    }
  }
}
```

The reporter prints only the anchorable types, in ascending order.

## Adding custom filters

`HttpSecurity` exposes `addFilterBefore`, `addFilterAfter` and `addFilter`.
Each forwards to the matching method on `SecurityFilterChainBuilder`.

```dart title="lib/security_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'audit_filter.dart';
import 'request_id_filter.dart';
import 'timing_filter.dart';

@Configuration()
final class SecurityConfiguration {
  @Pod()
  SecurityFilterChain apiChain(
    AuthenticationManager manager,
    RequestIdFilter requestId,
    AuditFilter audit,
    TimingFilter timing,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..authenticationManager(manager)
            ..addFilterBefore(requestId, AuthenticationFilter)
            ..addFilterAfter(audit, AuthorizationFilter)
            ..addFilter(timing)
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

### addFilterBefore

`addFilterBefore(filter, anchor)` looks up the anchor in
`SecurityFilterOrders.BY_TYPE` and wraps the filter with order `anchor - 1`.
`RequestIdFilter` lands at `-51`, just before `AuthenticationFilter`.

```dart
..addFilterBefore(requestId, AuthenticationFilter)
```

### addFilterAfter

`addFilterAfter(filter, anchor)` uses `anchor + 1`. `AuditFilter` lands at `1`,
just after the final authorization gate.

```dart
..addFilterAfter(audit, AuthorizationFilter)
```

The wrapper owns the position: the wrapped filter's own `order` getter is not
used for placement. `AuditFilter` still extends `SecurityFilter` and implements
`doFilter`, but its `order` only matters when it is added with `addFilter`.

```dart title="lib/audit_filter.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
final class AuditFilter extends SecurityFilter {
  @override
  int get order => SecurityFilterOrders.AUTHORIZATION;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    await chain.next(request, response);
    print('${request.getRequestURI().path} -> ${response.getStatus()}');
  }
}
```

### addFilter

`addFilter(filter)` adds the filter unwrapped. Its own `order` decides where it
runs, because the chain sorts every filter together at construction.

```dart
..addFilter(timing)
```

```dart title="lib/timing_filter.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
final class TimingFilter extends SecurityFilter {
  @override
  int get order => SecurityFilterOrders.AUTHORIZATION - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final started = DateTime.now();
    await chain.next(request, response);
    print('${DateTime.now().difference(started).inMilliseconds} ms');
  }
}
```

`TimingFilter` runs at `-1`, just before authorization, not at the end of the
chain.

## Anchors and errors

An anchor is a `Type` key in `SecurityFilterOrders.BY_TYPE`. Only the types in
that map resolve. Any other type throws `IllegalArgumentException` with the
message `anchor: Unknown security filter type (got <type>)`, from both
`addFilterBefore` and `addFilterAfter`.

The lookup is exact: a subclass of `AuthenticationFilter` is a different
`Type` and does not resolve to the `AUTHENTICATION` slot. `BY_TYPE` also omits
`SessionManagementFilter`, `SessionCreationFilter` and `FilterChainProxy`, so
none of them can be an anchor even though the first two have a slot and the
last has an external order.

The check runs when the builder method is called, so a bad anchor in a chain
declared as a pod fails application startup.

```dart title="lib/invalid_anchor_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'request_id_filter.dart';

@Configuration()
final class InvalidAnchorConfiguration {
  @Pod()
  SecurityFilterChain invalidChain(RequestIdFilter requestId) =>
      (HttpSecurity()
            // Throws: SessionManagementFilter is not in BY_TYPE.
            ..addFilterBefore(requestId, SessionManagementFilter))
          .build();
}
```

## Worked example

The following files make a complete application. `RequestIdFilter` is the
component from the first section, `AuditFilter` is the one above, and the
configuration positions both in a single API chain.

```dart title="lib/security_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'audit_filter.dart';
import 'request_id_filter.dart';

@Configuration()
final class SecurityConfiguration {
  @Pod()
  SecurityFilterChain apiChain(
    AuthenticationManager manager,
    RequestIdFilter requestId,
    AuditFilter audit,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..authenticationManager(manager)
            ..addFilterBefore(requestId, AuthenticationFilter)
            ..addFilterAfter(audit, AuthorizationFilter)
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/annotation.dart';

@EnableWebSecurity()
@JetleafApplicationStarter()
class OrdersApplication {}

void main(List<String> args) async {
  await JetleafApplication.run(OrdersApplication(), args);
}
```

Inside the API chain, `RequestIdFilter` runs at `-51`, before
`AuthenticationFilter` at `-50`, and `AuditFilter` runs at `1`, after
`AuthorizationFilter` at `0`. The order of the `..addFilterBefore` and
`..addFilterAfter` calls in the DSL does not change those positions.

For the chain and its URL rules see [Authorization](../authorization.md). For
the authentication manager and providers see
[Authentication](../authentication.md).
