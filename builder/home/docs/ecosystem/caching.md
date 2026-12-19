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
  jetleaf_resource: ^2.1.0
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
class ProductCatalog with Interceptable {
  final ProductRepository _products;

  ProductCatalog(this._products);

  @Cacheable({'products'})
  Future<Product?> findById(String id) async {
    return when(() => _products.findById(id));
  }

  @Cacheable({'product-lists'})
  Future<List<Product>> featured() async {
    return when(() => _products.featured());
  }
}
```

The `Interceptable` mixin and the `when(...)` wrapper are required. Without them the annotation is never seen and the method runs normally.

| Attribute | Default | Meaning |
| --- | --- | --- |
| positional set | required | Logical cache names the result is stored in. |
| `ttl` | Cache default | Time-to-live for this entry. `@Cacheable` currently ignores it; only `@CachePut` passes it to storage. |
| `keyGenerator` | `CompositeKeyGenerator` | Named generator producing the key from the invocation. The simple generator is its fallback. |
| `cacheManager` | Default manager | Named manager. When set, the operation uses **every** cache in that manager, not only the names on the annotation. |
| `cacheResolver` | Default resolver | Named resolver mapping the operation to storage. It wins over `cacheManager`. |
| `condition` | `WhenAlways()` | Whether caching applies to this call. |
| `unless` | `WhenNever()` | Veto based on the result. |

Conditions compose: `WhenAll`, `WhenAny`, `WhenNot`, `WhenNone`, and `WhenEnv` for environment-backed checks. A cache name of the form `#param_<name>` is resolved from the `String` method argument `<name>`.

## `@CachePut`

```dart title="lib/product_catalog.dart"
@CachePut({'products'}, ttl: Duration(minutes: 10))
Future<Product> save(Product product) async {
  return when(() => _products.save(product));
}
```

The method always runs and its result replaces the cached entry. Use it on writes so a following read sees the new value without a separate eviction.

## `@CacheEvict`

```dart title="lib/product_catalog.dart"
@CacheEvict({'product-lists'}, allEntries: true)
Future<Product> update(Product product) async {
  return when(() => _products.save(product));
}

@CacheEvict({'products'}, beforeInvocation: true)
Future<void> delete(String id) async {
  return when(() => _products.deleteById(id));
}
```

| Attribute | Default | Meaning |
| --- | --- | --- |
| `allEntries` | `false` | Clear the whole named cache instead of one key. |
| `beforeInvocation` | `false` | Evict before the method runs, even if it throws. |

`@CacheEvict` also accepts `condition`, `unless`, `keyGenerator`, `cacheManager` and `cacheResolver`.

## Keys

The default `KeyGenerator` is `CompositeKeyGenerator`, which delegates to the registered generators and falls back to `SimpleKeyGenerator`. The simple rules are:

- No arguments: `SimpleKey.EMPTY`.
- One argument: that value itself.
- Several arguments: a `SimpleKey` over all of them.

The method identity is not part of the key, so two methods with the same arguments share an entry if they use the same cache name. That is wrong whenever the result depends on something else: the current user, the tenant, or an authorization scope.

Implement `KeyGenerator.generate(target, method, argument)` (and `ConditionalKeyGenerator.canGenerate` if a generator should decline) and select it by name, or register it globally in the key generator registry. Never cache authorization-sensitive data under a key that omits the user or tenant.

## How interception works

For an annotated call, the interceptor runs:

1. `@CacheEvict(beforeInvocation: true)` operations.
2. `@Cacheable` lookup; on a hit it returns the value without calling the method.
3. The method itself.
4. `@CachePut`.
5. `@Cacheable` on a miss stores the result.
6. `@CacheEvict` operations after the call.

`condition` is evaluated before the call, and `unless` also after it, so `#result` only works in the post-invocation evaluation.

## Result and storage semantics

- `null` results are not cached, and a stored `null` is treated as a miss.
- Expiry is lazy: an entry is checked on `get`, `put` and `invalidate`; there is no background sweeper.
- At `maxEntries` with no eviction policy, `put` throws `CacheCapacityExceededException`.
- With several caches, lookup tries each in order and the first hit wins; errors are isolated per cache through the `CacheErrorHandler`.
- The default storage is process-local. Multiple instances need shared storage.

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
| `jetleaf.cache.enable.events` | Emit hit, miss, put, evict, clear and expire events. |
| `jetleaf.cache.enable.metrics` | Record cache metrics. |
| `jetleaf.cache.error-handler` | `log` (default) to log storage errors, or `throw` to propagate them. |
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

  @override
  void configureErrorHandler(CacheErrorHandlerRegistry registry) {
    registry.setErrorHandler(LoggableCacheErrorHandler());
  }

  @override
  void configure(String name, ConfigurableCacheStorage storage) {
    storage
      ..setDefaultTtl(const Duration(minutes: 5))
      ..setMaxEntries(1000)
      ..setEvictionPolicy(LruEvictionPolicy());
  }
}
```

A `CacheStorage` exposes `getName()`, `getResource()`, `get(key)`, `getAs<T>(key, [type])`, `put(key, [value, ttl])`, `putIfAbsent`, `evict`, `evictIfPresent`, `clear`, `invalidate` and resource access. `CacheStorageRegistry.addCreator(...)` can create storage on demand.

A `ConfigurableCacheStorage` adds `setEvictionPolicy`, `setDefaultTtl`, `setZoneId` and `setMaxEntries`. Built-in eviction policies are `LruEvictionPolicy`, `LfuEvictionPolicy` and `FifoEvictionPolicy`.

The default storage is in-process. For more than one instance, back it with a shared store such as Redis.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| The method runs every time | No `@EnableResource()`, or a stale build | Enable it and run `jl build` |
| Stale data after a write | No eviction or put | Add `@CacheEvict` or `@CachePut` |
| One user sees another user's data | The key omits user or tenant | Include it in the key |
| Many recomputes at once | Stampede after expiry | Longer TTL or single-flight |
| Entries never expire | No default TTL and no eviction (a `ttl` on `@Cacheable` is ignored) | Set `jetleaf.cache.ttl`, a storage default, or an eviction policy |
| A cached method is bypassed | Self-invocation | Call it through another pod |
| The cache grows without bound | No `maxEntries` | Bound it and set a policy |

For quotas per caller, see [Rate limiting](./rate-limiting.md). For the interception rules, see the [proxy generation guide](/guides/guide/proxy-generation).
