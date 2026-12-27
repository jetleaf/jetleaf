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

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/annotation.dart' show Isolation;
import 'package:jetleaf_data/jetleaf_data.dart' show DataAccessException;
import 'package:jetleaf_data_postgres_driver/postgres.dart';
import 'package:jetleaf_data_postgres_driver/src/postgres_session.dart';
import 'package:test/test.dart';

void main() {
  late FakePostgresSession session;
  late PostgresDatabaseClient client;

  setUp(() {
    session = FakePostgresSession();
    client = PostgresDatabaseClient(
      const PostgresConnectionConfig(database: 'app'),
      opener: (_) async => session,
    );
  });

  tearDown(() async {
    await client.close();
  });

  group('row mapping', () {
    test('maps driver rows into a QueryResult', () async {
      session.enqueue(PostgresStatementResult(
        rows: [
          {'id': 1, 'name': 'ada'},
          {'id': 2, 'name': 'grace'},
        ],
        affectedRows: 2,
      ));

      final result = await client.query('SELECT id, name FROM users');

      expect(result.getRows(), [
        {'id': 1, 'name': 'ada'},
        {'id': 2, 'name': 'grace'},
      ]);
      expect(result.getAffectedRows(), 2);
      expect(result.getTotalRows(), 2);
    });

    test('reports the affected count for a mutation', () async {
      session.enqueue(PostgresStatementResult(rows: const [], affectedRows: 3));

      expect(await client.execute('DELETE FROM users'), 3);
    });
  });

  group('parameter mapping', () {
    test('binds parameters positionally and sends enums by name', () async {
      session.enqueue(PostgresStatementResult(rows: const [], affectedRows: 1));

      await client.query(
        r'INSERT INTO users (id, name, color) VALUES ($1, $2, $3)',
        parameters: [7, 'ada', _Color.green],
      );

      expect(session.calls.single.value, [7, 'ada', 'green']);
    });

    test('passes null and common scalar values through unchanged', () async {
      final now = DateTime.utc(2026, 1, 2);
      session.enqueue(PostgresStatementResult(rows: const [], affectedRows: 0));

      await client.query(
        r'SELECT $1, $2, $3',
        parameters: [null, 1.5, now],
      );

      expect(session.calls.single.value, [null, 1.5, now]);
    });
  });

  group('generated keys', () {
    test('records a single-column integer result', () async {
      session.enqueue(PostgresStatementResult(
        rows: [
          {'id': 42},
        ],
        affectedRows: 1,
      ));

      await client.query(r'INSERT INTO users (name) VALUES ($1) RETURNING id', parameters: ['ada']);

      expect(await client.getLastInsertId(), 42);
    });

    test('ignores results that are not a single integer column', () async {
      session.enqueue(PostgresStatementResult(
        rows: [
          {'id': 42},
        ],
        affectedRows: 1,
      ));
      await client.query(r'INSERT INTO users (name) VALUES ($1) RETURNING id', parameters: ['ada']);

      session.enqueue(PostgresStatementResult(
        rows: [
          {'id': 43, 'name': 'grace'},
        ],
        affectedRows: 1,
      ));
      await client.query('SELECT id, name FROM users');

      expect(await client.getLastInsertId(), 42);
    });
  });

  group('transaction state machine', () {
    test('nests transactions as savepoints', () async {
      await client.beginTransaction();
      await client.beginTransaction();
      expect(client.getTransactionDepth(), 2);

      await client.commitTransaction();
      await client.commitTransaction();

      expect(session.sql, [
        'BEGIN',
        'SAVEPOINT jetleaf_sp_1',
        'RELEASE SAVEPOINT jetleaf_sp_1',
        'COMMIT',
      ]);
      expect(client.getTransactionDepth(), 0);
    });

    test('rolls a nested frame back to its savepoint', () async {
      await client.beginTransaction();
      await client.beginTransaction();

      await client.rollbackTransaction();

      expect(session.sql, [
        'BEGIN',
        'SAVEPOINT jetleaf_sp_1',
        'ROLLBACK TO SAVEPOINT jetleaf_sp_1',
        'RELEASE SAVEPOINT jetleaf_sp_1',
      ]);
      expect(client.getTransactionDepth(), 1);
    });

    test('commit and rollback outside a transaction are no-ops', () async {
      await client.commitTransaction();
      await client.rollbackTransaction();

      expect(session.calls, isEmpty);
    });

    test('applies isolation and read-only when beginning', () async {
      await client.setIsolationLevel(Isolation.serializable);
      await client.setReadOnly(true);

      await client.beginTransaction();

      expect(session.sql, ['BEGIN ISOLATION LEVEL SERIALIZABLE READ ONLY']);
    });

    test('applies read-only and isolation inside a transaction', () async {
      await client.beginTransaction();

      await client.setReadOnly(true);
      await client.setIsolationLevel(Isolation.repeatableRead);

      expect(session.sql, [
        'BEGIN',
        'SET TRANSACTION READ ONLY',
        'SET TRANSACTION ISOLATION LEVEL REPEATABLE READ',
      ]);
    });

    test('resetTransactionState rolls back and clears the flags', () async {
      await client.beginTransaction();
      await client.setReadOnly(true);

      await client.resetTransactionState();

      expect(client.getTransactionDepth(), 0);
      expect(client.isReadOnly(), isFalse);
      expect(client.getIsolation(), Isolation.defaultIsolation);
      expect(session.sql.last, 'ROLLBACK');
    });

    test('close rolls an open transaction back and closes the session', () async {
      await client.beginTransaction();

      await client.close();

      expect(session.sql.last, 'ROLLBACK');
      expect(session.closed, isTrue);
    });
  });

  group('savepoints', () {
    test('issues explicit savepoint statements', () async {
      await client.createSavepoint('before_update');
      await client.rollbackToSavepoint('before_update');
      await client.releaseSavepoint('before_update');

      expect(session.sql, [
        'SAVEPOINT before_update',
        'ROLLBACK TO SAVEPOINT before_update',
        'RELEASE SAVEPOINT before_update',
      ]);
    });

    test('rejects a name that is not an SQL identifier', () async {
      expect(
        () => client.createSavepoint('bad; DROP TABLE users'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('capabilities and errors', () {
    test('advertises SQL, isolation and savepoints but not documents', () {
      expect(client.supportsSql(), isTrue);
      expect(client.supportsDocuments(), isFalse);
      expect(client.supportsIsolationLevels(), isTrue);
      expect(client.supportsSavepoints(), isTrue);
    });

    test('translates raw driver errors', () async {
      session.error = Exception('boom');

      expect(() => client.query('SELECT 1'), throwsA(isA<DataAccessException>()));
    });

    test('rejects operations after close', () async {
      await client.close();

      expect(() => client.query('SELECT 1'), throwsA(isA<IllegalStateException>()));
    });
  });
}

enum _Color { green }

final class FakePostgresSession implements PostgresSession {
  final List<MapEntry<String, List<Object?>>> calls = [];
  final List<PostgresStatementResult> _results = [];

  Object? error;
  bool closed = false;

  void enqueue(PostgresStatementResult result) => _results.add(result);

  List<String> get sql => [for (final call in calls) call.key];

  @override
  Future<PostgresStatementResult> execute(String sql, {List<Object?> parameters = const []}) async {
    calls.add(MapEntry(sql, List<Object?>.of(parameters)));
    final failure = error;
    if (failure != null) throw failure;
    if (_results.isEmpty) {
      return PostgresStatementResult(rows: const [], affectedRows: 0);
    }
    return _results.removeAt(0);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}
