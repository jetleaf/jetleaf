// test/driver/pool_leasing_client_test.dart
//
// Cursor and capability forwarding for PoolLeasingDatabaseClient. Each test
// checks that a cursor keeps exactly one pooled connection until it is closed,
// cancelled or exhausted, and that a transaction lease is reused instead of a
// second one being taken.

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/repository.dart' as repo;
import 'package:test/test.dart';

import '../support/cursor_recording_client.dart';
import '../support/ensure_registry.dart';

void main() {
  setUpAll(ensureAotRegistered);

  late List<CursorRecordingClient> clients;
  late DefaultConnectionPool pool;
  late repo.PoolLeasingDatabaseClient client;

  DefaultConnectionPool buildPool({bool transactionSupport = true}) {
    clients = [];
    return DefaultConnectionPool(
      clientFactory: () async {
        final created = CursorRecordingClient(transactionSupport: transactionSupport);
        clients.add(created);
        return created;
      },
      configuration: const PoolConfiguration(maxConnections: 1),
    );
  }

  setUp(() {
    pool = buildPool();
    client = repo.PoolLeasingDatabaseClient(pool);
  });

  tearDown(() async {
    await pool.close();
  });

  group('PoolLeasingDatabaseClient capability forwarding', () {
    test('reports transaction support from the active lease, or optimistically', () async {
      expect(client.hasTransactionSupport(), isTrue, reason: 'a pool lease can run a transaction');

      await client.beginTransaction();
      expect(client.hasTransactionSupport(), isTrue);

      await client.commitTransaction();
    });

    test('delegates transaction support to the lease when it cannot transact', () async {
      pool = buildPool(transactionSupport: false);
      client = repo.PoolLeasingDatabaseClient(pool);

      expect(client.hasTransactionSupport(), isTrue, reason: 'no lease to inspect yet');

      await client.beginTransaction();
      expect(client.hasTransactionSupport(), isFalse);

      await client.rollbackTransaction();
    });

    test('forwards statement options through the lease', () async {
      const options = StatementOptions(fetchSize: 25, maxRows: 10);

      await client.queryWithOptions('SELECT 1', options: options);
      await client.executeWithOptions('DELETE FROM t', options: options);

      expect(clients.single.queryOptions.single, options);
      expect(clients.single.executeOptions.single, options);
      expect(pool.getActiveCount(), 0, reason: 'each lease is returned');
    });
  });

  group('PoolLeasingDatabaseClient cursor leasing', () {
    test('holds one lease until the cursor is closed', () async {
      final cursor = await client.openCursor('SELECT * FROM users');

      expect(pool.getActiveCount(), 1);
      expect(clients.single.openedCursors, ['SELECT * FROM users']);

      expect(await cursor.nextRow(), isNotNull);
      expect(pool.getActiveCount(), 1, reason: 'still leased while the cursor is open');

      await cursor.close();
      expect(pool.getActiveCount(), 0);
    });

    test('releases the lease when the cursor is exhausted', () async {
      final cursor = await client.openDocumentCursor('users', {'active': true});

      expect(pool.getActiveCount(), 1);
      expect(await cursor.nextRow(), isNotNull);
      expect(await cursor.nextRow(), isNull, reason: 'exhaustion closes the cursor');

      expect(pool.getActiveCount(), 0);
    });

    test('releases the lease when the cursor stream is cancelled', () async {
      final cursor = await client.openCursor('SELECT * FROM users');

      await for (final _ in cursor.rows()) {
        break;
      }

      expect(pool.getActiveCount(), 0);
    });

    test('reuses the transaction lease and leaves it open until commit', () async {
      await client.beginTransaction();
      expect(pool.getActiveCount(), 1);

      final cursor = await client.openCursor('SELECT 1');
      await cursor.close();

      expect(pool.getActiveCount(), 1, reason: 'the transaction still owns the lease');

      await client.commitTransaction();
      expect(pool.getActiveCount(), 0);
    });

    test('returns the lease when opening the cursor fails', () async {
      final failing = DefaultConnectionPool(
        clientFactory: () async => _FailingCursorClient(),
        configuration: const PoolConfiguration(maxConnections: 1),
      );
      final failingClient = repo.PoolLeasingDatabaseClient(failing);

      await expectLater(
        failingClient.openCursor('SELECT 1'),
        throwsA(isA<StateError>()),
      );

      expect(failing.getActiveCount(), 0);

      await failing.close();
    });
  });
}

/// A client whose [openCursor] fails, to prove the lease is still returned.
final class _FailingCursorClient extends CursorRecordingClient {
  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) {
    throw StateError('cannot open cursor');
  }
}
