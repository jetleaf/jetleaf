---
title: CORS
description: Configuring cross-origin policy, origin patterns and credentials, and understanding preflight behavior.
---

# CORS

Cross-Origin Resource Sharing (CORS) is the browser mechanism that lets a page
on one origin read a response from another origin. This page explains the policy
model `jetleaf_web_security` implements, how `CorsFilter` enforces it, and how
to configure it on a security chain.

## Same-origin policy

An origin is the triple of scheme, host and port. `https://app.example.com` and
`https://api.example.com` differ by host; `https://app.example.com:8443`
differs by port. The same-origin policy lets a document read responses only
from its own origin.

A cross-origin request is still sent. The browser hides the response unless the
server opts in, and CORS is that opt-in, expressed in response headers. The
server states which origins may read the response with
`Access-Control-Allow-Origin`, and the browser enforces it.

A cross-origin request carries an `Origin` header:

```http
GET /orders HTTP/1.1
Host: api.example.com
Origin: https://app.example.com
```

Without a matching `Access-Control-Allow-Origin` in the response, the browser
discards the body. The request already reached the server, which is why CORS is
not a substitute for authorization. A client that is not a browser, such as
curl, a Dart `HttpClient` or a mobile app, sends no `Origin` and enforces
nothing.

## Simple vs preflight

Browsers split cross-origin requests into two kinds.

A *simple* request uses `GET`, `HEAD` or `POST` with only safelisted headers and
content types. The browser sends it directly and checks the response headers
afterward.

A *preflighted* request is anything else: `DELETE`, `PUT`, a `POST` with
`Content-Type: application/json`, or any request with an `Authorization` header.
The browser first sends an `OPTIONS` request with `Access-Control-Request-Method`
and `Access-Control-Request-Headers`, and sends the real request only if the
preflight is approved.

`CorsFilter` recognizes a preflight by the method `OPTIONS` together with an
`Access-Control-Request-Method` header (`cors_filter.dart:113`). A controller
that exposes a safe read and an unsafe write shows the difference:

```dart title="lib/orders_controller.dart"
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/orders')
class OrdersController {
  @GetMapping(path: '/')
  List<String> list() => ['order-1', 'order-2'];

  @DeleteMapping(path: '/{id}')
  Map<String, String> remove(@PathVariable(value: 'id') String id) =>
      {'removed': id};
}
```

`GET /orders` from another origin is simple. `DELETE /orders/1` is preflighted
because `DELETE` is not a simple method. Neither endpoint is protected by CORS:
the browser decides whether the caller may read the response, and the server
still authorizes the request. See
[Authorization rules](./authorization-rules.md).

## CorsConfiguration

`CorsConfiguration` is an immutable policy object. You construct it directly or
tune it through `CorsConfigurer` inside `HttpSecurity.cors`. Its fields and
defaults are:

| Field | Default | Meaning |
| --- | --- | --- |
| `allowedOrigins` | `['*']` | Exact origins, or the `*` wildcard. |
| `allowedOriginPatterns` | `[]` | Shell-style patterns matched in addition to the exact origins. |
| `allowedMethods` | `GET POST PUT PATCH DELETE OPTIONS` | Methods a preflight may request. |
| `allowedHeaders` | `Authorization Content-Type X-XSRF-TOKEN` | Request headers a preflight may request. |
| `exposedHeaders` | `[]` | Response headers the browser may read. |
| `allowCredentials` | `false` | Whether cookies and authorization headers are supported. |
| `maxAgeSeconds` | `3600` | Preflight cache lifetime. |
| `originMatcher` | `DefaultCorsOriginMatcher` | Strategy that decides whether an origin is allowed. |

A policy registered as a pod and injected into a chain:

```dart title="lib/security/cors_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class CorsPolicy {
  @Pod()
  CorsConfiguration browserCors() => const CorsConfiguration(
        allowedOrigins: ['https://app.example.com'],
        allowedMethods: ['GET', 'POST'],
        allowedHeaders: ['Content-Type', 'Authorization'],
        exposedHeaders: ['X-Total-Count'],
        maxAgeSeconds: 600,
      );

  @Pod()
  SecurityFilterChain browserChain(CorsConfiguration browserCors) =>
      (HttpSecurity()
            ..cors((cors) => cors.configuration(browserCors))
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

### origins

`allowedOrigins` is an exact list. Each entry is compared verbatim against the
`Origin` header. The single entry `*` allows every origin. When `*` is in effect
and credentials are off, the response carries `Access-Control-Allow-Origin: *`
(`cors_configuration.dart:262-264`). Use exact origins for anything that
involves cookies, because a wildcard cannot be combined with credentials.

### origin patterns

`allowedOriginPatterns` are shell-style: `*` matches any sequence of
characters and `?` matches exactly one. Matching is case-insensitive against the
whole origin. A pattern match always echoes the concrete origin, because a
pattern is not a valid header value (`cors_configuration.dart:159-166`).
Structured syntax such as port lists is not supported and is matched literally
(`cors_configuration.dart:47-50`). Patterns fit when subdomains are dynamic,
for example `https://*.example.com`.

### methods, headers, exposed headers

`allowedMethods` and `allowedHeaders` gate a preflight. The filter upper-cases
the requested method before comparing it, and compares requested headers
case-insensitively (`cors_filter.dart:139-157`). An empty `allowedMethods` list
rejects every preflight, because no requested method can be contained in an
empty list.

`exposedHeaders` affects the browser on simple responses: a response header from
another origin can be read only if it is listed in
`Access-Control-Expose-Headers` (`cors_filter.dart:127-132`). An empty list emits
no such header.

### credentials

`allowCredentials` defaults to `false`. When it is `true`, the filter emits
`Access-Control-Allow-Credentials: true` (`cors_filter.dart:124-126`) and the
browser may send cookies and authorization headers. The origin must then be
listed explicitly, or matched by a pattern that echoes it. A `*` origin is
rejected.

### max age

`maxAgeSeconds` controls `Access-Control-Max-Age` on a preflight response
(`cors_filter.dart:171-176`): how many seconds the browser may cache the
preflight result. The default is `3600`. A `null` value omits the header.
Browsers cap the value they honor.

## Origin matching

`CorsOriginMatcher` is a one-method strategy (`cors_configuration.dart:23-35`):

```dart
bool matches(String origin, CorsConfiguration configuration);
```

The default implementation, `DefaultCorsOriginMatcher`, allows an origin when
`allowedOrigins` contains `*`, when it contains the origin verbatim, or when a
pattern matches (`cors_configuration.dart:72-85`).

A matcher only decides whether an origin is permitted. The header value is
still computed by `CorsConfiguration.resolveAllowedOrigin`: `*` when the
wildcard is configured without credentials, otherwise the echoed origin
(`cors_configuration.dart:258-266`). Returning `true` from a custom matcher
never invents a header value.

### CorsOriginMatcher

Replace the matcher when the policy lives outside the configuration, for
example a tenant allow list. Implement the interface, register it as a pod, and
inject it:

```dart title="lib/security/cors_policy.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Component()
final class TenantOriginMatcher implements CorsOriginMatcher {
  const TenantOriginMatcher();

  static const Set<String> _tenants = {'tenant-a.example.com'};

  @override
  bool matches(String origin, CorsConfiguration configuration) {
    final host = Uri.tryParse(origin)?.host ?? '';
    return _tenants.contains(host) ||
        configuration.allowedOrigins.contains(origin);
  }
}

@Configuration()
class CorsPolicy {
  @Pod()
  SecurityFilterChain tenantChain(TenantOriginMatcher matcher) =>
      (HttpSecurity()
            ..cors((cors) {
              cors.allowedOrigins([]);
              cors.allowedOriginPatterns(['https://*.example.com']);
              cors.originMatcher(matcher);
            })
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

## CorsFilter

`CorsFilter` is a `SecurityFilter` at `SecurityFilterOrders.CORS`, which is
`-100` (`cors_filter.dart:53-54`, `filter_orders.dart:76`). It runs before rate
limiting (`-95`), response headers (`-80`), CSRF (`-70`) and every
authentication filter, so a preflight is answered before credentials are
examined. Because the filter answers a preflight and returns, the rate limiter
never sees it: preflight traffic is exempt from rate limiting, whether it is
accepted (`204`) or rejected (`403`). The ordering lives in
[Filter ordering](./filter-ordering.md).

Its request flow:

1. No `Origin` header, or an empty one: pass to the next filter unchanged
   (`cors_filter.dart:101-105`).
2. Resolve the origin; when it is not permitted, respond `403` and stop
   (`cors_filter.dart:107-111`).
3. Write `Access-Control-Allow-Origin`, `Vary`, credentials and exposed headers
   (`cors_filter.dart:115-132`).
4. For a preflight: validate the requested method and headers, write the
   allow and max-age headers, respond `204`, and do not call the rest of the
   chain (`cors_filter.dart:134-179`).
5. Otherwise continue the chain (`cors_filter.dart:182`).

You can add it to a chain directly:

```dart title="lib/security/public_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class PublicChain {
  @Pod()
  SecurityFilterChain publicChain() => SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/public/**'),
        filters: [
          CorsFilter(const CorsConfiguration(
            allowedOrigins: ['https://app.example.com'],
          )),
        ],
      );
}
```

Or let `HttpSecurity.cors` contribute it, which is the usual path and is shown
in the next sections.

## Credentials and wildcards

`allowedOrigins: ['*']` and `allowCredentials: true` cannot coexist.
`CorsConfiguration.validate` throws `IllegalArgumentException`, and `CorsFilter`
calls it in its constructor, so an impossible policy fails when the filter is
built rather than on the first request (`cors_configuration.dart:227-236`,
`cors_filter.dart:65-67`). A browser rejects `Access-Control-Allow-Origin: *` on
a credentialed request, and echoing back an arbitrary caller origin would
defeat the same-origin policy.

A valid credentialed policy lists origins explicitly:

```dart title="lib/security/credentialed_cors.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class CredentialedCors {
  @Pod()
  SecurityFilterChain accountChain() => (HttpSecurity()
        ..cors((cors) {
          cors.allowedOrigins([
            'https://app.example.com',
            'https://admin.example.com',
          ]);
          cors.allowCredentials(true);
          cors.exposedHeaders(['X-Total-Count']);
        })
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

When you need a broad set of origins and credentials, use
`allowedOriginPatterns` instead of `*`: a pattern match echoes the concrete
origin, which is a valid credentialed value.

:::caution
`CorsConfiguration(allowedOrigins: ['*'], allowCredentials: true)` compiles but
throws when the chain is built. If you see `IllegalArgumentException` while
creating a security chain, check this pair first.
:::

## Vary and 403

The filter appends to `Vary`; it never replaces it. An existing
`Vary: Accept-Encoding` gains `Origin`, and an existing token is not duplicated
(`cors_filter.dart:197-207`). Appending keeps the cache key that earlier filters
wrote. A preflight also varies on `Access-Control-Request-Method` and
`Access-Control-Request-Headers` (`cors_filter.dart:120-123`).

`Vary: Origin` is written only when the response echoes a concrete origin. When
the policy is `*` without credentials, the response is the same for every
caller, so the filter omits `Vary: Origin` and lets caches share it
(`cors_filter.dart:117-119`).

A disallowed origin terminates the request with `403 Forbidden` and an empty
body, and the chain is not called (`cors_filter.dart:107-111`, `185-189`). The
same happens for a permitted origin whose preflight requests a method or header
outside the policy (`cors_filter.dart:139-157`). In that second case the
`Access-Control-*` headers were already written before the check, so the 403
still carries them; the browser rejects the preflight because the requested
method or header is missing from the allow list.

An allowed preflight response looks like this:

```http
HTTP/1.1 204 No Content
Access-Control-Allow-Origin: https://app.example.com
Access-Control-Allow-Methods: GET, POST
Access-Control-Allow-Headers: Content-Type, Authorization
Access-Control-Max-Age: 600
Vary: Origin, Access-Control-Request-Method, Access-Control-Request-Headers
```

A request without an `Origin` header gets no CORS headers and runs the chain
normally.

## CORS is not authorization

CORS is enforced by the browser. It decides whether a page may *read* a
cross-origin response; it does not decide whether the request may run.
`CorsFilter` checks only the `Origin` header and runs before any authentication
or authorization filter. A non-browser client can send any `Origin` it likes, or
none, and ignore the response headers entirely.

Keep authentication and authorization in the chain. A complete application:

```dart title="lib/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class CorsAndAccessPolicy {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..cors((cors) => cors.configuration(const CorsConfiguration(
              allowedOrigins: ['https://app.example.com'],
              allowCredentials: true,
              exposedHeaders: ['X-Total-Count'],
            )))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}

@JetleafApplicationStarter()
class OrdersApplication {}

void main(List<String> args) async {
  await JetleafApplication.run(OrdersApplication(), args);
}
```

The CORS policy lets the browser read the response; `authorizeHttpRequests`
still decides whether the caller is allowed to get one.

## Failure table

| Situation | Result | Chain |
| --- | --- | --- |
| No `Origin` header | No CORS headers | Continues |
| Origin not allowed | `403` | Stops |
| `allowedOrigins: ['*']` with `allowCredentials: true` | `IllegalArgumentException` when `CorsFilter` is constructed | The chain is not built |
| Preflight method not in `allowedMethods` | `403`, with the CORS headers already set | Stops |
| Preflight header not in `allowedHeaders` | `403`, with the CORS headers already set | Stops |
| Allowed preflight | `204` with `Access-Control-*` headers | Stops; the handler never runs |
| Allowed simple request | `Access-Control-*` headers on the response | Continues |
| Credentials allowed | `Access-Control-Allow-Credentials: true` is added | Follows the request kind |

For the surrounding chain, see [The security filter chain](./filter-chain.md)
and [The HttpSecurity DSL](./http-security-dsl.md). For the related
cookie-based defense, see [CSRF protection](./csrf.md).
