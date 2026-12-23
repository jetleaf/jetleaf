---
title: Caching
description: "Cache repository reads with RepositoryCache, RepositoryCacheManager and CachingDatabaseClient."
---

# Caching

The data layer has two independent caches:

- the **persistence context**, a first-level cache for one unit of work (see
  [Persistence and unit of work](./persistence.md));
- the **repository cache**, a cross-request cache of query results and entities.

This page covers the repository cache. It is opt-in: nothing is cached unless
you configure a cache, and a stale entry is your responsibility to evict.

## The two cache layers

| Layer | Scope | Key | Configured by |
| --- | --- | --- | --- |
| Persistence context | One unit of work | Entity identity | `UnitOfWork` / `PersistenceContextHolder` |
| Repository cache manager | Application-wide | `(entityType, id, queryKey)` | Pod or direct construction |
| `CachingDatabaseClient` | Around one client | `(sql, parameters, tables)` or document operation | Pod or direct construction |

You can use the last two independently or together.

## `RepositoryCache`

A cache is a keyed map with optional bounds:

| Member | Purpose |
| --- | --- |
| `get(key)` | Returns the value or `null`. |
| `put(key, value)` | Stores a value. |
| `evict(key)` | Removes and returns one entry. |
| `evictAll()` | Clears the cache. |
| `contains(key)` | Whether the key is present. |
| `getSize()` | Number of entries. |
| `getKeys()` | The stored keys. |

`DefaultRepositoryCache({int? maxEntries, Duration? ttl, DateTime Function()? clock})`
is the default implementation:

- `maxEntries` bounds the cache with LRU eviction.
- `ttl` expires entries; expired entries are purged on access.
- `clock` is injectable for tests.

It tracks `getHits()`, `getMisses()`, `getPuts()` and `getEvictions()`, and
`resetStatistics()` clears the counters.

```dart title="lib/cache.dart"
final cache = DefaultRepositoryCache(
  maxEntries: 500,
  ttl: const Duration(minutes: 5),
);

cache.put('user:1', user);
final cached = cache.get('user:1');
cache.evict('user:1');
```

## `RepositoryCacheManager`

The manager keeps one region per entity type and builds keys from
`(entityType, id, queryKey)`:

```dart title="lib/cache.dart"
final manager = DefaultRepositoryCacheManager(
  evictionPolicy: CacheEvictionPolicy.onUpdate,
  maxEntriesPerRegion: 200,
  ttlPerRegion: const Duration(minutes: 2),
);

manager.put(User, '1', 'findByEmail', user);
final hit = manager.get(User, '1', 'findByEmail');
manager.evictEntity(User, '1');
```

| Member | Purpose |
| --- | --- |
| `getRegion(entityType)` | The region cache for one entity type. |
| `get(entityType, id, queryKey)` / `put(...)` / `contains(...)` / `evict(...)` | Entry operations. |
| `evictEntity(entityType, id)` | Drops every entry for one identity. |
| `evictRegion(entityType)` / `evictAll()` | Drops a region or everything. |
| `getStatistics()` / `getRegionStatistics(entityType)` / `resetStatistics()` | Counters. |
| `getEvictionPolicy()` | The configured policy. |
| `onInsert(...)` / `onUpdate(...)` / `onDelete(...)` | Apply the policy after a write. |

`RepositoryCacheKey` exposes `getEntityType()`, `getId()` and `getQueryKey()`.
Region names come from the entity type: a `Class` contributes its qualified
name, a `Type` is resolved through the runtime registry, and any other object
uses `toString()`. Two distinct objects with the same string form share a
region, so pass stable identities.

### Eviction policy

`CacheEvictionPolicy` decides what a write evicts:

| Value | Evicts on |
| --- | --- |
| `onInsert` | Insert. |
| `onUpdate` | Update. This is the default. |
| `onDelete` | Delete. |
| `always` | Every write. |

Call `onInsert`, `onUpdate` or `onDelete` from the write path; the manager
applies the policy. With the default `onUpdate`, an insert does not evict old
query results, which can leave a cached list without the new row. Use `always`
when every write must invalidate.

### Statistics

`CacheStatistics` exposes:

| Member | Meaning |
| --- | --- |
| `getHits()` / `getMisses()` | Lookups that found or did not find a value. |
| `getPuts()` | Values stored. |
| `getEvictions()` | Entries removed. |
| `getRequests()` | `hits + misses`. |
| `getHitRate()` | `hits / requests`, or `0` when there were no requests. |

## Transaction awareness

The manager is transaction-aware by default (`transactionAware: true`). Entries
written inside a transaction are buffered by `TransactionalCacheSupport` and
published on commit. A rollback discards them, and a rollback to a savepoint
drops only the operations after that savepoint. Reads inside the transaction see
the buffered values, and a key invalidated inside the transaction is treated as
a miss even if the shared cache still holds an old value.

Set `transactionAware: false` only when you accept that uncommitted values may
become visible.

## `CachingDatabaseClient`

The decorator caches at the client level, below repositories:

```dart title="lib/data_config.dart"
@Configuration()
class DataConfig {
  @Pod()
  DatabaseClient databaseClient(DatabaseClient driver) => CachingDatabaseClient(
        delegate: driver,
        cache: DefaultRepositoryCache(maxEntries: 1000),
        evictOnWrite: true,
        cacheable: (sql, parameters) =>
            sql.trimLeft().toUpperCase().startsWith('SELECT'),
      );
}
```

| Constructor option | Default | Meaning |
| --- | --- | --- |
| `delegate` | required | The client to wrap. |
| `cache` | `DefaultRepositoryCache()` | The cache to use. |
| `evictOnWrite` | `true` | Invalidate affected entries after a write. |
| `cacheable` | all reads | Predicate deciding whether a statement may be cached. |
| `transactionAware` | `true` | Defer publication until commit. |

The decorator serves repeated reads from the cache and forwards writes and
transaction control to the delegate. It tracks `getHits()`, `getMisses()`,
`getPuts()`, `getEvictions()` and `getHitRate()`, and `getDelegate()` and
`getCache()` expose its parts.

How it decides what to cache and what to invalidate:

- Read statements are cached by SQL text, parameters and the tables they touch.
- On a write, it infers the affected tables from the statement text and evicts
  entries that read them.
- Document reads are keyed by operation, collection and arguments; a document
  write invalidates the whole collection.
- Cached values are frozen when stored, so a later mutation of the underlying
  object does not silently change the cached value.
- Cursors (`openCursor`, `openDocumentCursor`) bypass the cache: a streamed
  result is consumed once.

## Choosing where to cache

| Layer | Granularity | Good for |
| --- | --- | --- |
| `CachingDatabaseClient` | Statement and parameters | Repeated identical reads across repositories. |
| `RepositoryCacheManager` | Entity identity and query key | Entity-level invalidation on writes. |
| Persistence context | One unit of work | Consistency inside a transaction. |

Do not stack all three without a reason; each layer must be invalidated
correctly or it serves stale data.

## A complete example

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```dart title="lib/article.dart"
@Entity()
@Table(name: 'articles')
class Article {
  @Id()
  @GeneratedValue()
  int? id;

  @Column(name: 'slug', unique: true)
  String slug = '';

  Article();
}

@Repository()
abstract class ArticleRepository extends JetleafRepository<Article, int> {
  Future<Article?> findBySlug(String slug);
}
```

```dart title="lib/article_service.dart"
@Service()
class ArticleService {
  ArticleService(this._articles, this._cache);

  final ArticleRepository _articles;
  final RepositoryCacheManager _cache;

  Future<Article?> bySlug(String slug) async {
    final cached = _cache.get(Article, slug, 'findBySlug');
    if (cached is Article) return cached;

    final article = await _articles.findBySlug(slug);
    if (article != null) _cache.put(Article, slug, 'findBySlug', article);
    return article;
  }

  Future<Article> update(Article article) async {
    final saved = await _articles.save(article);
    _cache.onUpdate(Article, saved.slug);
    return saved;
  }
}
```

```dart title="lib/data_config.dart"
@Configuration()
class DataConfig {
  @Pod()
  RepositoryCacheManager repositoryCacheManager() =>
      DefaultRepositoryCacheManager(evictionPolicy: CacheEvictionPolicy.always);
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/article_service.dart';
import 'package:my_app/data_config.dart';

@JetleafApplicationStarter()
class CacheApplication implements CommandLineRunner {
  CacheApplication(this._service);

  final ArticleService _service;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await _service.bySlug('hello');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    CacheApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

## Caveats

- The cache has no distributed backing. Each application instance keeps its own
  copy.
- `evictOnWrite` relies on parsing the statement text. An unusual statement may
  not be recognized, leaving a stale entry.
- A cached collection is frozen when stored; it is not a live view.
- Caching a mutable entity object returns the same instance to every caller.
  Prefer immutable projections or short TTLs.
- Transaction-aware publication avoids exposing uncommitted values, but a
  rollback only discards entries written in that transaction.
- The default region identity is the type's string form; two types with the same
  simple name in different libraries are distinguished only by qualified name
  where the registry can resolve them.
- There is no automatic eviction on process memory pressure beyond
  `maxEntries` / `maxEntriesPerRegion`.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Stale results after an update | The write did not evict the read | Enable `evictOnWrite`, use `always`, lower the TTL, or evict explicitly |
| A new row is missing from a cached list | Default `onUpdate` policy does not evict on insert | Use `CacheEvictionPolicy.always` |
| Memory grows | No bound or TTL | Set `maxEntries` and `ttl` |
| Two callers mutate one entity | Cached mutable objects | Cache projections or copies |
| Cache misses every time | Keys include an unstable object | Use stable identities such as `Class` or `Type` |
| Entries visible before commit | Non-transaction-aware cache | Keep `transactionAware` enabled |
| Cursor results are stale | Cursors bypass the cache | Expected; invalidate on writes instead |
