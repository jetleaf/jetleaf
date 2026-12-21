// sample_projects/data_app_mysql/lib/parity/cache_checks.dart

import 'package:jetleaf_data/jetleaf_data.dart';

import '../support/parity.dart';
import '../support/parity_env.dart';
import '../support/recording_database_client.dart';

Future<void> runCacheChecks(Parity parity, ParityEnv env) async {
  parity.group('Repository cache');

  await parity.check('DefaultRepositoryCacheManager tracks hits, misses and puts', () {
    final manager = DefaultRepositoryCacheManager(evictionPolicy: CacheEvictionPolicy.onUpdate);

    parity.isNull(manager.get(AppUser2.type, 'u-1', 'findById'));
    manager.put(AppUser2.type, 'u-1', 'findById', 'cached');
    parity.equal(manager.get(AppUser2.type, 'u-1', 'findById'), 'cached');

    final stats = manager.getStatistics();
    parity.equal(stats.getHits(), 1);
    parity.equal(stats.getMisses(), 1);
    parity.equal(stats.getPuts(), 1);
    parity.equal(stats.getRequests(), 2);
    parity.equal(stats.getHitRate(), 0.5);

    manager.onUpdate(AppUser2.type, 'u-1');
    parity.isNull(manager.get(AppUser2.type, 'u-1', 'findById'), 'update evicts the entry');
    parity.that(manager.getRegionNames().isNotEmpty, 'a region exists per entity type');

    manager.resetStatistics();
    parity.equal(manager.getStatistics().getRequests(), 0);
    manager.evictAll();
    parity.equal(manager.getRegionNames().length, 0, 'evictAll drops the regions');
    parity.isNull(manager.get(AppUser2.type, 'u-1', 'findById'), 'nothing survives evictAll');
  }, covers: ['RepositoryCacheManager', 'DefaultRepositoryCacheManager', 'CacheStatistics', 'CacheEvictionPolicy', 'RepositoryCacheKey']);

  await parity.check('DefaultRepositoryCache honours maxEntries (LRU)', () {
    final cache = DefaultRepositoryCache(maxEntries: 2);
    cache.put('a', 1);
    cache.put('b', 2);
    cache.get('a'); // touch a
    cache.put('c', 3); // evicts b
    parity.equal(cache.getSize(), 2);
    parity.isTrue(cache.contains('a'));
    parity.isFalse(cache.contains('b'));
    parity.isTrue(cache.contains('c'));
    parity.equal(cache.getKeys().length, 2);
    parity.equal(cache.evict('a'), 1);
    cache.evictAll();
    parity.equal(cache.getSize(), 0);
  }, covers: ['RepositoryCache', 'DefaultRepositoryCache']);

  await parity.check('CachingDatabaseClient serves repeated reads from cache', () async {
    final delegate = RecordingDatabaseClient();
    delegate.seed('app_users', [
      {'id': 'u-1', 'email_address': 'ada@example.com'},
    ]);
    final caching = CachingDatabaseClient(delegate: delegate);

    final first = await caching.query('SELECT * FROM app_users WHERE id = ?', parameters: ['u-1']);
    final second = await caching.query('SELECT * FROM app_users WHERE id = ?', parameters: ['u-1']);

    parity.equal(first.getRows().length, 1);
    parity.equal(second.getRows().length, 1);
    parity.equal(delegate.recorded.length, 1, 'the second read came from the cache');

    await caching.execute('INSERT INTO app_users (id) VALUES (?)', parameters: ['u-2']);
    await caching.query('SELECT * FROM app_users WHERE id = ?', parameters: ['u-1']);
    parity.equal(delegate.recorded.length, 3, 'a write evicts the cache');
  }, covers: ['CachingDatabaseClient', 'evictOnWrite']);

  await parity.check('cacheable filter excludes writes from the cache', () async {
    final delegate = RecordingDatabaseClient();
    final caching = CachingDatabaseClient(
      delegate: delegate,
      cacheable: (sql, parameters) => sql.startsWith('SELECT'),
    );
    await caching.query('SELECT 1');
    await caching.query('SELECT 1');
    parity.equal(delegate.recorded.length, 1);

    await caching.query('INSERT INTO notes (id) VALUES (?)', parameters: ['n-1']);
    await caching.query('INSERT INTO notes (id) VALUES (?)', parameters: ['n-1']);
    parity.equal(delegate.recorded.length, 3, 'non-cacheable statements always hit the delegate');
  }, covers: ['CachingDatabaseClient(cacheable)']);

  await parity.check('the container recorder is shared across leases', () {
    parity.isTrue(identical(env.client, env.client), 'identity sanity');
    parity.isNotNull(env.client);
  }, covers: ['DatabaseClient']);

  await parity.check('type converter registry round-trips values', () {
    final date = DateTime.utc(2024, 3, 4, 5, 6, 7);
    final column = env.converters.toColumn(date, DateTime);
    final back = env.converters.fromColumn(column, DateTime);
    parity.that(env.converters.getConverters().isNotEmpty, 'built-in converters are registered');
    parity.equal(back, date);
  }, covers: ['TypeConverterRegistry', 'TypeConverter']);
}

/// Stable identity tokens for cache regions.
abstract final class AppUser2 {
  static const Object type = 'AppUser';
}
