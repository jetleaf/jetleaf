---
title: Rate limiting
description: "Fixed-window quotas with @RateLimit, per-caller keys, the rejection exception, storage, metrics and multi-instance deployments."
---

# Rate limiting

Rate limiting caps how often an operation may run for an identifier in a time window. It protects a login form from guessing, an API from a noisy client, and a database from a runaway loop.

Jetleaf uses a fixed window: each identifier gets a counter that resets at the end of the window. It is simple and predictable, and it can allow a burst at a window boundary.

## Enable it

```dart title="lib/app.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';

@EnableResource()
@JetleafApplicationStarter()
class Application {}
```

The same `@EnableResource()` that enables caching enables rate limiting. The interceptors are generated, so run `jl build` after changing annotations.

## `@RateLimit`

```dart title="lib/auth_endpoints.dart"
@Service()
class AuthEndpoints with Interceptable {
  @RateLimit({'login'}, limit: 10, window: Duration(minutes: 1))
  Future<LoginResponse> login(String email, String password) {
    return when(() => _auth.login(email, password));
  }

  @RateLimit(
    {'api'},
    limit: 100,
    window: Duration(minutes: 1),
    keyGenerator: 'apiKeyKeyGenerator',
  )
  Future<ApiPage> search(String query, String apiKey) {
    return when(() => _search.run(query, apiKey));
  }
}
```

The `Interceptable` mixin and the `when(...)` wrapper are required; otherwise the interceptor never sees the call.

| Attribute | Default | Meaning |
| --- | --- | --- |
| positional set | required | Logical rate-limit storage names. |
| `limit` | required | Maximum allowed calls in the window. |
| `window` | required | Length of the window. |
| `keyGenerator` | `CompositeKeyGenerator` | Produces the per-caller identifier. The simple generator is its fallback. |
| `rateLimitManager` | Default manager | Named manager. When set, all of its storages are used, not only the names on the annotation. |
| `rateLimitResolver` | Default resolver | Maps the operation to storage. It wins over the manager. |
| `condition` | `WhenAlways()` | Whether the limit applies to this call. |
| `unless` | `WhenNever()` | Additional veto. |

The identifier is what separates one caller from another. If the default key does not include the API key, user, or tenant you care about, different callers share one counter and the limit is meaningless. A storage name of the form `#param_<name>` is resolved from the `String` method argument `<name>`.

## Handle the rejection

When the quota is exceeded, `RateLimitExceededException` is thrown with the current count, limit, window, reset time, retry-after duration and zone. In an HTTP API, map it in advice:

```dart title="lib/api_exception_handler.dart"
@ExceptionHandler([ClassType<RateLimitExceededException>()])
ResponseBody<Map<String, Object>> rateLimited(RateLimitExceededException ex) {
  final headers = HttpHeaders()
    ..set(HttpHeaders.RETRY_AFTER, '${ex.retryAfter.inSeconds}');

  return ResponseBody.of(
    HttpStatus.TOO_MANY_REQUESTS,
    {
      'error': 'rate_limited',
      'limit': ex.limit,
      'remaining': ex.remainingCount,
      'retryAfterSeconds': ex.retryAfter.inSeconds,
    },
    headers,
  );
}
```

Always send `Retry-After`. A client that does not know when to try again retries immediately.

The exception already carries helpers: `toHttpHeaders()` produces `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`, `Retry-After`, `X-RateLimit-Name` and `X-RateLimit-Window`; `toMap()` produces a JSON-ready map. `remaining` (clamped at zero), `usageRatio` and `isFullyExhausted` are also available.

## Configuration and events

| Property | Purpose |
| --- | --- |
| `jetleaf.rate-limit.timezone` | Timezone for window calculations. |
| `jetleaf.rate-limit.enable.events` | Emit allowed, denied, reset and clear events. |
| `jetleaf.rate-limit.enable.metrics` | Record rate-limit metrics. |
| `jetleaf.rate-limit.enable.auto-creation` | Create missing storage on demand. |
| `jetleaf.rate-limit.enable.fail-on-missing` | Fail when configured storage is missing. |
| `jetleaf.rate-limit.storage` | `default` or `rollback`. |

Events include `RateLimitAllowedEvent`, `RateLimitDeniedEvent`, `RateLimitResetEvent` and `RateLimitClearEvent`.

## Storage and multiple instances

The default storage counts in process. With several instances, each has its own counter, so a limit of 100 becomes 100 per instance.

Extend `RateLimitConfigurer` to register shared storage or a manager:

```dart title="lib/rate_limit_config.dart"
@Component()
class LimitConfig extends RateLimitConfigurer {
  @override
  void configureRateLimitStorage(RateLimitStorageRegistry registry) {
    registry.addStorage(RedisRateLimitStorage());
  }

  @override
  void configureRateLimitManager(RateLimitManagerRegistry registry) {
    registry.addManager(DistributedRateLimitManager());
  }
}
```

A `RateLimitStorage` exposes `getName()`, `getResource()`, `tryConsume(identifier, limit, window)` (returning a `RateLimitResult`, not a `bool`), `recordRequest`, `getRequestCount`, `getRemainingRequests`, `getResetTime`, `getRetryAfter` (a `ZonedDateTime?`), `reset`, `clear`, `invalidate` and `getMetrics`. `RateLimitStorageRegistry.addCreator(...)` and `ConfigurableRateLimitStorage.setZoneId(...)` support custom storage.

With several storages, all must allow the call. If one denies, the earlier ones are rolled back when they implement `RollbackCapableRateLimitStorage`, and then `RateLimitExceededException` is thrown.

## How the fixed window works

Each identifier and window pair is stored under a composite key. The window starts at the identifier's first request, not at a wall-clock boundary, and the entry resets `window` after that start. `tryConsume` increments only while the count is below the limit, caps the reported count at the limit, and reports a retry-after based on the reset time. Expired entries are reset lazily on the next access; there is no background cleanup, so memory grows with the number of distinct identifiers unless storage is cleared.

All mutations are synchronized inside one isolate. There is no cross-instance coordination, so limits are per instance unless you configure shared storage.

The security filter chain also uses rate limiting through `RateLimitConfig(capacity: 60, refillTokens: 60, refillPeriod: Duration(minutes: 1), trustedProxies: {...})` for edge protection. That is a separate token-bucket filter, not the fixed-window `@RateLimit` mechanism described above; `keyExtractor` and `maxBuckets` are also available.

## Choosing a limit

- Base the limit on the cost of the operation, not on a round number.
- Separate limits for login, expensive searches and general API traffic.
- Make the key precise: API key, user id, or tenant, not just an IP behind a proxy.
- Count rejections and watch them. A limit that never triggers is untested; one that always triggers is too low.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| The limit never triggers | No `@EnableResource()`, or a stale build | Enable it and rebuild |
| Every caller shares one quota | The key omits the caller | Use a key generator with the API key or user |
| Too many rejections behind a proxy | The key is the proxy IP | Trust forwarded headers or key on a user |
| Quota resets unexpectedly | Window timezone or clock skew | Align the timezone and instances |
| The limit is per instance, not global | In-process storage | Use shared storage |
| No `Retry-After` in the response | Advice does not set it | Set it from `retryAfter` |

For caching, see [Caching](./caching.md). For the security chain, see [Authorization rules](../security/jetleaf-web-security/authorization-rules.md).