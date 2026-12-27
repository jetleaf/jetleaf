// test/transaction/transaction_timeout_test.dart
//
// Timeout enforcement during work, read-only participation rules and the
// suspension cleanup path. Imports the concrete sources directly so it does
// not depend on the generated AOT registry or on unrelated library files.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/annotation/transactional.dart';
import 'package:jetleaf_data/src/driver/client/pooled_connection.dart';
import 'package:jetleaf_data/src/driver/client/query_result.dart';
import 'package:jetleaf_data/src/driver/execution/row_cursor.dart';
import 'package:jetleaf_data/src/driver/pool/connection_factory.dart';
import 'package:jetleaf_data/src/exception/transaction_exception.dart';
import 'package:jetleaf_data/src/transaction/definition/default_transaction_definition.dart';
import 'package:jetleaf_data/src/transaction/holder/zone_transaction_holder.dart';
import 'package:jetleaf_data/src/transaction/manager/data_source_transaction_manager.dart';
import 'package:jetleaf_data/src/transaction/status/transaction_context.dart';
import 'package:jetleaf_data/src/transaction/support/transaction_synchronization.dart';
import 'package:jetleaf_data/src/transaction/support/transaction_template.dart';
import 'package:jetleaf_data/src/transaction/support/transaction_timeout_database_client.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

final class _SlowClient extends FakeDatabaseClient {
  final Duration delay;

  _SlowClient(this.delay);

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    await Future<void>.delayed(delay);
    return super.query(sql, parameters: parameters);
  }
}

final class _SavepointClient extends FakeDatabaseClient {
  final List<String> savepointEvents = [];

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async => savepointEvents.add('create:$name');

  @override
  Future<void> rollbackToSavepoint(String name) async => savepointEvents.add('rollbackTo:$name');

  @override
  Future<void> releaseSavepoint(String name) async => savepointEvents.add('release:$name');
}

final class _StreamingDocumentClient extends FakeDatabaseClient {
  int documentCursorCalls = 0;
  int findCalls = 0;

  @override
  bool hasTransactionSupport() => true;

  @override
  bool supportsDocumentStreaming() => true;

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    documentCursorCalls++;
    return QueryCursor.fromRows(const []);
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    findCalls++;
    return super.findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);
  }
}

final class _TestConnectionFactory implements ConnectionFactory {
  final FakeDatabaseClient client;
  final int? failAtLease;
  int leases = 0;

  _TestConnectionFactory(this.client, {this.failAtLease});

  @override
  Future<PooledConnection> getConnection() async {
    leases++;
    if (failAtLease != null && leases >= failAtLease!) {
      throw StateError('connection lease $leases refused');
    }
    return PooledConnection(client);
  }

  @override
  Future<void> close() async {}

  @override
  int? getMaxConnections() => 10;
}

final class _RecordingSynchronization extends AbstractTransactionSynchronization {
  final List<String> events;

  _RecordingSynchronization(this.events);

  @override
  Future<void> suspend() async => events.add('suspend');

  @override
  Future<void> resume() async => events.add('resume');
}

void main() {
  group('TransactionContext timeout', () {
    test('checkTimeout throws and marks the transaction rollback-only', () {
      final context = TransactionContext(
        definition: const DefaultTransactionDefinition(timeoutSeconds: 1, name: 'orders'),
        startedAt: DateTime.now().toUtc().subtract(const Duration(seconds: 2)),
      );

      expect(
        context.checkTimeout,
        throwsA(
          isA<TransactionTimedOutException>().having(
            (error) => error.getMessage(),
            'message',
            allOf(contains('orders'), contains('1s')),
          ),
        ),
      );
      expect(context.isRollbackOnly(), isTrue);
    });

    test('checkTimeout does nothing without a timeout', () {
      final context = TransactionContext(
        definition: const DefaultTransactionDefinition(timeoutSeconds: 0),
        startedAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
      );

      expect(context.isTimedOut(), isFalse);
      context.checkTimeout();
      expect(context.isRollbackOnly(), isFalse);
    });

    test('getRemaining clamps at zero', () {
      final context = TransactionContext(
        definition: const DefaultTransactionDefinition(timeoutSeconds: 1),
        startedAt: DateTime.now().toUtc().subtract(const Duration(seconds: 5)),
      );

      expect(context.getRemaining(), Duration.zero);
    });
  });

  group('timeout during work', () {
    late FakeDatabaseClient client;
    late _TestConnectionFactory factory;
    late DataSourceTransactionManager manager;

    setUp(() {
      client = FakeDatabaseClient();
      factory = _TestConnectionFactory(client);
      manager = DataSourceTransactionManager(factory);
    });

    test('the transaction-bound client rejects work after the deadline', () async {
      final status = await manager.getTransaction(const DefaultTransactionDefinition(timeoutSeconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 1100));

      final boundClient = status.getContext()!.getResource().getClient()!;
      await expectLater(
        boundClient.query('SELECT 1'),
        throwsA(isA<TransactionTimedOutException>()),
      );

      // The check runs before the statement, so nothing reached the driver.
      expect(client.recorded, isEmpty);
      expect(status.getContext()!.isRollbackOnly(), isTrue);

      await manager.rollback(status);
    });

    test('a slow statement is detected after it completes', () async {
      final slowClient = _SlowClient(const Duration(milliseconds: 1100));
      final slowManager = DataSourceTransactionManager(_TestConnectionFactory(slowClient));
      final status = await slowManager.getTransaction(const DefaultTransactionDefinition(timeoutSeconds: 1));

      final boundClient = status.getContext()!.getResource().getClient()!;
      await expectLater(
        boundClient.query('SELECT pg_sleep(1.1)'),
        throwsA(isA<TransactionTimedOutException>()),
      );

      // The statement could not be interrupted, but it was recorded and the
      // transaction is now doomed.
      expect(slowClient.recorded, hasLength(1));
      expect(status.getContext()!.isRollbackOnly(), isTrue);
      await slowManager.rollback(status);
    });

    test('joining a timed-out transaction fails before running', () async {
      final outer = await manager.getTransaction(const DefaultTransactionDefinition(timeoutSeconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 1100));

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        await expectLater(
          manager.getTransaction(const DefaultTransactionDefinition()),
          throwsA(isA<TransactionTimedOutException>()),
        );
      });

      expect(outer.getContext()!.isRollbackOnly(), isTrue);
      await manager.rollback(outer);
    });

    test('commit still rolls back and reports the timeout', () async {
      final status = await manager.getTransaction(const DefaultTransactionDefinition(timeoutSeconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 1100));

      await expectLater(manager.commit(status), throwsA(isA<TransactionTimedOutException>()));
      expect(client.transactionRollbackCount, 1);
      expect(client.transactionCommitCount, 0);
    });

    test('TransactionTemplate surfaces the timeout instead of a double-completion error', () async {
      final template = TransactionTemplate(
        manager,
        definition: const DefaultTransactionDefinition(timeoutSeconds: 1),
      );

      await expectLater(
        template.execute((status) async {
          await Future<void>.delayed(const Duration(milliseconds: 1100));
          return 1;
        }),
        throwsA(isA<TransactionTimedOutException>()),
      );
    });

    test('TransactionTemplate surfaces an unexpected rollback', () async {
      final template = TransactionTemplate(manager);

      await expectLater(
        template.execute((status) async {
          final inner = await manager.getTransaction(const DefaultTransactionDefinition());
          await manager.rollback(inner);
          return null;
        }),
        throwsA(isA<UnexpectedRollbackException>()),
      );
    });
  });

  group('capability forwarding', () {
    test('forwards document streaming and transaction support to the delegate', () async {
      final client = _StreamingDocumentClient();
      final timeoutClient = TransactionTimeoutDatabaseClient(
        client,
        TransactionContext(definition: const DefaultTransactionDefinition()),
      );

      expect(timeoutClient.hasTransactionSupport(), isTrue);
      expect(timeoutClient.supportsDocumentStreaming(), isTrue);

      await timeoutClient.openDocumentCursor('users', {'active': true});

      expect(client.documentCursorCalls, 1);
      expect(client.findCalls, 0, reason: 'the decorator must not materialize a native document cursor');
    });
  });

  group('read-only participation', () {
    late FakeDatabaseClient client;
    late DataSourceTransactionManager manager;

    setUp(() {
      client = FakeDatabaseClient();
      manager = DataSourceTransactionManager(_TestConnectionFactory(client));
    });

    test('a read-write participant cannot join a read-only transaction', () async {
      final outer = await manager.getTransaction(const DefaultTransactionDefinition(readOnly: true));

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        await expectLater(
          manager.getTransaction(const DefaultTransactionDefinition()),
          throwsA(isA<IllegalStateException>()),
        );
      });

      await manager.rollback(outer);
    });

    test('a read-only participant may join a read-write transaction', () async {
      final outer = await manager.getTransaction(const DefaultTransactionDefinition());

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        final inner = await manager.getTransaction(const DefaultTransactionDefinition(readOnly: true));
        expect(inner.isNewTransaction(), isFalse);
        await manager.commit(inner);
      });

      await manager.commit(outer);
      expect(client.transactionCommitCount, 1);
    });
  });

  group('suspension cleanup', () {
    test('a failed requiresNew resumes the outer transaction', () async {
      final client = FakeDatabaseClient();
      final factory = _TestConnectionFactory(client, failAtLease: 2);
      final manager = DataSourceTransactionManager(factory);

      final outer = await manager.getTransaction(const DefaultTransactionDefinition());
      final events = <String>[];
      outer.getContext()!.registerSynchronization(_RecordingSynchronization(events));

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        await expectLater(
          manager.getTransaction(const DefaultTransactionDefinition(propagation: Propagation.requiresNew)),
          throwsA(isA<StateError>()),
        );
        expect(ZoneTransactionHolder.getCurrent(), same(outer.getContext()));
      });

      expect(events, containsAllInOrder(['suspend', 'resume']));
      await manager.rollback(outer);
    });
  });

  group('nested savepoint completion', () {
    test('committing a nested scope releases and pops its savepoint', () async {
      final client = _SavepointClient();
      final manager = DataSourceTransactionManager(_TestConnectionFactory(client));
      final outer = await manager.getTransaction(const DefaultTransactionDefinition());

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        final nested = await manager.getTransaction(
          const DefaultTransactionDefinition(propagation: Propagation.nested),
        );
        expect(outer.getContext()!.getCurrentSavepoint(), isNotNull);
        await manager.commit(nested);
        expect(outer.getContext()!.getCurrentSavepoint(), isNull);
      });

      expect(client.savepointEvents, ['create:JETLEAF_SAVEPOINT_1', 'release:JETLEAF_SAVEPOINT_1']);
      await manager.commit(outer);
    });
  });
}
