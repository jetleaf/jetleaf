---
title: Rate limiting in the filter chain
description: The token-bucket filter, client key resolution, trusted proxies, stores and response headers.
---

# Rate limiting in the filter chain

`RateLimitingFilter` is a `SecurityFilter` that sheds abusive traffic before
credential work. This page explains the token-bucket model it uses, how it
decides which client a request belongs to, where it keeps counters, what it
writes back, and how a chain quota differs from a method quota.

## The token bucket

Each client key owns one bucket of tokens. The bucket starts full at
`capacity`. A request takes one token, and tokens accrue continuously at
`refillTokens` per `refillPeriod`, capped at `capacity`. A client that idles
recovers quota; a client that bursts is bounded by the bucket size.

Two numbers describe the shape:

- `capacity` is the burst size, the most requests a client can make at once
  with a full bucket.
- `refillTokens / refillPeriod` is the sustained rate, in tokens per unit of
  time.

A request is allowed when the bucket holds at least one whole token. Tokens are
kept as a fractional number between refills, so a partial token is not lost.
When the bucket holds less than one, the request is rejected and the store
reports how long it takes to accrue the missing amount.

```mermaid
flowchart LR
  A[Request for key K] --> B{Bucket K has a token?}
  B -- yes --> C[Take one token]
  C --> D[Continue the chain]
  B -- no --> E[429 and Retry-After]
  F[Time passes] --> G[Refill up to capacity]
  G --> B
```

The diagram shows the decision for one request against one client's bucket.

The state for one client is a `RateLimitBucket`: a token count and the time of
the last refill. Stores replace that snapshot atomically instead of mutating it,
which keeps a distributed implementation possible.

The refill rate is exposed in the unit stores use:

```dart title="lib/token_bucket_math.dart"
import 'package:jetleaf_web_security/filter.dart';

final policy = RateLimitPolicy.fromConfig(
  const RateLimitConfig(
    capacity: 2,
    refillTokens: 1,
    refillPeriod: Duration(seconds: 10),
  ),
);

// One token every ten seconds, expressed per microsecond.
final tokensPerMicrosecond = policy.obtainTokensPerMicrosecond();
```

`tokensPerMicrosecond` is `1 / 10000000`. Microseconds keep sub-millisecond
refill periods meaningful.

## RateLimitConfig

`RateLimitConfig` is the immutable value object the filter reads. Its defaults
are:

| Field | Default | Meaning |
| --- | --- | --- |
| `capacity` | `60` | Maximum tokens, and the burst size. |
| `refillTokens` | `60` | Tokens added per `refillPeriod`. |
| `refillPeriod` | one minute | Interval for the refill. |
| `keyExtractor` | `null` | Overrides the built-in client key resolution. |
| `trustedProxies` | empty set | Peers allowed to set `X-Forwarded-For`. |
| `maxBuckets` | `10000` | Cap for the default in-memory store. |

`validate()` rejects a `capacity`, `refillTokens` or `maxBuckets` below one and
a non-positive `refillPeriod` with an `IllegalArgumentException`. The filter
validates when it is constructed, so a bad value fails at startup rather than
on the first rejected request.

```dart title="lib/api_rate_limit.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class ApiRateLimitConfiguration {
  @Pod()
  RateLimitConfig apiRateLimitConfig() => const RateLimitConfig(
        capacity: 100,
        refillTokens: 100,
        refillPeriod: Duration(minutes: 1),
        trustedProxies: {'10.0.0.10'},
        maxBuckets: 50000,
      );
}
```

### Capacity, refill and period

`capacity` is both the initial token count and the upper bound after a refill.
`refillTokens` is how much returns over `refillPeriod`. Together they separate
burst tolerance from sustained throughput:

- A high `capacity` with a low `refillTokens` allows a large burst and then
  throttles to the slow rate.
- `refillTokens` equal to `capacity` restores the whole bucket each period.
- A short `refillPeriod` spreads the same rate more smoothly, which matters
  when `capacity` is small.

`refillTokens` and `refillPeriod` must both be positive; a zero either way is
rejected at construction.

### The key extractor

`keyExtractor` is a `ClientKeyExtractor`, the typedef
`String Function(ServerHttpRequest)`. When it is set, the filter calls it
instead of the built-in resolver. An implementation must return a stable,
non-empty key, and it must not trust a client-controlled header unless the
direct peer is a trusted proxy.

The built-in resolution is described under Client key resolution below.

### Trusted proxies

`trustedProxies` lists the peers whose `X-Forwarded-For` header may be believed.
Entries must be IP literals, IPv4 or IPv6. A malformed entry throws
`IllegalArgumentException` when the filter is constructed, not when a request
arrives.

:::warning
The set is empty by default. Leave it empty unless every address in it is a
proxy you operate. Adding a client's own address lets that client choose its
bucket by sending a header.
:::

### Max buckets

`maxBuckets` bounds the default `InMemoryRateLimitStore`: once the store tracks
more buckets, it evicts the least recently used one. It is only consulted when
the filter creates its own store. If you inject a `RateLimitStore`, that store
owns its capacity policy and `maxBuckets` is ignored.

## RateLimitingFilter

`RateLimitingFilter` extends `SecurityFilter` and occupies the
`SecurityFilterOrders.RATE_LIMITING` slot. That places it after CORS and before
response headers, CSRF, context binding and any credential work, so an abusive
request is shed early. See [Filter ordering](./filter-ordering.md) for the full
table.

The constructor takes three optional values:

| Parameter | Default | Meaning |
| --- | --- | --- |
| `config` | `const RateLimitConfig()` | Bucket and key settings. |
| `clock` | `DateTime.now` | Time source, injectable for deterministic tests. |
| `store` | `InMemoryRateLimitStore(maxBuckets: config.maxBuckets)` | Bucket storage. |

On each request the filter checks whether the request is a preflight, resolves
the client key, asks the store to consume one token, and then either sets
`X-RateLimit-Remaining` and continues the chain or writes a `429` response and
stops. A rejected request never reaches the rest of the chain.

The `HttpSecurity` DSL builds the filter for you. Rate limiting is disabled
until `rateLimit` is called:

```dart title="lib/api_security.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class ApiSecurityConfiguration {
  @Pod()
  SecurityFilterChain apiChain(RateLimitConfig apiRateLimitConfig) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..rateLimit(apiRateLimitConfig)
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/annotation.dart';

@EnableWebSecurity()
@JetleafApplicationStarter()
class ApiApplication {}

void main(List<String> args) async {
  await JetleafApplication.run(ApiApplication(), args);
}
```

With this wiring, a client that exhausts its bucket receives `429` on
`/api/**` and other paths do not share that quota.

## Client key resolution

A `ClientKeyResolver` maps a request to a bucket key. It has one method,
`String resolve(ServerHttpRequest request)`, and the result must be stable and
non-empty. The default implementation is `TrustedProxyClientKeyResolver`,
constructed by the filter from `trustedProxies`.

The key is an identity, not a routing decision. A resolver that keys on a
header the client can change gives the client a new bucket per value.

You can supply your own extractor when the default identity is too coarse or
too fine. This one keeps the transport peer and adds the path, so one client
gets a separate bucket per route:

```dart title="lib/route_peer_key.dart"
import 'package:jetleaf_web/jetleaf_web.dart';

String routePeerKey(ServerHttpRequest request) {
  final peer = request is ClientAddressAware
      ? request.getClientAddress() ?? 'unknown'
      : 'unknown';
  return '$peer|${request.getRequestURI().path}';
}
```

```dart title="lib/route_quota_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

import 'route_peer_key.dart';

@Configuration()
class RouteQuotaConfiguration {
  @Pod()
  RateLimitConfig routeQuotaConfig() => RateLimitConfig(
        capacity: 30,
        refillTokens: 30,
        refillPeriod: Duration(minutes: 1),
        keyExtractor: routePeerKey,
      );
}
```

### The peer address

`ClientAddressAware` is an opt-in capability on a `ServerHttpRequest` that
exposes the direct transport peer:

```dart title="lib/peer_key.dart"
import 'package:jetleaf_web/jetleaf_web.dart';

String peerKey(ServerHttpRequest request) {
  if (request is ClientAddressAware) {
    return request.getClientAddress() ?? 'unknown';
  }
  return 'unknown';
}
```

`ServerHttpRequest` itself does not declare the method, because not every
transport or test double can provide an address. `IoRequest` implements the
interface from the socket connection information, so the value is the peer that
opened the connection.

The default resolver returns that peer and never consults `Origin`. A client
controls `Origin` freely, so using it would let one client occupy many buckets.
The same reasoning applies to `X-Forwarded-For` when the peer is not a trusted
proxy.

Requests whose transport does not implement `ClientAddressAware` share the
`direct-unknown` bucket. There is no trustworthy identity to distinguish them,
so they are limited together rather than each getting a fresh bucket.

### X-Forwarded-For from trusted proxies only

When the direct peer is in `trustedProxies`, the resolver reads
`X-Forwarded-For` and walks it from right to left, which is the hop nearest the
server first. It skips entries that are malformed and entries that are
themselves trusted, and returns the first untrusted address. That address is
the real client.

The rightmost untrusted hop is used because a client can prepend arbitrary
values to the header, while each proxy appends the address it actually saw.
Reading from the right ignores anything the client wrote.

| Peer | Trusted proxies | `X-Forwarded-For` | Key |
| --- | --- | --- | --- |
| `203.0.113.7` | none | `10.0.0.1` | `203.0.113.7` |
| `127.0.0.1` | `127.0.0.1` | `1.1.1.1, 10.0.0.5` | `10.0.0.5` |
| `127.0.0.1` | `127.0.0.1`, `10.0.0.1` | `203.0.113.9, 10.0.0.1` | `203.0.113.9` |
| `127.0.0.1` | `127.0.0.1` | `not-an-ip` | `127.0.0.1` |
| unknown | any | `10.0.0.1` | `direct-unknown` |

A forwarded entry may be a bare IPv4 or IPv6 address, a bracketed IPv6
literal, or an IPv4 address with a trailing port. Anything else is ignored. If
no untrusted hop remains, the resolver falls back to the direct peer.

## RateLimitStore

A `RateLimitStore` persists bucket state. It has three members:

| Member | Purpose |
| --- | --- |
| `consume({key, policy, now})` | Refill, decide and write back one bucket atomically. |
| `clear()` | Remove every tracked bucket. |
| `obtainSize()` | Number of tracked buckets; approximate for a remote store. |

`consume` is deliberately the whole decision rather than a `get` and a `put`.
A store backed by a shared cache can perform the read-modify-write as one
atomic operation, which a separate pair cannot guarantee across processes.
`now` is passed in so tests can control time.

### The in-memory LRU store

`InMemoryRateLimitStore` is the default. It keeps buckets in a `LinkedHashMap`
and removes then reinserts the touched key on every `consume`, so insertion
order is access order and eviction of the oldest entry is constant time. It
retains at most `maxBuckets` entries.

:::warning
The default store is process-local. Each isolate and each application instance
has its own counters, so a deployment with several instances enforces the
quota per instance, not globally. Inject a shared `RateLimitStore` when the
quota must be global.
:::

A store can be wrapped without changing the filter. This decorator counts
decisions and delegates the bucket work:

```dart title="lib/metered_rate_limit_store.dart"
import 'package:jetleaf_web_security/filter.dart';

class MeteredRateLimitStore implements RateLimitStore {
  MeteredRateLimitStore(this._delegate);

  final RateLimitStore _delegate;
  int consumed = 0;
  int denied = 0;

  @override
  Future<RateLimitDecision> consume({
    required String key,
    required RateLimitPolicy policy,
    required DateTime now,
  }) async {
    consumed++;
    final decision =
        await _delegate.consume(key: key, policy: policy, now: now);
    if (!decision.allowed) denied++;
    return decision;
  }

  @override
  Future<void> clear() => _delegate.clear();

  @override
  Future<int> obtainSize() => _delegate.obtainSize();
}
```

```dart title="lib/store_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

import 'metered_rate_limit_store.dart';

@Configuration()
class StoreConfiguration {
  @Pod()
  RateLimitStore rateLimitStore() =>
      MeteredRateLimitStore(InMemoryRateLimitStore(maxBuckets: 50000));

  @Pod()
  SecurityFilterChain apiChain(
    RateLimitConfig apiRateLimitConfig,
    RateLimitStore rateLimitStore,
  ) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..addFilter(RateLimitingFilter(
              config: apiRateLimitConfig,
              store: rateLimitStore,
            ))
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

`..rateLimit(config)` builds the filter with the default store. Use
`..addFilter(filter)` when you need to pass a store or a clock.

### A custom store

To share quotas, implement `RateLimitStore` over a cache or database that
supports an atomic increment or compare-and-set. Keep these rules:

- Treat the key as an opaque string and do not parse it.
- Apply the `policy` passed on each call; do not capture one policy at
  construction.
- Do the refill, the decision and the write in one atomic step.
- Return `Duration.zero` for `retryAfter` when the request is allowed.
- Keep `clear()` and `obtainSize()` best effort if the backend is remote.

The `RateLimitBucket` type is public, so a store can persist `tokens` and
`lastRefill` and rebuild the bucket with `copyWith`.

## RateLimitPolicy and RateLimitDecision

`RateLimitPolicy` is the three values a store needs: `capacity`,
`refillTokens` and `refillPeriod`. Build it with `RateLimitPolicy.fromConfig`,
which validates the configuration first. `obtainTokensPerMicrosecond()` returns
the refill rate.

`RateLimitDecision` is the outcome of one `consume` call:

| Field | Meaning |
| --- | --- |
| `allowed` | Whether the request took a token. |
| `remainingTokens` | Bucket level after the decision; fractional when blocked. |
| `retryAfter` | Wait until one token exists; `Duration.zero` when allowed. |

The pair lets code outside the HTTP filter use the same quota logic:

```dart title="lib/export_quota.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Service()
class ExportQuota {
  ExportQuota(this._store);

  final RateLimitStore _store;
  final RateLimitPolicy _policy = RateLimitPolicy.fromConfig(
    const RateLimitConfig(
      capacity: 5,
      refillTokens: 5,
      refillPeriod: Duration(hours: 1),
    ),
  );

  Future<RateLimitDecision> reserve(String tenant) => _store.consume(
        key: 'export:$tenant',
        policy: _policy,
        now: DateTime.now(),
      );
}
```

A caller checks `allowed`, reads `remainingTokens` for a progress message and,
when blocked, waits for `retryAfter` or reports it to the user.

## Response headers and Retry-After

The filter writes a small, fixed set of headers:

| Outcome | Status | Headers | Body |
| --- | --- | --- | --- |
| Allowed | downstream status | `X-RateLimit-Remaining: floor(tokens)` | downstream |
| Rejected | `429` | `X-RateLimit-Remaining: 0`, `Retry-After: seconds` | JSON error |

`X-RateLimit-Remaining` is the whole-token count after the decision, so a
bucket holding `0.7` reports `0`. A rejected response also sets
`Content-Type: application/json` and writes
`{"error":"too_many_requests","message":"Rate limit exceeded. Try again later."}`.

`Retry-After` is the real time needed to accrue one token from the bucket's
current level, rounded up to whole seconds and never below one. It is not a
fixed clamp: a bucket that needs two hours reports `7200`. The filter does not
emit `X-RateLimit-Limit` or a reset timestamp.

If you surface a decision outside the filter, mirror the same rule:

```dart title="lib/rate_limit_headers.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Service()
class RateLimitHeaders {
  Map<String, String> forDecision(RateLimitDecision decision) {
    final headers = <String, String>{
      'X-RateLimit-Remaining': decision.remainingTokens.floor().toString(),
    };
    if (!decision.allowed) {
      final micros = decision.retryAfter.inMicroseconds;
      final seconds = (micros / Duration.microsecondsPerSecond).ceil();
      headers['Retry-After'] = (seconds < 1 ? 1 : seconds).toString();
    }
    return headers;
  }
}
```

## Preflight exemption

A CORS preflight is exempt from the quota. The filter treats a request as a
preflight when the method is `OPTIONS` and it carries
`Access-Control-Request-Method`, and in that case it continues the chain
without consuming a token.

The reason is ordering: `CorsFilter` runs earlier at the CORS slot and answers
preflights itself. Charging them would only change behavior when no CORS filter
is configured, so exempting them keeps both setups consistent. A plain
`OPTIONS` request without the header is not a preflight and is charged
normally.

```dart title="lib/preflight_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class PreflightConfiguration {
  @Pod()
  SecurityFilterChain apiChain(RateLimitConfig apiRateLimitConfig) =>
      (HttpSecurity()
            ..securityMatcher(PathPatternMatcher('/api/**'))
            ..cors((cors) => cors.configuration(const CorsConfiguration(
                  allowedOrigins: ['https://app.example.com'],
                )))
            ..rateLimit(apiRateLimitConfig)
            ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
          .build();
}
```

A browser preflight to `/api/orders` passes through without using one of the
client's tokens, while the actual request that follows does use one.

## Chain quotas vs per-method quotas

A chain quota belongs to the `RateLimitingFilter` instance in that chain: one
configuration, one store, and one bucket per client key. Every request the
chain matches shares it, regardless of the controller or route.

Different chains get different filters and, by default, different stores. That
is how you give HTTP methods separate quotas:

```dart title="lib/method_quota_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

@Configuration()
class MethodQuotaConfiguration {
  @Pod()
  SecurityFilterChain writeChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**', method: 'POST'))
        ..rateLimit(const RateLimitConfig(capacity: 20, refillTokens: 20))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();

  @Pod()
  SecurityFilterChain fallbackChain() => (HttpSecurity()
        ..rateLimit(const RateLimitConfig(capacity: 120, refillTokens: 120))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

The POST chain matches first, and the fallback covers everything else. Because
each filter has its own store, a client has a separate bucket in each chain.
Sharing one store across chains requires building both filters yourself with
`..addFilter(...)`. Do that deliberately: the bucket key does not include the
policy, so a shared bucket is interpreted under whichever policy handles the
next request.

A method quota is a different mechanism. `@RateLimit` from
`package:jetleaf_resource/rate_limit.dart` applies at method invocation through
interception, keyed by a `KeyGenerator`, with storage resolved from the
resource subsystem rather than the HTTP chain:

```dart title="lib/report_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_resource/rate_limit.dart';

@Service()
class ReportService {
  @RateLimit({'reportStorage'}, limit: 10, window: Duration(minutes: 1))
  Future<String> generate(String tenant) async {
    return 'report for $tenant';
  }
}
```

The named storage must be registered with a `RateLimitConfigurer` or the
`RateLimitStorageRegistry`. The interceptor either throws
`RateLimitExceededException` or records the denial, depending on its
configuration. Use a method quota for a business operation such as an export
or a login attempt; use a chain quota for traffic arriving over HTTP.

For where the filter sits, see [Filter ordering](./filter-ordering.md). For the
DSL that installs it, see [The HTTP security DSL](./http-security-dsl.md). For
the chain that contains it, see [The security filter chain](./filter-chain.md).
For the wider abuse-prevention model, see
[Abuse prevention](../concepts/abuse-prevention.md), and for method
interception, see [Method security](../method-security.md).
