---
title: Abuse prevention
description: Rate limiting, quotas, lockout and enumeration defenses, and what each one actually stops.
---

# Abuse prevention

Abuse prevention is the set of controls that bound how much work an attacker
can make you do, and how many guesses they can spend. It sits between
authentication and the rest of your application: it does not decide who may
log in, it decides how often they may try.

Every control on this page stops something specific and nothing else. The
useful question is not "do we have a rate limit" but "what does this limit
stop, what does it not stop, and what does it break for legitimate users".

## Rate limiting, throttling and quotas

The words are related but not interchangeable:

| Control | Question it answers | Unit | Typical use |
| --- | --- | --- | --- |
| Rate limit | How many requests per unit of time? | Requests per second or minute | Login, API, expensive endpoints |
| Throttle | How fast may this proceed? | Concurrency, delay or queue depth | Slow down one client, protect a pool |
| Quota | How much in total? | Requests, bytes or sends per day or month | Billing plans, storage, outbound email |
| Lockout | Is this identity blocked right now? | Consecutive failures per identity | Credential guessing |
| Backoff | How long until the next attempt? | Growing delay | Client retries, login after failure |

A rate limit is a policy on request arrival. A throttle shapes what already
arrived. A quota is an accounting total that may be enforced slowly. Lockout
is a state attached to an identity. Backoff is what a client or a login form
does between attempts.

What limits help with, and what they do not:

| Abuse | A limit helps? | The better control |
| --- | --- | --- |
| Password guessing against one account | Yes, slows it | Backoff plus MFA |
| Credential stuffing across many accounts | Partly | Breached-password checks, MFA, per-account backoff |
| Scraping | Partly | Authentication, per-user quotas |
| SMS or email pumping | Yes | Per-number and per-IP quotas, a challenge |
| Expensive queries | Yes | Per-route limits, timeouts, caching |
| Retry storms | Yes | Jittered backoff and `Retry-After` |
| Distributed denial of service | Weakly | Global limits, upstream filtering |
| One malformed request that crashes | No | Validation and timeouts |
| Broken access control | No | Authorization (see [Access control models](./access-control-models.md)) |

A limit is not authorization, not validation and not a fix for a bug. It
reduces the number of times an attacker can try.

Jetleaf implements the request-arrival limit with `RateLimitingFilter`. It keys
a token bucket per client, returns HTTP 429 with `Retry-After` and
`X-RateLimit-Remaining`, and leaves quotas, lockout and backoff to your own code
or authentication provider.

| Control | Jetleaf types | Behavior |
| --- | --- | --- |
| Request limit | `RateLimitingFilter`, `RateLimitConfig` | Token bucket per client key with 429 responses |
| Bucket math | `RateLimitPolicy`, `RateLimitDecision`, `RateLimitBucket` | Capacity, refill, remaining tokens and retry delay |
| Bucket storage | `RateLimitStore`, `InMemoryRateLimitStore` | Atomic `consume`, plus `clear` and `obtainSize` |
| Client keying | `ClientKeyResolver`, `TrustedProxyClientKeyResolver`, `ClientKeyExtractor` | Peer address, with forwarded hops only behind trusted proxies |
| DSL wiring | `HttpSecurity.rateLimit` | Adds the filter to a chain |

```dart title="lib/security/login_limiter_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class LoginLimiterConfig {
  @Pod()
  RateLimitingFilter loginLimiter() => RateLimitingFilter(
        config: const RateLimitConfig(
          capacity: 5,
          refillTokens: 5,
          refillPeriod: Duration(minutes: 1),
          trustedProxies: {'10.0.0.10'},
          maxBuckets: 2000,
        ),
        store: InMemoryRateLimitStore(maxBuckets: 2000),
      );
}
```

`RateLimitingFilter` validates its configuration when it is constructed and
defaults to an `InMemoryRateLimitStore` bounded by `maxBuckets`.

## Algorithms

Every limiter is a counter plus a rule for decaying it. The choice is about
burst tolerance, memory and accuracy.

### Token bucket

A bucket holds up to `capacity` tokens and refills at `refillPerSecond`. Each
request takes one token (or more, for an expensive route); if the bucket is
empty, the request is rejected or delayed.

- **Burst:** up to `capacity` immediately, then the refill rate.
- **State:** a token count and a timestamp per key, so O(1) memory.
- **Good for:** general API limits, where a short burst is acceptable.

Jetleaf's store seam is `RateLimitStore`, so the algorithm can be a component
that implements it with `RateLimitPolicy`, `RateLimitBucket` and
`RateLimitDecision`:

```dart title="lib/limits/token_bucket_store.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
class TokenBucketRateLimitStore implements RateLimitStore {
  TokenBucketRateLimitStore({this.maxBuckets = 10000});

  final int maxBuckets;
  final Map<String, RateLimitBucket> _buckets = {};

  @override
  Future<RateLimitDecision> consume({
    required String key,
    required RateLimitPolicy policy,
    required DateTime now,
  }) async {
    final previous = _buckets.remove(key);
    var tokens = previous?.tokens ?? policy.capacity.toDouble();
    final lastRefill = previous?.lastRefill ?? now;

    final elapsed = now.difference(lastRefill).inMicroseconds;
    if (elapsed > 0) {
      tokens = (tokens + elapsed * policy.obtainTokensPerMicrosecond())
          .clamp(0.0, policy.capacity.toDouble());
    }

    final allowed = tokens >= 1;
    var retryAfter = Duration.zero;
    if (allowed) {
      tokens -= 1;
    } else {
      retryAfter = Duration(
        microseconds:
            ((1 - tokens) / policy.obtainTokensPerMicrosecond()).ceil(),
      );
    }

    if (_buckets.length >= maxBuckets) _buckets.remove(_buckets.keys.first);
    _buckets[key] = RateLimitBucket(tokens: tokens, lastRefill: now);

    return RateLimitDecision(
      allowed: allowed,
      remainingTokens: tokens,
      retryAfter: retryAfter,
    );
  }

  @override
  Future<void> clear() async => _buckets.clear();

  @override
  Future<int> obtainSize() async => _buckets.length;
}
```

A login component then asks the store for a decision instead of counting by
hand:

```dart title="lib/auth/login_attempts.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Service()
class LoginAttempts {
  LoginAttempts(this._store);

  final RateLimitStore _store;

  Future<bool> tryAcquire(String account, DateTime now) async {
    final decision = await _store.consume(
      key: 'login:$account',
      policy: const RateLimitPolicy(
        capacity: 10,
        refillTokens: 2,
        refillPeriod: Duration(seconds: 1),
      ),
      now: now,
    );
    return decision.allowed;
  }
}
```

This bucket lives in one process and is not isolate-safe. With several
application instances, each enforces its own copy, so the effective limit is
`instances × limit`. A shared limiter needs a shared counter (a gateway, or a
store that supports atomic increment with expiry) and must tolerate clock skew
between the nodes.

The default `InMemoryRateLimitStore` is a token bucket: `RateLimitPolicy`
carries the capacity and refill rate, and `RateLimitDecision` reports whether a
token was consumed, what remains and how long until the next one.

A custom store can be decorated without touching the filter, since
`RateLimitStore` is the only contract the filter depends on:

```dart title="lib/limits/logging_store.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Component()
class LoggingRateLimitStore implements RateLimitStore {
  LoggingRateLimitStore(this._delegate);

  final RateLimitStore _delegate;

  @override
  Future<RateLimitDecision> consume({
    required String key,
    required RateLimitPolicy policy,
    required DateTime now,
  }) async {
    final decision =
        await _delegate.consume(key: key, policy: policy, now: now);
    if (!decision.allowed) {
      print('blocked $key for ${decision.retryAfter}');
    }
    return decision;
  }

  @override
  Future<void> clear() => _delegate.clear();

  @override
  Future<int> obtainSize() => _delegate.obtainSize();
}
```

### Leaky bucket

Requests enter a queue of fixed capacity that drains at a constant rate. When
the queue is full, new requests are rejected. The output is smooth: no bursts
ever reach the backend, unlike a token bucket that allows `capacity` at once.

The queue version delays requests. The meter version only counts and rejects,
and is the usual choice for rate limiting because holding requests consumes
memory exactly when you are under attack. A meter with a drain rate is
mathematically close to a token bucket with a capacity of one token, and the
common "generic cell rate algorithm" is an O(1)-state variant of it.

- **Burst:** none, by design.
- **State:** queue depth (or a counter and a timestamp), O(1).
- **Good for:** shaping traffic to a fragile backend, smoothing writes to a
  third-party API.

Jetleaf has no dedicated leaky-bucket type; implement it behind the same
`RateLimitStore` contract when you need its smoothing.

### Fixed and sliding window

A **fixed window** keeps one integer per key per calendar window:

```text
key = user:42:2026-12-23T10:15
count = count + 1; reject when count > 100
```

It is the cheapest limiter and the least accurate. At a window boundary a
client can send the full limit immediately before and immediately after, so
the backend sees twice the limit in a short span:

```text
11:59:59  ████████████████████ 100 requests
12:00:00  ████████████████████ 100 requests
          └──────── 200 requests in ~1 second
```

A **sliding window log** stores every request timestamp and counts the entries
inside the last interval. It is exact and memory-hungry: O(limit) per key, which
is fine for 5 login attempts per minute and not fine for 10,000 API calls.

A **sliding window counter** approximates the log with two integers: the count
in the current window and a weighted share of the previous one:

```text
estimate = previous * (1 - elapsed / window) + current
```

It uses O(1) memory and is close enough for high-volume limits, at the cost of
being an estimate.

| Algorithm | State per key | Bursts | Accuracy | Best for |
| --- | --- | --- | --- | --- |
| Token bucket | Tokens, timestamp | Up to capacity | Exact rate | General API limits |
| Leaky bucket | Queue or counter, timestamp | None | Exact rate | Shaping, protecting a backend |
| Fixed window | One integer per window | Two times the limit at boundaries | Coarse | Cheap counters, dashboards |
| Sliding window log | Every timestamp | None | Exact | Low limits, login |
| Sliding window counter | Two integers | Small approximation error | Near-exact | High-volume APIs |

## Keying a limit

A limit is only as good as the key it counts. The same number of requests per
minute means different things counted per IP, per user or per API key.

### IP, user, API key, route

| Key | What it protects | Weakness |
| --- | --- | --- |
| Remote IP | The service, before authentication | Shared by everyone behind NAT; rotateable with IPv6 or proxies; useless against many IPs |
| User | One account's fair share | Requires authentication; an attacker can create accounts |
| API key | One integration's quota | Shared keys; a leaked key is everyone's problem |
| Route | An expensive operation | Alone it says nothing about who is calling |
| Composite (user + route) | One account on one operation | Needs a consistent key format across instances |

Real deployments use several tiers at once:

| Tier | Key | Example limit | Purpose |
| --- | --- | --- | --- |
| Global | Service | 20,000/min | Keep the backend inside capacity |
| Per IP | Remote address | 300/min | Slow anonymous abuse |
| Per user | Subject | 600/min | Fair use between accounts |
| Per route | User + `/login` | 5/min | Slow credential guessing |
| Per route | IP + `/password-reset` | 3/hour | Stop email bombing |

A **per-IP limit is weak behind NAT** because every user in an office, a
school, a mobile carrier's network or a container cluster shares one address.
One abusive user then consumes the allowance for everyone else, or a tight
limit blocks the whole building during a busy hour. It is also weak against a
distributed attack: an attacker with a botnet or a pool of proxies gets a fresh
allowance per address, so a limit of 5 logins per minute per IP becomes
thousands per minute overall. That is why a global limit and a per-account
limit are needed in addition, and why per-IP limits are best set loosely on
anonymous routes and replaced by per-identity limits once the user is known.

### Proxies and `X-Forwarded-For`

The only address you can trust is the one of the peer that opened the
connection to you, often called the remote address. Everything else in the
headers is supplied by someone upstream, and a client can send it directly.

`X-Forwarded-For` is a comma-separated list, appended by each proxy as the
request passes:

```http
X-Forwarded-For: 198.51.100.23, 203.0.113.7
```

The leftmost entry is what the original client claimed (or what the first proxy
saw), and the rightmost entry was added by the proxy closest to you. Any of it
can be forged by the client before it reaches your first proxy.

| Situation | Trusted proxies | Correct key |
| --- | --- | --- |
| Directly exposed | 0 | Remote address; ignore the header |
| One load balancer that overwrites the header | 1 | Rightmost entry |
| Two proxies that each append | 2 | Second from the right |
| Client sends `X-Forwarded-For: 1.2.3.4` directly to you | 0 | Remote address; the header is a lie |

Rules that keep this safe:

1. When nothing is in front of you, ignore `X-Forwarded-For` completely.
2. Only parse it when the connection's remote address is a trusted proxy.
3. Count from the right by the number of proxies you operate.
4. Strip the header at the edge and rebuild it, so clients cannot seed it.
5. Apply the same logic to `Forwarded` (RFC 7239) and `X-Real-IP`.

If you key a limit on a spoofable header, an attacker bypasses the limit by
changing the header per request. Worse, if you block based on it, they can get
an innocent address blocked by putting it in the header.

`TrustedProxyClientKeyResolver` implements these rules: it uses the transport
peer address unless that peer is listed in `trustedProxies`, then walks
`X-Forwarded-For` from the right and returns the first untrusted hop.

```dart title="lib/security/routed_limiter_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class RoutedLimiterConfig {
  @Pod()
  RateLimitingFilter routedLimiter() {
    final resolver = TrustedProxyClientKeyResolver({'10.0.0.10'});
    return RateLimitingFilter(
      config: RateLimitConfig(
        capacity: 60,
        refillTokens: 60,
        refillPeriod: const Duration(minutes: 1),
        keyExtractor: (request) =>
            '${request.getMethod()}:${resolver.resolve(request)}',
      ),
    );
  }
}
```

The resolver returns the peer address unless that peer is trusted, so a
client-supplied `X-Forwarded-For` cannot choose its own bucket.

## Account lockout and user enumeration

**Lockout** blocks an account after a number of failed attempts. It is effective
against slow guessing of one password, and it is a denial-of-service vector:
anyone who knows a user name, often nothing more than an email address, can send the
configured number of wrong passwords and lock the real owner out.

That is why a hard account lockout is usually the wrong control:

| Approach | Guessing slowed? | Can block the owner? |
| --- | --- | --- |
| Hard lock for 30 minutes after 5 failures | Yes | Yes, trivially |
| Permanent lock until support intervention | Yes | Yes, and it costs support time |
| Exponential backoff per (account, IP) | Yes | Barely; other IPs and the owner are unaffected |
| Challenge (CAPTCHA or second factor) after failures | Yes | No, it is solvable |
| Per-IP limit on the login route | Yes for one source | No, for the account |
| Revoke sessions and tokens on suspicion | Not relevant | No |

Backoff is the usual compromise: after each failure, the delay for that
account from that address grows, while the account stays usable from a known
device and resettable everywhere. Notify the user of failures, so an attack is
visible, and let a password reset proceed regardless of lock state, so the owner
always has a path back.

**User enumeration** is a different leak: responses that differ for "user
exists" and "user does not exist" let an attacker build a list of valid user
names. That list shrinks the search space for every guessing attack above.

| Source | Leaky | Uniform |
| --- | --- | --- |
| Login | "No such user" versus "Wrong password" | "Invalid email or password" |
| Login status | 404 versus 401 | 401 for both |
| Login timing | Fast when the user is missing | Hash a dummy value for missing users |
| Password reset | "No account with that email" | "If an account exists, a message was sent" |
| Registration | "Email already registered" | Hard to hide; rate limit and confirm by email |

Timing deserves its own line. If you skip the password hash when the user is
missing, the response is measurably faster and the difference is the oracle.
Compute a hash against a fixed dummy value on the missing-user path so both
paths do the same work.

Jetleaf has no built-in account lockout. `RateLimitingFilter` slows repeated
attempts per client key, but the per-account counter, the backoff and the
uniform error message belong in your `AuthenticationProvider` and
`UserDetailsService`. A login endpoint keeps the message uniform while the
manager decides:

```dart title="lib/auth/login_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/auth')
class LoginController {
  LoginController(this._manager);

  final AuthenticationManager _manager;

  @PostMapping(path: '/login')
  Future<Map<String, Object?>> login(
    @RequestBody() Map<String, String> body,
  ) async {
    try {
      final result = await _manager.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(
          principal: body['email'],
          credentials: body['password'],
        ),
      );
      return {'subject': result.obtainName()};
    } on AuthenticationException {
      // One message for "unknown user" and "wrong password".
      return {'error': 'Invalid email or password'};
    }
  }
}
```

Enumeration is not a breach by itself. It is a multiplier, and it is worth
closing when the cost is low. When the product genuinely needs to tell the user
"we sent you an email", accept the trade and rate limit the endpoint.

## 429 and `Retry-After`

`429 Too Many Requests` is the status for a client that exceeded a limit.
`503 Service Unavailable` is for a server that cannot serve right now; use it
for overload, and `429` for abuse or quota.

```http title="429 response"
HTTP/1.1 429 Too Many Requests
Content-Type: application/json; charset=utf-8
Retry-After: 30
RateLimit-Limit: 60
RateLimit-Remaining: 0
RateLimit-Reset: 30

{"error":"rate_limited","message":"Too many requests","retryAfter":30}
```

| Header | Meaning |
| --- | --- |
| `Retry-After` | Seconds to wait, or an HTTP date; valid on 429 and 503 |
| `RateLimit-Limit` | The allowance for this window |
| `RateLimit-Remaining` | What is left |
| `RateLimit-Reset` | Seconds until the window resets, or an epoch time; pick one and document it |
| `X-RateLimit-*` | Vendor variants; keep them consistent if you use them |

Details that matter in practice:

- Return `429`, not `403`. A 403 means "authenticated, not allowed", and mixing
  the two makes incident response guess.
- Send `Retry-After` when you know it. Clients that honor it back off; clients
  that do not will hammer you anyway.
- Keep the body generic on login and reset routes, so the limit does not
  reintroduce enumeration.
- Clients should retry with jittered exponential backoff, not in lockstep.
- If a retry could repeat a side effect (a payment, an order), require an
  idempotency key so a retried `POST` is not executed twice.
- Advertise the remaining allowance on successful responses too, so well-behaved
  clients can slow down before they are rejected.

`RateLimitingFilter` emits the parts it owns: `429`, a `Retry-After` computed
from the bucket's deficit, and `X-RateLimit-Remaining` on both accepted and
rejected responses. Add the filter to a chain through the DSL:

```dart title="lib/security/api_chain_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/config.dart';
import 'package:jetleaf_web_security/filter.dart';

@Configuration()
class ApiChainConfig {
  @Pod()
  SecurityFilterChain apiChain() => (HttpSecurity()
        ..securityMatcher(PathPatternMatcher('/api/**'))
        ..rateLimit(const RateLimitConfig(
          capacity: 120,
          refillTokens: 120,
          refillPeriod: Duration(minutes: 1),
          maxBuckets: 5000,
        ))
        ..authorizeHttpRequests((auth) => auth.anyRequest().authenticated()))
      .build();
}
```

`InMemoryRateLimitStore` keeps buckets in the process, so the limit is per
isolate. Inject a shared `RateLimitStore` when several instances must enforce one
quota. The `HttpSecurity` DSL and filter types are web-layer types from
`jetleaf_web_security`.

## Limits are not a substitute for hashing

Rate limits and password hashing address two different attackers:

|  | Online attack | Offline attack |
| --- | --- | --- |
| Where the attacker is | Sending requests to your server | Holding a copy of your database |
| What you control | Limits, backoff, challenges, MFA | The hash function and its cost |
| What helps | Abuse controls plus hashing | Slow salted hashing, a pepper, encryption at rest |
| What does not help | A fast hash alone | Rate limits; the attacker is not asking you |

A limit bounds how many guesses can be made per unit of time. A password hash
bounds how long each guess takes once the hashes are out. If your database
leaks, the limit is gone; if your hash is fast, the leak is fatal. Tune the
hash cost for your hardware and store the salt with each hash. See
[Password storage](./password-storage.md) for the algorithms and parameters,
and [Credentials and factors](./credentials-and-factors.md) for what counts as
a second factor.

Jetleaf supplies the hash side through `PasswordEncoder` and
`PasswordEncoderFactories`, which route to Argon2id, BCrypt, PBKDF2 and SCrypt
by the algorithm id stored with the hash:

```dart title="lib/security/password_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/crypto.dart';

@Configuration()
class PasswordConfig {
  @Pod()
  PasswordEncoder passwordEncoder() =>
      PasswordEncoderFactories.createDelegatingPasswordEncoder();
}
```

One more place hashing belongs: inside the limiter. If you key buckets by raw
API key or session token, a memory dump or a log line exposes them, and an
attacker can create unlimited distinct keys to grow the bucket map until the
process runs out of memory. Hash the key before using it as a map key, bound
the map (LRU or TTL eviction of idle buckets), and treat the limiter itself as
an attack surface.

Continue with [Threat model](./threat-model.md) for where these controls sit
in an attack, [Sessions, cookies and tokens](./sessions-cookies-and-tokens.md)
for what a limit is protecting, and [Browser security](./browser-security.md)
for the client-side defenses that work alongside them.
