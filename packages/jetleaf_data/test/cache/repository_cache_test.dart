// test/cache/repository_cache_test.dart
//
// Unit coverage for the repository cache contracts, the in-memory cache, the
// cache manager and the caching database client. Uses the recording fake
// driver; no registry is loaded.

import 'package:jetleaf_data/src/cache/caching_database_client.dart';
import 'package:jetleaf_data/src/cache/repository_cache.dart';
import 'package:jetleaf_data/src/cache/repository_cache_manager.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

void main() {
  group('DefaultRepositoryCache', () {
    test('put/get/contains/evict/evictAll', () {
      final cache = DefaultRepositoryCache();

      expect(cache.contains('a'), isFalse);
      expect(cache.get('a'), isNull);

      cache.put('a', 1);
      expect(cache.contains('a'), isTrue);
      expect(cache.get('a'), 1);
      expect(cache.getSize(), 1);

      expect(cache.evict('a'), 1);
      expect(cache.contains('a'), isFalse);
      expect(cache.evict('a'), isNull);

      cache.put('b', 2);
      cache.put('c', 3);
      cache.evictAll();
      expect(cache.getSize(), 0);
    });

    test('distinguishes an absent key from a null value', () {
      final cache = DefaultRepositoryCache();
      cache.put('null', null);

      expect(cache.contains('null'), isTrue);
      expect(cache.get('null'), isNull);
      expect(cache.contains('missing'), isFalse);
    });

    test('bounded cache evicts the least recently used entry', () {
      final cache = DefaultRepositoryCache(maxEntries: 2);

      cache.put('a', 1);
      cache.put('b', 2);
      cache.get('a'); // refresh a
      cache.put('c', 3); // evicts b

      expect(cache.contains('a'), isTrue);
      expect(cache.contains('b'), isFalse);
      expect(cache.contains('c'), isTrue);
      expect(cache.getSize(), 2);
    });

    test('a non-positive maximum leaves the cache unbounded', () {
      final cache = DefaultRepositoryCache(maxEntries: 0);
      expect(cache.getMaxEntries(), isNull);

      for (var i = 0; i < 10; i++) {
        cache.put(i, i);
      }
      expect(cache.getSize(), 10);
    });

    test('getKeys returns a detached snapshot', () {
      final cache = DefaultRepositoryCache()..put('a', 1);
      final keys = cache.getKeys();
      cache.put('b', 2);

      expect(keys, ['a']);
      expect(cache.getKeys(), ['a', 'b']);
    });
  });

  group('CacheEvictionPolicy', () {
    test('targeted policies only react to their mutation', () {
      expect(CacheEvictionPolicy.onInsert.shouldEvictOnInsert(), isTrue);
      expect(CacheEvictionPolicy.onInsert.shouldEvictOnUpdate(), isFalse);
      expect(CacheEvictionPolicy.onInsert.shouldEvictOnDelete(), isFalse);

      expect(CacheEvictionPolicy.onUpdate.shouldEvictOnInsert(), isFalse);
      expect(CacheEvictionPolicy.onUpdate.shouldEvictOnUpdate(), isTrue);

      expect(CacheEvictionPolicy.onDelete.shouldEvictOnDelete(), isTrue);
      expect(CacheEvictionPolicy.onDelete.shouldEvictOnInsert(), isFalse);
    });

    test('always reacts to every mutation', () {
      for (final policy in [CacheEvictionPolicy.always]) {
        expect(policy.shouldEvictOnInsert(), isTrue);
        expect(policy.shouldEvictOnUpdate(), isTrue);
        expect(policy.shouldEvictOnDelete(), isTrue);
      }
    });
  });

  group('RepositoryCacheKey', () {
    test('is equal only when all components match', () {
      expect(
        const RepositoryCacheKey('User', 1, 'findById'),
        const RepositoryCacheKey('User', 1, 'findById'),
      );
      expect(
        const RepositoryCacheKey('User', 1, 'findById'),
        isNot(const RepositoryCacheKey('User', 2, 'findById')),
      );
      expect(
        const RepositoryCacheKey('User', 1, 'findById'),
        isNot(const RepositoryCacheKey('Order', 1, 'findById')),
      );
    });

    test('exposes its components', () {
      const key = RepositoryCacheKey('User', 7, 'byEmail');
      expect(key.getEntityType(), 'User');
      expect(key.getId(), 7);
      expect(key.getQueryKey(), 'byEmail');
    });
  });

  group('CacheStatistics', () {
    test('derives requests and hit rate', () {
      const stats = CacheStatistics(hits: 3, misses: 1, puts: 4, evictions: 2);

      expect(stats.getRequests(), 4);
      expect(stats.getHitRate(), closeTo(0.75, 1e-9));
      expect(stats.getPuts(), 4);
      expect(stats.getEvictions(), 2);
    });

    test('hit rate is zero without requests', () {
      expect(const CacheStatistics().getHitRate(), 0.0);
    });
  });

  group('DefaultRepositoryCacheManager', () {
    test('tracks hits and misses', () {
      final manager = DefaultRepositoryCacheManager();

      manager.put('User', 1, 'byId', 'alice');
      expect(manager.get('User', 1, 'byId'), 'alice');
      expect(manager.get('User', 1, 'other'), isNull);

      final stats = manager.getStatistics();
      expect(stats.getHits(), 1);
      expect(stats.getMisses(), 1);
      expect(stats.getPuts(), 1);
      expect(stats.getHitRate(), 0.5);

      manager.resetStatistics();
      expect(manager.getStatistics().getRequests(), 0);
    });

    test('creates one region per entity type', () {
      final manager = DefaultRepositoryCacheManager();

      final userRegion = manager.getRegion('User');
      final orderRegion = manager.getRegion('Order');

      expect(manager.getRegion('User'), same(userRegion));
      expect(orderRegion, isNot(same(userRegion)));
      expect(manager.getRegionNames().length, 2);
    });

    test('evictEntity removes every query entry for one id', () {
      final manager = DefaultRepositoryCacheManager();

      manager.put('User', 1, 'byId', 'a');
      manager.put('User', 1, 'byEmail', 'b');
      manager.put('User', 2, 'byId', 'c');

      manager.evictEntity('User', 1);

      expect(manager.contains('User', 1, 'byId'), isFalse);
      expect(manager.contains('User', 1, 'byEmail'), isFalse);
      expect(manager.contains('User', 2, 'byId'), isTrue);
      expect(manager.getStatistics().getEvictions(), 2);
    });

    test('evictRegion and evictAll discard entries', () {
      final manager = DefaultRepositoryCacheManager();

      manager.put('User', 1, 'q', 1);
      manager.put('Order', 1, 'q', 2);

      manager.evictRegion('User');
      expect(manager.getRegionNames(), ['Order']);

      manager.evictAll();
      expect(manager.getRegionNames(), isEmpty);
      expect(manager.getStatistics().getEvictions(), 2);
    });

    test('evict removes a single entry and counts it', () {
      final manager = DefaultRepositoryCacheManager();
      manager.put('User', 1, 'q', 'v');

      expect(manager.evict('User', 1, 'q'), 'v');
      expect(manager.evict('User', 1, 'q'), isNull);
      expect(manager.getStatistics().getEvictions(), 1);
    });

    test('eviction policy controls mutation invalidation', () {
      final manager = DefaultRepositoryCacheManager(evictionPolicy: CacheEvictionPolicy.onUpdate);

      manager.put('User', 1, 'q', 'v');
      manager.onInsert('User', 1);
      expect(manager.contains('User', 1, 'q'), isTrue);

      manager.onUpdate('User', 1);
      expect(manager.contains('User', 1, 'q'), isFalse);
    });

    test('always policy evicts on insert', () {
      final manager = DefaultRepositoryCacheManager(evictionPolicy: CacheEvictionPolicy.always);
      manager.put('User', 1, 'q', 'v');

      manager.onInsert('User', 1);

      expect(manager.contains('User', 1, 'q'), isFalse);
      expect(manager.getEvictionPolicy(), CacheEvictionPolicy.always);
    });
  });

  group('CachingDatabaseClient', () {
    test('caches query results by statement and parameters', () async {
      final delegate = FakeDatabaseClient(defaultRows: [{'id': 1}]);
      final client = CachingDatabaseClient(delegate: delegate);

      final first = await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
      final second = await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
      await client.query('SELECT * FROM users WHERE id = ?', parameters: [2]);

      expect(identical(first, second), isTrue);
      expect(delegate.recorded.length, 2);
    });

    test('never caches execute and clears reads after a write', () async {
      final delegate = FakeDatabaseClient(defaultRows: [{'id': 1}]);
      final client = CachingDatabaseClient(delegate: delegate);

      await client.query('SELECT 1');
      await client.query('SELECT 1');
      expect(delegate.recorded.length, 1);

      await client.execute('UPDATE users SET name = ?', parameters: ['x']);
      await client.execute('UPDATE users SET name = ?', parameters: ['x']);
      expect(delegate.recorded.length, 3);

      await client.query('SELECT 1');
      expect(delegate.recorded.length, 4);
    });

    test('keeps cached reads when eviction on write is disabled', () async {
      final delegate = FakeDatabaseClient(defaultRows: [{'id': 1}]);
      final client = CachingDatabaseClient(delegate: delegate, evictOnWrite: false);

      await client.query('SELECT 1');
      await client.execute('UPDATE users SET name = ?', parameters: ['x']);
      await client.query('SELECT 1');

      expect(delegate.recorded.length, 2);
    });

    test('honors the cacheable predicate', () async {
      final delegate = FakeDatabaseClient(defaultRows: [{'id': 1}]);
      final client = CachingDatabaseClient(
        delegate: delegate,
        cacheable: (sql, parameters) => sql.trimLeft().toUpperCase().startsWith('SELECT'),
      );

      await client.query('INSERT INTO users (id) VALUES (?) RETURNING id', parameters: [1]);
      await client.query('INSERT INTO users (id) VALUES (?) RETURNING id', parameters: [1]);
      expect(delegate.recorded.length, 2);

      await client.query('SELECT 1');
      await client.query('SELECT 1');
      expect(delegate.recorded.length, 3);
    });

    test('caches document reads but not document writes', () async {
      final delegate = FakeDatabaseClient()
        ..collections['users'] = [
          {'_id': '1', 'name': 'Alice'},
        ];
      final client = CachingDatabaseClient(delegate: delegate);

      final first = await client.findDocuments('users', {'name': 'Alice'});
      final second = await client.findDocuments('users', {'name': 'Alice'});
      expect(identical(first, second), isTrue);
      expect(delegate.recorded.length, 1);

      await client.countDocuments('users', {'name': 'Alice'});
      await client.countDocuments('users', {'name': 'Alice'});
      expect(delegate.recorded.length, 2);

      await client.updateDocuments('users', {'name': 'Alice'}, {r'$set': {'name': 'Alicia'}});
      await client.findDocuments('users', {'name': 'Alice'});
      expect(delegate.recorded.length, 4);
    });

    test('delegates transactions, capabilities and close', () async {
      final delegate = FakeDatabaseClient();
      final client = CachingDatabaseClient(delegate: delegate);

      expect(client.supportsSql(), isTrue);
      expect(client.supportsDocuments(), isTrue);
      expect(client.getDelegate(), same(delegate));
      expect(client.shouldEvictOnWrite(), isTrue);

      await client.beginTransaction();
      await client.commitTransaction();
      await client.rollbackTransaction();
      await client.close();

      expect(delegate.transactionBeginCount, 1);
      expect(delegate.transactionCommitCount, 1);
      expect(delegate.transactionRollbackCount, 1);
      expect(delegate.closeCount, 1);
    });
  });
}
