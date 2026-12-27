// test/repository/proxyable/jql_proxy_test.dart
//
// End-to-end JQL and reactive-stream proxy tests. They use the shared fake
// database client and the SQLite dialect, so no database is needed.

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../../support/ensure_registry.dart';
import '../../support/fake_database_client.dart';
import '../../support/test_entities.dart';

/// Reactive contract, used to prove the proxy recognizes the reactive
/// repository hierarchy.
abstract class ReactiveUserRepository extends ReactivePagingAndSortingRepository<TestUser, int> {
  Stream<TestUser> findByEmail(String email);
}

/// Runtime projection used to prove stream projections compose.
class StreamUserView {
  final String? email;
  final int? age;

  const StreamUserView({this.email, this.age});
}

/// Repository contract exercising JQL and streaming dispatch.
abstract interface class JqlRepository {
  @Query('SELECT u FROM TestUser u WHERE u.age > :age ORDER BY u.firstName DESC LIMIT 5')
  Future<List<TestUser>> findOlder(@Param('age') int age);

  @Query('SELECT u FROM TestUser u WHERE (u.active = :active OR u.age BETWEEN :low AND :high) AND NOT u.email IS NULL')
  Future<List<TestUser>> findComplex(
    @Param('active') bool active,
    @Param('low') int low,
    @Param('high') int high,
  );

  @Modifying()
  @Query('UPDATE TestUser u SET u.active = :active WHERE u.email = :email')
  Future<int> updateActive(@Param('active') bool active, @Param('email') String email);

  @Modifying()
  @Query('DELETE FROM TestUser u WHERE u.lastName = :lastName')
  Future<int> deleteByLastNameJql(@Param('lastName') String lastName);

  @Query('SELECT u FROM TestUser u WHERE u.active = :active')
  Stream<TestUser> streamActiveJql(@Param('active') bool active);

  Stream<TestUser> findByLastName(String lastName);

  Stream<StreamUserView> findByActiveTrue(Class<StreamUserView> projection);

  Stream<TestUser> findAll();
}

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadata<TestUser> users;

  setUpAll(() {
    users = EntityMetadataRegistry.instance.get<TestUser>();
  });

  ProxyableRepository proxy(FakeDatabaseClient client) => ProxyableRepository(
        repositoryClass: Class<JqlRepository>(),
        metadata: users,
        client: client,
        dialect: const SqliteDialect(),
      );

  Map<String, Object?> row(int id, {String email = 'ada@example.com', String? lastName}) => {
        'id': id,
        'email_address': email,
        'first_name': 'Ada',
        'last_name': lastName ?? 'Lovelace',
        'user_age': 36,
        'is_active': 1,
        'created_at': '2024-01-01T00:00:00.000Z',
        'updated_at': '2024-01-02T00:00:00.000Z',
        'version': 1,
      };

  test('JQL SELECT renders predicate, order and limit through the dialect', () async {
    final client = FakeDatabaseClient(defaultRows: [row(1)]);
    final repo = proxy(client);

    final result = await (repo as dynamic).findOlder(30);

    expect(result, hasLength(1));
    final statement = client.recorded.single;
    expect(statement.sql, contains('WHERE "user_age" > ?'));
    expect(statement.sql, contains('ORDER BY "first_name" DESC'));
    expect(statement.sql, contains('LIMIT 5'));
    expect(statement.parameters, [30]);
  });

  test('JQL SELECT supports OR, BETWEEN, parentheses and NOT', () async {
    final client = FakeDatabaseClient(defaultRows: [row(1)]);
    final repo = proxy(client);

    await (repo as dynamic).findComplex(true, 18, 65);

    final statement = client.recorded.single;
    expect(statement.sql, contains('OR'));
    expect(statement.sql, contains('BETWEEN ? AND ?'));
    expect(statement.sql, contains('IS NOT NULL'));
    expect(statement.parameters, [1, 18, 65]);
  });

  test('JQL UPDATE sets resolved columns and keeps parameter order', () async {
    final client = FakeDatabaseClient(defaultAffectedRows: 2);
    final repo = proxy(client);

    final affected = await (repo as dynamic).updateActive(false, 'ada@example.com');

    expect(affected, 2);
    final statement = client.recorded.single;
    expect(statement.sql, 'UPDATE "users" SET "is_active" = ? WHERE "email_address" = ?');
    expect(statement.parameters, [0, 'ada@example.com']);
  });

  test('JQL DELETE runs a delete statement and returns the affected count', () async {
    final client = FakeDatabaseClient(defaultAffectedRows: 3);
    final repo = proxy(client);

    final affected = await (repo as dynamic).deleteByLastNameJql('Lovelace');

    expect(affected, 3);
    final statement = client.recorded.single;
    expect(statement.sql, contains('DELETE FROM "users"'));
    expect(statement.sql, contains('"last_name" = ?'));
    expect(statement.parameters, ['Lovelace']);
  });

  test('declared stream query is lazy and yields mapped entities', () async {
    final client = FakeDatabaseClient(defaultRows: [row(1), row(2)]);
    final repo = proxy(client);

    final stream = (repo as dynamic).streamActiveJql(true) as Stream;
    expect(client.recorded, isEmpty, reason: 'nothing runs before listen');

    final collected = await stream.cast<TestUser>().toList();
    expect(collected.map((user) => user.id), [1, 2]);
    expect(client.recorded, hasLength(1));
  });

  test('derived stream query is lazy and yields mapped entities', () async {
    final client = FakeDatabaseClient(defaultRows: [row(1)]);
    final repo = proxy(client);

    final stream = (repo as dynamic).findByLastName('Lovelace') as Stream;
    expect(client.recorded, isEmpty, reason: 'nothing runs before listen');

    expect((await stream.cast<TestUser>().toList()).single.lastName, 'Lovelace');
    expect(client.recorded.single.sql, contains('"last_name" = ?'));
  });

  test('CRUD findAll returns a stream on a reactive-style contract', () async {
    final client = FakeDatabaseClient(defaultRows: [row(1), row(2)]);
    final repo = proxy(client);

    final stream = (repo as dynamic).findAll() as Stream;
    expect((await stream.cast<TestUser>().toList()).map((user) => user.id), [1, 2]);
  });

  test('reactive contract streams findAll and derived queries', () async {
    final client = FakeDatabaseClient(defaultRows: [row(1)]);
    final repo = ProxyableRepository(
      repositoryClass: Class<ReactiveUserRepository>(),
      metadata: users,
      client: client,
      dialect: const SqliteDialect(),
    );

    final all = (repo as dynamic).findAll() as Stream;
    expect((await all.cast<TestUser>().toList()).single.id, 1);

    final byEmail = (repo as dynamic).findByEmail('ada@example.com') as Stream;
    expect((await byEmail.cast<TestUser>().toList()).single.email, 'ada@example.com');
  });

  test('stream dynamic projection maps each element', () async {
    final client = FakeDatabaseClient(defaultRows: [row(1)]);
    final repo = proxy(client);

    final stream = (repo as dynamic).findByActiveTrue(Class<StreamUserView>()) as Stream;
    final projected = await stream.cast<StreamUserView>().toList();

    expect(projected.single, isA<StreamUserView>());
    expect(projected.single.email, 'ada@example.com');
    expect(projected.single.age, 36);
  });
}
