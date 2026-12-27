// test/cache/repository_cache_transaction_test.dart
//
// Transaction-awareness coverage for the repository cache manager. It runs
// real TransactionTemplate boundaries over a fake pooled connection so the
// cache observes the same commit/rollback lifecycle as a repository.

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

final class _TxClient extends FakeDatabaseClient {
  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async {}

  @override
  Future<void> rollbackToSavepoint(String name) async {}

  @override
  Future<void> releaseSavepoint(String name) async {}
}

final class _FakeConnectionFactory implements ConnectionFactory {
  @override
  Future<PooledConnection> getConnection() async => PooledConnection(_TxClient());

  @override
  Future<void> close() async {}

  @override
  int? getMaxConnections() => 10;
}

void main() {
  late DefaultRepositoryCacheManager cache;
  late TransactionTemplate template;

  setUp(() {
    cache = DefaultRepositoryCacheManager(
      evictionPolicy: CacheEvictionPolicy.always,
    );
    template = TransactionTemplate(DataSourceTransactionManager(_FakeConnectionFactory()));
  });

  RepositoryCacheKey key(int id, [String query = 'q']) => RepositoryCacheKey('User', id, query);

  group('DefaultRepositoryCacheManager transactions', () {
    test('buffers puts until commit and serves them inside the transaction', () async {
      await template.execute((status) async {
        cache.put('User', 1, 'q', 'v');

        expect(cache.get('User', 1, 'q'), 'v', reason: 'read-your-writes inside the transaction');
        expect(cache.getRegion('User').contains(key(1)), isFalse, reason: 'not published before commit');
      });

      expect(cache.get('User', 1, 'q'), 'v');
      expect(cache.getRegion('User').contains(key(1)), isTrue);
      expect(cache.getStatistics().getPuts(), 1);
    });

    test('discards puts on rollback', () async {
      await expectLater(
        template.execute((status) async {
          cache.put('User', 1, 'q', 'v');
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );

      expect(cache.get('User', 1, 'q'), isNull);
      expect(cache.getRegion('User').contains(key(1)), isFalse);
      expect(cache.getStatistics().getPuts(), 0);
    });

    test('defers evictions until commit but hides stale entries immediately', () async {
      cache.put('User', 1, 'q', 'old');

      await template.execute((status) async {
        cache.onUpdate('User', 1);

        expect(cache.get('User', 1, 'q'), isNull, reason: 'pending eviction must read as a miss');
        expect(cache.getRegion('User').contains(key(1)), isTrue, reason: 'shared entry survives until commit');
      });

      expect(cache.get('User', 1, 'q'), isNull);
      expect(cache.getRegion('User').contains(key(1)), isFalse);
      expect(cache.getStatistics().getEvictions(), 1);
    });

    test('discards deferred evictions on rollback', () async {
      cache.put('User', 1, 'q', 'old');

      await expectLater(
        template.execute((status) async {
          cache.onUpdate('User', 1);
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );

      expect(cache.get('User', 1, 'q'), 'old');
      expect(cache.getRegion('User').contains(key(1)), isTrue);
      expect(cache.getStatistics().getEvictions(), 0);
    });

    test('keeps regions isolated when a region is invalidated', () async {
      await template.execute((status) async {
        cache.put('User', 1, 'q', 'user');
        cache.put('Order', 1, 'q', 'order');
        cache.evictRegion('User');

        expect(cache.get('User', 1, 'q'), isNull);
        expect(cache.get('Order', 1, 'q'), 'order');
      });

      expect(cache.getRegion('User').getSize(), 0);
      expect(cache.getRegion('Order').getSize(), 1);
    });
  });

  group('transactionAware: false', () {
    test('applies puts and evictions immediately', () async {
      final plain = DefaultRepositoryCacheManager(transactionAware: false);
      final plainTemplate = TransactionTemplate(DataSourceTransactionManager(_FakeConnectionFactory()));

      await plainTemplate.execute((status) async {
        plain.put('User', 1, 'q', 'v');
        expect(plain.getRegion('User').contains(key(1)), isTrue, reason: 'published immediately');

        plain.onUpdate('User', 1);
        expect(plain.getRegion('User').contains(key(1)), isFalse, reason: 'evicted immediately');
      });
    });
  });
}
