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

// test/mongo_database_client_test.dart
//
// Drives the document operations through the internal gateway seam, so the
// filter, sort, limit and skip forwarding is verified without a server.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:test/test.dart';

import 'support/fake_mongo_gateway.dart';

void main() {
  late FakeMongoConnection connection;
  late MongoDatabaseClient client;

  setUp(() {
    connection = FakeMongoConnection();
    client = MongoDatabaseClient.fromGateway(connection);
  });

  group('capabilities', () {
    test('advertises document support and rejects SQL', () {
      expect(client.supportsDocuments(), isTrue);
      expect(client.supportsSql(), isFalse);
    });

    test('reports that transactions are not supported', () {
      expect(client.hasTransactionSupport(), isFalse);
    });
  });

  group('document operations', () {
    test('insertDocument forwards the document and returns the stored form', () async {
      final result = await client.insertDocument('users', {'name': 'Ada'});

      expect(result, {'name': 'Ada', '_id': 'fake-id'});
      final call = connection.collectionFor('users').calls.single;
      expect(call.method, 'insertOne');
      expect(call.arguments['document'], {'name': 'Ada'});
    });

    test('updateDocuments forwards filter and update and returns the count', () async {
      final collection = connection.collectionFor('users');
      collection.updateCount = 3;
      final filter = {'active': true};
      final update = {r'$set': {'seen': true}};

      final affected = await client.updateDocuments('users', filter, update);

      expect(affected, 3);
      final call = collection.calls.single;
      expect(call.method, 'updateMany');
      expect(call.arguments['filter'], same(filter));
      expect(call.arguments['update'], same(update));
    });

    test('deleteDocuments forwards the filter and returns the count', () async {
      final collection = connection.collectionFor('users');
      collection.deleteCount = 2;
      final filter = {'active': false};

      final removed = await client.deleteDocuments('users', filter);

      expect(removed, 2);
      final call = collection.calls.single;
      expect(call.method, 'deleteMany');
      expect(call.arguments['filter'], same(filter));
    });

    test('findDocuments forwards filter, sort, limit and skip', () async {
      final collection = connection.collectionFor('users');
      collection.findResult = [
        {'name': 'Ada'},
        {'name': 'Grace'},
      ];
      final filter = {
        'age': {r'$gte': 18},
      };
      final sort = {'age': -1};

      final documents = await client.findDocuments(
        'users',
        filter,
        sort: sort,
        limit: 2,
        skip: 1,
      );

      expect(documents, collection.findResult);
      final call = collection.calls.single;
      expect(call.method, 'find');
      expect(call.arguments['filter'], same(filter));
      expect(call.arguments['sort'], same(sort));
      expect(call.arguments['limit'], 2);
      expect(call.arguments['skip'], 1);
    });

    test('findDocuments rejects a negative limit or skip', () {
      expect(
        () => client.findDocuments('users', {}, limit: -1),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => client.findDocuments('users', {}, skip: -1),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('findDocuments rejects a null sort direction', () {
      expect(
        () => client.findDocuments('users', {}, sort: {'age': null}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('countDocuments forwards the filter and returns the count', () async {
      final collection = connection.collectionFor('users');
      collection.countResult = 7;
      final filter = {'active': true};

      final count = await client.countDocuments('users', filter);

      expect(count, 7);
      final call = collection.calls.single;
      expect(call.method, 'count');
      expect(call.arguments['filter'], same(filter));
    });
  });

  group('unsupported SQL', () {
    test('query fails with UnsupportedOperationException', () {
      expectLater(
        client.query('SELECT 1'),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test('execute fails with UnsupportedOperationException', () {
      expectLater(
        client.execute('DELETE FROM users'),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });
  });

  group('transactions', () {
    test('begin, commit and rollback fail with the reason', () async {
      for (final action in [
        client.beginTransaction,
        client.commitTransaction,
        client.rollbackTransaction,
        () => client.setReadOnly(true),
      ]) {
        await expectLater(
          action(),
          throwsA(
            isA<UnsupportedOperationException>().having(
              (error) => error.message,
              'message',
              contains('mongo_dart does not expose MongoDB client sessions'),
            ),
          ),
        );
      }
    });

    test('isolation levels and savepoints are reported unsupported', () {
      expect(client.supportsIsolationLevels(), isFalse);
      expect(client.supportsSavepoints(), isFalse);
    });
  });

  group('health and lifecycle', () {
    test('isValid pings the connection', () async {
      expect(await client.isValid(), isTrue);
      expect(connection.pingCount, 1);
    });

    test('isValid is false when the ping fails', () async {
      connection.pingFails = true;

      expect(await client.isValid(), isFalse);
    });

    test('close closes the underlying connection', () async {
      await client.close();

      expect(connection.closed, isTrue);
    });
  });
}
