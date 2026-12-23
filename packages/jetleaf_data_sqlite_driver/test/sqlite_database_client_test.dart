// test/sqlite_database_client_test.dart
//
// Exercise the real SqliteDatabaseClient against a private in-memory SQLite
// database: DDL/DML, parameter binding, error translation, read-only mode,
// isolation, generated ids, the document capability and close semantics.

import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';
import 'package:test/test.dart';

void main() {
  late SqliteDatabaseClient client;

  setUp(() async {
    client = SqliteDatabaseClient.open(SqliteConnectionConfig.inMemory());
    await client.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        score REAL,
        active INTEGER,
        created_at TEXT,
        nickname TEXT,
        payload BLOB
      )
    ''');
  });

  tearDown(() async {
    await client.close();
  });

  group('capabilities', () {
    test('supports SQL but not documents', () {
      expect(client.supportsSql(), isTrue);
      expect(client.supportsDocuments(), isFalse);
    });

    test('is valid while open', () async {
      expect(await client.isValid(), isTrue);
    });

    test('document operations are unsupported', () {
      expect(
        () => client.insertDocument('users', {'name': 'Ada'}),
        throwsA(isA<UnsupportedOperationException>()),
      );
      expect(
        () => client.findDocuments('users', {}),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });
  });

  group('statements', () {
    test('inserts and selects rows', () async {
      final affected = await client.execute(
        'INSERT INTO users (name, score) VALUES (?, ?)',
        parameters: ['Ada', 9.5],
      );
      expect(affected, 1);

      final result = await client.query('SELECT id, name, score FROM users');
      expect(result.getLength(), 1);
      expect(result.getFirst(), {'id': 1, 'name': 'Ada', 'score': 9.5});
    });

    test('binds every supported parameter type', () async {
      final payload = Uint8List.fromList([1, 2, 3]);
      await client.execute(
        'INSERT INTO users (name, score, active, created_at, nickname, payload) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        parameters: [
          'Grace',
          10,
          true,
          DateTime.utc(2025, 1, 2, 3, 4, 5),
          _Nickname.hopper,
          payload,
        ],
      );

      final row = (await client.query('SELECT * FROM users')).getFirst()!;
      expect(row['name'], 'Grace');
      expect(row['score'], 10);
      expect(row['active'], 1);
      expect(row['created_at'], DateTime.utc(2025, 1, 2, 3, 4, 5).toIso8601String());
      expect(row['nickname'], 'hopper');
      expect(row['payload'], equals([1, 2, 3]));
    });

    test('binds null', () async {
      await client.execute(
        'INSERT INTO users (name, score) VALUES (?, ?)',
        parameters: ['Null', null],
      );
      final row = (await client.query('SELECT score FROM users')).getFirst()!;
      expect(row['score'], isNull);
    });

    test('rejects a value SQLite cannot bind', () async {
      await expectLater(
        client.execute('INSERT INTO users (name) VALUES (?)', parameters: [Object()]),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('reports affected rows for updates and deletes', () async {
      await client.execute("INSERT INTO users (name) VALUES ('a'), ('b'), ('c')");

      expect(await client.execute("UPDATE users SET score = 1 WHERE name IN ('a','b')"), 2);
      expect(await client.execute('DELETE FROM users WHERE name = ?', parameters: ['c']), 1);
    });

    test('tracks the last inserted id', () async {
      expect(await client.getLastInsertId(), isNull);

      await client.execute('INSERT INTO users (name) VALUES (?)', parameters: ['first']);
      expect(await client.getLastInsertId(), 1);

      await client.execute('INSERT INTO users (name) VALUES (?)', parameters: ['second']);
      expect(await client.getLastInsertId(), 2);
      expect(await client.lastInsertId(), 2);
    });

    test('returns rows from INSERT ... RETURNING through query', () async {
      final result = await client.query(
        'INSERT INTO users (name) VALUES (?) RETURNING id, name',
        parameters: ['returned'],
      );
      expect(result.getFirst(), {'id': 1, 'name': 'returned'});
    });
  });

  group('error translation', () {
    test('missing table becomes BadSqlGrammarException', () async {
      await expectLater(
        client.query('SELECT * FROM missing_table'),
        throwsA(isA<BadSqlGrammarException>()),
      );
    });

    test('unique violation becomes DuplicateKeyException', () async {
      await client.execute('CREATE TABLE unique_names (name TEXT UNIQUE)');
      await client.execute('INSERT INTO unique_names (name) VALUES (?)', parameters: ['x']);

      await expectLater(
        client.execute('INSERT INTO unique_names (name) VALUES (?)', parameters: ['x']),
        throwsA(isA<DuplicateKeyException>()),
      );
    });

    test('syntax error becomes BadSqlGrammarException', () async {
      await expectLater(
        client.execute('NOT VALID SQL'),
        throwsA(isA<BadSqlGrammarException>()),
      );
    });
  });

  group('session settings', () {
    test('read-only mode rejects writes until it is cleared', () async {
      await client.setReadOnly(true);

      await expectLater(
        client.execute("INSERT INTO users (name) VALUES ('blocked')"),
        throwsA(isA<DataAccessException>()),
      );

      await client.setReadOnly(false);
      expect(await client.execute("INSERT INTO users (name) VALUES ('allowed')"), 1);
    });

    test('isolation maps to PRAGMA read_uncommitted', () async {
      expect(client.supportsIsolationLevels(), isTrue);

      await client.setIsolationLevel(Isolation.readUncommitted);
      expect((await client.query('PRAGMA read_uncommitted')).getFirst()!['read_uncommitted'], 1);

      await client.setIsolationLevel(Isolation.serializable);
      expect((await client.query('PRAGMA read_uncommitted')).getFirst()!['read_uncommitted'], 0);
    });

    test('foreign keys are enforced by default', () async {
      await client.execute('CREATE TABLE parent (id INTEGER PRIMARY KEY)');
      await client.execute('CREATE TABLE child (parent_id INTEGER REFERENCES parent(id))');

      await expectLater(
        client.execute('INSERT INTO child (parent_id) VALUES (99)'),
        throwsA(isA<DataAccessException>()),
      );
    });
  });

  group('lifecycle', () {
    test('close is idempotent and operations after it fail', () async {
      await client.close();
      await client.close();

      expect(client.isClosed(), isTrue);
      await expectLater(
        client.query('SELECT 1'),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('a non-owning client leaves a shared handle open', () async {
      final handle = client.getHandle();
      final lease = SqliteDatabaseClient(handle, ownsHandle: false);

      await lease.close();
      expect(lease.isClosed(), isTrue);

      // The original client still owns and can use the handle.
      expect(await client.query('SELECT 1 AS one').then((r) => r.getFirst()!['one']), 1);
    });
  });
}

enum _Nickname { hopper }
