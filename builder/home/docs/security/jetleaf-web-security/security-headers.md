---
title: Security headers
description: The default header set, HSTS over HTTPS only, CSP nonces, and how to replace the writers.
---

# Security headers

`SecurityHeadersFilter` writes the HTTP response headers that tell a browser
how to treat a page: whether it may be framed, which sources may load scripts,
and whether the response may be cached. This page lists the defaults, explains
the headers whose behavior depends on the request, and shows how to replace
individual writers.

## The default set

The filter is driven by `SecurityHeadersConfig` and runs at
`SecurityFilterOrders.HEADERS` (`-80`), ahead of CSRF, authentication and
authorization. It writes the headers before calling `chain.next`, so a response
produced later in the chain, including an error response, still carries them.

Each field maps to one header. Every field is nullable, and `null` omits that
header entirely.

| Field | Header | Default | Writer |
| --- | --- | --- | --- |
| `strictTransportSecurity` | `Strict-Transport-Security` | `max-age=31536000; includeSubDomains` | `HstsHeaderWriter` |
| `contentTypeOptions` | `X-Content-Type-Options` | `nosniff` | `StaticHeaderWriter` |
| `frameOptions` | `X-Frame-Options` | `DENY` | `StaticHeaderWriter` |
| `referrerPolicy` | `Referrer-Policy` | `no-referrer` | `StaticHeaderWriter` |
| `contentSecurityPolicy` | `Content-Security-Policy` | `null`, omitted | `StaticHeaderWriter` when set |
| `permissionsPolicy` | `Permissions-Policy` | `null`, omitted | `StaticHeaderWriter` when set |
| `cacheControl` | `Cache-Control` | `no-cache, no-store, max-age=0, must-revalidate` | `StaticHeaderWriter` |
| `pragma` | `Pragma` | `no-cache` | `StaticHeaderWriter` |
| `expires` | `Expires` | `0` | `StaticHeaderWriter` |

The default `contentSecurityPolicy` and `permissionsPolicy` are `null`, so those
two headers are absent unless you supply them. The HSTS value is non-null by
default, but its writer emits the header only on HTTPS, described under
[HSTS](#hsts).

```dart title="lib/security/web_security_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WebSecurityConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..headers(const SecurityHeadersConfig())
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

Writers run in list order. A later writer can replace an earlier value only
when it is configured to overwrite. The default writers never replace a header
the application already set, so a controller or a template that sets
`X-Frame-Options` keeps that value.

## HSTS

`Strict-Transport-Security` (HSTS) tells the browser to use HTTPS for a host
for a period and to refuse plaintext. Its attributes are `max-age` in seconds,
`includeSubDomains` to extend the rule to every subdomain, and `preload` to
request inclusion in the browser's built-in list. The first visit is not
covered until the browser has seen the header once, which is what `preload`
closes.

### HTTPS-only behavior

`HstsHeaderWriter` writes the header only when
`request.getUri().scheme.toLowerCase() == 'https'`. On any other scheme it
returns without writing. HSTS is a promise that the origin is reachable over
TLS; sending it on a plain-HTTP response lets an active attacker pin the
browser to an insecure origin, and browsers ignore the header over HTTP
anyway. A transport that exposes only a path cannot prove TLS, so it is treated
as insecure.

```dart title="lib/security/hsts_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class HstsConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        // Keep max-age short while you verify the HTTPS deployment.
        ..headers(const SecurityHeadersConfig(
          strictTransportSecurity: 'max-age=3600; includeSubDomains',
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

A long `max-age` is hard to undo: a `max-age=0` is the only way to clear the
policy, and users who never reach the host again stay pinned for the full
period. Raise the value after the deployment has served HTTPS reliably.

### Proxies

When a load balancer or reverse proxy terminates TLS, the request that reaches
Jetleaf may be plain HTTP. The writer reads only the request URI scheme, so in
that setup it writes no HSTS header even though the browser connected over
HTTPS. Configure the proxy or the server so the URI that Jetleaf sees reports
`https`; otherwise the header is silently omitted. The same distinction is
covered in [Transport security](../concepts/transport-security.md).

## Content Security Policy

`Content-Security-Policy` (CSP) restricts which sources may load scripts,
styles, frames and other content. It is the strongest mitigation against an
injected script, because it stops the script from running even after it reaches
the page. It does not remove the injection.

`contentSecurityPolicy` is `null` by default, so no CSP header is sent unless
you set it. A static policy through the config is enough when every inline
script is listed by hash or host:

```dart title="lib/security/csp_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class CspConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..headers(const SecurityHeadersConfig(
          contentSecurityPolicy:
              "default-src 'self'; object-src 'none'; frame-ancestors 'none'",
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

### The nonce generator

A nonce lets an inline script run for one response only. The server writes a
fresh unguessable value into both the policy header and the element's `nonce`
attribute, so an injected script cannot guess it.
`ContentSecurityPolicyHeaderWriter` implements this:

| Member | Value |
| --- | --- |
| `policy` | Template written to the response. |
| `NONCE_PLACEHOLDER` | `{nonce}`, replaced in the policy on every request. |
| `NONCE_ATTRIBUTE` | `jetleaf.security.csp.nonce`, the request attribute holding the value. |
| `headerName` | `Content-Security-Policy` by default. |
| `nonceByteLength` | `16` bytes by default. |
| `nonceGenerator` | Optional `CspNonceGenerator`, a `String Function()`. |
| `overwrite` | `false` by default. |

The nonce is unpadded base64url of `nonceByteLength` random bytes from
`Random.secure()` when no generator is supplied. A generator is mainly for
tests, where a fixed value makes the rendered output predictable:
`nonceGenerator: () => 'fixed-nonce'`.

A nonce is generated for every request, even when the header is already
present, because the request attribute must match whatever the view renders.
The attribute is always set. The header itself is written only when it is
absent, unless `overwrite` is `true`.

```dart title="lib/security/nonce_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class NonceConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        // Supplying writers replaces the defaults derived from the config,
        // so this chain writes only the CSP header.
        ..headers(
          const SecurityHeadersConfig(),
          writers: [
            ContentSecurityPolicyHeaderWriter(
              "default-src 'self'; script-src 'self' 'nonce-{nonce}'; "
              "object-src 'none'; frame-ancestors 'none'",
            ),
          ],
        )
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The view reads the same attribute the writer set:

```dart title="lib/security/nonce_renderer.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Service()
class NonceRenderer {
  const NonceRenderer();

  String scriptTag(ServerHttpRequest request) {
    final nonce = request.getAttribute(
      ContentSecurityPolicyHeaderWriter.NONCE_ATTRIBUTE,
    ) as String?;
    return '<script nonce="$nonce">init();</script>';
  }
}
```

If the view generates its own nonce instead of reading the attribute, the
header and the tag disagree and the browser blocks the script.

## Frame options and clickjacking

Clickjacking is UI redress: an attacker loads your page in a transparent frame
over their own content, positions it so one of your buttons sits under the
cursor, and lets the user click it. The click is real, on your page, made by
the user, so a CSRF token does not help.

`X-Frame-Options` controls framing. `DENY` forbids it, `SAMEORIGIN` allows only
your own origin, and `ALLOW-FROM` is deprecated and inconsistently supported.
The default is `DENY`. CSP's `frame-ancestors` supersedes `X-Frame-Options` in
browsers that support it and can express a list of origins, so send both for
older clients.

```dart title="lib/security/frame_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class FrameConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..headers(const SecurityHeadersConfig(
          frameOptions: 'SAMEORIGIN',
          contentSecurityPolicy:
              "default-src 'self'; frame-ancestors 'self'",
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

For pages that must be embedded, keep destructive actions out of the
embeddable page and require confirmation on a page you do not allow to be
framed. Frame-busting JavaScript is not a defense; the header is.

## nosniff

`X-Content-Type-Options: nosniff` stops the browser from guessing a content
type. Without it, a file served as `text/plain` that begins with HTML can be
sniffed and rendered as HTML, which turns a user-uploaded text file into stored
XSS.

The default is `nosniff`. It is only effective when every response also carries
an accurate `Content-Type`; pair it with a correct type and serve user uploads
from a separate origin or with `Content-Disposition: attachment`.

```dart title="lib/security/uploads_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class UploadsConfig {
  @Pod()
  SecurityFilterChain uploadsChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/files/**'))
        ..headers(const SecurityHeadersConfig(
          contentTypeOptions: 'nosniff',
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

## Referrer and permissions policy

`Referrer-Policy` limits what a navigation sends in the `Referer` header,
which can otherwise leak paths and query strings to other sites. The default
is `no-referrer`. `strict-origin-when-cross-origin` sends the origin
cross-site, the full URL same-site, and nothing on a downgrade to HTTP.

`Permissions-Policy` disables browser features for the page and its frames.
`camera=()` disables a feature for everyone, `camera=(self)` allows only your
origin, and `camera=(self "https://checkout.example.com")` adds a named origin.
Its default is `null`, so the header is omitted until you set it.

```dart title="lib/security/browser_headers_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class BrowserHeadersConfig {
  @Pod()
  SecurityFilterChain browserChain() => (HttpSecurity()
        ..headers(const SecurityHeadersConfig(
          referrerPolicy: 'strict-origin-when-cross-origin',
          permissionsPolicy: 'camera=(), microphone=(), geolocation=()',
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

## Cache headers for sensitive responses

The filter sets a no-store policy by default so an authenticated response is
not kept by a browser or a shared cache:

| Header | Default |
| --- | --- |
| `Cache-Control` | `no-cache, no-store, max-age=0, must-revalidate` |
| `Pragma` | `no-cache` |
| `Expires` | `0` |

These are written on every response that passes through the filter, not only on
authenticated ones. The policy is safe for sensitive responses because it
forbids storage, but it also prevents caching of static assets. Scope the chain
with a matcher, or set the fields to `null` for routes that should be cacheable.

```dart title="lib/security/api_headers_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiHeadersConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..headers(const SecurityHeadersConfig(
          cacheControl: 'no-store',
          pragma: null,
          expires: null,
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

As with every other header, an application value already on the response wins
over the filter's default.

## HeaderWriter

A `HeaderWriter` writes one header, or a related group, onto a response. The
interface has a single synchronous method,
`void writeHeaders(ServerHttpRequest request, ServerHttpResponse response)`.

A writer must not advance the filter chain. It receives both sides of the
exchange so it can make request-dependent decisions, such as whether to emit a
header at all. Writers are applied in list order, and a writer must not replace
a header the application already set unless it is explicitly configured to do
so.

### StaticHeaderWriter

`StaticHeaderWriter(name, value, {overwrite = false})` writes a fixed value.
With the default `overwrite: false`, the value is written only when the header
is absent, so application code wins. With `overwrite: true`, any existing value
is replaced.

### HstsHeaderWriter

`HstsHeaderWriter(value, {overwrite = false})` writes
`Strict-Transport-Security` only for HTTPS requests. An application-supplied
HSTS value is preserved unless `overwrite` is `true`.

### ContentSecurityPolicyHeaderWriter

`ContentSecurityPolicyHeaderWriter(policy, {headerName, nonceByteLength,
overwrite, nonceGenerator, random})` generates a nonce, substitutes
`{nonce}` in the policy, stores the nonce on the request, and writes the
header when it is absent or `overwrite` is `true`.

You can compose the three writers directly:

```dart title="lib/security/writers_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class WritersConfig {
  @Pod()
  SecurityFilterChain appChain() => (HttpSecurity()
        ..headers(
          const SecurityHeadersConfig(),
          writers: [
            const HstsHeaderWriter(
              'max-age=31536000; includeSubDomains',
            ),
            const StaticHeaderWriter('X-Content-Type-Options', 'nosniff'),
            ContentSecurityPolicyHeaderWriter(
              "default-src 'self'; script-src 'self' 'nonce-{nonce}'",
              nonceByteLength: 24,
            ),
          ],
        )
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

## Replacing the defaults

Supplying a writer list replaces the whole default set, both through
`SecurityHeadersFilter(config, writers)` and through
`headers(config, writers: [...])`. No header from the config is kept. Include a
writer for every header you still want, or omit `writers` and change the config
fields one by one.

`headers(null)` removes the headers filter from the chain. A filter constructed
directly with an empty list, `SecurityHeadersFilter(config, [])`, also writes
nothing, while an empty list passed through `HeadersConfigurer` is treated as
"no override" and the defaults stay.

A custom writer participates like the built-in ones:

```dart title="lib/security/server_timing_header_writer.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Component()
final class ServerTimingHeaderWriter implements HeaderWriter {
  const ServerTimingHeaderWriter();

  @override
  void writeHeaders(
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) {
    response.getHeaders().set('Server-Timing', 'app');
  }
}
```

```dart title="lib/security/custom_headers_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import './server_timing_header_writer.dart';

@Configuration()
class CustomHeadersConfig {
  @Pod()
  SecurityFilterChain appChain(ServerTimingHeaderWriter timing) =>
      (HttpSecurity()
            // Only Server-Timing is written: the list replaces the defaults.
            ..headers(
              const SecurityHeadersConfig(),
              writers: [timing],
            )
            ..authorizeHttpRequests((auth) {
              auth.anyRequest().authenticated();
            }))
          .build();
}
```

## Failure table

| Symptom | Cause | Fix |
| --- | --- | --- |
| No `Strict-Transport-Security` header | The request URI scheme is not `https`, often because a proxy terminated TLS | Make the scheme `https` where Jetleaf reads it, or end TLS at the server |
| A header you expected is missing after passing writers | The writer list replaced the config-derived defaults | Add a writer for it, or use the config fields |
| Your writer's value does not appear | The application already set the header and `overwrite` is `false` | Leave the application value, or pass `overwrite: true` |
| CSP blocks an inline script that carries a nonce | The view rendered a different nonce than the header | Read `NONCE_ATTRIBUTE` from the request after the writer ran |
| CSP header is not updated | An application CSP exists and the writer does not overwrite | Set the policy in one place, or pass `overwrite: true` |
| No `Permissions-Policy` or CSP header | Both default to `null` | Set the config field or add the writer |
| Headers absent on a preflight or rate-limit rejection | Those responses are produced before `-80` by CORS (`-100`) and rate limiting (`-95`) | Accept the gap or reorder, as described in [Filter ordering](./filter-ordering.md) |
| Sensitive response is cached | An application `Cache-Control` was set, and the default writer does not overwrite | Set the no-store header yourself or use a writer with `overwrite: true` |

For the chain that installs these filters and the `headers` DSL method, see
[The HttpSecurity DSL](./http-security-dsl.md). For the browser attacks the
headers mitigate, see [Browser security](../concepts/browser-security.md) and
[Transport security](../concepts/transport-security.md).
