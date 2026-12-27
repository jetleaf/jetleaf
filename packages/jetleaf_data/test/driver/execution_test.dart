// test/driver/execution_test.dart
//
// Unit coverage for the driver execution helpers: cursors, batching,
// statement options, stored procedure calls and exception translation.
// Deliberately avoids the generated AOT registry and any real database.

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/driver/client/database_client.dart';
import 'package:jetleaf_data/src/driver/client/query_result.dart';
import 'package:jetleaf_data/src/driver/execution/batch_executor.dart';
import 'package:jetleaf_data/src/driver/execution/driver_exception_translator.dart';
import 'package:jetleaf_data/src/driver/execution/row_cursor.dart';
import 'package:jetleaf_data/src/driver/execution/statement_options.dart';
import 'package:jetleaf_data/src/driver/execution/stored_procedure_call.dart';
import 'package:jetleaf_data/src/exception/data_access_exception.dart';
import 'package:jetleaf_data/src/exception/resource_exception.dart';
import 'package:jetleaf_data/src/driver/template/database_exception_translator.dart';
import 'package:test/test.dart';

/// A recording [DatabaseClient] that serves canned results.
final class _FakeClient extends DatabaseClient {
  final List<String> statements = [];
  final List<List<Object?>> boundParameters = [];
  final Map<String, QueryResult> queryResults = {};
  final Map<String, int> affectedRows = {};

  QueryResult defaultResult = QueryResult.empty;

  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    statements.add(sql);
    boundParameters.add(parameters);
    return queryResults[sql] ?? defaultResult;
  }

  @override
  Future<int> execute(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    statements.add(sql);
    boundParameters.add(parameters);
    return affectedRows[sql] ?? 0;
  }
}

/// Matches errors containing [marker] and translates them with a known message.
final class _MarkerTranslator implements DriverExceptionTranslator {
  final String marker;

  const _MarkerTranslator(this.marker);

  @override
  bool supports(Object error) => error.toString().contains(marker);

  @override
  DataAccessException translate(
    Object error, {
    String? sql,
    List<Object?>? parameters,
  }) => DataAccessException('translated $marker', error);
}

void main() {
  group('RowCursor', () {
    test('materialized cursor walks rows once and then reports exhaustion', () async {
      final cursor = MaterializedRowCursor.fromRows([
        {'id': 1},
        {'id': 2},
      ]);

      expect(cursor.getLength(), 2);
      expect(cursor.getPosition(), 0);
      expect(await cursor.nextRow(), {'id': 1});
      expect(cursor.getPosition(), 1);

      // The stream continues where nextRow stopped.
      expect(await cursor.rows().toList(), [
        {'id': 2},
      ]);
      expect(await cursor.nextRow(), isNull);
    });

    test('materialized cursor reads a QueryResult without copying rows', () async {
      final result = QueryResult.fromRows([
        {'name': 'Ada'},
      ]);
      final cursor = MaterializedRowCursor(result);

      expect(await cursor.nextRow(), {'name': 'Ada'});
    });

    test('close is idempotent and stops the stream', () async {
      final cursor = MaterializedRowCursor.fromRows([
        {'id': 1},
      ]);

      await cursor.close();
      await cursor.close();

      expect(cursor.isClosed(), isTrue);
      expect(await cursor.nextRow(), isNull);
      expect(await cursor.rows().toList(), isEmpty);
    });

    test('DatabaseClient.openCursor materializes by default', () async {
      final client = _FakeClient()
        ..defaultResult = QueryResult.fromRows([
          {'id': 7},
        ]);

      expect(client.supportsStreaming(), isFalse);

      final cursor = await client.openCursor('SELECT id FROM t', parameters: [1]);
      expect(await cursor.nextRow(), {'id': 7});
      expect(client.statements, ['SELECT id FROM t']);
      expect(client.boundParameters, [
        [1],
      ]);
    });

    test('openCursor throws only when streaming is required', () async {
      final client = _FakeClient();

      await expectLater(
        client.openCursor('SELECT 1', requireStreaming: true),
        throwsA(isA<UnsupportedOperationException>()),
      );
      expect(client.statements, isEmpty);
    });

    test('findDocumentsWithOptions rejects hints it cannot apply', () async {
      final client = _FakeClient();

      expect(
        () => client.findDocumentsWithOptions(
          'users',
          {},
          options: const StatementOptions(hints: {'hint': 'idx_email'}),
        ),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });
  });

  group('StatementOptions', () {
    test('stores every option and reports presence', () {
      const options = StatementOptions(
        fetchSize: 250,
        queryTimeout: Duration(seconds: 30),
        maxRows: 1000,
      );

      expect(options.getFetchSize(), 250);
      expect(options.getQueryTimeout(), const Duration(seconds: 30));
      expect(options.getMaxRows(), 1000);
      expect(options.hasFetchSize(), isTrue);
      expect(options.hasQueryTimeout(), isTrue);
      expect(options.hasMaxRows(), isTrue);

      expect(StatementOptions.defaults.hasFetchSize(), isFalse);
      expect(StatementOptions.defaults.getMaxRows(), isNull);
    });

    test('is value-equal and supports copyWith', () {
      const options = StatementOptions(fetchSize: 10);
      const same = StatementOptions(fetchSize: 10);
      final changed = options.copyWith(fetchSize: 20, maxRows: 5);

      expect(options, equals(same));
      expect(options.hashCode, same.hashCode);
      expect(changed.getFetchSize(), 20);
      expect(changed.getMaxRows(), 5);
      expect(options.getFetchSize(), 10);
    });

    test('carries engine hints', () {
      const options = StatementOptions(hints: {'hint': 'idx_email', 'maxTimeMS': '50'});

      expect(options.hasHints(), isTrue);
      expect(options.getHints(), {'hint': 'idx_email', 'maxTimeMS': '50'});
      expect(options, const StatementOptions(hints: {'hint': 'idx_email', 'maxTimeMS': '50'}));
      expect(StatementOptions.defaults.hasHints(), isFalse);
    });

    test('DatabaseClient option methods delegate to query and execute', () async {
      final client = _FakeClient();
      const options = StatementOptions(fetchSize: 5, maxRows: 2);

      await client.queryWithOptions('SELECT 1', parameters: ['a'], options: options);
      await client.executeWithOptions('UPDATE t', parameters: ['b'], options: options);

      expect(client.statements, ['SELECT 1', 'UPDATE t']);
      expect(client.boundParameters, [
        ['a'],
        ['b'],
      ]);
    });
  });

  group('BatchExecutor', () {
    test('runs statements in order and aggregates per-statement counts', () async {
      final client = _FakeClient()
        ..affectedRows['INSERT a'] = 1
        ..affectedRows['INSERT b'] = 3
        ..affectedRows['INSERT c'] = 2;

      final batch = DefaultBatchExecutor(client)
        ..add('INSERT a', parameters: [1])
        ..add('INSERT b')
        ..add('INSERT c', parameters: ['x', 'y']);

      expect(batch.getStatements().map((statement) => statement.getSql()), [
        'INSERT a',
        'INSERT b',
        'INSERT c',
      ]);

      final counts = await batch.execute();

      expect(counts, [1, 3, 2]);
      expect(batch.getStatementResults(), [1, 3, 2]);
      expect(batch.getAffectedRows(), 6);
      expect(client.statements, ['INSERT a', 'INSERT b', 'INSERT c']);
      expect(client.boundParameters, [
        [1],
        [],
        ['x', 'y'],
      ]);
    });

    test('adding a statement resets the previous results', () async {
      final client = _FakeClient()..affectedRows['A'] = 4;
      final batch = DefaultBatchExecutor(client)..add('A');

      expect(await batch.execute(), [4]);
      expect(batch.getAffectedRows(), 4);

      batch.add('B');
      expect(batch.getStatementResults(), isEmpty);
      expect(batch.getAffectedRows(), 0);
    });

    test('clear empties the queue and the results', () async {
      final client = _FakeClient()..affectedRows['A'] = 1;
      final batch = DefaultBatchExecutor(client)
        ..add('A')
        ..add('B');

      await batch.execute();
      batch.clear();

      expect(batch.getStatements(), isEmpty);
      expect(batch.getStatementResults(), isEmpty);
      expect(batch.getAffectedRows(), 0);
    });

    test('a failing statement stops the batch and keeps earlier counts', () async {
      final batch = DefaultBatchExecutor(_FailingClient());

      batch.add('OK');
      batch.add('BOOM');
      batch.add('NEVER');

      await expectLater(batch.execute(), throwsA(isA<StateError>()));
      expect(batch.getStatementResults(), [1]);
      expect(batch.getAffectedRows(), 1);
    });
  });

  group('StoredProcedureCall', () {
    test('collects positional and named parameters', () {
      final call = SimpleStoredProcedureCall('transfer_funds')
        ..addParameter(100)
        ..addParameter('USD')
        ..addNamedParameter('from', 'A-1')
        ..addNamedParameter('to', 'B-2');

      expect(call.getProcedureName(), 'transfer_funds');
      expect(call.getParameters(), [100, 'USD']);
      expect(call.getNamedParameters(), {'from': 'A-1', 'to': 'B-2'});
      expect(() => call.getParameters().add(1), throwsUnsupportedError);
      expect(() => call.getNamedParameters()['x'] = 1, throwsUnsupportedError);
    });

    test('withParameters preloads positional values', () {
      final call = SimpleStoredProcedureCall.withParameters('p', [1, 2]);

      expect(call.getParameters(), [1, 2]);
    });

    test('rejects an empty procedure name', () {
      expect(() => SimpleStoredProcedureCall(''), throwsA(isA<IllegalArgumentException>()));
    });

    test('is value-equal over name and bindings', () {
      final left = SimpleStoredProcedureCall('p')
        ..addParameter(1)
        ..addNamedParameter('a', 'x');
      final right = SimpleStoredProcedureCall('p')
        ..addParameter(1)
        ..addNamedParameter('a', 'x');

      expect(left, equals(right));
      expect(left.hashCode, right.hashCode);
    });
  });

  group('TranslatorRegistry', () {
    test('uses the first matching translator', () {
      final registry = TranslatorRegistry()
          .register(const _MarkerTranslator('unique'))
          .register(const _MarkerTranslator('syntax'));

      final translated = registry.translate('unique constraint violated');

      expect(translated.message, contains('unique'));
      expect(registry.canTranslate('syntax error'), isTrue);
      expect(registry.canTranslate('something else'), isFalse);
    });

    test('falls back to the default translator when nothing matches', () {
      final registry = TranslatorRegistry();

      final translated = registry.translate(TimeoutException('slow query'));

      expect(translated, isA<QueryTimeoutException>());
    });

    test('honours a custom fallback', () {
      final registry = TranslatorRegistry(fallback: const _MarkerTranslator('custom'));

      expect(registry.translate('anything').message, contains('custom'));
    });

    test('register returns a new registry and leaves the original unchanged', () {
      final empty = TranslatorRegistry();
      final extended = empty.register(const _MarkerTranslator('unique'));

      expect(empty.getTranslators(), isEmpty);
      expect(extended.getTranslators(), hasLength(1));
      expect(extended.getFallback(), isA<DefaultDatabaseExceptionTranslator>());
    });

    test('is value-equal over translators and fallback', () {
      const translator = _MarkerTranslator('unique');

      expect(
        TranslatorRegistry(translators: [translator]),
        equals(TranslatorRegistry(translators: [translator])),
      );
    });
  });
}

/// A client whose `BOOM` statement always fails.
final class _FailingClient extends DatabaseClient {
  @override
  Future<QueryResult> query(
    String sql, {
    List<Object?> parameters = const [],
  }) async => QueryResult.empty;

  @override
  Future<int> execute(
    String sql, {
    List<Object?> parameters = const [],
  }) async {
    if (sql == 'BOOM') {
      throw StateError('boom');
    }
    return 1;
  }
}