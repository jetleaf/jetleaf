// test/sqlite_transaction_test.dart
//
// Real transaction behavior on an in-memory SQLite database: commit,
// rollback, nested transactions through savepoints and explicit savepoints.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';
import 'package:test/test.dart';

void main() {
  late SqliteDatabaseClient client;

  setUp(() async {
    client = SqliteDatabaseClient.open(SqliteConnectionConfig.inMemory());
    await client.execute('CREATE TABLE events (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)');
  });

  tearDown(() async {
    await client.close();
  });

  Future<List<String>> names() async {
    final result = await client.query('SELECT name FROM events ORDER BY id');
    return [for (final row in result.getRows()) row['name'] as String];
  }

  group('root transaction', () {
    test('commit makes changes durable', () async {
      await client.beginTransaction();
      await client.execute('INSERT INTO events (name) VALUES (?)', parameters: ['kept']);
      await client.commitTransaction();

      expect(await names(), ['kept']);
    });

    test('rollback discards changes', () async {
      await client.beginTransaction();
      await client.execute('INSERT INTO events (name) VALUES (?)', parameters: ['gone']);
      await client.rollbackTransaction();

      expect(await names(), isEmpty);
    });

    test('commit and rollback without a transaction are no-ops', () async {
      await client.commitTransaction();
      await client.rollbackTransaction();

      expect(await names(), isEmpty);
    });
  });

  group('nested transactions', () {
    test('inner rollback keeps the outer transaction', () async {
      await client.beginTransaction();
      await client.execute('INSERT INTO events (name) VALUES (?)', parameters: ['outer']);

      await client.beginTransaction(); // savepoint
      await client.execute('INSERT INTO events (name) VALUES (?)', parameters: ['inner']);
      await client.rollbackTransaction(); // back to savepoint

      await client.commitTransaction();

      expect(await names(), ['outer']);
    });

    test('inner commit is released by the outer commit', () async {
      await client.beginTransaction();
      await client.beginTransaction();
      await client.execute('INSERT INTO events (name) VALUES (?)', parameters: ['nested']);
      await client.commitTransaction();
      await client.commitTransaction();

      expect(await names(), ['nested']);
    });
  });

  group('savepoints', () {
    test('are supported and can be rolled back and released', () async {
      expect(client.supportsSavepoints(), isTrue);

      await client.beginTransaction();
      await client.execute('INSERT INTO events (name) VALUES (?)', parameters: ['a']);
      await client.createSavepoint('s1');
      await client.execute('INSERT INTO events (name) VALUES (?)', parameters: ['b']);
      await client.rollbackToSavepoint('s1');
      await client.execute('INSERT INTO events (name) VALUES (?)', parameters: ['c']);
      await client.releaseSavepoint('s1');
      await client.commitTransaction();

      expect(await names(), ['a', 'c']);
    });

    test('require an active transaction', () async {
      await expectLater(
        client.createSavepoint('s1'),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('reject an empty name', () async {
      await client.beginTransaction();
      await expectLater(
        client.createSavepoint('   '),
        throwsA(isA<IllegalArgumentException>()),
      );
      await client.rollbackTransaction();
    });
  });
}
