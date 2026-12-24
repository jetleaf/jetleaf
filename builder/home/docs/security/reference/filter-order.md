---
title: Filter order reference
description: Every built-in filter slot, the external chain-proxy order, and the anchor map.
---

# Filter order reference

`SecurityFilterOrders` is the canonical order table for the security filter
pipeline. This page lists every constant it declares, gives each numeric value,
separates the two order domains, and maps the filter types that
`addFilterBefore` and `addFilterAfter` accept as anchors.

Use it when you place a custom filter or when you need to know which built-in
filter runs at a given position. The narrative version is
[Filter ordering](../jetleaf-web-security/filter-ordering.md); how a custom
filter behaves at its position is covered in
[Custom filters](../jetleaf-web-security/custom-filters.md).

## Internal slots

Most constants order filters *inside* a `SecurityFilterChain`. Lower values run
earlier. `SecurityFilterChain` sorts by `SecurityFilter.order` when it is built,
and equal orders keep their registration order. The constants leave gaps, so a
small offset such as `AUTHENTICATION - 1` cannot collide with a built-in slot.

Several constants are defined relative to an anchor rather than as literals:
`REQUEST_CACHE_AWARE` is `AUTHENTICATION - 9`, `LOGOUT` is `AUTHENTICATION - 8`,
`LOGIN_PAGE` is `AUTHENTICATION - 7`, `FORM_LOGIN` is `AUTHENTICATION - 6`,
`BASIC` is `AUTHENTICATION - 4`, and `REMEMBER_ME` is `AUTHENTICATION + 4`. The
values below are the results.

| Constant | Value | Filter |
| --- | --- | --- |
| `REQUEST_FIREWALL` | `-110` | `SecurityRequestFirewall` |
| `CORS` | `-100` | `CorsFilter` |
| `RATE_LIMITING` | `-95` | `RateLimitingFilter` |
| `HEADERS` | `-80` | `SecurityHeadersFilter` |
| `CSRF` | `-70` | `CsrfFilter` |
| `SECURITY_CONTEXT_HOLDER` | `-60` | `SecurityContextHolderFilter` |
| `REQUEST_CACHE_AWARE` | `-59` | `RequestCacheAwareFilter` |
| `LOGOUT` | `-58` | `LogoutFilter` |
| `LOGIN_PAGE` | `-57` | `DefaultLoginPageGeneratingFilter` |
| `FORM_LOGIN` | `-56` | `UsernamePasswordAuthenticationFilter` |
| `EXCEPTION_TRANSLATION` | `-55` | `ExceptionTranslationFilter` |
| `BASIC` | `-54` | `BasicAuthenticationFilter` |
| `AUTHENTICATION` | `-50` | `AuthenticationFilter` |
| `REMEMBER_ME` | `-46` | `RememberMeAuthenticationFilter` |
| `ANONYMOUS` | `-40` | `AnonymousAuthenticationFilter` |
| `SESSION_MANAGEMENT` | `-30` | `SessionManagementFilter`, `SessionCreationFilter` |
| `AUTHORIZATION` | `0` | `AuthorizationFilter` |

`SESSION_MANAGEMENT` is a slot with two consumers and no anchor. Nothing in
`BY_TYPE` maps to it.

## External proxy order

`CHAIN_PROXY` is not a chain slot. It is the position of `FilterChainProxy`
among the web filters discovered by `FilterManager`, and it is declared as
`Ordered.HIGHEST_PRECEDENCE + 2`, immediately after `jetleaf_web`'s CORS and
CSRF filters (which use `Ordered.HIGHEST_PRECEDENCE` and
`Ordered.HIGHEST_PRECEDENCE + 1`).

| Constant | Value | Filter | Domain |
| --- | --- | --- | --- |
| `CHAIN_PROXY` | `Ordered.HIGHEST_PRECEDENCE + 2` | `FilterChainProxy` | Web filters sorted by `FilterManager` |

In this release `Ordered.HIGHEST_PRECEDENCE` is `0x7FFFFFFF`, so the expression
evaluates to `2147483649`. Do not compare that number with an internal slot.
The web filter list is sorted by `AnnotationAwareOrderComparator`; a
`SecurityFilterChain` sorts its own list by `SecurityFilter.order`. Arithmetic
between `CHAIN_PROXY` and `AUTHENTICATION` says nothing about execution order.
`CHAIN_PROXY` also never appears in `BY_TYPE`, so `FilterChainProxy` is not an
anchor.

## Anchor lookup table

An anchor is a `Type` key in `SecurityFilterOrders.BY_TYPE`. The lookup is
exact: a subclass of an anchor type is a different `Type` and does not resolve.
Only the following types can be passed to `addFilterBefore` or `addFilterAfter`.

| Anchor type | Slot | Value |
| --- | --- | --- |
| `SecurityRequestFirewall` | `REQUEST_FIREWALL` | `-110` |
| `CorsFilter` | `CORS` | `-100` |
| `RateLimitingFilter` | `RATE_LIMITING` | `-95` |
| `SecurityHeadersFilter` | `HEADERS` | `-80` |
| `CsrfFilter` | `CSRF` | `-70` |
| `SecurityContextHolderFilter` | `SECURITY_CONTEXT_HOLDER` | `-60` |
| `RequestCacheAwareFilter` | `REQUEST_CACHE_AWARE` | `-59` |
| `LogoutFilter` | `LOGOUT` | `-58` |
| `DefaultLoginPageGeneratingFilter` | `LOGIN_PAGE` | `-57` |
| `UsernamePasswordAuthenticationFilter` | `FORM_LOGIN` | `-56` |
| `ExceptionTranslationFilter` | `EXCEPTION_TRANSLATION` | `-55` |
| `BasicAuthenticationFilter` | `BASIC` | `-54` |
| `AuthenticationFilter` | `AUTHENTICATION` | `-50` |
| `RememberMeAuthenticationFilter` | `REMEMBER_ME` | `-46` |
| `AnonymousAuthenticationFilter` | `ANONYMOUS` | `-40` |
| `AuthorizationFilter` | `AUTHORIZATION` | `0` |

The map has sixteen entries, one for each internal constant that is anchorable.
Not anchorable:

- `SessionManagementFilter` and `SessionCreationFilter`, which share
  `SESSION_MANAGEMENT` (`-30`) but are absent from `BY_TYPE`.
- `FilterChainProxy`, whose `CHAIN_PROXY` order belongs to the external domain.
- Any custom filter or subclass, including a subclass of an anchor type.

## Insertion rules

`HttpSecurity` exposes `addFilter`, `addFilterBefore` and `addFilterAfter`, each
forwarding to `SecurityFilterChainBuilder`:

- `addFilter(filter)` adds the filter unwrapped. Its own `order` decides where it
  runs.
- `addFilterBefore(filter, anchor)` wraps the filter with order `anchor - 1`.
- `addFilterAfter(filter, anchor)` wraps the filter with order `anchor + 1`.

The wrapper owns the position. A filter placed with an anchor still has an
`order` getter, but that value is ignored for that placement; it matters only
when the same filter is added with `addFilter`.

An anchor that is not a key in `BY_TYPE` throws `IllegalArgumentException` with
the message `anchor: Unknown security filter type (got <type>)`. The check runs
when the builder method is called, so an invalid anchor in a chain declared as a
`@Pod` fails application startup.

The sample below defines a request-id filter and places it immediately before
authentication. `RequestIdFilter` is your code, not part of Jetleaf.

```dart title="lib/request_id_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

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

@Configuration()
final class RequestIdConfiguration {
  @Pod()
  SecurityFilterChain apiChain() =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..addFilterBefore(RequestIdFilter(), AuthenticationFilter)
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

`addFilterBefore` resolves `AuthenticationFilter` to `AUTHENTICATION`
(`-50`), so the wrapped filter runs at `-51`.

For the chain that consumes these orders see
[The security filter chain](../jetleaf-web-security/filter-chain.md). For the
authentication manager behind `AuthenticationFilter` see
[Authentication](../authentication.md), and for the final gate see
[Authorization](../authorization.md).
