// test/transaction/read_write_routing_test.dart
//
// Unit coverage for read/write splitting: the statement classifier, replica
// selection and the routing database client. Placed under test/transaction
// because routing shares the connection-selection concerns of transactions.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/driver/execution/statement_options.dart';
import 'package:jetleaf_data/src/driver/routing/read_write_routing_database_client.dart';
import 'package:jetleaf_data/src/driver/routing/statement_classifier.dart';
import 'package:test/test.dart';

import '../support/cursor_recording_client.dart';
import '../support/fake_database_client.dart';

void main() {
  group('DefaultStatementClassifier', () {
    const classifier = DefaultStatementClassifier();

    test('classifies reads', () {
      expect(classifier.classify('SELECT * FROM users'), RoutingDecision.read);
      expect(classifier.classify('  show tables'), RoutingDecision.read);
      expect(classifier.classify('EXPLAIN SELECT 1'), RoutingDecision.read);
      expect(classifier.classify('PRAGMA foreign_keys'), RoutingDecision.read);
      expect(classifier.classify('-- leading comment\nSELECT 1'), RoutingDecision.read);
      expect(classifier.classify('/* block */ SELECT 1'), RoutingDecision.read);
    });

    test('classifies writes', () {
      expect(classifier.classify('INSERT INTO users VALUES (1)'), RoutingDecision.write);
      expect(classifier.classify('update users set a = 1'), RoutingDecision.write);
      expect(classifier.classify('DELETE FROM users'), RoutingDecision.write);
      expect(classifier.classify('CREATE TABLE t (id int)'), RoutingDecision.write);
      expect(classifier.classify('DROP TABLE t'), RoutingDecision.write);
    });

    test('defaults ambiguous and empty statements to write', () {
      expect(classifier.classify('WITH x AS (SELECT 1) SELECT * FROM x'), RoutingDecision.read);
      expect(classifier.classify('WITH x AS (DELETE FROM t RETURNING id) SELECT * FROM x'), RoutingDecision.write);
      expect(classifier.classify(''), RoutingDecision.write);
      expect(classifier.classify('   '), RoutingDecision.write);
      expect(classifier.classify('-- only a comment'), RoutingDecision.write);
    });

    test('decisions expose their polarity', () {
      expect(RoutingDecision.read.isRead(), isTrue);
      expect(RoutingDecision.read.isWrite(), isFalse);
      expect(RoutingDecision.write.isWrite(), isTrue);
    });
  });

  group('ReplicaSelection', () {
    test('round robin rotates and first is stable', () {
      expect(
        [for (var i = 0; i < 5; i++) ReplicaSelection.roundRobin.nextIndex(i, 3)],
        [0, 1, 2, 0, 1],
      );
      expect(
        [for (var i = 0; i < 3; i++) ReplicaSelection.first.nextIndex(i, 3)],
        [0, 0, 0],
      );
    });

    test('rejects an empty replica list', () {
      expect(
        () => ReplicaSelection.roundRobin.nextIndex(0, 0),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('ReadWriteRoutingDatabaseClient', () {
    late FakeDatabaseClient write;
    late FakeDatabaseClient readA;
    late FakeDatabaseClient readB;

    setUp(() {
      write = FakeDatabaseClient();
      readA = FakeDatabaseClient();
      readB = FakeDatabaseClient();
    });

    test('routes reads round-robin and writes to the primary', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: write,
        readClients: [readA, readB],
      );

      await client.query('SELECT 1');
      await client.query('SELECT 2');
      await client.query('SELECT 3');
      await client.execute('INSERT INTO t VALUES (1)');

      expect(readA.recorded.length, 2);
      expect(readB.recorded.length, 1);
      expect(write.recorded.length, 1);
      expect(write.recorded.single.sql, 'INSERT INTO t VALUES (1)');
    });

    test('routes reads to the primary inside a transaction', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: write,
        readClients: [readA, readB],
      );

      await client.beginTransaction();
      await client.query('SELECT 1');
      await client.findDocuments('things', {});
      await client.commitTransaction();

      expect(write.recorded.length, 2);
      expect(readA.recorded, isEmpty);
      expect(readB.recorded, isEmpty);

      await client.query('SELECT 2');
      expect(readA.recorded.length, 1);
    });

    test('first selection always uses the first replica', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: write,
        readClients: [readA, readB],
        replicaSelection: ReplicaSelection.first,
      );

      await client.query('SELECT 1');
      await client.query('SELECT 2');

      expect(readA.recorded.length, 2);
      expect(readB.recorded.length, 0);
      expect(client.getReplicaSelection(), ReplicaSelection.first);
    });

    test('falls back to the primary without replicas', () async {
      final client = ReadWriteRoutingDatabaseClient(writeClient: write);

      await client.query('SELECT 1');

      expect(write.recorded.length, 1);
      expect(client.getReadClients(), isEmpty);
    });

    test('routes document reads and writes separately', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: write,
        readClients: [readA],
      );

      await client.findDocuments('users', {});
      await client.countDocuments('users', {});
      await client.insertDocument('users', {'name': 'Alice'});
      await client.updateDocuments('users', {}, {});
      await client.deleteDocuments('users', {});

      expect(readA.recorded.length, 2);
      expect(write.recorded.length, 3);
    });

    test('keeps stateful operations on the primary', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: write,
        readClients: [readA],
      );

      await client.beginTransaction();
      await client.setReadOnly(true);
      await client.getLastInsertId();
      await client.commitTransaction();

      expect(write.transactionBeginCount, 1);
      expect(write.transactionCommitCount, 1);
      expect(write.readOnlyFlag, isTrue);
      expect(readA.recorded, isEmpty);
    });

    test('exposes its parts and classification', () {
      final client = ReadWriteRoutingDatabaseClient(writeClient: write, readClients: [readA]);

      expect(client.getWriteClient(), same(write));
      expect(client.getReadClients(), [readA]);
      expect(client.getClassifier(), isA<StatementClassifier>());
      expect(client.decide('SELECT 1'), RoutingDecision.read);
      expect(client.decide('DELETE FROM t'), RoutingDecision.write);
    });

    test('closes each distinct client once', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: write,
        readClients: [readA, write],
      );

      await client.close();

      expect(write.closeCount, 1);
      expect(readA.closeCount, 1);
    });
  });

  group('ReadWriteRoutingDatabaseClient capability and cursor forwarding', () {
    late CursorRecordingClient primary;
    late CursorRecordingClient replicaA;
    late CursorRecordingClient replicaB;

    setUp(() {
      primary = CursorRecordingClient(label: 'primary');
      replicaA = CursorRecordingClient(label: 'replicaA');
      replicaB = CursorRecordingClient(label: 'replicaB');
    });

    test('takes hasTransactionSupport from the primary', () {
      primary = CursorRecordingClient(label: 'primary', transactionSupport: false);
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: primary,
        readClients: [replicaA],
      );

      expect(client.hasTransactionSupport(), isFalse);
    });

    test('probes streaming on the read path without advancing selection', () {
      replicaA = CursorRecordingClient(label: 'replicaA', streaming: true, documentStreaming: false);
      replicaB = CursorRecordingClient(label: 'replicaB', streaming: false, documentStreaming: true);
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: primary,
        readClients: [replicaA, replicaB],
      );

      expect(client.supportsStreaming(), isTrue);
      expect(client.supportsDocumentStreaming(), isFalse);
      expect(client.supportsStreaming(), isTrue, reason: 'the probe does not consume a round-robin turn');
    });

    test('routes read cursors to a replica and write cursors to the primary', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: primary,
        readClients: [replicaA, replicaB],
      );

      final readCursor = await client.openCursor('SELECT * FROM users');
      final writeCursor = await client.openCursor('INSERT INTO users VALUES (1)');
      await readCursor.close();
      await writeCursor.close();

      expect(replicaA.openedCursors, ['SELECT * FROM users']);
      expect(replicaB.openedCursors, isEmpty);
      expect(primary.openedCursors, ['INSERT INTO users VALUES (1)']);
    });

    test('sends document cursors to the read client', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: primary,
        readClients: [replicaA],
      );

      final cursor = await client.openDocumentCursor('users', {'active': true});
      await cursor.close();

      expect(replicaA.openedDocumentCursors, ['users']);
      expect(replicaA.documentFilters.single, {'active': true});
      expect(primary.openedDocumentCursors, isEmpty);
    });

    test('sends read cursors to the primary inside a transaction', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: primary,
        readClients: [replicaA],
      );

      await client.beginTransaction();
      final cursor = await client.openCursor('SELECT 1');
      await cursor.close();
      await client.commitTransaction();

      expect(primary.openedCursors, ['SELECT 1']);
      expect(replicaA.openedCursors, isEmpty);
    });

    test('routes statement options with the statement', () async {
      final client = ReadWriteRoutingDatabaseClient(
        writeClient: primary,
        readClients: [replicaA],
      );
      const options = StatementOptions(fetchSize: 10, maxRows: 5);

      await client.queryWithOptions('SELECT 1', options: options);
      await client.executeWithOptions('DELETE FROM users', options: options);

      expect(replicaA.queryOptions.single, options);
      expect(primary.executeOptions.single, options);
    });
  });
}