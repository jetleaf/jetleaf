// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart'
    show IllegalArgumentException, IllegalStateException;
import 'package:jetleaf_data/jetleaf_data.dart'
    show DuplicateKeyException, Isolation;
import 'package:jetleaf_data_mysql_driver/mysql.dart';
import 'package:jetleaf_data_mysql_driver/src/mysql_raw_connection.dart';
import 'package:mysql1/mysql1.dart' show MySqlClientError;
import 'package:test/test.dart';

final class _FakeRawConnection implements MySqlRawConnection {
  _FakeRawConnection({List<MySqlRawResult> results = const [], this.error})
    : _results = [...results];

  final List<MySqlRawResult> _results;
  final List<(String, List<Object?>)> calls = [];
  Object? error;
  bool closed = false;

  @override
  Future<MySqlRawResult> run(String sql, List<Object?> parameters) async {
    calls.add((sql, parameters));
    if (error != null) throw error!;
    if (_results.isEmpty) return const MySqlRawResult();
    return _results.removeAt(0);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

void main() {
  group('capabilities', () {
    test('advertises SQL, transactions and savepoints but not documents', () {
      final client = MySqlDatabaseClient(_FakeRawConnection());

      expect(client.supportsSql(), isTrue);
      expect(client.supportsDocuments(), isFalse);
      expect(client.supportsIsolationLevels(), isTrue);
      expect(client.supportsSavepoints(), isTrue);
    });
  });

  group('row and parameter mapping', () {
    test('query maps rows and forwards the statement and parameters', () async {
      final raw = _FakeRawConnection(
        results: [
          const MySqlRawResult(
            rows: [
              {'id': 1, 'name': 'ada'},
              {'id': 2, 'name': 'grace'},
            ],
            affectedRows: 2,
            insertId: 7,
          ),
        ],
      );
      final client = MySqlDatabaseClient(raw);

      final result = await client.query(
        'SELECT id, name FROM users WHERE active = ?',
        parameters: [true],
      );

      expect(result.getRows(), [
        {'id': 1, 'name': 'ada'},
        {'id': 2, 'name': 'grace'},
      ]);
      expect(result.getAffectedRows(), 2);
      expect(result.getTotalRows(), 2);
      expect(
        raw.calls.single.$1,
        'SELECT id, name FROM users WHERE active = ?',
      );
      expect(raw.calls.single.$2, [true]);
      expect(await client.getLastInsertId(), 7);
    });

    test(
      'execute returns the affected count and records the generated key',
      () async {
        final raw = _FakeRawConnection(
          results: [const MySqlRawResult(affectedRows: 3, insertId: 42)],
        );
        final client = MySqlDatabaseClient(raw);

        expect(
          await client.execute(
            'UPDATE users SET active = ?',
            parameters: [false],
          ),
          3,
        );
        expect(await client.getLastInsertId(), 42);
        expect(await client.lastInsertId(), 42);
      },
    );

    test('normalizes enums, date times and collections before binding', () async {
      final utc = DateTime.utc(2026, 1, 2, 3, 4, 5);
      final raw = _FakeRawConnection();
      final client = MySqlDatabaseClient(raw);

      await client.execute(
        'INSERT INTO events (flag, at, color, payload, tags) VALUES (?, ?, ?, ?, ?)',
        parameters: [
          true,
          utc,
          Isolation.readCommitted,
          {'a': 1, 'when': utc},
          [1, 2],
        ],
      );

      expect(raw.calls.single.$2, [
        true,
        utc,
        'readCommitted',
        '{"a":1,"when":"2026-01-02T03:04:05.000Z"}',
        '[1,2]',
      ]);
    });
  });

  group('transactions and savepoints', () {
    test(
      'nested begin creates a savepoint and nested commit releases it',
      () async {
        final raw = _FakeRawConnection();
        final client = MySqlDatabaseClient(raw);

        await client.beginTransaction();
        await client.beginTransaction();
        await client.commitTransaction();
        await client.commitTransaction();

        expect(raw.calls.map((call) => call.$1), [
          'START TRANSACTION',
          'SAVEPOINT jetleaf_sp_0',
          'RELEASE SAVEPOINT jetleaf_sp_0',
          'COMMIT',
        ]);
      },
    );

    test('nested rollback returns to and releases the savepoint', () async {
      final raw = _FakeRawConnection();
      final client = MySqlDatabaseClient(raw);

      await client.beginTransaction();
      await client.beginTransaction();
      await client.rollbackTransaction();
      await client.rollbackTransaction();

      expect(raw.calls.map((call) => call.$1), [
        'START TRANSACTION',
        'SAVEPOINT jetleaf_sp_0',
        'ROLLBACK TO SAVEPOINT jetleaf_sp_0',
        'RELEASE SAVEPOINT jetleaf_sp_0',
        'ROLLBACK',
      ]);
    });

    test('explicit savepoints are issued in order', () async {
      final raw = _FakeRawConnection();
      final client = MySqlDatabaseClient(raw);

      await client.beginTransaction();
      await client.createSavepoint('manual');
      await client.rollbackToSavepoint('manual');
      await client.releaseSavepoint('manual');

      expect(raw.calls.map((call) => call.$1), [
        'START TRANSACTION',
        'SAVEPOINT manual',
        'ROLLBACK TO SAVEPOINT manual',
        'RELEASE SAVEPOINT manual',
      ]);
    });

    test('savepoint operations require an active transaction', () async {
      final client = MySqlDatabaseClient(_FakeRawConnection());

      await expectLater(
        client.createSavepoint('sp'),
        throwsA(isA<IllegalStateException>()),
      );
      await expectLater(
        client.rollbackToSavepoint('sp'),
        throwsA(isA<IllegalStateException>()),
      );
      await expectLater(
        client.releaseSavepoint('sp'),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('rejects a savepoint name that is not an identifier', () async {
      final raw = _FakeRawConnection();
      final client = MySqlDatabaseClient(raw);

      await client.beginTransaction();
      await expectLater(
        client.createSavepoint('bad name'),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(raw.calls.map((call) => call.$1), ['START TRANSACTION']);
    });

    test('sets session read-only mode and isolation level', () async {
      final raw = _FakeRawConnection();
      final client = MySqlDatabaseClient(raw);

      await client.setReadOnly(true);
      await client.setIsolationLevel(Isolation.serializable);
      await client.setReadOnly(false);

      expect(raw.calls.map((call) => call.$1), [
        'SET SESSION TRANSACTION READ ONLY',
        'SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE',
        'SET SESSION TRANSACTION READ WRITE',
      ]);
    });

    test('maps every isolation level to a MySQL clause', () async {
      final raw = _FakeRawConnection();
      final client = MySqlDatabaseClient(raw);

      for (final isolation in Isolation.values) {
        await client.setIsolationLevel(isolation);
      }

      expect(raw.calls.map((call) => call.$1), [
        'SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ',
        'SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED',
        'SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED',
        'SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ',
        'SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE',
      ]);
    });
  });

  group('lifecycle and errors', () {
    test(
      'close rolls back an open transaction and closes the connection',
      () async {
        final raw = _FakeRawConnection();
        final client = MySqlDatabaseClient(raw);

        await client.beginTransaction();
        await client.close();

        expect(raw.calls.map((call) => call.$1), [
          'START TRANSACTION',
          'ROLLBACK',
        ]);
        expect(raw.closed, isTrue);
      },
    );

    test('close is idempotent', () async {
      final raw = _FakeRawConnection();
      final client = MySqlDatabaseClient(raw);

      await client.close();
      await client.close();

      expect(raw.closed, isTrue);
    });

    test('operations after close throw IllegalStateException', () async {
      final client = MySqlDatabaseClient(_FakeRawConnection());
      await client.close();

      await expectLater(
        client.query('SELECT 1'),
        throwsA(isA<IllegalStateException>()),
      );
      await expectLater(
        client.execute('DELETE FROM users'),
        throwsA(isA<IllegalStateException>()),
      );
      await expectLater(
        client.beginTransaction(),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test(
      'translates driver errors into the Jetleaf exception hierarchy',
      () async {
        final raw = _FakeRawConnection(
          error: MySqlClientError('Duplicate entry 1 for key PRIMARY'),
        );
        final client = MySqlDatabaseClient(raw);

        await expectLater(
          client.execute('INSERT INTO users (id) VALUES (?)', parameters: [1]),
          throwsA(isA<DuplicateKeyException>()),
        );
      },
    );
  });
}
