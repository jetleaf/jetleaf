---
title: Caching
description: "Declarative method caching with @Cacheable, @CachePut and @CacheEvict, key generation, TTL, storage and eviction."
---

# Caching

Caching skips work that has already been done. In Jetleaf it is applied to pod methods: the first call runs the method and stores the result, and later calls with the same key return the stored value until it expires or is evicted.

The hard part is not storing the value. It is deciding the key and knowing when the value becomes wrong.

## Enable it

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_resource: ^2.1.2
```

```dart title="lib/app.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';

@EnableResource()
@JetleafApplicationStarter()
class Application {}
```

`@EnableResource()` activates the resource auto-configuration, which registers the cache managers, resolvers, storage and interceptors. The annotations do nothing without it. Run `jl build` after changing them, because the interception is generated.

## `@Cacheable`

```dart title="lib/product_catalog.dart"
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
| `ttl` | Cache default | Time-to-live for this entry. |
| `keyGenerator` | `SimpleKeyGenerator` | Named generator producing the key from the invocation. |
| `cacheManager` | Default manager | Named manager resolving the cache names. |
| `cacheResolver` | Default resolver | Named resolver mapping the operation to storage. |
| `condition` | `WhenAlways()` | Whether caching applies to this call. |
| `unless` | `WhenNever()` | Veto based on the result. |

## `@CachePut`

```dart title="lib/product_catalog.dart"
@CachePut({'products'}, ttl: Duration(minutes: 10))
Future<Product> save(Product product) async => _products.save(product);
```

The method always runs and its result replaces the cached entry. Use it on writes so a following read sees the new value without a separate eviction.

## `@CacheEvict`

```dart title="lib/product_catalog.dart"
@CacheEvict({'product-lists'}, allEntries: true)
Future<Product> update(Product product) async => _products.save(product);

@CacheEvict({'products'}, beforeInvocation: true)
Future<void> delete(String id) async => _products.deleteById(id);
```

| Attribute | Default | Meaning |
| --- | --- | --- |
| `allEntries` | `false` | Clear the whole named cache instead of one key. |
| `beforeInvocation` | `false` | Evict before the method runs, even if it throws. |

## Keys

`SimpleKeyGenerator` derives the key from the method arguments. That is wrong whenever the result depends on something else: the current user, the tenant, or an authorization scope.

Implement `KeyGenerator.generate(target, method, argument)` and select it by name, or register it globally in the key generator registry. Never cache authorization-sensitive data under a key that omits the user or tenant.

## Invalidation strategy

- Evict collection caches with `allEntries: true` after any write to the collection.
- Evict per key when the key is computable from the arguments.
- Keep TTL short for fast-changing data. Use eviction for correctness and TTL only to bound staleness.
- Watch for a stampede: a very short TTL on an expensive call lets many requests recompute at once. Use a longer TTL, `@CachePut` on writes, or single-flight in the loader.

## Configuration and events

| Property | Purpose |
| --- | --- |
| `jetleaf.cache.ttl` | Default entry TTL. |
| `jetleaf.cache.timezone` | Timezone for expiry calculations. |
| `jetleaf.cache.eviction-policy` | Eviction policy for bounded caches. |
| `jetleaf.cache.maxEntries` | Maximum entries per cache. |
| `jetleaf.cache.enable.events` | Emit hit, miss, put, evict and clear events. |
| `jetleaf.cache.enable.metrics` | Record cache metrics. |
| `jetleaf.cache.enable.auto-creation` | Create missing storage on demand. |
| `jetleaf.cache.enable.fail-on-missing` | Fail when a configured cache is missing. |

Events include `CacheHitEvent`, `CacheMissEvent`, `CachePutEvent`, `CacheEvictEvent`, `CacheClearEvent` and `CacheExpireEvent`. Metrics are exposed through `CacheMetrics`.

## Custom storage and managers

Extend `CacheConfigurer` to register storage, key generators, managers, resolvers and an error handler:

```dart title="lib/cache_config.dart"
@Component()
class CacheConfig extends CacheConfigurer {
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
}
```

A `CacheStorage` exposes `getName()`, `getResource()`, `get(key)`, `getAs<T>(key, [type])`, `put(key, [value, ttl])`, `putIfAbsent`, `evict`, `clear`, `invalidate` and resource access. The default storage is in-process. For more than one instance, back it with a shared store such as Redis.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| The method runs every time | No `@EnableResource()`, or a stale build | Enable it and run `jl build` |
| Stale data after a write | No eviction or put | Add `@CacheEvict` or `@CachePut` |
| One user sees another user's data | The key omits user or tenant | Include it in the key |
| Many recomputes at once | Stampede after expiry | Longer TTL or single-flight |
| Entries never expire | TTL not set and no eviction | Set `ttl` or an eviction policy |
| A cached method is bypassed | Self-invocation | Call it through another pod |
| The cache grows without bound | No `maxEntries` | Bound it and set a policy |

For quotas per caller, see [Rate limiting](./rate-limiting.md). For the interception rules, see the [proxy generation guide](/guides/guide/proxy-generation).
