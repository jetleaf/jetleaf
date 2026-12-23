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

// test/postgres/supabase_postgres_database_client_test.dart
//
// Offline tests for SupabasePostgresDatabaseClient over a fake Session. They
// assert row mapping, parameter forwarding, error translation and the SQL the
// transaction methods emit; no Postgres server is involved.

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_supabase/postgres.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

void main() {
  group('SupabasePostgresDatabaseClient', () {
    test('the compatibility constructor builds the default implementation', () {
      final session = _FakeSession();

      final client = SupabasePostgresDatabaseClient(session);

      expect(client, isA<DefaultSupabasePostgresDatabaseClient>());
      expect(client.getSession(), same(session));
    });

    test('the default client factory creates the default implementation', () {
      final session = _FakeSession();

      final client = const DefaultSupabasePostgresDatabaseClientFactory().create(session);

      expect(client, isA<DefaultSupabasePostgresDatabaseClient>());
      expect(client.getSession(), same(session));
    });

    test('maps driver rows to column maps', () async {
      final session = _FakeSession()
        ..result = _result([
          {'id': 1, 'name': 'Ada'},
          {'id': 2, 'name': 'Grace'},
        ], affected: 2);
      final client = SupabasePostgresDatabaseClient(session);

      final result = await client.query('SELECT id, name FROM people');

      expect(result.getRows(), [
        {'id': 1, 'name': 'Ada'},
        {'id': 2, 'name': 'Grace'},
      ]);
      expect(result.getAffectedRows(), 2);
      expect(result.getTotalRows(), 2);
    });

    test('forwards positional parameters unchanged', () async {
      final session = _FakeSession();
      final client = SupabasePostgresDatabaseClient(session);

      await client.query(
        r'SELECT * FROM people WHERE age > $1 AND name = $2',
        parameters: [18, 'Ada'],
      );

      expect(session.executed.single.parameters, [18, 'Ada']);
    });

    test('execute returns the affected-row count', () async {
      final session = _FakeSession()..result = _result(const [], affected: 5);
      final client = SupabasePostgresDatabaseClient(session);

      expect(await client.execute('UPDATE people SET active = true'), 5);
    });

    test(
      'captures an integer generated key from a single-row result',
      () async {
        final session = _FakeSession()
          ..result = _result([
            {'id': 42},
          ]);
        final client = SupabasePostgresDatabaseClient(session);

        await client.query(
          r'INSERT INTO people (name) VALUES ($1) RETURNING id',
          parameters: ['Ada'],
        );

        expect(await client.getLastInsertId(), 42);
      },
    );

    test('translates driver errors into Jetleaf Data exceptions', () async {
      final session = _FakeSession()
        ..error = PgException(
          'duplicate key value violates unique constraint "people_pkey"',
        );
      final client = SupabasePostgresDatabaseClient(session);

      await expectLater(
        client.query(r'INSERT INTO people (id) VALUES ($1)', parameters: [1]),
        throwsA(isA<DuplicateKeyException>()),
      );
    });

    test('emits BEGIN and COMMIT for a transaction', () async {
      final session = _FakeSession();
      final client = SupabasePostgresDatabaseClient(session);

      await client.beginTransaction();
      await client.commitTransaction();

      expect(session.executed.map((call) => call.sql), ['BEGIN', 'COMMIT']);
    });

    test('applies isolation and read-only to the next transaction', () async {
      final session = _FakeSession();
      final client = SupabasePostgresDatabaseClient(session);

      await client.setIsolationLevel(Isolation.serializable);
      await client.setReadOnly(true);
      await client.beginTransaction();

      expect(
        session.executed.last.sql,
        'BEGIN ISOLATION LEVEL SERIALIZABLE READ ONLY',
      );
    });

    test('records savepoints and rejects an invalid identifier', () async {
      final session = _FakeSession();
      final client = SupabasePostgresDatabaseClient(session);

      await client.createSavepoint('sp_1');
      expect(session.executed.single.sql, 'SAVEPOINT sp_1');

      await expectLater(
        client.createSavepoint('sp; DROP TABLE people'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects operations after close', () async {
      final session = _FakeSession();
      final client = SupabasePostgresDatabaseClient(session, ownsSession: true);

      await client.close();

      await expectLater(
        client.query('SELECT 1'),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('reports SQL support and no document support', () {
      final client = SupabasePostgresDatabaseClient(_FakeSession());

      expect(client.supportsSql(), isTrue);
      expect(client.supportsDocuments(), isFalse);
      expect(client.supportsIsolationLevels(), isTrue);
      expect(client.supportsSavepoints(), isTrue);
    });
  });
}

/// One statement the fake session received.
final class _ExecutedStatement {
  final String sql;
  final Object? parameters;

  const _ExecutedStatement(this.sql, this.parameters);
}

/// A [Session] that answers from memory and records what it was asked.
final class _FakeSession implements Session {
  final List<_ExecutedStatement> executed = [];
  final Completer<void> _closed = Completer<void>();

  Result result = _result(const []);
  Object? error;

  @override
  bool get isOpen => true;

  @override
  Future<void> get closed => _closed.future;

  @override
  Future<Statement> prepare(Object query) {
    throw UnsupportedOperationException('prepare is not needed by these tests');
  }

  @override
  Future<Result> execute(
    Object query, {
    Object? parameters,
    bool ignoreRows = false,
    QueryMode? queryMode,
    Duration? timeout,
  }) async {
    executed.add(_ExecutedStatement('$query', parameters));
    final failure = error;
    if (failure != null) throw failure;
    return result;
  }

  @override
  Future<List<Result>> executeAll(
    Object query, {
    bool ignoreRows = false,
    Duration? timeout,
  }) async {
    executed.add(_ExecutedStatement('$query', null));
    final failure = error;
    if (failure != null) throw failure;
    return [result];
  }
}

/// Builds a driver [Result] from plain row maps.
Result _result(List<Map<String, Object?>> rows, {int affected = 0}) {
  final columns = rows.isEmpty ? const <String>[] : rows.first.keys.toList();
  final schema = ResultSchema([
    for (final column in columns)
      ResultSchemaColumn(
        typeOid: 25,
        type: Type.unspecified,
        columnName: column,
      ),
  ]);
  return Result(
    rows: [
      for (final row in rows)
        ResultRow(
          values: [for (final column in columns) row[column]],
          schema: schema,
        ),
    ],
    affectedRows: affected,
    schema: schema,
  );
}
