// test/persistence/persistence_context_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';
import '../support/fake_database_client.dart';
import '../support/test_entities.dart';

Map<String, Object?> userRow(int id, {String firstName = 'Ada'}) => {
      'id': id,
      'email_address': 'ada@example.com',
      'first_name': firstName,
      'last_name': 'Lovelace',
      'user_age': 36,
      'is_active': 1,
      'created_at': '2024-01-01T00:00:00.000Z',
      'updated_at': '2024-01-02T00:00:00.000Z',
      'version': 1,
    };

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadataRegistry registry;
  late EntityMetadata<TestUser> metadata;

  setUp(() {
    registry = EntityMetadataRegistry.instance;
    metadata = registry.get<TestUser>();
  });

  ConfigurablePersistenceContext newContext() =>
      DefaultPersistenceContext(metadataRegistry: registry);

  SimpleJetleafRepository<TestUser, int> userRepository(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestUser, int>(metadata, client, const SqliteDialect());

  group('identity map', () {
    test('a row loaded twice is the same instance and queries once', () async {
      final client = FakeDatabaseClient(defaultRows: [userRow(1)]);
      final repository = userRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final first = await repository.findById(1);
        final second = await repository.findById(1);

        expect(identical(first, second), isTrue);
      });

      final selects = client.recorded
          .where((statement) => statement.sql.trimLeft().toUpperCase().startsWith('SELECT'))
          .length;
      expect(selects, 1);
    });
  });

  group('entity states', () {
    test('save queues an insert until flush', () async {
      final client = FakeDatabaseClient();
      final repository = userRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final user = TestUser()..email = 'new@example.com';
        await repository.save(user);

        expect(context.getState(user), EntityState.pending);
        expect(
          client.recorded.any((statement) => statement.sql.startsWith('INSERT')),
          isFalse,
        );

        await repository.flush();

        expect(context.getState(user), EntityState.managed);
        expect(
          client.recorded.any((statement) => statement.sql.startsWith('INSERT')),
          isTrue,
        );
      });
    });

    test('delete queues a removal until flush', () async {
      final client = FakeDatabaseClient(defaultRows: [userRow(1)]);
      final repository = userRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final user = (await repository.findById(1))!;
        await repository.delete(user);

        expect(context.getState(user), EntityState.removed);
        expect(
          client.recorded.any((statement) => statement.sql.startsWith('DELETE')),
          isFalse,
        );

        await repository.flush();

        expect(context.contains(user), isFalse);
        expect(
          client.recorded.any((statement) => statement.sql.startsWith('DELETE')),
          isTrue,
        );
      });
    });
  });

  group('dirty checking', () {
    test('a changed managed entity is updated on flush', () async {
      final client = FakeDatabaseClient(defaultRows: [userRow(1)]);
      final repository = userRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final user = (await repository.findById(1))!;
        expect(context.isDirty(user), isFalse);

        user.firstName = 'Grace';
        expect(context.isDirty(user), isTrue);

        await repository.flush();
      });

      expect(
        client.recorded.any((statement) => statement.sql.startsWith('UPDATE')),
        isTrue,
      );
    });

    test('an unchanged entity is not updated', () async {
      final client = FakeDatabaseClient(defaultRows: [userRow(1)]);
      final repository = userRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        await repository.findById(1);
        await repository.flush();
      });

      expect(
        client.recorded.any((statement) => statement.sql.startsWith('UPDATE')),
        isFalse,
      );
    });
  });

  group('references', () {
    test('getReferenceById returns an id-only instance without querying', () async {
      final client = FakeDatabaseClient();
      final repository = userRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final reference = await repository.getReferenceById(42);

        expect(reference.id, 42);
        expect(identical(reference, await repository.getReferenceById(42)), isTrue);
      });

      expect(client.recorded, isEmpty);
    });
  });

  group('transaction-bound unit of work', () {
    test('flushes before commit', () async {
      final client = FakeDatabaseClient();
      final repository = userRepository(client);
      final manager = DataSourceTransactionManager(_SingleConnectionFactory(client));
      final unitOfWork = DefaultUnitOfWork();

      await unitOfWork.runInTransaction(
        manager,
        (context) async {
          await repository.save(TestUser()..email = 'tx@example.com');
        },
        () => repository.flush(),
      );

      expect(client.transactionCommitCount, 1);
      expect(client.recorded.any((statement) => statement.sql.startsWith('INSERT')), isTrue);
    });

    test('rolls back when the body throws', () async {
      final client = FakeDatabaseClient();
      final repository = userRepository(client);
      final manager = DataSourceTransactionManager(_SingleConnectionFactory(client));

      await expectLater(
        DefaultUnitOfWork().runInTransaction(
          manager,
          (context) async => throw StateError('boom'),
          () => repository.flush(),
        ),
        throwsA(isA<StateError>()),
      );

      expect(client.transactionRollbackCount, 1);
      expect(client.recorded.any((statement) => statement.sql.startsWith('INSERT')), isFalse);
    });
  });

  group('cascade', () {
    test('save registers cascaded children as pending', () async {
      final client = FakeDatabaseClient();
      final accountMetadata = registry.get<TestAccount>();
      final accountRepository = SimpleJetleafRepository<TestAccount, String>(
        accountMetadata,
        client,
        const SqliteDialect(),
      );
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final account = TestAccount()..profile = (TestProfile()..bio = 'hello');
        await accountRepository.save(account);

        expect(context.getPendingInserts(), hasLength(2));

        await accountRepository.flush();
        expect(account.id, isNotNull);
        expect(context.getPendingInserts(accountMetadata).whereType<TestAccount>(), isEmpty);
      });
    });
  });
}

final class _SingleConnectionFactory implements ConnectionFactory {
  final FakeDatabaseClient client;

  _SingleConnectionFactory(this.client);

  @override
  Future<PooledConnection> getConnection() async => PooledConnection(client);

  @override
  Future<void> close() async {}

  @override
  int? getMaxConnections() => 2;
}