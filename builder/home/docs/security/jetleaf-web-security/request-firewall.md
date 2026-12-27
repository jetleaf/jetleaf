---
title: The request firewall
description: The path validation that rejects ambiguous request targets before any matcher runs, and what it costs.
---

# The request firewall

Before a security chain matcher, an authorization rule or the router reads a
request, `SecurityRequestFirewall` decides whether the request target has one
unambiguous meaning. It is for anyone configuring URL security, writing a
matcher, or wondering why a path with a semicolon or an encoded dot receives
`400 Bad Request`.

The firewall does not authenticate or authorize. It answers a narrower
question: is this path safe to interpret at all?

## What it rejects

The firewall reads only `request.getRequestURI().path`. It rejects a path when
one of these is true:

- it contains a raw backslash (`\`), a semicolon (`;`) or a double slash (`//`);
- it contains a control character, meaning a rune below `0x20` or equal to
  `0x7f`;
- one of its slash-separated segments is exactly `.` or `..`;
- it contains an always-ambiguous percent escape (see
  [Encoded variants](#encoded-variants));
- it contains a malformed percent escape, or an escape whose byte is a control
  byte.

An empty path passes. A rejected request receives `400 Bad Request`, its body
is closed, and the chain is not called.

Every chain built through `HttpSecurity` carries the firewall at
`SecurityFilterOrders.REQUEST_FIREWALL`, before every other security filter:

```dart title="lib/security/api_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class ApiSecurityConfiguration {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

You do not add the firewall to this chain. The builder contributes it, and
`FilterChainProxy` holds a second instance that validates before chain matching.

### `//`, `.` and `..`

A double slash is rejected anywhere in the path, including at the end. A path
segment is rejected only when it is exactly `.` or `..`: a segment such as
`...` or `file..txt` passes. The check splits on `/`, so `/api/./orders` and
`/api/../admin` are rejected, while `/api/v1.2/orders` is not.

This matters because consumers normalize differently. The web router runs a
path through `WebUtils.normalizePath`, which collapses repeated slashes and
removes a trailing slash. `PathPatternMatcher` does not: it matches an anchored
regular expression against the raw path. `/api//public/orders` is therefore one
path to the router and a different string to the matcher. The firewall refuses
to guess which reading is intended.

### `;`, `%2e` and `%00`

A raw semicolon is rejected because it starts a matrix variable, so the path
`/cars;color=red` means two things: a segment named `cars;color=red` to the
router, and the segment `cars` with a variable `color` to the matrix resolver.

`%2e` is rejected even when it would not form a dot segment, and `%00` is
rejected as an encoded NUL. The firewall also rejects `%2f`, `%5c`, `%3b` and
`%25`, all case-insensitively.

## Encoded variants

Encoding gives an attacker a second way to spell a character, so the firewall
checks both the literal path and every `%XX` escape in it.

| Escape | Byte | Why it is ambiguous |
| --- | --- | --- |
| `%2e` | `.` | Can build `.` or `..` after one decode. |
| `%2f` | `/` | Adds a path separator after one decode. |
| `%5c` | `\` | A backslash is a separator on some servers and clients. |
| `%3b` | `;` | Starts a matrix variable after one decode. |
| `%00` | NUL | Truncates a path in code that treats it as a C string. |
| `%25` | `%` | Hides a second encoding layer, as in `%252e`. |
| `%0a` | newline | A control byte, rejected by the per-escape check. |

The deny list is matched against the lowercased path, so `%2E` and `%2e` are
the same. After the list, the firewall walks every `%` in the path with a
`%XX` pattern. A `%` without two hexadecimal digits is malformed and rejected,
and an escape whose byte is below `0x20` or equal to `0x7f` is rejected even
when it is not in the list. That is how `%0a` is caught.

You can call the same validation outside a security chain. Register the
firewall as a pod and inject it:

```dart title="lib/security/request_target_guard.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class FirewallConfiguration {
  @Pod()
  SecurityRequestFirewall requestFirewall() => SecurityRequestFirewall();
}

@Service()
final class RequestTargetGuard {
  RequestTargetGuard(this._firewall);

  final SecurityRequestFirewall _firewall;

  Future<bool> accepts(
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) =>
      _firewall.validate(request, response);
}
```

`validate` returns `true` when the path is safe. When it returns `false`, it has
already written `400` and closed the body, so the caller must stop. The request
itself is not modified.

Only the path is validated. The query string is data, not routing: a request
for `/api/orders?redirect=%2e` passes, because the firewall never reads the
query. Dart also treats the two parts differently, since `Uri.path` keeps its
percent escapes while `Uri.query` is decoded.

## Why before matching

Ambiguity is the attack. A rule can only be bypassed when two components read
the same target differently: the matcher sees a path that is public, and the
router later resolves it to a handler that is protected. A target with one
meaning cannot do that, whatever the rule.

The firewall therefore runs first, and it runs on every path:

- Inside a chain it has order `REQUEST_FIREWALL` (`-110`), below CORS,
  headers, CSRF, authentication and authorization.
- `FilterChainProxy` calls `validate` before it asks any chain matcher, so an
  unmatched path is validated too, not only a path that would reach a chain.

Consider two chains, one public and one protected:

```dart title="lib/security/split_chains.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class SplitSecurityConfiguration {
  @Pod()
  SecurityFilterChain publicChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/public/**'))
        ..order(0)
        ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
      .build();

  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..order(1)
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The public chain is considered first because its order is lower. Both matchers
read the same raw path, but the router can read a normalized one. If the two
readings disagree, a request can be governed by one chain and dispatched to a
handler that belongs to the other. Validating before either matcher removes
that possibility.

## Interaction with matrix parameters and the router

Matrix variables are name-value pairs inside a path segment, written after a
semicolon: `/cars;color=red;year=2012`. `MatrixVariableUtils` parses the part
after the first `;` and URL-decodes each value. The router does not strip that
part: it splits the path on `/` and hands the whole segment to the pattern. A
literal segment `cars` does not match `cars;color=red`, but a variable segment
captures the entire string, and the matrix resolver then splits it.

The handler below reads matrix variables from two path segments:

```dart title="lib/products/product_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/products')
final class ProductController {
  @GetMapping(path: '/{category}/items/{id}')
  String item(
    @MatrixVariable(value: 'sort', pathVar: 'category') String sort,
    @MatrixVariable(value: 'version', pathVar: 'id', required: false)
    String? version,
  ) =>
      'sort=$sort version=$version';
}
```

Behind the default chain this handler never runs for
`/products/electronics;sort=price/items/123;version=2`. The firewall rejects
the raw semicolon with `400` before the router or the resolver sees it. Matrix
variables cannot be used behind the default chain.

:::note
The query string is not part of the path, so
`/products/electronics/items/123?sort=price` is accepted. The matrix syntax is
the part that conflicts with the firewall.
:::

## When to relax it

There is no configuration switch. `FilterChainProxy` always owns a firewall,
because its constructor uses `SecurityRequestFirewall()` when none is passed,
and `HttpSecurity` always contributes one to a chain. Replacing the pod is not
enough either: any `FilterChainProxy` you register validates in the same way.

Accepting matrix syntax therefore means removing both layers: no
`FilterChainProxy`, and a chain built without the firewall contribution. A
`SecurityFilterChain` constructed directly and registered as a filter pod does
that:

```dart title="lib/security/legacy_matrix_chain.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class LegacyMatrixConfiguration {
  @Pod()
  SecurityFilterChain legacyMatrixChain() => SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/legacy/**'),
        filters: [
          AuthorizationFilter(
            rules: [
              AuthorizationRule(
                matcher: PathPatternMatcher('/legacy/**'),
                manager: AuthenticatedAuthorizationManager.authenticated(),
              ),
            ],
          ),
        ],
      );
}
```

:::warning
This chain omits the firewall, and it only governs requests when no
`FilterChainProxy` is also registered. You take back the ambiguity the firewall
removed: decoded dots, duplicate slashes and matrix segments now reach every
later reader. Prefer accepting the same data as query parameters, which the
firewall does not inspect.
:::

The cost of keeping the firewall is visible in ordinary URLs. A file named
`report;final.pdf`, a path value containing `%2e`, or a legacy client that sends
`;jsessionid=` is rejected. Each of those is a target with a second reading, and
the firewall chooses `400` over choosing one.

## Failure table

The rows below assume the default chain is installed.

| Request target | Result | Reason |
| --- | --- | --- |
| `GET /api//admin` | `400` | Double slash. |
| `GET /api/./admin` | `400` | `.` segment. |
| `GET /api/../admin` | `400` | `..` segment. |
| `GET /api/orders;status=open` | `400` | Raw semicolon. |
| `GET /api/%2e%2e/admin` | `400` | Encoded dot. |
| `GET /api/%252e%252e/admin` | `400` | Double encoding, caught by `%25`. |
| `GET /api/%2fadmin` | `400` | Encoded slash. |
| `GET /api/%00admin` | `400` | Encoded NUL. |
| `GET /api/%0aadmin` | `400` | Encoded control byte. |
| `GET /api/orders?redirect=%2e` | Accepted | The query is not validated. |
| `GET /api/orders/42` | Accepted | Passes the firewall. |

An accepted target continues to chain matching. When a chain permits it, the
handler receives the request:

```dart title="lib/orders/order_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/api/orders')
final class OrderController {
  @GetMapping(path: '/{id}')
  String byId(@PathVariable(value: 'id') String id) => 'order $id';
}
```

When the chain permits the request, `GET /api/orders/42` reaches `byId` with
`id` equal to `42`. The rejected rows never reach it, because the firewall
stops the request before matching.

For the chain that runs after validation, see
[The security filter chain](./filter-chain.md). For the firewall's place in the
order table, see [Filter ordering](./filter-ordering.md). For the model behind
these rules, see the [Security overview](../overview.md) and the
[Threat model](../concepts/threat-model.md).
