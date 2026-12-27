// test/cache/repository_cache_region_test.dart
//
// Region-level coverage: TTL expiry, per-region counters, entity-type
// normalization and region isolation.

import 'package:jetleaf_data/src/cache/repository_cache.dart';
import 'package:jetleaf_data/src/cache/repository_cache_manager.dart';
import 'package:test/test.dart';

/// An identity object whose string form matches an entity type name.
final class _EntityToken {
  @override
  String toString() => 'User';
}

void main() {
  group('DefaultRepositoryCache TTL', () {
    test('expires entries after the configured lifetime', () {
      var now = DateTime.utc(2024, 1, 1);
      final cache = DefaultRepositoryCache(
        ttl: const Duration(seconds: 10),
        clock: () => now,
      );

      cache.put('a', 1);
      expect(cache.get('a'), 1);

      now = now.add(const Duration(seconds: 9));
      expect(cache.contains('a'), isTrue);

      now = now.add(const Duration(seconds: 1));
      expect(cache.contains('a'), isFalse);
      expect(cache.get('a'), isNull);
      expect(cache.getSize(), 0);
      expect(cache.getEvictions(), 1);
    });

    test('a new put restarts the lifetime', () {
      var now = DateTime.utc(2024, 1, 1);
      final cache = DefaultRepositoryCache(
        ttl: const Duration(seconds: 10),
        clock: () => now,
      );

      cache.put('a', 1);
      now = now.add(const Duration(seconds: 8));
      cache.put('a', 2);
      now = now.add(const Duration(seconds: 5));

      expect(cache.get('a'), 2);
    });

    test('a non-positive TTL disables expiry', () {
      final cache = DefaultRepositoryCache(ttl: Duration.zero);
      expect(cache.getTtl(), isNull);
    });

    test('getSize sweeps expired entries', () {
      var now = DateTime.utc(2024, 1, 1);
      final cache = DefaultRepositoryCache(
        ttl: const Duration(seconds: 1),
        clock: () => now,
      );

      cache.put('a', 1);
      cache.put('b', 2);
      now = now.add(const Duration(seconds: 2));

      expect(cache.getSize(), 0);
      expect(cache.getEvictions(), 2);
    });
  });

  group('DefaultRepositoryCache counters', () {
    test('counts hits, misses, puts and evictions', () {
      final cache = DefaultRepositoryCache();

      cache.put('a', 1);
      cache.get('a');
      cache.get('missing');
      cache.evict('a');
      cache.evict('a');

      expect(cache.getHits(), 1);
      expect(cache.getMisses(), 1);
      expect(cache.getPuts(), 1);
      expect(cache.getEvictions(), 1);
    });

    test('resetStatistics keeps entries', () {
      final cache = DefaultRepositoryCache()..put('a', 1);
      cache.get('a');
      cache.resetStatistics();

      expect(cache.getHits(), 0);
      expect(cache.contains('a'), isTrue);
    });

    test('LRU pressure counts as an eviction', () {
      final cache = DefaultRepositoryCache(maxEntries: 1);
      cache.put('a', 1);
      cache.put('b', 2);

      expect(cache.getEvictions(), 1);
      expect(cache.contains('a'), isFalse);
    });
  });

  group('DefaultRepositoryCacheManager regions', () {
    test('normalizes an entity token and its string form to one region', () {
      final manager = DefaultRepositoryCacheManager();
      final token = _EntityToken();

      manager.put(token, 1, 'q', 'v');

      expect(manager.get('User', 1, 'q'), 'v');
      expect(manager.getRegionName(token), 'User');
      expect(manager.getRegionNames(), ['User']);
    });

    test('isolates entries by entity type even with the same id and query', () {
      final manager = DefaultRepositoryCacheManager();

      manager.put('User', 1, 'q', 'user');
      manager.put('Order', 1, 'q', 'order');

      expect(manager.get('User', 1, 'q'), 'user');
      expect(manager.get('Order', 1, 'q'), 'order');
      expect(manager.getRegion('User').getSize(), 1);
      expect(manager.getRegion('Order').getSize(), 1);
    });

    test('reports per-region counters', () {
      final manager = DefaultRepositoryCacheManager();

      manager.put('User', 1, 'q', 'v');
      manager.get('User', 1, 'q');
      manager.get('User', 2, 'q');

      final stats = manager.getRegionStatistics('User');
      expect(stats.getHits(), 1);
      expect(stats.getMisses(), 1);
      expect(stats.getPuts(), 1);
      expect(stats.getEvictions(), 0);
    });

    test('applies the region TTL through the manager', () {
      var now = DateTime.utc(2024, 1, 1);
      final manager = DefaultRepositoryCacheManager(
        ttlPerRegion: const Duration(seconds: 5),
        clock: () => now,
      );

      manager.put('User', 1, 'q', 'v');
      now = now.add(const Duration(seconds: 5));

      expect(manager.get('User', 1, 'q'), isNull);
    });

    test('onInsert and onDelete follow their policies', () {
      final manager = DefaultRepositoryCacheManager(evictionPolicy: CacheEvictionPolicy.onInsert);
      manager.put('User', 1, 'q', 'v');
      manager.onDelete('User', 1);
      expect(manager.contains('User', 1, 'q'), isTrue, reason: 'delete is ignored by onInsert');

      manager.onInsert('User', 1);
      expect(manager.contains('User', 1, 'q'), isFalse);

      final deleteOnly = DefaultRepositoryCacheManager(evictionPolicy: CacheEvictionPolicy.onDelete);
      deleteOnly.put('User', 1, 'q', 'v');
      deleteOnly.onInsert('User', 1);
      expect(deleteOnly.contains('User', 1, 'q'), isTrue);
      deleteOnly.onDelete('User', 1);
      expect(deleteOnly.contains('User', 1, 'q'), isFalse);
    });

    test('shared access from interleaved async flows stays consistent', () async {
      final cache = DefaultRepositoryCache(maxEntries: 50);

      await Future.wait([
        for (var index = 0; index < 100; index++)
          Future<void>(() {
            cache.put(index, index);
            cache.get(index);
          }),
      ]);

      expect(cache.getSize(), lessThanOrEqualTo(50));
      expect(cache.getPuts(), 100);
    });
  });
}
