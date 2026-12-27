// test/testing/in_memory_document_client_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/driver.dart' show TailableQueryClient;
import 'package:jetleaf_data_mongo/testing.dart';
import 'package:test/test.dart';

void main() {
  late InMemoryDocumentClient client;

  setUp(() {
    client = InMemoryDocumentClient();
  });

  group('document operations', () {
    test('insert generates ids and stores documents', () async {
      final first = await client.insertDocument('users', {'name': 'Ada'});
      final second = await client.insertDocument('users', {'name': 'Grace', '_id': 'custom'});

      expect(first['_id'], 'doc-1');
      expect(second['_id'], 'custom');
      expect(client.sizeOf('users'), 2);
      expect(client.documentsOf('users').map((document) => document['name']), ['Ada', 'Grace']);
    });

    test('insert returns a copy, not the stored document', () async {
      final stored = await client.insertDocument('users', {'name': 'Ada'});
      stored['name'] = 'mutated';

      expect(client.documentsOf('users').single['name'], 'Ada');
    });

    test('update applies operators to matching documents', () async {
      client.seed('users', [
        {'name': 'Ada', 'age': 36, 'tags': ['math']},
        {'name': 'Bob', 'age': 12},
      ]);

      final affected = await client.updateDocuments(
        'users',
        {'age': {'\$gte': 18}},
        {
          '\$set': {'role': 'adult'},
          '\$inc': {'age': 1},
          '\$push': {'tags': 'promoted'},
        },
      );

      expect(affected, 1);
      expect(client.documentsOf('users').first, {
        'name': 'Ada',
        'age': 37,
        'tags': ['math', 'promoted'],
        'role': 'adult',
      });
      expect(client.documentsOf('users').last['age'], 12);
    });

    test('update rejects an empty update document', () async {
      expect(
        () => client.updateDocuments('users', {}, {}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('delete removes matches and reports the count', () async {
      client.seed('users', [
        {'name': 'Ada', 'active': true},
        {'name': 'Bob', 'active': false},
        {'name': 'Cy', 'active': true},
      ]);

      expect(await client.deleteDocuments('users', {'active': true}), 2);
      expect(client.documentsOf('users').single['name'], 'Bob');
    });

    test('count uses the filter', () async {
      client.seed('users', [
        {'age': 12},
        {'age': 36},
        {'age': 50},
      ]);

      expect(await client.countDocuments('users', {}), 3);
      expect(await client.countDocuments('users', {'age': {'\$gte': 18}}), 2);
    });
  });

  group('filters, sorts, limits', () {
    setUp(() {
      client.seed('people', [
        {'name': 'Ada', 'age': 36, 'address': {'city': 'London'}, 'tags': ['math', 'ops']},
        {'name': 'Bob', 'age': 20, 'address': {'city': 'Paris'}, 'tags': []},
        {'name': 'Cy', 'age': 45, 'address': {'city': 'London'}, 'tags': ['design']},
      ]);
    });

    test('supports dotted paths and logical operators', () async {
      final rows = await client.findDocuments('people', {
        'address.city': 'London',
        '\$or': [
          {'age': {'\$gt': 30}},
          {'tags': {'\$size': 1}},
        ],
      });

      expect(rows.map((row) => row['name']), ['Ada', 'Cy']);
    });

    test('supports array contains and \$elemMatch-style operators', () async {
      expect(
        (await client.findDocuments('people', {'tags': 'math'})).single['name'],
        'Ada',
      );
      expect(
        (await client.findDocuments('people', {'tags': {'\$all': ['math', 'ops']}})).single['name'],
        'Ada',
      );
      expect(
        (await client.findDocuments('people', {'tags': {'\$exists': true}})).length,
        3,
      );
    });

    test('supports regex with options', () async {
      final rows = await client.findDocuments('people', {
        'name': {'\$regex': '^a', '\$options': 'i'},
      });

      expect(rows.single['name'], 'Ada');
    });

    test('sorts, skips and limits', () async {
      final rows = await client.findDocuments(
        'people',
        {},
        sort: {'age': -1},
        skip: 1,
        limit: 1,
      );

      expect(rows.single['name'], 'Ada');
    });

    test('rejects negative limits and skips', () async {
      expect(
        () => client.findDocuments('people', {}, limit: -1),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => client.findDocuments('people', {}, skip: -1),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('cursors', () {
    test('supports document streaming and opens a cursor', () async {
      client.seed('people', [
        {'name': 'Ada', 'age': 36},
        {'name': 'Bob', 'age': 12},
        {'name': 'Cy', 'age': 45},
      ]);

      expect(client.supportsDocumentStreaming(), isTrue);
      expect(client, isA<TailableQueryClient>());

      final cursor = await client.openDocumentCursor(
        'people',
        {'age': {'\$gte': 18}},
        sort: {'age': -1},
      );
      final rows = await cursor.rows().toList();

      expect(rows.map((row) => row['name']), ['Cy', 'Ada']);
      expect(client.recorder.ofKind('document-cursor'), hasLength(1));
      expect(client.recorder.ofKind('find'), isEmpty, reason: 'the cursor path must not fall back to findDocuments');
    });

    test('pulls documents on demand without materializing the result list', () async {
      client.seed('people', [
        {'name': 'Ada', 'age': 36},
        {'name': 'Bob', 'age': 12},
      ]);

      final cursor = await client.openDocumentCursor('people', {});
      final first = await cursor.nextRow();

      expect(first!['name'], 'Ada');
      expect(await cursor.nextRow(), isNotNull);
      expect(await cursor.nextRow(), isNull);
    });

    test('cancelling the row stream closes the cursor', () async {
      client.seed('people', [
        {'name': 'Ada'},
        {'name': 'Bob'},
      ]);

      final cursor = await client.openDocumentCursor('people', {});
      final first = await cursor.rows().first;

      expect(first['name'], 'Ada');
      expect(await cursor.nextRow(), isNull, reason: 'the cancelled stream must close the cursor');
    });

    test('SQL cursors report no streaming support and reject statements', () async {
      expect(client.supportsStreaming(), isFalse);

      await expectLater(
        () => client.openCursor('SELECT 1'),
        throwsA(isA<UnsupportedOperationException>()),
      );
      await expectLater(
        () => client.openCursor('SELECT 1', requireStreaming: true),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test('tailDocuments yields existing matches and completes', () async {
      client.seed('logs', [
        {'level': 'error', 'message': 'boom'},
        {'level': 'info', 'message': 'ok'},
      ]);

      final rows = await client
          .tailDocuments('logs', {'level': 'error'})
          .toList();

      expect(rows.single['message'], 'boom');
      expect(client.recorder.ofKind('tail'), hasLength(1));
    });
  });

  group('transactions and savepoints', () {
    test('reports transaction support', () {
      expect(client.hasTransactionSupport(), isTrue);
    });

    test('rollback restores the snapshot', () async {
      client.seed('users', [
        {'name': 'Ada'},
      ]);

      await client.beginTransaction();
      await client.insertDocument('users', {'name': 'Bob'});
      expect(client.sizeOf('users'), 2);

      await client.rollbackTransaction();

      expect(client.sizeOf('users'), 1);
      expect(client.inTransaction, isFalse);
      expect(client.beginCount, 1);
      expect(client.rollbackCount, 1);
    });

    test('commit keeps changes', () async {
      await client.beginTransaction();
      await client.insertDocument('users', {'name': 'Ada'});
      await client.commitTransaction();

      expect(client.sizeOf('users'), 1);
      expect(client.commitCount, 1);
    });

    test('savepoints roll back only later work', () async {
      await client.beginTransaction();
      await client.insertDocument('users', {'name': 'Ada'});
      await client.createSavepoint('after-ada');
      await client.insertDocument('users', {'name': 'Bob'});

      await client.rollbackToSavepoint('after-ada');

      expect(client.documentsOf('users').map((document) => document['name']), ['Ada']);
      await client.releaseSavepoint('after-ada');
      expect(client.savepointNames, isEmpty);

      await client.commitTransaction();
    });

    test('transaction verbs are validated', () async {
      expect(() => client.commitTransaction(), throwsA(isA<IllegalStateException>()));
      expect(() => client.createSavepoint('x'), throwsA(isA<IllegalStateException>()));
      await client.beginTransaction();
      expect(() => client.beginTransaction(), throwsA(isA<IllegalStateException>()));
      expect(() => client.rollbackToSavepoint('missing'), throwsA(isA<IllegalStateException>()));
      await client.commitTransaction();
    });

    test('setReadOnly is recorded', () async {
      await client.setReadOnly(true);

      expect(client.readOnlyFlag, isTrue);
      expect(client.recorder.ofKind('read-only').single.extra, [true]);
    });
  });

  group('recording', () {
    test('records document operations with their arguments', () async {
      await client.insertDocument('users', {'name': 'Ada'});
      await client.findDocuments('users', {'name': 'Ada'}, sort: {'name': 1}, limit: 1, skip: 0);

      final operations = client.recorder.operations;
      expect(operations.map((operation) => operation.kind), ['insert', 'find']);
      expect(operations.last.filter, {'name': 'Ada'});
      expect(operations.last.sort, {'name': 1});
      expect(operations.last.limit, 1);
      expect(operations.last.skip, 0);
      expect(client.recorder.onCollection('users'), hasLength(2));
    });

    test('recorder can discard operations and clear', () async {
      await client.insertDocument('users', {'name': 'Ada'});
      await client.findDocuments('users', {});

      client.recorder.discardWhere((operation) => operation.kind == 'find');
      expect(client.recorder.ofKind('find'), isEmpty);

      client.recorder.clear();
      expect(client.recorder.operations, isEmpty);
    });

    test('recorded operations have value equality', () {
      const left = RecordedDocumentOperation('find', 'users', filter: {'a': 1});
      const right = RecordedDocumentOperation('find', 'users', filter: {'a': 1});
      const other = RecordedDocumentOperation('count', 'users', filter: {'a': 1});

      expect(left, right);
      expect(left, isNot(other));
    });
  });

  group('SQL surface', () {
    test('reports no SQL support and rejects statements', () async {
      expect(client.supportsSql(), isFalse);
      expect(client.supportsDocuments(), isTrue);

      await expectLater(
        () => client.query('SELECT 1'),
        throwsA(isA<UnsupportedOperationException>()),
      );
      await expectLater(
        () => client.execute('DELETE FROM users'),
        throwsA(isA<UnsupportedOperationException>()),
      );

      expect(client.recorder.ofKind('sql-query'), hasLength(1));
      expect(client.recorder.ofKind('sql-execute'), hasLength(1));
    });
  });

  group('lifecycle', () {
    test('reset clears data, recording and transaction state', () async {
      client.seed('users', [
        {'name': 'Ada'},
      ]);
      await client.beginTransaction();
      await client.setReadOnly(true);

      client.reset();

      expect(client.sizeOf('users'), 0);
      expect(client.recorder.operations, isEmpty);
      expect(client.inTransaction, isFalse);
      expect(client.readOnlyFlag, isNull);
      expect(client.beginCount, 0);
    });

    test('close is counted and recorded', () async {
      await client.close();

      expect(client.closeCount, 1);
      expect(client.recorder.ofKind('close'), hasLength(1));
    });
  });
}
