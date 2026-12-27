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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_firebase/firestore.dart';
import 'package:test/test.dart';

import '../support/in_memory_firestore_transport.dart';

void main() {
  late InMemoryFirestoreTransport transport;
  late FirestoreDatabaseClient client;

  setUp(() {
    transport = InMemoryFirestoreTransport();
    client = FirestoreDatabaseClient(transport);
  });

  tearDown(() async {
    await client.close();
  });

  group('capabilities', () {
    test('is a document client, not a SQL one', () {
      expect(client.supportsSql(), isFalse);
      expect(client.supportsDocuments(), isTrue);
      expect(client.supportsStreaming(), isTrue);
      expect(client.isInTransaction(), isFalse);
    });

    test('SQL operations are rejected with a reason', () {
      expect(() => client.query('SELECT 1'), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.execute('DELETE FROM users'), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.getLastInsertId(), throwsA(isA<UnsupportedOperationException>()));
    });

    test('savepoints and isolation levels are rejected', () {
      expect(client.supportsIsolationLevels(), isFalse);
      expect(client.supportsSavepoints(), isFalse);
      expect(() => client.setIsolationLevel(Isolation.readCommitted), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.createSavepoint('sp1'), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.setReadOnly(true), throwsA(isA<UnsupportedOperationException>()));
    });
  });

  group('document CRUD', () {
    test('insert returns the id and find reads it back', () async {
      final inserted = await client.insertDocument('users', {'name': 'Ada', 'age': 36});

      expect(inserted[FirestoreDatabaseClient.DOCUMENT_ID_FIELD], isNotNull);
      final documents = await client.findDocuments('users', {});
      expect(documents, hasLength(1));
      expect(documents.single['name'], 'Ada');
    });

    test('get, set, update and delete address a document by id', () async {
      await client.setDocument('users', 'ada', {'name': 'Ada', 'age': 36});
      expect((await client.getDocument('users', 'ada'))?['name'], 'Ada');

      await client.setDocument('users', 'ada', {'age': 37}, merge: true);
      final merged = await client.getDocument('users', 'ada');
      expect(merged?['name'], 'Ada');
      expect(merged?['age'], 37);

      await client.updateDocument('users', 'ada', {
        '\$set': {'age': 38},
      });
      expect((await client.getDocument('users', 'ada'))?['age'], 38);

      await client.deleteDocument('users', 'ada');
      expect(await client.getDocument('users', 'ada'), isNull);
    });

    test('find honours filter, sort, limit and skip', () async {
      await client.insertDocument('users', {'name': 'Ada', 'age': 36});
      await client.insertDocument('users', {'name': 'Grace', 'age': 45});
      await client.insertDocument('users', {'name': 'Linus', 'age': 16});
      await client.insertDocument('users', {'name': 'Margaret', 'age': 85});

      final page = await client.findDocuments(
        'users',
        {
          'age': {'\$gte': 18},
        },
        sort: {'name': 1},
        limit: 2,
        skip: 1,
      );

      expect(page.map((document) => document['name']), ['Grace', 'Margaret']);
    });

    test('count matches the filter', () async {
      await client.insertDocument('users', {'active': true});
      await client.insertDocument('users', {'active': false});
      await client.insertDocument('users', {'active': true});

      expect(await client.countDocuments('users', {'active': true}), 2);
    });

    test('filter-based update and delete report affected documents', () async {
      await client.insertDocument('users', {'active': true});
      await client.insertDocument('users', {'active': false});

      final updated = await client.updateDocuments(
        'users',
        {'active': true},
        {
          '\$set': {'verified': true},
        },
      );
      expect(updated, 1);
      expect(await client.countDocuments('users', {'verified': true}), 1);

      final deleted = await client.deleteDocuments('users', {'active': false});
      expect(deleted, 1);
      expect(await client.countDocuments('users', {}), 1);
    });
  });

  group('streaming', () {
    test('emits the current result and later snapshots', () async {
      await client.insertDocument('users', {'name': 'Ada'});

      final snapshots = <List<Map<String, Object?>>>[];
      final settled = Completer<void>();
      final subscription = client.streamDocuments('users').listen((snapshot) {
        snapshots.add(snapshot);
        if (snapshot.length == 2 && !settled.isCompleted) settled.complete();
      });

      await client.insertDocument('users', {'name': 'Grace'});
      await settled.future.timeout(const Duration(seconds: 2));
      await subscription.cancel();

      expect(snapshots.first, hasLength(1));
      expect(snapshots.last, hasLength(2));
    });
  });

  group('transactions', () {
    test('writes inside a transaction are visible until rollback', () async {
      await client.beginTransaction();
      expect(client.isInTransaction(), isTrue);
      await client.insertDocument('users', {'name': 'Temporary'});
      expect(await client.countDocuments('users', {}), 1);

      await client.rollbackTransaction();
      expect(client.isInTransaction(), isFalse);
      expect(await client.countDocuments('users', {}), 0);
    });

    test('commit keeps the writes', () async {
      await client.beginTransaction();
      await client.insertDocument('users', {'name': 'Kept'});
      await client.commitTransaction();

      expect(await client.countDocuments('users', {}), 1);
    });

    test('a transport without transaction support is rejected', () async {
      final plain = InMemoryFirestoreTransport(transactionsEnabled: false);
      final plainClient = FirestoreDatabaseClient(plain);
      addTearDown(plainClient.close);

      await expectLater(plainClient.beginTransaction(), throwsA(isA<UnsupportedOperationException>()));
    });

    test('commit and rollback without a transaction fail', () async {
      await expectLater(client.commitTransaction(), throwsA(isA<IllegalStateException>()));
      await expectLater(client.rollbackTransaction(), throwsA(isA<IllegalStateException>()));
    });
  });

  group('transport ownership', () {
    test('closing a factory lease leaves the shared transport open', () async {
      final shared = InMemoryFirestoreTransport();
      final factory = FirestoreConnectionFactory(shared);
      final lease = await factory.getConnection();
      final leasedClient = lease.getDelegate() as FirestoreDatabaseClient;

      await leasedClient.close();

      // The transport is still usable through a second lease.
      final second = await factory.getConnection();
      await second.insertDocument('users', {'name': 'Ada'});
      expect(await second.countDocuments('users', {}), 1);

      await second.close();
      await lease.close();
      await factory.close();
    });

    test('closing a directly constructed client closes its transport', () async {
      final transport = InMemoryFirestoreTransport();
      final owned = FirestoreDatabaseClient(transport);

      await owned.close();

      await expectLater(
        transport.queryDocuments(FirestoreQuery('users')),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });

  group('error handling and lifecycle', () {
    test('transport errors are translated to DataAccessException', () async {
      transport.failReads = true;
      await expectLater(
        client.findDocuments('users', {}),
        throwsA(isA<DataAccessException>()),
      );
    });

    test('a closed client rejects operations', () async {
      await client.close();
      expect(() => client.findDocuments('users', {}), throwsA(isA<IllegalStateException>()));
    });

    test('close is idempotent', () async {
      await client.close();
      await client.close();
    });
  });
}
