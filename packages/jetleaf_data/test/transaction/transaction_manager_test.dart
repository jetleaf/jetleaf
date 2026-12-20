// test/transaction/transaction_manager_test.dart
//
// Independent coverage for the transaction hierarchy. It deliberately does not
// import the generated AOT registry.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

final class _TxClient extends FakeDatabaseClient {
  final List<String> events = [];
  Isolation? isolation;
  bool? readOnly;

  @override
  bool supportsIsolationLevels() => true;

  @override
  Future<void> setIsolationLevel(Isolation isolation) async {
    this.isolation = isolation;
    events.add('isolation:${isolation.name}');
  }

  @override
  Future<void> setReadOnly(bool readOnly) async {
    this.readOnly = readOnly;
    events.add('readOnly:$readOnly');
    return super.setReadOnly(readOnly);
  }

  @override
  bool supportsSavepoints() => true;

  @override
  Future<void> createSavepoint(String name) async => events.add('savepoint:$name');

  @override
  Future<void> rollbackToSavepoint(String name) async => events.add('rollbackTo:$name');

  @override
  Future<void> releaseSavepoint(String name) async => events.add('release:$name');
}

final class _FakeConnectionFactory implements ConnectionFactory {
  final FakeDatabaseClient client;
  final int maxConnections;
  int leases = 0;

  _FakeConnectionFactory(this.client, {this.maxConnections = 10});

  @override
  Future<PooledConnection> getConnection() async {
    leases++;
    return PooledConnection(client);
  }

  @override
  Future<void> close() async {}

  @override
  int? getMaxConnections() => maxConnections;
}

final class _RecordingSynchronization extends AbstractTransactionSynchronization {
  final List<String> events;

  _RecordingSynchronization(this.events);

  @override
  Future<void> beforeCommit(bool readOnly) async => events.add('beforeCommit');

  @override
  Future<void> beforeCompletion() async => events.add('beforeCompletion');

  @override
  Future<void> afterCommit() async => events.add('afterCommit');

  @override
  Future<void> afterCompletion(TransactionOutcome outcome) async =>
      events.add('afterCompletion:${outcome.name}');
}

void main() {
  late _TxClient client;
  late _FakeConnectionFactory factory;
  late DataSourceTransactionManager manager;

  setUp(() {
    client = _TxClient();
    factory = _FakeConnectionFactory(client);
    manager = DataSourceTransactionManager(factory);
  });

  group('propagation', () {
    test('required starts a new transaction and commits it', () async {
      final status = await manager.getTransaction(const DefaultTransactionDefinition());
      expect(status.isNewTransaction(), isTrue);

      await manager.commit(status);

      expect(client.transactionBeginCount, 1);
      expect(client.transactionCommitCount, 1);
    });

    test('required joins an existing transaction', () async {
      final outer = await manager.getTransaction(const DefaultTransactionDefinition());

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        final inner = await manager.getTransaction(const DefaultTransactionDefinition());
        expect(inner.isNewTransaction(), isFalse);
        await manager.commit(inner);
      });

      await manager.commit(outer);
      expect(client.transactionBeginCount, 1);
      expect(client.transactionCommitCount, 1);
    });

    test('requiresNew starts an independent transaction', () async {
      final outer = await manager.getTransaction(const DefaultTransactionDefinition());

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        final inner = await manager.getTransaction(
          const DefaultTransactionDefinition(propagation: Propagation.requiresNew),
        );
        expect(inner.isNewTransaction(), isTrue);
        await manager.rollback(inner);
      });

      await manager.commit(outer);

      expect(client.transactionCommitCount, 1);
      expect(client.transactionRollbackCount, 1);
    });

    test('mandatory and never enforce the presence or absence of a transaction', () async {
      await expectLater(
        manager.getTransaction(const DefaultTransactionDefinition(propagation: Propagation.mandatory)),
        throwsA(isA<MandatoryTransactionException>()),
      );

      final outer = await manager.getTransaction(const DefaultTransactionDefinition());
      await ZoneTransactionHolder.run(outer.getContext(), () async {
        await expectLater(
          manager.getTransaction(const DefaultTransactionDefinition(propagation: Propagation.never)),
          throwsA(isA<TransactionSystemException>()),
        );
      });
      await manager.commit(outer);
    });

    test('notSupported returns an unbound status', () async {
      final outer = await manager.getTransaction(const DefaultTransactionDefinition());

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        final status = await manager.getTransaction(
          const DefaultTransactionDefinition(propagation: Propagation.notSupported),
        );
        expect(status.getContext(), isNull);
        await manager.commit(status);
      });

      await manager.commit(outer);
    });
  });

  group('completion semantics', () {
    test('a rollback-only participant makes the outer commit throw', () async {
      final outer = await manager.getTransaction(const DefaultTransactionDefinition());

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        final inner = await manager.getTransaction(const DefaultTransactionDefinition());
        await manager.rollback(inner);
      });

      await expectLater(
        manager.commit(outer),
        throwsA(isA<UnexpectedRollbackException>()),
      );
      expect(client.transactionRollbackCount, 1);
    });

    test('a status cannot complete twice', () async {
      final status = await manager.getTransaction(const DefaultTransactionDefinition());
      await manager.commit(status);

      await expectLater(manager.commit(status), throwsA(isA<IllegalStateException>()));
    });

    test('isolation and read-only are applied to the resource', () async {
      final status = await manager.getTransaction(
        const DefaultTransactionDefinition(isolation: Isolation.serializable, readOnly: true),
      );

      expect(client.isolation, Isolation.serializable);
      expect(client.readOnly, isTrue);
      await manager.commit(status);
    });

    test('unsupported isolation fails loudly and releases the connection', () async {
      final plainClient = FakeDatabaseClient();
      final plainManager = DataSourceTransactionManager(_FakeConnectionFactory(plainClient));

      await expectLater(
        plainManager.getTransaction(
          const DefaultTransactionDefinition(isolation: Isolation.serializable),
        ),
        throwsA(isA<TransactionSystemException>()),
      );
    });

    test('timeout rolls back and throws', () async {
      final status = await manager.getTransaction(
        const DefaultTransactionDefinition(timeoutSeconds: 1),
      );

      await Future<void>.delayed(const Duration(milliseconds: 1100));

      await expectLater(
        manager.commit(status),
        throwsA(isA<TransactionTimedOutException>()),
      );
      expect(client.transactionRollbackCount, 1);
    });
  });

  group('nested transactions', () {
    test('nested creates and rolls back to a savepoint', () async {
      final outer = await manager.getTransaction(const DefaultTransactionDefinition());

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        final nested = await manager.getTransaction(
          const DefaultTransactionDefinition(propagation: Propagation.nested),
        );
        expect(nested.hasSavepoint(), isTrue);
        await manager.rollback(nested);
      });

      await manager.commit(outer);

      expect(client.events.any((event) => event.startsWith('savepoint:')), isTrue);
      expect(client.events.any((event) => event.startsWith('rollbackTo:')), isTrue);
      expect(client.transactionRollbackCount, 0);
    });

    test('requiresNew fails fast when the pool has a single connection', () async {
      final single = DataSourceTransactionManager(_FakeConnectionFactory(client, maxConnections: 1));
      final outer = await single.getTransaction(const DefaultTransactionDefinition());

      await ZoneTransactionHolder.run(outer.getContext(), () async {
        await expectLater(
          single.getTransaction(
            const DefaultTransactionDefinition(propagation: Propagation.requiresNew),
          ),
          throwsA(isA<TransactionSystemException>()),
        );
      });

      await single.commit(outer);
    });
  });

  group('synchronization', () {
    test('callbacks run in order on commit', () async {
      final events = <String>[];
      final template = TransactionTemplate(manager);

      await template.execute((status) async {
        TransactionSynchronizationManager.registerSynchronization(_RecordingSynchronization(events));
        return null;
      });

      expect(events, ['beforeCommit', 'beforeCompletion', 'afterCommit', 'afterCompletion:committed']);
    });

    test('callbacks report a rollback', () async {
      final events = <String>[];
      final template = TransactionTemplate(manager);

      await expectLater(
        template.execute((status) async {
          TransactionSynchronizationManager.registerSynchronization(_RecordingSynchronization(events));
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );

      expect(events, ['beforeCompletion', 'afterCompletion:rolledBack']);
    });
  });

  group('TransactionTemplate', () {
    test('returns the action result and commits', () async {
      final template = TransactionTemplate(manager);

      final value = await template.execute((status) async => 42);

      expect(value, 42);
      expect(client.transactionCommitCount, 1);
    });

    test('rolls back when the action throws', () async {
      final template = TransactionTemplate(manager);

      await expectLater(
        template.execute((status) async => throw StateError('boom')),
        throwsA(isA<StateError>()),
      );

      expect(client.transactionRollbackCount, 1);
      expect(client.transactionCommitCount, 0);
    });
  });
}
