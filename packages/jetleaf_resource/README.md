<div align="center">

# jetleaf_resource

**Caching and rate limiting for Jetleaf applications.**

[![pub package](https://img.shields.io/pub/v/jetleaf_resource.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_resource)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_resource` provides the cache and rate-limit subsystems of Jetleaf: in-memory cache storage with TTL and eviction policies, declarative `@Cacheable` / `@CachePut` / `@CacheEvict` and `@RateLimit` annotations, key generators, metrics, events, and the manager/resolver registries that wire them into the application context.

## Features

- **Cache storage** — `DefaultCacheStorage` and `DefaultCache` entries with TTL, access counts, and lazy expiration checks.
- **Manager and resolver layers** — `CacheManager` / `SimpleCacheManager`, `CacheResolver` / `SimpleCacheResolver`, and their registries.
- **Eviction policies** — `LruEvictionPolicy`, `LfuEvictionPolicy`, and `FifoEvictionPolicy`.
- **Declarative caching** — `@Cacheable`, `@CachePut`, and `@CacheEvict` with cache names, TTL, conditions, key generator, manager, and resolver selection.
- **Key generation** — `SimpleKeyGenerator` and `CompositeKeyGenerator`, extensible through `KeyGeneratorRegistry`.
- **Rate limiting** — `RateLimitManager` / `SimpleRateLimitManager`, storage and resolver registries, token windows, and `@RateLimit`.
- **Metrics and events** — `CacheMetrics`, `RateLimitMetrics`, and cache/rate-limit lifecycle events.
- **Error handling** — pluggable `CacheErrorHandler` with logging and throwing implementations.
- **Configuration hooks** — `CacheConfigurer` and `RateLimitConfigurer` for programmatic registration, plus `ResourceAutoConfiguration`.

## Installation

```yaml
dependencies:
  jetleaf_resource: ^2.1.0
```

```sh
dart pub get
```

```dart
import 'package:jetleaf_resource/jetleaf_resource.dart';
```

The unified barrel re-exports both subsystems. Import `package:jetleaf_resource/cache.dart` or `package:jetleaf_resource/rate_limit.dart` to scope the surface.

## Quick Start

```dart
import 'package:jetleaf_resource/jetleaf_resource.dart';

void main() async {
  final storage = DefaultCacheStorage.named('users');

  await storage.put('user:42', {'name': 'Ada'}, const Duration(minutes: 5));

  final cached = await storage.getAs<Map<String, Object?>>('user:42');
  print(cached); // {name: Ada}

  final metrics = storage.getMetrics();
  print('hits=${metrics.getTotalNumberOfHits()} misses=${metrics.getTotalNumberOfMisses()}');

  await storage.evict('user:42');
  print(await storage.get('user:42')); // null
}
```

## Core Concepts

### Cache layers

| Layer | Types | Responsibility |
|:---|:---|:---|
| Storage | `CacheStorage`, `DefaultCacheStorage`, `ConfigurableCacheStorage` | Holds entries keyed by object; `get`, `getAs<T>`, `put`, `putIfAbsent`, `evict`, `evictIfPresent`, `clear`, `invalidate` |
| Entry | `Cache`, `DefaultCache`, `CacheResource` | One value with TTL, creation time, last-access time, access count, and `isExpired()` |
| Manager | `CacheManager`, `SimpleCacheManager`, `CacheManagerRegistry` | Finds or creates named caches |
| Resolver | `CacheResolver`, `SimpleCacheResolver` | Decides which storage serves an annotated operation |
| Key generator | `KeyGenerator`, `SimpleKeyGenerator`, `CompositeKeyGenerator` | Builds the key for a method invocation |
| Metrics / events | `CacheMetrics`, `CacheHitEvent`, `CacheMissEvent`, `CachePutEvent`, `CacheEvictEvent` | Observation and monitoring |

### Rate-limit layers

`RateLimitStorage` tracks counters per identifier and window (`tryConsume`, `recordRequest`, `getRequestCount`, `getRemainingRequests`, `getResetTime`, `reset`). `RateLimitManager` resolves named storages. `RateLimitEntry` (`SimpleRateLimitEntry`) is a single window with an incrementing count, reset time, and retry-after calculation. `RateLimitResult` reports `allowed`, `currentCount`, `remainingCount`, `limit`, `window`, `resetTime`, and `retryAfter`.

### Declarative interception

`@Cacheable`, `@CachePut`, `@CacheEvict`, and `@RateLimit` are method annotations. The corresponding `CacheAnnotationMethodInterceptor` and `RateLimitAnnotationMethodInterceptor` registered by the auto-configuration execute them. Optional attributes name a custom key generator, cache manager, cache resolver, rate-limit manager, or rate-limit resolver that must exist as a pod.

## Examples

### Declarative caching

```dart
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';

@Service()
class UserService {
  @Cacheable({'users'}, ttl: Duration(minutes: 10))
  Future<User?> findById(String id) => repository.findById(id);

  @CachePut({'users'}, ttl: Duration(minutes: 10))
  Future<User> update(User user) => repository.save(user);

  @CacheEvict({'users'}, allEntries: true)
  Future<void> clearUsers() async => repository.deleteAll();
}
```

```dart
@CacheEvict({'users'})
Future<void> deleteUser(String id) => repository.delete(id);
```

`@CacheEvict(allEntries: true)` clears the whole cache; `beforeInvocation: true` evicts before the method runs instead of after.

### Rate limiting a method

```dart
@RateLimit({'mainStorage'}, limit: 100, window: Duration(minutes: 1))
Future<Quote> requestQuote(String symbol) => quoteClient.fetch(symbol);
```

```dart
@RateLimit(
  {'mainStorage'},
  limit: 5,
  window: Duration(seconds: 30),
  condition: WhenEnv('APP_MODE', value: 'production', match: WhenMatching.EQUALS),
)
Future<void> sendNotification(String user, String message) async { ... }
```

`storageNames` must match registered `RateLimitStorage` pods. `condition` and `unless` accept `ResourceCondition` values (`WhenAlways` and `WhenNever` are the defaults). Built-in conditions include `WhenEnv`, `WhenAll`, `WhenAny`, `WhenNot`, and `WhenNone`; `WhenMatching` selects how `WhenEnv` compares a value (`EQUALS`, `NOT_EQUALS`, `EQUALS_IGNORE_CASE`, `NOT_EQUALS_IGNORE_CASE`, `EXISTS`, `NOT_EXISTS`, `REGEX`).

### Programmatic cache with metrics

```dart
final cache = DefaultCacheStorage.named('sessions');

await cache.put('session:abc', session, const Duration(minutes: 30));

final entry = await cache.get('session:abc');
if (entry == null || entry.isExpired()) {
  await cache.evict('session:abc');
} else {
  final session = await cache.getAs<Session>('session:abc');
  print(session);
}

print(cache.getMetrics().getHitRate());
```

### Inspecting a rate-limit entry

```dart
final entry = SimpleRateLimitEntry(
  'client_ip:192.168.1.100',
  const Duration(minutes: 1),
  ZoneId.UTC,
);

entry.increment();
entry.increment();
print(entry.getCount());       // 2
print(entry.getWindowKey());   // client_ip:192.168.1.100
print(entry.isExpired());      // false
print(entry.getRetryAfter());  // reset time of the window
```

## Configuration Hooks

Implement `CacheConfigurer` or `RateLimitConfigurer` to register components:

```dart
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';

@Configuration()
class CacheSettings extends CacheConfigurer {
  @override
  void configureCacheStorage(CacheStorageRegistry registry) {
    registry.addStorage(DefaultCacheStorage.named('users'));
  }
}

@Configuration()
class RateLimitSettings extends RateLimitConfigurer {
  @override
  void configureRateLimitStorage(RateLimitStorageRegistry registry) {
    registry.addStorage(DefaultRateLimitStorage.named('mainStorage'));
  }
}
```

Environment properties under `jetleaf.cache.*` and `jetleaf.rate-limit.*` toggle metrics and events; for example `jetleaf.rate-limit.enable.metrics` and `jetleaf.rate-limit.enable.events` default to `false`.

## Caveats and Limitations

- **Storage is in-memory by default.** `DefaultCacheStorage` and `DefaultRateLimitStorage` keep state in the current process. There is no built-in persistence or distributed backend; implement `CacheStorage` or `RateLimitStorage` for shared state.
- **Expiration is checked on access.** `Cache.isExpired()` compares the TTL with the current time when called; nothing asynchronously purges entries unless an eviction policy or storage cleanup runs.
- **Unbounded maps grow.** Set TTLs and eviction policies, or evict explicitly, when keys are unbounded.
- **Annotations are intercepted, not inlined.** A direct call that bypasses the interceptor (for example a self-call inside the same object) is not cached or limited. Route the call through the pod.
- **Named references must resolve.** A `keyGenerator`, `cacheManager`, `cacheResolver`, `rateLimitManager`, or `rateLimitResolver` named in an annotation must be registered as a pod, or resolution fails.
- **Default rate-limit storage needs a context.** `DefaultRateLimitStorage` stays inactive until its application context is set; use it inside a Jetleaf context or use `SimpleRateLimitEntry` for standalone window arithmetic.
- **The default storage has no distributed atomicity.** In-memory counters are only consistent inside one process.

## Testing

```sh
dart test
```

The suite covers annotations, base types, cache events, eviction, metrics, storage, error handlers, key generation, and rate limiting.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Resource documentation | [jetleaf.hapnium.com/docs/resource](https://jetleaf.hapnium.com/docs/resource) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
