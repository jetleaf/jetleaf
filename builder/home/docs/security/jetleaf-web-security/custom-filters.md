---
title: Custom filters
description: Extend SecurityFilter, choose an order, place it with an anchor, and handle the context and errors correctly.
---

# Custom filters

A custom filter is a subclass of `SecurityFilter` that you add to a
`SecurityFilterChain`. It runs at a position you choose, can read and write the
request's security context, and can stop the request or pass it on.

This page covers the contract a subclass must satisfy, how to place it, how to
handle the context and errors, and how to test it. The chain that runs it is
described in [The security filter chain](filter-chain.md), and the full order
table in [Filter ordering](filter-ordering.md).

## Extending SecurityFilter

`SecurityFilter` implements the web `Filter` contract and `Ordered`. A subclass
supplies two members: `order` and `doFilter`. Equality and hashing are derived
from the runtime type and the order, so two instances of the same filter class
at the same order are equal.

The following filter accepts a tenant header and exposes it to the rest of the
request. The validator is a `@Service`, injected through the constructor.

```dart title="lib/tenant/tenant_validator.dart"
import 'package:jetleaf/jetleaf.dart';

@Service()
final class TenantValidator {
  static const Set<String> _known = {'acme', 'globex'};

  bool isKnown(String tenantId) => _known.contains(tenantId);
}
```

```dart title="lib/tenant/tenant_filter.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'tenant_validator.dart';

final class TenantFilter extends SecurityFilter {
  TenantFilter(this._validator);

  static const String TENANT_ATTRIBUTE = 'tenantId';

  final TenantValidator _validator;

  @override
  int get order => SecurityFilterOrders.AUTHENTICATION - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final tenant = request.getHeaders().get('X-Tenant-Id')?.first;
    if (tenant == null || !_validator.isKnown(tenant)) {
      response.setStatus(HttpStatus.FORBIDDEN);
      await response.getBody().close();
      return;
    }

    request.setAttribute(TENANT_ATTRIBUTE, tenant);
    try {
      await chain.next(request, response);
    } finally {
      request.removeAttribute(TENANT_ATTRIBUTE);
    }
  }
}
```

`TenantFilter` carries no annotation, so the container does not register it.
The [placing](#placing-it) section constructs it inside a `@Configuration`.

### order

`order` is an `int` read by `SecurityFilter.getOrder()`. Lower values run
earlier, and a `SecurityFilterChain` sorts its filters by this value when it is
constructed.

- Read the position from `SecurityFilterOrders` instead of writing a literal.
  The table leaves gaps between built-in slots, so a small offset such as
  `AUTHENTICATION - 1` cannot collide with another filter.
- Pick a position relative to what your filter depends on. A filter that reads
  the current authentication runs after `SECURITY_CONTEXT_HOLDER` (`-60`). A
  filter whose exceptions should be translated runs after
  `EXCEPTION_TRANSLATION` (`-55`).
- `getOrder()` also exposes the value to `AnnotationAwareOrderComparator`,
  which sorts web filter Pods. The same number is reused there, but the two
  pipelines are separate; see [Filter ordering](filter-ordering.md).

Equal orders keep their registration order inside a chain, because the sort
uses the original index as a tie-break.

### doFilter

`doFilter` receives the request, the response and the remaining chain. One rule
governs it: call `chain.next(request, response)` exactly once, unless the filter
deliberately ends the request.

- To continue, `await chain.next(request, response)`. Code after the `await`
  runs on the way back out.
- To stop, write a complete response, close the body if you opened it, and
  `return` without calling `next`. `TenantFilter` does this for an unknown
  tenant.
- Calling `next` twice invokes the remainder of the chain again.
  `FilterChain.next` documents this as unexpected behavior, and the chain's
  internal cursor advances on every call, so the second call starts where the
  first stopped.

:::caution
Do not call `next` after you have written a status or body. The downstream
filter and the handler then write to a response that is already committed.
:::

## Placing it

There are two ways to add a filter to a chain. `addFilter` uses the filter's own
`order`. `addFilterBefore` and `addFilterAfter` place it relative to a built-in
filter, called an anchor.

```dart title="lib/tenant/tenant_security_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'tenant_filter.dart';
import 'tenant_validator.dart';

@Configuration()
final class TenantSecurityConfiguration {
  @Pod()
  SecurityFilterChain apiChain(TenantValidator validator) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..addFilterBefore(TenantFilter(validator), AuthenticationFilter)
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().authenticated(),
            ))
          .build();
}
```

`addFilterBefore(filter, anchor)` wraps the filter with order `anchor - 1`, and
`addFilterAfter` uses `anchor + 1`. The wrapper owns the position; the filter's
own `order` is ignored for that placement. Here `TenantFilter` lands at `-51`,
immediately before `AuthenticationFilter` at `-50`.

The anchor must be a key in `SecurityFilterOrders.BY_TYPE`. The lookup is exact:
a subclass of an anchor type is a different `Type` and does not resolve. An
unknown type throws `IllegalArgumentException` with the message
`anchor: Unknown security filter type (got <type>)`.

```dart title="lib/tenant/broken_anchor_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'tenant_filter.dart';
import 'tenant_validator.dart';

@Configuration()
final class BrokenAnchorConfiguration {
  @Pod()
  SecurityFilterChain brokenChain(TenantValidator validator) =>
      (HttpSecurity()
            // Throws: TenantFilter is not a key in BY_TYPE.
            ..addFilterBefore(TenantFilter(validator), TenantFilter))
          .build();
}
```

The check runs when the builder method is called, so a bad anchor in a `@Pod`
method fails application startup.

### A Pod is also a web filter

`FilterManager` discovers every Pod assignable to `Filter` and runs it in the
web pipeline. `SecurityFilter` implements `Filter`, so a filter registered as a
Pod is picked up there as well as anywhere you add it to a chain.

```dart title="lib/audit/pod_audit_filter.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
final class PodAuditFilter extends SecurityFilter {
  @override
  int get order => SecurityFilterOrders.AUTHORIZATION + 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    await chain.next(request, response);
  }
}
```

`PodAuditFilter` runs as a web filter at order `1` through `getOrder()`, whether
or not a chain contains it. If a configuration also calls
`..addFilter(podAuditFilter)`, the same work runs inside the chain and again in
the web pipeline.

:::warning
Decide once where the filter belongs. For a chain-only filter, leave the class
unannotated and construct it in the chain's `@Pod` method, as
`TenantSecurityConfiguration` does. For a web-only filter, annotate it and do
not add it to a chain. Registering it as a Pod and also placing it in a chain
runs it in both pipelines.
:::

The numeric order is reused in both pipelines, but it means different things in
each. A Pod filter's position relative to `FilterChainProxy` comes from the
web-filter sort, not from its chain slot.

## Reading and writing the context

The current identity lives in `SecurityContextHolder`. The
`SecurityContextHolderFilter` runs at `-60` and binds a `SecurityContext` to a
forked zone around the rest of the chain; it saves the context when the chain
finishes and clears it in a `finally`. A filter with a higher order runs inside
that binding, where `SecurityContextHolder.hasContext()` is `true`.

To read, obtain the context and inspect its `authentication`:

```dart title="lib/audit/audit_filter.dart"
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

final class AuditFilter extends SecurityFilter {
  @override
  int get order => SecurityFilterOrders.AUTHORIZATION - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final authentication =
        SecurityContextHolder.obtainContext().authentication;
    print('principal=${authentication?.obtainName() ?? 'none'}');

    await chain.next(request, response);

    print('${request.getRequestURI().path} -> ${response.getStatus()}');
  }
}
```

To write, replace the authentication of the bound context. `updateContext`
copies the authentication from the context you pass into the bound one:

```dart title="lib/audit/service_elevation_filter.dart"
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

final class ServiceElevationFilter extends SecurityFilter {
  @override
  int get order => SecurityFilterOrders.AUTHORIZATION - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    if (!SecurityContextHolder.hasContext()) {
      await chain.next(request, response);
      return;
    }

    final previous = SecurityContextHolder.obtainContext().authentication;
    SecurityContextHolder.updateContext(
      SecurityContext(
        UsernamePasswordAuthenticationToken.authenticated(
          principal: 'service-account',
          authorities: {const SimpleGrantedAuthority('ROLE_SERVICE')},
        ),
      ),
    );

    try {
      await chain.next(request, response);
    } finally {
      SecurityContextHolder.updateContext(SecurityContext(previous));
    }
  }
}
```

Two rules for writes:

- **Clear or restore what you set.** The holder saves the context it loaded when
  the chain finishes, so a mutation you leave on that context can be persisted
  to the session. Restore the previous authentication in a `finally`, as above,
  or set it to `null` with `SecurityContextHolder.clearContext()`.
- **Check the binding first.** Outside a zone created by `runWithContext`,
  `updateContext` throws `IllegalStateException`, and the fallback context
  returned by `obtainContext` rejects assignment. A filter that runs before the
  holder, or outside a chain, cannot mutate the ambient context.

If you need a context of your own for a nested call, bind it with
`SecurityContextHolder.runWithContext(callback, context)`. The previous zone
binding is restored when the callback returns, and `clearContext` is a safe
no-op outside a bound zone.

## Error handling

An exception thrown from `doFilter` unwinds the chain. Downstream filters do not
run, and the error reaches whoever called the chain. Two choices follow from
that.

Let the error propagate when you cannot act on it. `ExceptionTranslationFilter`
at `-55` catches `AuthenticationException` and `AccessDeniedException` from the
filters after it and turns them into a challenge or a denial. An
`AccessDeniedException` produces a 401 challenge for an anonymous or remembered
caller and a 403 for a trusted principal. A filter placed after `-55` gets this
translation; one placed before it throws past the translator, which has not been
entered yet.

```dart title="lib/tenant/strict_tenant_filter.dart"
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'tenant_filter.dart';
import 'tenant_validator.dart';

final class StrictTenantFilter extends SecurityFilter {
  StrictTenantFilter(this._validator);

  final TenantValidator _validator;

  @override
  int get order => SecurityFilterOrders.AUTHENTICATION - 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    final tenant = request.getHeaders().get('X-Tenant-Id')?.first;
    if (tenant == null || !_validator.isKnown(tenant)) {
      // Runs after ExceptionTranslationFilter, so it is translated:
      // a 403 for a trusted principal, a 401 challenge otherwise.
      throw AccessDeniedException('Unknown tenant: $tenant');
    }

    request.setAttribute(TenantFilter.TENANT_ATTRIBUTE, tenant);
    try {
      await chain.next(request, response);
    } finally {
      request.removeAttribute(TenantFilter.TENANT_ATTRIBUTE);
    }
  }
}
```

Handle the error yourself when you can write a complete response. The excerpt
below replaces the `try` block in `StrictTenantFilter`; the surrounding class
and imports are unchanged. Do not rethrow, and do not call `next`:

```dart title="lib/tenant/strict_tenant_filter.dart (excerpt)"
try {
  await chain.next(request, response);
} on AccessDeniedException catch (error) {
  response.setStatus(HttpStatus.FORBIDDEN);
  await response.getBody().close();
  print('denied: ${error.message}');
  return;
}
```

Keep cleanup in a `finally`, not after `next`. A context, a request attribute or
a header you set before delegating must be released on the error path too. The
chain's own filters use this pattern: `SecurityContextHolderFilter` saves and
clears in nested `finally` blocks, and `FilterChainProxy` clears the context in
an outer one.

## Once-per-request considerations

Inside a chain, each filter is invoked once per request when the chain matches,
because the chain walks its list with a cursor that advances on every call. You
rarely need a guard there. The guard matters when the same filter can enter the
pipeline again through a nested, error or async dispatch, which is the case for
web filters.

The built-in components use request attributes for this. `FilterChainProxy` sets
`HANDLED_ATTRIBUTE`, `SecurityContextHolderFilter` sets `APPLIED_ATTRIBUTE`, and
a chain sets a per-run marker that it removes afterwards. A custom filter can
use the same idea:

```dart title="lib/audit/once_per_request_audit_filter.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

final class OncePerRequestAuditFilter extends SecurityFilter {
  static const String APPLIED = 'myapp.audit.applied';

  @override
  int get order => SecurityFilterOrders.AUTHORIZATION + 1;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    if (request.getAttribute(APPLIED) == true) {
      await chain.next(request, response);
      return;
    }
    request.setAttribute(APPLIED, true);

    print('auditing ${request.getRequestURI().path}');
    await chain.next(request, response);
  }
}
```

The marker is deliberately left in place: it lives for the request, so later
dispatches skip the work. Remove it in a `finally` only when a retry after a
failure is what you want, as `SecurityContextHolderFilter` does when loading the
context fails.

Keep per-request state out of instance fields. A filter is normally a singleton,
shared by concurrent requests. Store per-request values on the request or in the
zone-bound context instead.

## Testing a filter

Test placement and behavior separately. Placement is visible on the built chain
through its public `filters` list:

```dart title="test/tenant_security_configuration_test.dart"
import 'package:jetleaf_web_security/filter.dart';
import 'package:test/test.dart';

import 'package:my_app/tenant/tenant_security_configuration.dart';
import 'package:my_app/tenant/tenant_validator.dart';

void main() {
  test('the tenant filter is anchored before authentication', () {
    final chain =
        TenantSecurityConfiguration().apiChain(TenantValidator());

    final orders = chain.filters.map((filter) => filter.order);

    expect(orders, contains(SecurityFilterOrders.AUTHENTICATION - 1));
  });
}
```

For behavior, call `doFilter` with a recording chain. The request and response
below are test doubles, not part of Jetleaf; `noSuchMethod` covers the members
the filter does not touch.

```dart title="test/tenant_filter_test.dart"
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import 'package:my_app/tenant/tenant_filter.dart';
import 'package:my_app/tenant/tenant_validator.dart';

final class _TestRequest implements ServerHttpRequest {
  _TestRequest({
    this.path = '/api/orders',
    Map<String, String> headers = const {},
  }) {
    headers.forEach(_headers.set);
  }

  final String path;
  final HttpHeaders _headers = HttpHeaders();
  final Map<String, Object> _attributes = {};

  @override
  HttpHeaders getHeaders() => _headers;

  @override
  Uri getRequestURI() => Uri.parse(path);

  @override
  Object? getAttribute(String name) => _attributes[name];

  @override
  void setAttribute(String name, Object value) => _attributes[name] = value;

  @override
  void removeAttribute(String name) => _attributes.remove(name);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final class _TestResponse implements ServerHttpResponse {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final class _RecordingChain implements FilterChain {
  int calls = 0;

  @override
  Future<void> next(
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    calls++;
  }
}

void main() {
  test('records the tenant and continues the chain once', () async {
    final request = _TestRequest(headers: {'X-Tenant-Id': 'acme'});
    final chain = _RecordingChain();

    await TenantFilter(TenantValidator())
        .doFilter(request, _TestResponse(), chain);

    expect(chain.calls, 1);
    expect(request.getAttribute(TenantFilter.TENANT_ATTRIBUTE), 'acme');
  });
}
```

Add a second test for the terminating branch with a response double that records
`setStatus` and `getBody().close()`, and a third that asserts the tenant
attribute is removed after the chain completes.

For the surrounding pipeline see [The security filter chain](filter-chain.md)
and [Filter ordering](filter-ordering.md). For the context a filter reads, see
[The SecurityContextHolderFilter](context-holder-filter.md), and for translated
errors see [Exception translation](exception-translation.md).
