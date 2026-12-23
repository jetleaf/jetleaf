// test/cache/caching_database_client_test.dart
//
// Caching database client coverage: table and collection scoped
// invalidation, frozen keys, single-flight loads, statistics, transaction
// buffering and savepoints.

import 'dart:async';

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

import '../support/cursor_recording_client.dart';
import '../support/fake_database_client.dart';

/// A fake whose queries wait for [gate] before delegating.
///
/// Two overlapping reads of the same key should share one delegate call; the
/// gate keeps the first load in flight while the second arrives.
final class _SlowDatabaseClient extends FakeDatabaseClient {
  final Completer<void> gate = Completer<void>();

  _SlowDatabaseClient({super.defaultRows});

  @override
  Future<QueryResult> query(String sql, {List<Object?> parameters = const []}) async {
    await gate.future;
    return super.query(sql, parameters: parameters);
  }
}

/// A fake that supports savepoints so the caching client can exercise them.
final class _SavepointClient extends FakeDatabaseClient {
  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async {}

  @override
  Future<void> rollbackToSavepoint(String name) async {}

  @override
  Future<void> releaseSavepoint(String name) async {}
}

final class _ConnectionFactory implements ConnectionFactory {
  final DatabaseClient client;

  _ConnectionFactory(this.client);

  @override
  Future<PooledConnection> getConnection() async => PooledConnection(client);

  @override
  Future<void> close() async {}

  @override
  int? getMaxConnections() => 10;
}

void main() {
  int selects(FakeDatabaseClient delegate, String fragment) => delegate.recorded
      .where((statement) =>
          statement.sql.toUpperCase().startsWith('SELECT') && statement.sql.contains(fragment))
      .length;

  group('CachingDatabaseClient invalidation', () {
    test('a SQL write invalidates only statements over its table', () async {
      final delegate = FakeDatabaseClient(defaultRows: [
        {'id': 1},
      ]);
      final client = CachingDatabaseClient(delegate: delegate);

      await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
      await client.query('SELECT * FROM orders WHERE id = ?', parameters: [1]);
      await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);

      expect(selects(delegate, 'users'), 1);
      expect(selects(delegate, 'orders'), 1);

      await client.execute('UPDATE users SET name = ?', parameters: ['x']);

      await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
      await client.query('SELECT * FROM orders WHERE id = ?', parameters: [1]);

      expect(selects(delegate, 'users'), 2);
      expect(selects(delegate, 'orders'), 1, reason: 'unrelated table stays cached');
      expect(client.getEvictions(), 1);
    });

    test('a document write invalidates only its collection', () async {
      final delegate = FakeDatabaseClient()
        ..collections['users'] = [
          {'_id': '1', 'name': 'Alice'},
        ]
        ..collections['orders'] = [
          {'_id': '1', 'total': 10},
        ];
      final client = CachingDatabaseClient(delegate: delegate);

      await client.findDocuments('users', const {});
      await client.findDocuments('orders', const {});
      await client.findDocuments('users', const {});

      expect(delegate.recorded.length, 2);

      await client.updateDocuments('users', const {'_id': '1'}, const {
        r'$set': {'name': 'Alicia'},
      });

      await client.findDocuments('users', const {});
      await client.findDocuments('orders', const {});

      expect(delegate.recorded.length, 4);
      expect(
        delegate.recorded.where((statement) => statement.sql == 'find orders').length,
        1,
      );
    });

    test('an unparseable write clears everything', () async {
      final delegate = FakeDatabaseClient(defaultRows: [
        {'id': 1},
      ]);
      final client = CachingDatabaseClient(delegate: delegate);

      await client.query('SELECT 1');
      await client.query('SELECT 1');
      expect(delegate.recorded.length, 1);

      await client.execute('VACUUM');
      await client.query('SELECT 1');

      expect(delegate.recorded.where((statement) => statement.sql == 'SELECT 1').length, 2);
    });
  });

  group('CachingDatabaseClient keys and concurrency', () {
    test('freezes mutable parameters when building the key', () async {
      final delegate = FakeDatabaseClient(defaultRows: [
        {'id': 1},
      ]);
      final client = CachingDatabaseClient(delegate: delegate);
      final parameters = <Object?>[1];

      await client.query('SELECT * FROM users WHERE id = ?', parameters: parameters);
      parameters[0] = 2;
      await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);

      expect(delegate.recorded.length, 1);
    });

    test('coalesces concurrent reads of the same key', () async {
      final delegate = _SlowDatabaseClient(defaultRows: [
        {'id': 1},
      ]);
      final client = CachingDatabaseClient(delegate: delegate);

      final first = client.query('SELECT * FROM users');
      final second = client.query('SELECT * FROM users');
      delegate.gate.complete();

      final results = await Future.wait([first, second]);

      expect(identical(results[0], results[1]), isTrue);
      expect(delegate.recorded.length, 1);
    });

    test('tracks hits, misses and puts', () async {
      final delegate = FakeDatabaseClient(defaultRows: [
        {'id': 1},
      ]);
      final client = CachingDatabaseClient(delegate: delegate);

      await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
      await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
      await client.query('SELECT * FROM users WHERE id = ?', parameters: [2]);

      expect(client.getHits(), 1);
      expect(client.getMisses(), 2);
      expect(client.getPuts(), 2);
      expect(client.getHitRate(), closeTo(1 / 3, 1e-9));
    });
  });

  group('CachingDatabaseClient transactions', () {
    late FakeDatabaseClient delegate;
    late CachingDatabaseClient client;
    late TransactionTemplate template;

    setUp(() {
      delegate = _SavepointClient();
      client = CachingDatabaseClient(delegate: delegate);
      template = TransactionTemplate(DataSourceTransactionManager(_ConnectionFactory(client)));
    });

    test('a committed write invalidates the shared cache', () async {
      await client.query('SELECT * FROM users');
      expect(selects(delegate, 'users'), 1);

      await template.execute((status) async {
        await client.execute('UPDATE users SET name = ?', parameters: ['x']);
        expect(selects(delegate, 'users'), 1, reason: 'eviction is deferred until commit');
      });

      await client.query('SELECT * FROM users');
      expect(selects(delegate, 'users'), 2);
    });

    test('a rolled-back write keeps the shared cache', () async {
      await client.query('SELECT * FROM users');
      expect(selects(delegate, 'users'), 1);

      await expectLater(
        template.execute((status) async {
          await client.execute('UPDATE users SET name = ?', parameters: ['x']);
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );

      await client.query('SELECT * FROM users');
      expect(selects(delegate, 'users'), 1);
    });

    test('transaction reads are buffered and discarded on rollback', () async {
      await client.query('SELECT * FROM users');
      expect(selects(delegate, 'users'), 1);

      await expectLater(
        template.execute((status) async {
          await client.execute('UPDATE users SET name = ?', parameters: ['x']);

          await client.query('SELECT * FROM users');
          await client.query('SELECT * FROM users');
          expect(selects(delegate, 'users'), 2, reason: 'first miss, second buffered hit');

          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );

      await client.query('SELECT * FROM users');
      expect(selects(delegate, 'users'), 2, reason: 'shared entry survived the rollback');
    });

    test('a savepoint rollback drops later buffered work', () async {
      await template.execute((status) async {
        await client.query('SELECT * FROM users');
        expect(selects(delegate, 'users'), 1);

        await client.createSavepoint('sp1');
        await client.execute('UPDATE users SET name = ?', parameters: ['x']);
        await client.query('SELECT * FROM users');
        expect(selects(delegate, 'users'), 2);

        await client.rollbackToSavepoint('sp1');
        await client.query('SELECT * FROM users');
        expect(selects(delegate, 'users'), 2, reason: 'served by the pre-savepoint buffered read');

        await client.releaseSavepoint('sp1');
      });
    });
  });

  group('CachingDatabaseClient capability and cursor forwarding', () {
    test('forwards the transaction and streaming probes', () {
      final delegate = CursorRecordingClient(
        streaming: true,
        documentStreaming: false,
        transactionSupport: false,
      );
      final client = CachingDatabaseClient(delegate: delegate);

      expect(client.hasTransactionSupport(), isFalse);
      expect(client.supportsStreaming(), isTrue);
      expect(client.supportsDocumentStreaming(), isFalse);
    });

    test('bypasses the cache for SQL cursors', () async {
      final delegate = CursorRecordingClient();
      final client = CachingDatabaseClient(delegate: delegate);

      final first = await client.openCursor('SELECT * FROM users');
      await first.close();
      final second = await client.openCursor('SELECT * FROM users');
      await second.close();

      expect(delegate.openedCursors, ['SELECT * FROM users', 'SELECT * FROM users']);
      expect(delegate.recorded, isEmpty, reason: 'the cursor path never materializes through query');
      expect(client.getHits(), 0);
      expect(client.getMisses(), 0);
    });

    test('passes requireStreaming through and forwards document cursors', () async {
      final delegate = CursorRecordingClient();
      final client = CachingDatabaseClient(delegate: delegate);

      await client.openCursor('SELECT 1', parameters: [7], requireStreaming: true);
      await client.openDocumentCursor('users', {'active': true}, limit: 2);

      expect(delegate.cursors.single.pulls, 0);
      expect(delegate.openedDocumentCursors, ['users']);
      expect(delegate.documentFilters.single, {'active': true});
    });

    test('forwards statement options on a cache miss and reuses the entry', () async {
      final delegate = CursorRecordingClient();
      final client = CachingDatabaseClient(delegate: delegate);
      const options = StatementOptions(fetchSize: 25);

      await client.queryWithOptions('SELECT * FROM users', options: options);
      await client.queryWithOptions('SELECT * FROM users', options: options);

      expect(delegate.recorded.length, 1, reason: 'the second call is a cache hit');
      expect(delegate.queryOptions.single.getFetchSize(), 25);
    });
  });
}
