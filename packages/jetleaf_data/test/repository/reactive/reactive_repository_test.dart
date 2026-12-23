// test/repository/reactive/reactive_repository_test.dart
//
// Integration tests for the reactive layer over the real repository stack:
// SimpleJetleafRepository + DefaultRepositoryExecutor + FakeDatabaseClient.
//
// Like the rest of the repository suite they require the generated AOT test
// registry (see support/ensure_registry.dart), which `jl build --test` /
// `jl test` produce. The self-contained semantics live in
// reactive_streaming_test.dart.

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../../support/ensure_registry.dart';
import '../../support/fake_database_client.dart';
import '../../support/test_entities.dart';

/// A fake client that fails a chosen query call while still serving the rest.
class _ThrowingClient extends FakeDatabaseClient {
  final int failOnQuery;
  int _queryCount = 0;

  _ThrowingClient({required this.failOnQuery});

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) {
    _queryCount++;
    if (_queryCount == failOnQuery) {
      return Future.error(DataAccessException('simulated store failure'));
    }

    return super.query(sql, parameters: parameters);
  }
}

Map<String, Object?> userRow(int id) => {
      'id': id,
      'email_address': 'user$id@example.com',
      'first_name': 'User',
      'last_name': '$id',
      'user_age': 20 + id,
      'is_active': 1,
      'created_at': '2024-01-01T00:00:00.000Z',
      'updated_at': '2024-01-02T00:00:00.000Z',
      'version': 1,
    };

TestUser newUser({int? id, String? email}) => TestUser.withValues(
      id: id,
      email: email ?? 'new@example.com',
      firstName: 'New',
      lastName: 'User',
      age: 30,
      active: true,
    );

/// Serves real page semantics: counts the fixture and slices it by the
/// rendered LIMIT/OFFSET so the stream terminates exactly at the last row.
void servePagedRows(FakeDatabaseClient client, List<Map<String, Object?>> rows) {
  client.when((sql, parameters) {
    if (!sql.trimLeft().toUpperCase().startsWith('SELECT')) {
      return null;
    }

    if (sql.contains('COUNT(*)')) {
      return QueryResult.fromRows([
        {'COUNT(*)': rows.length},
      ]);
    }

    final limitMatch = RegExp(r'LIMIT (\d+)').firstMatch(sql);
    final offsetMatch = RegExp(r'OFFSET (\d+)').firstMatch(sql);
    final limit = limitMatch == null ? rows.length : int.parse(limitMatch.group(1)!);
    final offset = offsetMatch == null ? 0 : int.parse(offsetMatch.group(1)!);

    return QueryResult.fromRows(rows.skip(offset).take(limit).toList());
  });
}

void main() {
  setUpAll(ensureAotRegistered);

  SimpleReactiveRepository<TestUser, int> reactiveRepo(
    FakeDatabaseClient client, {
    int batchSize = 2,
  }) {
    final factory = RepositoryFactorySupport(
      client: client,
      dialect: const SqliteDialect(),
    );

    return SimpleReactiveRepository<TestUser, int>.fromExecutor(
      DefaultRepositoryExecutor(factory),
      batchSize: batchSize,
    );
  }

  group('single results', () {
    test('findById completes with the mapped entity', () async {
      final client = FakeDatabaseClient(defaultRows: [userRow(7)]);
      final repo = reactiveRepo(client);

      final found = await repo.findById(7);

      expect(found, isNotNull);
      expect(found!.id, 7);
      expect(found.email, 'user7@example.com');
    });

    test('findById completes with null when nothing matches', () async {
      final repo = reactiveRepo(FakeDatabaseClient());

      expect(await repo.findById(99), isNull);
    });

    test('existsById and count answer from the store', () async {
      final client = FakeDatabaseClient();
      client.when((sql, parameters) => sql.contains('COUNT(*)')
          ? QueryResult.fromRows([
              {'COUNT(*)': 5},
            ])
          : null);
      client.when((sql, parameters) =>
          sql.contains('SELECT') ? QueryResult.fromRows([userRow(1)]) : null);

      final repo = reactiveRepo(client);
      expect(await repo.existsById(1), isTrue);
      expect(await repo.count(), 5);
    });

    test('save completes with the persisted entity', () async {
      final client = FakeDatabaseClient(nextLastInsertId: 42);
      client.whenSqlContains('INSERT INTO', [
        {'id': 42},
      ]);
      final repo = reactiveRepo(client);

      final saved = await repo.save(newUser());

      expect(saved.id, 42);
    });

    test('delete and deleteAll reach the store', () async {
      final client = FakeDatabaseClient(defaultRows: [userRow(7)]);
      final repo = reactiveRepo(client);

      await repo.deleteById(7);
      expect(client.recorded.any((statement) => statement.sql.contains('DELETE')), isTrue);

      final before = client.recorded.length;
      await repo.deleteAll();
      expect(client.recorded.length, before + 1);
      expect(client.recorded.last.sql, contains('DELETE'));
    });
  });

  group('multi results', () {
    test('findAll streams every row through one cursor-backed select', () async {
      final rows = [for (var id = 1; id <= 5; id++) userRow(id)];
      final client = FakeDatabaseClient();
      servePagedRows(client, rows);
      final repo = reactiveRepo(client, batchSize: 2);

      final collected = await repo.findAll().toList();

      expect(collected.map((user) => user.id), [1, 2, 3, 4, 5]);
      final selects = client.recorded
          .where((statement) => statement.sql.startsWith('SELECT') && !statement.sql.contains('COUNT(*)'))
          .toList();
      expect(selects, hasLength(1), reason: 'the cursor reads the result once');
      expect(selects.single.sql, isNot(contains('LIMIT')), reason: 'no page window is applied');
    });

    test('findAll on an empty store emits nothing', () async {
      final client = FakeDatabaseClient();
      servePagedRows(client, const []);
      final repo = reactiveRepo(client);

      expect(await repo.findAll().toList(), isEmpty);
      expect(client.recorded, isNotEmpty, reason: 'the first page is still probed');
    });

    test('findAllById looks identifiers up in chunks', () async {
      final rows = [for (var id = 1; id <= 3; id++) userRow(id)];
      final client = FakeDatabaseClient();
      client.when((sql, parameters) {
        if (!sql.contains(' IN (')) {
          return null;
        }

        final ids = parameters.whereType<int>().toSet();
        return QueryResult.fromRows(rows.where((row) => ids.contains(row['id'])).toList());
      });
      final repo = reactiveRepo(client, batchSize: 2);

      final collected = await repo.findAllById([1, 2, 3]).toList();

      expect(collected.map((user) => user.id), [1, 2, 3]);
      expect(client.recorded, hasLength(2), reason: 'one lookup for [1, 2] and one for [3]');
    });

    test('findAllById with no identifiers emits nothing and runs nothing', () async {
      final client = FakeDatabaseClient();
      final repo = reactiveRepo(client);

      expect(await repo.findAllById(const []).toList(), isEmpty);
      expect(client.recorded, isEmpty);
    });

    test('findAll applies the requested sort', () async {
      final rows = [userRow(1)];
      final client = FakeDatabaseClient();
      servePagedRows(client, rows);
      final repo = reactiveRepo(client);

      final collected = await repo.findAll(Sort.by([SortOrder.desc('email')])).toList();

      expect(collected, hasLength(1));
      expect(
        client.recorded.any((statement) => statement.sql.contains('ORDER BY "email_address" DESC')),
        isTrue,
      );
    });

    test('saveAll streams saved entities in order and stays lazy', () async {
      final client = FakeDatabaseClient(nextLastInsertId: 1);
      client.whenSqlContains('INSERT INTO', [
        {'id': 1},
      ]);
      final repo = reactiveRepo(client);

      final saved = await repo.saveAll([newUser(email: 'a@example.com'), newUser(email: 'b@example.com')]).take(1).toList();

      expect(saved, hasLength(1));
      expect(
        client.recorded.where((statement) => statement.sql.contains('INSERT INTO')),
        hasLength(1),
        reason: 'take(1) must not save the second entity',
      );
    });
  });

  group('paging', () {
    test('findPage returns the content and totals of the requested page', () async {
      final rows = [for (var id = 1; id <= 5; id++) userRow(id)];
      final client = FakeDatabaseClient();
      servePagedRows(client, rows);
      final repo = reactiveRepo(client, batchSize: 2);

      final page = await repo.findPage(PageRequest(1, 2));

      expect(page.getNumber(), 1);
      expect(page.getSize(), 2);
      expect(page.getContent().map((user) => user.id), [3, 4]);
      expect(page.getTotalElements(), 5);
      expect(page.getTotalPages(), 3);
    });
  });

  group('errors and cancellation', () {
    test('a store failure is forwarded as a stream error', () async {
      final rows = [for (var id = 1; id <= 5; id++) userRow(id)];
      // The cursor materializes on its first read, so the failure surfaces as
      // soon as the stream is listened to.
      final client = _ThrowingClient(failOnQuery: 1);
      servePagedRows(client, rows);
      final repo = reactiveRepo(client, batchSize: 2);

      await expectLater(
        repo.findAll(),
        emitsError(isA<DataAccessException>()),
      );
    });

    test('cancelling the subscription stops further page reads', () async {
      final rows = [for (var id = 1; id <= 5; id++) userRow(id)];
      final client = FakeDatabaseClient();
      servePagedRows(client, rows);
      final repo = reactiveRepo(client, batchSize: 2);

      final first = await repo.findAll().first;

      expect(first.id, 1);
      expect(
        client.recorded.where((statement) => statement.sql.contains('OFFSET 2')),
        isEmpty,
        reason: 'the second page must not be read after cancellation',
      );
    });

    test('a non-positive batch size is rejected with a Jetleaf exception', () {
      final client = FakeDatabaseClient();

      expect(
        () => reactiveRepo(client, batchSize: 0),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
