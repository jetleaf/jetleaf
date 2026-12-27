---
title: The security filter chain
description: How FilterChainProxy selects one SecurityFilterChain per request and what happens when none matches.
---

# The security filter chain

A Jetleaf web application enforces security with a small pipeline. A web filter
called `FilterChainProxy` chooses one `SecurityFilterChain` for the request, and
that chain runs its `SecurityFilter` instances in order before handing control
to the application.

This page explains the parts, how selection is ordered, and why a request that
matches no chain is denied instead of allowed. It is for application code that
configures web security, and for anyone writing a custom filter or matcher. The
wider model is described in the [Security overview](../overview.md).

## SecurityFilter

`SecurityFilter` is the base class for every filter that runs inside a security
chain. It implements the web `Filter` contract and `Ordered`, so it can take part
in the web pipeline, and it adds an `order` value that positions it inside a
security chain.

| Member | Meaning |
| --- | --- |
| `order` | Position inside the chain. Lower values run earlier. |
| `getOrder()` | Exposes `order` to `AnnotationAwareOrderComparator`, which `FilterManager` uses to sort web filter Pods. |
| `doFilter(request, response, chain)` | The work of the filter. Call `chain.next` unless the filter deliberately terminates the request. |

A chain sorts its filters by `order` when it is constructed, so the execution
sequence does not depend on the order in which the filters were configured.
Equality is derived from the runtime type and the order, which keeps filter sets
stable when chains are compared.

The framework ships filters for CORS, rate limiting, response headers, CSRF,
exception translation, context binding, authentication, anonymous principals,
authorization and the chain proxy itself. `SecurityFilterOrders` is the single
order table for the built-in filters, and it leaves gaps so a custom filter can
be inserted without colliding with a built-in one.

The following filter is application code, not a Jetleaf type. It shows the
contract a subclass implements: read an order from the table, do work, and
continue the chain unless the request is finished.

```dart title="lib/security/maintenance_filter.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

/// Application filter: rejects requests while maintenance mode is on.
final class MaintenanceFilter extends SecurityFilter {
  MaintenanceFilter(this._isMaintenanceMode);

  final bool Function() _isMaintenanceMode;

  @override
  int get order => SecurityFilterOrders.REQUEST_FIREWALL + 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    if (_isMaintenanceMode()) {
      response.setStatus(HttpStatus.SERVICE_UNAVAILABLE);
      await response.getBody().close();
      return;
    }
    await chain.next(request, response);
  }
}
```

A filter that writes a response and returns without calling `chain.next`
terminates the request. Every other filter must continue the chain, or the
downstream filters and the application never run.

## SecurityFilterChain

A `SecurityFilterChain` is an ordered list of `SecurityFilter` instances
guarded by a `RequestMatcher`. When the matcher accepts a request, the chain
runs its filters one at a time through an internal virtual chain whose final
link is the downstream web filter chain. When the matcher declines, the chain
delegates straight to the downstream filters.

The constructor takes a matcher, the filters and a selection order:

```dart title="lib/security/chain_builder.dart"
import 'package:jetleaf_web_security/filter.dart';

import 'maintenance_filter.dart';

final chain = SecurityFilterChain(
  requestMatcher: PathPatternMatcher('/api/**'),
  filters: [MaintenanceFilter(() => false)],
  order: 0,
);
```

`requestMatcher` defaults to `const AnyRequestMatcher()`, `order` defaults to
`0`, and `filters` is required. The filters are copied, sorted and made
unmodifiable.

### Matcher and order

Two values decide where a chain applies and when it is considered:

- **Matcher.** `requestMatcher` answers whether the chain is eligible for a
  request. A chain whose matcher is `AnyRequestMatcher` is a catch-all; the
  `isFallback()` method reports that case.
- **Order.** `order` is the selection order when several chains are registered.
  Lower values are considered first. It is separate from the order of the
  filters inside the chain.

The chain also guards against running twice for one request. `FilterChainProxy`
records the selected chain in the `PROXY_ATTRIBUTE` request attribute, and a
chain that sees a different chain there passes the request through. A
`HANDLED_ATTRIBUTE` marks that some chain already owns the request, and a
per-chain marker prevents a nested dispatch from re-entering a chain that is
still running.

The following configuration builds one chain with an explicit matcher. The
`order` call sets the chain's selection order, not a filter's order.

```dart title="lib/security/chain_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ChainConfiguration {
  @Pod()
  SecurityFilterChain apiChain() => HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/api/**'))
    ..order(0)
    ..authorizeHttpRequests((auth) {
      auth.requestMatchers(['/api/public/**']).permitAll();
      auth.anyRequest().authenticated();
    })
    ..build();
}
```

A `SecurityFilterChain` can also be registered directly, for example through
`WebConfigurer.addFilters`, without a proxy. In that case the chain is its own
selector: it checks its matcher, marks the request as handled when it accepts,
and the first matching directly registered chain wins exclusively.

## FilterChainProxy

`FilterChainProxy` is a single web `Filter` that selects the first matching
`SecurityFilterChain` and runs it. Register it as a Pod and `FilterManager`
discovers it automatically. Its own order is
`SecurityFilterOrders.CHAIN_PROXY`, an external web-filter order that is
distinct from every order inside a chain.

### Selection

For each request the proxy does the following:

1. If the request is already marked as handled, it passes the request through.
2. Otherwise it marks the request as handled.
3. It validates the raw request target with `SecurityRequestFirewall`.
4. It asks each chain's matcher in sorted order and stops at the first chain
   that matches.
5. If a chain matched, it records that chain in `PROXY_ATTRIBUTE` and runs it.
6. If no chain matched, it writes `403 Forbidden`.

The proxy copies and sorts the chains it receives, so the selection order is
deterministic no matter how the caller listed them.

```dart title="lib/security/proxy_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ProxyConfiguration {
  @Pod()
  FilterChainProxy filterChainProxy() {
    final api = HttpSecurity()
      ..securityMatcher(PathPatternMatcher('/api/**'))
      ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated())
      ..build();

    return FilterChainProxy([api]);
  }
}
```

With this proxy, `/api/orders` reaches the API chain, while `/health` matches
nothing and receives a `403`.

### One chain per request

At most one chain runs per request. When one matches, exactly that chain is
executed and the remaining chains are skipped. The proxy also runs at most once
per request: the marker it sets deliberately outlives the call, so an error
dispatch or an async dispatch does not repeat security processing. The selected
chain clears the
`PROXY_ATTRIBUTE` when it finishes, and the proxy clears the
`SecurityContextHolder` context in an outer `finally` block on every path,
including matcher and firewall failures.

### Unmatched requests are denied

An unmatched request is denied, not trusted. The proxy's no-match branch, shown
in outline with the surrounding method omitted (`selected` is the chain chosen
earlier in `doFilter`):

```dart title="lib/security/filter_chain_proxy.dart"
if (selected == null) {
  // Deny closed: an unmatched request is not implicitly trusted.
  response.setStatus(HttpStatus.FORBIDDEN);
  await response.getBody().close();
  return;
}
```

The proxy writes the status and closes the body without calling the downstream
chain, so the application never sees an ungoverned request. In a default
application `WebSecurityAutoConfiguration` registers a fallback chain that
matches every request, so the no-match branch is reached when you supply your
own chains or proxy without a fallback. A `403` can also come from a matching
chain whose authorization rules deny the request; that denial is produced later,
by the authorization filter and exception translation, not by the proxy's
selection branch.

## RequestMatcher

`RequestMatcher` is the strategy that decides whether a chain governs a
request. It has one method, `matches(ServerHttpRequest)`, and implementations
must be deterministic, free of side effects on the request, and safe to call
concurrently. A `true` result means the chain is eligible; it does not
guarantee that the request will be handled.

### Any request

`AnyRequestMatcher` always returns `true`. It is the default matcher of a chain
and the type that `isFallback()` checks for. Because a fallback accepts
everything, the proxy orders it after specific chains of the same order.

You can register a matcher as a Pod and inject it into the chain that uses it:

```dart title="lib/security/matcher_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class MatcherConfiguration {
  @Pod()
  RequestMatcher apiReadMatcher() =>
      PathPatternMatcher('/api/**', method: 'GET');

  @Pod()
  SecurityFilterChain apiReadChain(RequestMatcher apiReadMatcher) =>
      HttpSecurity()
        ..securityMatcher(apiReadMatcher)
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll())
        ..build();
}
```

### Path pattern with method

`PathPatternMatcher` matches an Ant-style path pattern and an optional HTTP
method. Patterns are compiled once at construction into an anchored regular
expression, so the whole path must match:

- `*` matches characters within one path segment.
- `**` spans segments.
- `?` matches exactly one character.

A `null` method matches any HTTP method, and method comparison is
case-insensitive.

```dart title="lib/security/path_matchers.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

bool isApiRead(ServerHttpRequest request) {
  const matcher = PathPatternMatcher('/api/**', method: 'GET');
  return matcher.matches(request);
}
```

`isApiRead` returns `true` only for a `GET` whose path is under `/api/`. A
`POST /api/orders` and a `GET /health` both return `false`.

## Multiple chains

A proxy usually holds more than one chain. They are sorted by:

1. `order` ascending, so an explicit order always wins;
2. specific chains before fallback chains, where a fallback matcher is
   `AnyRequestMatcher`;
3. registration order.

The second rule is why a fallback registered first cannot shadow a more
specific chain registered later at the same order. The third rule matters
because the sort is not stable: two chains with an equal order and the same
specificity keep the order in which you registered them. A fallback chain sorts
last only within its own order; a fallback with a lower `order` is still
considered first.

At request time the first matching chain wins and the rest are skipped, so the
order of the list is the order of precedence.

```dart title="lib/security/multiple_chains.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class SecurityChains {
  @Pod()
  SecurityFilterChain adminChain() => HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/admin/**'))
    ..order(0)
    ..authorizeHttpRequests((auth) => auth.anyRequest().hasRole('ADMIN'))
    ..build();

  @Pod()
  SecurityFilterChain apiChain() => HttpSecurity()
    ..securityMatcher(PathPatternMatcher('/api/**'))
    ..order(1)
    ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated())
    ..build();

  @Pod()
  SecurityFilterChain fallbackChain() => HttpSecurity()
    ..order(2)
    ..authorizeHttpRequests((auth) => auth.anyRequest().denyAll())
    ..build();
}
```

The auto-configuration collects every `SecurityFilterChain` Pod and passes
them to the proxy. A service can inspect the resulting order through the
proxy's public `chains` list:

```dart title="lib/security/chain_diagnostics.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Service()
class ChainDiagnostics {
  ChainDiagnostics(this._proxy);

  final FilterChainProxy _proxy;

  List<String> describe() => [
    for (final chain in _proxy.chains)
      '${chain.isFallback() ? 'fallback' : 'specific'} order=${chain.order}',
  ];
}
```

## The firewall relationship

Before any chain matcher runs, `FilterChainProxy` validates the raw request
target with `SecurityRequestFirewall`. Path matchers and the router may
normalize encoded or relative segments differently, so the firewall applies a
conservative rule: reject rather than interpret. A target that is ambiguous is
rejected even when no chain would have matched it.

The firewall inspects only the path, not the query string. It rejects a path
that contains `//`, `.` or `..` segments, `;`, a raw backslash, control
characters, a malformed percent escape, or an encoded form of any of these,
including `%2e`, `%2f`, `%5c`, `%3b`, `%00`, encoded control bytes and `%25`.
A rejected request receives `400 Bad Request`, the body is closed, and the
chain is not called. Inside a chain the firewall runs at
`SecurityFilterOrders.REQUEST_FIREWALL`, before every other security filter.

| Request | Result |
| --- | --- |
| `GET /api//admin` | `400`, rejected by the firewall before matching |
| `GET /api/orders?redirect=%2e` | Matched normally; the query is data, not routing |
| `GET /health` with no matching chain | `403`, denied by the proxy |

You can pass an explicit firewall when you construct a proxy:

```dart title="lib/security/firewall_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class FirewallConfiguration {
  @Pod()
  FilterChainProxy filterChainProxy() => FilterChainProxy(
    [
      HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated())
        ..build(),
    ],
    firewall: SecurityRequestFirewall(),
  );
}
```

The firewall answers whether a target is safe to interpret; it does not authenticate
or authorize. For the identity side see [Authentication](../authentication.md),
for the decisions that follow chain selection see
[Authorization](../authorization.md), and for the context the proxy clears see
[Security context](../jetleaf-security/security-context.md).
