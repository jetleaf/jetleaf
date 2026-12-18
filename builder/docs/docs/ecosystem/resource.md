---
title: Caching and rate limiting
description: Declaratively cache method results and enforce fixed-window rate limits with @Cacheable, @CachePut, @CacheEvict, and @RateLimit.
---

# Caching and rate limiting

`jetleaf_resource` provides two cross-cutting policies for pod methods:

- **Caching** — skip work when a result is already computed and invalidate it when data changes.
- **Rate limiting** — cap how many times an operation may run per identifier within a time window.

Both are annotation-driven, backed by pluggable storage and registries, and integrated with Jetleaf's pod and event model.

## Add and enable

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_resource: ^2.1.2
  jetleaf_core: ^2.1.2
```

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';

@EnableResource()
@JetleafApplicationStarter()
class Application {}
```

`@EnableResource()` activates `ResourceAutoConfiguration`, which registers cache and rate-limit managers, resolvers, storage, and annotation interceptors. Run `jl build` after changing annotations.

## Caching

### `@Cacheable`

Return the cached value when present; otherwise execute the method and cache the result:

```dart
@Service()
class ProductCatalog {
  final ProductRepository _products;

  ProductCatalog(this._products);

  @Cacheable({'products'}, ttl: Duration(minutes: 10))
  Future<Product?> findById(String id) async => _products.findById(id);

  @Cacheable({'product-lists'}, ttl: Duration(minutes: 2))
  Future<List<Product>> featured() async => _products.featured();
}
```

| Attribute | Default | Meaning |
| --- | --- | --- |
| positional set | required | Logical cache names the result is stored in. |
| `ttl` | cache default | Time-to-live for this entry. |
| `keyGenerator` | `SimpleKeyGenerator` | Named key generator producing the cache key from invocation arguments. |
| `cacheManager` | default manager | Named manager resolving the cache names. |
| `cacheResolver` | default resolver | Named resolver that maps the operation to cache storages. |
| `condition` | `WhenAlways()` | Predicate deciding whether caching applies for this call. |
| `unless` | `WhenNever()` | Predicate that vetoes caching based on the result. |

By default the key is derived from the method's arguments via `SimpleKeyGenerator`. Custom generators implement `KeyGenerator.generate(target, method, argument)` and can be selected by name (via the `keyGenerator` attribute) or registered globally in the `KeyGeneratorRegistry`.

### `@CachePut`

Always execute the method and store its return value, updating the cache:

```dart
@CachePut({'products'}, ttl: Duration(minutes: 10))
Future<Product> save(Product product) async => _products.save(product);
```

Use it on write methods so subsequent reads see the new value without a separate eviction.

### `@CacheEvict`

Remove entries after, or before, a mutating call:

```dart
@CacheEvict({'product-lists'}, allEntries: true)
Future<Product> update(Product product) async => _products.save(product);

@CacheEvict({'products'}, beforeInvocation: true)
Future<void> delete(String id) async => _products.deleteById(id);
```

| Attribute | Default | Meaning |
| --- | --- | --- |
| `allEntries` | `false` | Clear every entry in the named caches instead of just the key for this invocation. |
| `beforeInvocation` | `false` | Evict before the method runs (even if it throws) instead of after a successful return. |

### Combining and invalidating

- Use `@CacheEvict(allEntries: true)` on collection caches such as `product-lists` after any product write.
- Use per-key eviction when the key can be computed from the method arguments.
- Do not cache user-specific or authorization-sensitive data under keys that omit the user or tenant identifier. Include those values in the key via a custom `KeyGenerator` or method arguments.
- Keep TTLs short for data that changes often; rely on eviction for correctness and TTL for bounding stale data.

### Cache configuration

| Property | Purpose |
| --- | --- |
| `jetleaf.cache.ttl` | Default entry TTL. |
| `jetleaf.cache.timezone` | Timezone used for cache expiry calculations. |
| `jetleaf.cache.eviction-policy` | Eviction policy for bounded caches. |
| `jetleaf.cache.maxEntries` | Maximum entries per cache. |
| `jetleaf.cache.enable.events` | Emit cache hit/miss/put/evict events. |
| `jetleaf.cache.enable.metrics` | Record cache metrics. |
| `jetleaf.cache.enable.auto-creation` | Create missing cache storages on demand. |
| `jetleaf.cache.enable.fail-on-missing` | Fail when a configured cache does not exist. |

Cache events include `CacheHitEvent`, `CacheMissEvent`, `CachePutEvent`, `CacheEvictEvent`, and `CacheClearEvent`. Metrics are exposed through `CacheMetrics`.

## Rate limiting

### `@RateLimit`

```dart
@Service()
class AuthEndpoints {
  @RateLimit(
    {'login'},
    limit: 10,
    window: Duration(minutes: 1),
  )
  Future<LoginResponse> login(String email, String password) async {
    // ...
  }

  @RateLimit(
    {'api'},
    limit: 100,
    window: Duration(minutes: 1),
    keyGenerator: 'apiKeyKeyGenerator',
    condition: const WhenAlways(),
  )
  Future<ApiPage> search(String query, String apiKey) async {
    // ...
  }
}
```

| Attribute | Default | Meaning |
| --- | --- | --- |
| positional set | required | Logical rate-limit storage names. |
| `limit` | required | Maximum number of allowed calls. |
| `window` | required | Time window for the quota. |
| `keyGenerator` | default generator | Produces the per-caller identifier used to count consumption. |
| `rateLimitManager` | default manager | Named manager resolving the storages. |
| `rateLimitResolver` | default resolver | Named resolver that maps the operation to storages. |
| `condition` | `WhenAlways()` | Whether rate limiting applies for this call. |
| `unless` | `WhenNever()` | Additional veto predicate. |

When the quota is exceeded, the interceptor throws `RateLimitExceededException`, which carries the current count, limit, window, reset time, retry-after duration, and zone. In an HTTP API, handle it in your `@RestControllerAdvice` to return `429 Too Many Requests` with a `Retry-After` header:

```dart
@ExceptionHandler([ClassType<RateLimitExceededException>()])
ResponseBody<Map<String, Object>> rateLimited(RateLimitExceededException ex) {
  final headers = HttpHeaders()
    ..set(HttpHeaders.RETRY_AFTER, '${ex.retryAfter.inSeconds}');
  return ResponseBody.of(HttpStatus.TOO_MANY_REQUESTS, {
    'error': 'rate_limited',
    'limit': ex.limit,
    'remaining': ex.remainingCount,
    'retryAfterSeconds': ex.retryAfter.inSeconds,
  }, headers);
}
```

`@RateLimit` is also used by the security module on filter chains through `RateLimitConfig` (capacity, refill rate, refill period).

### Rate-limit configuration

| Property | Purpose |
| --- | --- |
| `jetleaf.rate-limit.timezone` | Timezone for window calculations. |
| `jetleaf.rate-limit.enable.events` | Emit `RateLimitAllowedEvent`, `RateLimitDeniedEvent`, and `RateLimitResetEvent`. |
| `jetleaf.rate-limit.enable.metrics` | Record rate-limit metrics. |

## Customizing storage and keys

Register a `CacheConfigurer` or `RateLimitConfigurer` pod to plug in storage, managers, resolvers, key generators, and error handlers:

```dart
@Component()
class InfrastructureConfigurator extends CacheConfigurer {
  @override
  void configureCacheStorage(CacheStorageRegistry registry) {
    registry.addStorage(RedisCacheStorage());
  }

  @override
  void configureKeyGenerator(KeyGeneratorRegistry registry) {
    registry.addKeyGenerator(TenantAwareKeyGenerator());
  }

  @override
  void configureCacheManager(CacheManagerRegistry registry) {
    registry.addManager(TenantCacheManager());
  }

  @override
  void configureCacheResolver(CacheResolverRegistry registry) {
    registry.addResolver(TenantCacheResolver());
  }

  @override
  void configureErrorHandler(CacheErrorHandlerRegistry registry) {
    // choose logging vs throwing behavior for cache failures
  }
}

@Component()
class LimitConfigurator extends RateLimitConfigurer {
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

Storage contracts:

- `CacheStorage` — `getName()`, `get(key)`, `getAs<T>(key, [type])`, `put(key, [value, ttl])`, `putIfAbsent`, `evict`, and clear/resource access. Built-in `SimpleCacheStorage`/default storage and custom implementations register under their `getName()`.
- `RateLimitStorage` — `getName()`, `tryConsume(identifier, limit, window)`, `recordRequest`, `getRequestCount`, and `getRemainingRequests`. `DefaultRateLimitStorage` and `RateLimitEntry` provide in-process counting; swap in a Redis-backed implementation for multi-instance deployments.

## Caching pitfalls

- **Self-invocation** bypasses interception. Call cached methods through a pod or generated proxy.
- **Null results**: confirm whether your use case caches `null` values before relying on a miss; use `@CachePut` with explicit saves for writes.
- **Clock and timezone**: TTL and rate-limit windows use the configured timezone and wall clock. Keep instances synchronized.
- **Stampede**: very short TTLs on expensive calls can let many requests recompute simultaneously. Use longer TTLs, `@CachePut` on writes, or single-flight in the loader.
- **Sensitive keys**: tenant, user, and permission scope must be part of the key for any authorization-sensitive cached method.

## Next steps

- [Security](./security.md)
- [Scheduling](./scheduling.md)
- [Validation](./validation.md)
