---
title: Transport security
description: What TLS protects, how HSTS and proxies change it, and what it does not protect against.
---

# Transport security

Transport security is the protection applied to data while it travels between
two parties. For an HTTP application it is almost always TLS (Transport Layer
Security), the same protocol that makes an address start with `https`. TLS
answers a narrow set of questions about the connection, and it answers them
well. It does not answer most of the questions people assume it does.

This page explains what TLS guarantees, how a certificate becomes trusted, why
HSTS only makes sense over HTTPS, what a terminating proxy changes, and where
the protection stops. The Dart, nginx and header examples illustrate the
concepts; each section also names the Jetleaf types that apply, when the
framework ships one.

## What TLS gives you

TLS sits between the application protocol (HTTP) and the transport (TCP, or
QUIC for HTTP/3). It negotiates keys, authenticates the server, and then wraps
every record in authenticated encryption. Three properties come out of that:

- **Confidentiality.** An observer on the path cannot read the request or the
  response. The bytes are encrypted with keys derived during the handshake.
- **Integrity.** An observer cannot modify, reorder or truncate records without
  the change being detected. Each record carries an authentication tag.
- **Peer authentication.** The client verifies that the server holds the
  private key for a certificate it trusts for that host name. With mutual TLS,
  the server also verifies a client certificate.

Modern TLS (1.2 with AEAD cipher suites, and all of TLS 1.3) also provides
**forward secrecy**: the session keys are derived from an ephemeral key
exchange, so stealing the server's long-term private key later does not decrypt
traffic recorded earlier.

Jetleaf does not implement TLS. The server, or the proxy in front of it, owns
the handshake, and application code sees an already-decrypted request. Security
filters that care about transport read `ServerHttpRequest.getUri().scheme`, so
the scheme the server reports is the one they act on.

| Property | What it means on the wire | What it does not cover |
| --- | --- | --- |
| Confidentiality | Records are encrypted in transit. | Data at rest, logs, backups, memory dumps. |
| Integrity | Tampering with records is detected. | Tampering before encryption or after decryption. |
| Server authentication | The client checks the certificate chain and host name. | Whether the server is trustworthy or the code correct. |
| Forward secrecy | Past sessions stay secret if the long-term key leaks later. | A compromised endpoint during the session. |

The handshake is where those properties are established:

```mermaid
sequenceDiagram
    participant C as Client
    participant S as Server
    C->>S: ClientHello (versions, cipher suites, key share)
    S->>C: ServerHello, Certificate, CertificateVerify
    C->>C: Validate chain, host name and expiry
    C->>S: Finished (traffic keys derived)
    S->>C: Finished
    Note over C,S: Encrypted, integrity-protected records
```

*The client validates the server's certificate before any application data is sent.*

You should disable TLS 1.0 and 1.1 (and never enable SSLv3); they lack modern
AEAD suites and have known weaknesses. Prefer TLS 1.3, allow TLS 1.2 with a
restricted cipher list, and let the library choose the suites rather than
hand-picking ciphers you cannot maintain.

## Certificates and trust

A certificate does not create encryption by itself. It binds a public key to a
name, and a signature from a certificate authority (CA) lets a client decide
whether to believe that binding. The client walks the chain from the server's
leaf certificate through intermediates to a root already present in its trust
store.

A client should check all of the following before it sends a request:

| Check | What it rejects | Common failure |
| --- | --- | --- |
| Signature chain | A leaf not signed by a trusted root through valid intermediates. | Missing intermediate on the server. |
| Host name | A certificate whose subject alternative names (SANs) do not match the requested host. | Certificate issued for `example.com` used on `api.example.com`. |
| Validity period | Expired or not-yet-valid certificates. | Expiry nobody monitored. |
| Key usage | A certificate not valid for server authentication. | A certificate issued for another purpose. |
| Revocation | Certificates withdrawn by the issuer (OCSP or CRL, where supported). | Soft-fail when the responder is unreachable. |

The private key matters as much as the certificate. Keep it off the application
image, restrict its file permissions, and rotate it if it may have leaked. A
certificate is public; the key is the secret that proves the server owns it.

Two related ideas are easy to confuse:

- **Trust on first use** remembers a key after the first connection. It helps
  against later interception but not the first one.
- **Certificate pinning** accepts only a known key or certificate hash. It
  narrows trust beyond the CA system, at the cost of breaking when the
  certificate rotates.

Jetleaf ships no certificate-validation type of its own; outbound trust comes
from the Dart and platform TLS stack. The service below is ordinary application
code, registered as a pod, that rejects every certificate the platform does not
already trust:

```dart title="lib/strict_tls_fetcher.dart"
import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/annotation.dart';

/// Fetches a URL over TLS from inside the application container.
@Service()
class StrictTlsFetcher {
  /// Fetches [uri] and refuses any certificate the platform rejects.
  Future<String> fetch(Uri uri) async {
    final client = HttpClient();

    // Runs only after the default validation has already failed.
    // Returning false aborts the handshake before a request is sent.
    client.badCertificateCallback =
        (X509Certificate certificate, String host, int port) => false;

    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      return await response.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }
}
```

Returning `true` from that callback would accept an untrusted certificate for
that connection, which disables the authentication property entirely. Do that
only for a pinned certificate you have verified out of band, never to make a
self-signed development certificate "work" in production.

## HSTS and why it is HTTPS-only

HTTP Strict Transport Security (HSTS) tells a browser to stop using plain HTTP
for a host, for a period of time. The server sends it as a response header:

```http title="HTTPS response"
Strict-Transport-Security: max-age=31536000; includeSubDomains
```

| Directive | Meaning |
| --- | --- |
| `max-age` | Seconds the browser remembers the policy. `0` removes it. |
| `includeSubDomains` | Applies the policy to every subdomain as well. |
| `preload` | Asks browser vendors to ship the host in their built-in list. |

The browser records the policy only when the header arrives over a connection
that already passed TLS validation. That is the point: **HSTS on plain HTTP is
meaningless**. A response received over unencrypted HTTP can be read and
rewritten by anyone on the path, so an attacker could add, change or strip the
header. Even a browser that honoured it would be trusting a message the attacker
controls. The header is ignored on an insecure response for that reason.

HSTS closes a specific gap. The first request a user makes to
`http://example.com` is in the clear, and a redirect to HTTPS does not help
because the attacker can intercept the redirect itself. After one successful
HTTPS visit, HSTS makes every later request go straight to HTTPS, and the
browser refuses to let the user click through a certificate warning for that
host.

Practical limits:

- The first visit is unprotected unless the host is in the browser's preload
  list.
- HSTS does not apply to IP addresses, and it is per host and port 443.
- A long `max-age` is sticky: if you later need plain HTTP on that host, users
  stay locked to HTTPS until the value expires.
- It protects browsers, not command-line clients or servers calling each other.

Start with a short `max-age`, confirm HTTPS works everywhere including
subdomains, then raise it. Add `preload` only when you are prepared for removal
to take months.

### HSTS in Jetleaf

`SecurityHeadersConfig.strictTransportSecurity` carries the header value and
already defaults to `max-age=31536000; includeSubDomains`; set it to `null` to
omit the header. `SecurityHeadersFilter` turns the configuration into
`HeaderWriter`s, and `HstsHeaderWriter` is the writer that emits
`Strict-Transport-Security`, only when the request URI scheme is `https`.

```dart title="lib/hsts_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class HstsConfig {
  @Pod(value: 'hstsChain')
  SecurityFilterChain hstsChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/**'))
        ..headers(const SecurityHeadersConfig(
          strictTransportSecurity: 'max-age=31536000; includeSubDomains',
        )))
      .build();
}
```

The header and CORS types are web-layer filters from
`package:jetleaf_web_security/filter.dart`.

:::warning
`HstsHeaderWriter` reads `ServerHttpRequest.getUri().scheme`. A transport that
exposes only a path, or a proxy that forwards plain HTTP without restoring the
scheme, is treated as insecure and receives no HSTS header. Terminate TLS in the
server or set the original scheme before the filter runs.
:::

## CORS in Jetleaf

`CorsFilter` applies a `CorsConfiguration`, answers preflight requests, and
rejects a disallowed origin with 403. On the `HttpSecurity` DSL, `cors` takes a
callback that receives a `CorsConfigurer`.

```dart title="lib/cors_config.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class CorsConfig {
  @Pod(value: 'corsChain')
  SecurityFilterChain corsChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..cors((cors) => cors.configuration(const CorsConfiguration(
              allowedOrigins: ['https://app.example.com'],
              allowedMethods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
              allowCredentials: true,
              maxAgeSeconds: 3600,
            ))))
      .build();
}
```

`CorsConfiguration` rejects `allowedOrigins: ['*']` together with
`allowCredentials: true`, because a browser does not accept a wildcard origin on
a credentialed request. `CorsFilter` calls `validate()` when it is created, so
that mistake fails at startup instead of at request time.

## Writing your own security header

`HeaderWriter` is the contract for one header, or a related group of headers.
`SecurityHeadersFilter` runs a list of writers over every response, and the
built-in `StaticHeaderWriter` and `HstsHeaderWriter` cover a fixed value and
HSTS. Implement the interface for a header the built-ins do not cover.

```dart title="lib/no_sniff_writer.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart'
    hide CorsConfiguration, CorsFilter;

@Component()
final class NoSniffWriter implements HeaderWriter {
  const NoSniffWriter();

  @override
  void writeHeaders(ServerHttpRequest request, ServerHttpResponse response) {
    final headers = response.getHeaders();
    if (headers.getFirst('X-Content-Type-Options') == null) {
      headers.set('X-Content-Type-Options', 'nosniff');
    }
  }
}
```

This writer adds `X-Content-Type-Options` and leaves a value the application
already set in place. Register it as a pod and inject it into the chain
configuration:

```dart title="lib/header_chain.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

import './no_sniff_writer.dart';

@Configuration()
class HeaderChainConfig {
  @Pod(value: 'headerChain')
  SecurityFilterChain headerChain(NoSniffWriter noSniffWriter) =>
      SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/api/**'),
        filters: [
          CorsFilter(const CorsConfiguration(
            allowedOrigins: ['https://app.example.com'],
            allowCredentials: true,
          )),
          SecurityHeadersFilter(
            const SecurityHeadersConfig(),
            [
              HstsHeaderWriter('max-age=31536000; includeSubDomains'),
              noSniffWriter,
              StaticHeaderWriter('X-Frame-Options', 'DENY'),
            ],
          ),
        ],
      );
}
```

`SecurityFilterChain` sorts its filters by `SecurityFilter.order`, so the CORS
filter runs before the header filter regardless of list order, and a request
that matches no chain is denied. The framework's default `FilterChainProxy`
discovers every `SecurityFilterChain` pod, so the chain needs no proxy of its
own.

## Reverse proxies and forwarded headers

Most deployments terminate TLS at a reverse proxy, load balancer or CDN, and
speak plain HTTP to the application behind it. The connection from the client is
encrypted; the connection from the proxy to the app is not. That is acceptable
only when the app is reachable solely from the proxy, on a private network.

An nginx terminator looks like this:

```nginx title="deploy/nginx.conf"
server {
    listen 443 ssl;
    server_name api.example.com;

    ssl_certificate     /etc/ssl/certs/api.example.com.pem;
    ssl_certificate_key /etc/ssl/private/api.example.com.key;

    location / {
        proxy_pass http://127.0.0.1:8080;

        # Overwrite, do not append to, client-supplied values.
        proxy_set_header Host              $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Host  $host;
        proxy_set_header X-Real-IP         $remote_addr;
    }
}
```

```mermaid
flowchart LR
    Client[Client] -->|"TLS on 443"| Proxy[Reverse proxy]
    Proxy -->|"plain HTTP on 8080 plus forwarded headers"| App[Application]
```

*TLS ends at the proxy, so the app's own view of the request is plain HTTP unless it reads the forwarded headers.*

The app now sees `http` even though the user used `https`. Anything that depends
on the scheme breaks or becomes insecure:

- `Secure` cookies may be omitted, so the session cookie can travel over HTTP.
- Redirects to HTTPS can loop, because the app keeps seeing `http`.
- HSTS may never be emitted, or may be emitted on a response the browser
  considers insecure.
- Absolute URLs in pages, emails and OAuth redirects come out with the wrong
  scheme.

| Header | Carries | Typical source |
| --- | --- | --- |
| `X-Forwarded-Proto` | Original scheme (`https`). | Proxy |
| `X-Forwarded-For` | Client address, then proxies. | Proxy |
| `X-Forwarded-Host` | Original `Host`. | Proxy |
| `X-Forwarded-Port` | Original port. | Proxy |
| `Forwarded` | Standardized equivalent (`proto=`, `for=`, `host=`). | Proxy |
| `X-Real-IP` | A single client address. | nginx-style proxies |

:::warning
Only trust forwarded headers from a proxy you control, and make the proxy
overwrite them rather than append to what the client sent. If the app is
reachable directly, a client can forge `X-Forwarded-Proto: https` and convince
it that an insecure request was secure.
:::

Jetleaf does not rewrite forwarded headers for you. The one place in
`jetleaf_web_security` that deliberately reads `X-Forwarded-For` is
`RateLimitingFilter`, and only when the immediate peer is listed in
`RateLimitConfig.trustedProxies`; it never changes the request scheme.

```dart title="lib/proxy_aware_rate_limit.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class ProxyAwareRateLimitConfig {
  @Pod(value: 'proxyAwareChain')
  SecurityFilterChain proxyAwareChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..rateLimit(const RateLimitConfig(
          capacity: 120,
          refillTokens: 120,
          refillPeriod: Duration(minutes: 1),
          trustedProxies: {'10.0.0.10'},
        )))
      .build();
}
```

Two more proxy details matter. If you can, re-encrypt between the proxy and the
app (or use mTLS) so the inner hop is authenticated too. And set HSTS at the edge,
where the TLS connection actually exists, rather than relying on the app to
guess the scheme.

## What TLS does not protect

TLS protects one channel. It says nothing about the endpoints or the data once a
message leaves that channel.

- **Data at rest.** Databases, backups, logs, object storage and crash dumps are
  outside TLS. Disk encryption, access control and hashing (for passwords) cover
  those.
- **Authentication and authorization.** TLS authenticates the server, not the
  user. Who the caller is and what they may do is the job of the session,
  token and access-control layers.
- **Application vulnerabilities.** Injection, broken access control, unsafe
  deserialization, SSRF and path traversal all happen inside the encrypted
  channel. An attacker who can send a request gets TLS's protection too.
- **Compromised endpoints.** Malware on the client, a backdoored server, or a
  stolen session cookie bypasses transport security entirely.
- **Logs and error reports.** By the time a request is logged, it is plaintext.
  Never log credentials, tokens or full bodies.
- **Metadata.** An observer still sees IP addresses, timing, packet sizes and,
  without Encrypted Client Hello, the server name (SNI).
- **Trust in the CA system.** A mis-issuing or coerced CA can produce a valid
  certificate for a host you do not control.
- **Mixed content.** A page loaded over HTTPS that pulls scripts or styles over
  HTTP is only as private as the weakest subresource.
- **User behaviour.** A user who clicks through a certificate warning has
  disabled the protection for that session.
- **Replay at the application layer.** TLS prevents tampering in transit, but a
  captured bearer token can still be replayed by whoever holds it; tokens need
  expiry, binding and revocation.

The useful mental model: TLS protects a pipe, not a system. Treat it as one
layer that you must combine with correct authentication, authorization, input
handling and storage.

Jetleaf covers some of these gaps once a request is inside the application:
`PasswordEncoder` for stored passwords, the authentication and authorization
layers for identity, and the header writers for browser policy. It cannot
restore a property TLS did not provide.

For the browser side of these limits, see
[Browser security](./browser-security.md). For how cookies and tokens cross
that pipe, see
[Sessions, cookies and tokens](./sessions-cookies-and-tokens.md). For what an
attacker is assumed to be able to do, see [Threat model](./threat-model.md), and
for how credentials are stored once they arrive, see
[Password storage](./password-storage.md).
