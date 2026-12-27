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
import 'package:jetleaf_data_firebase/realtime.dart';
import 'package:test/test.dart';

import '../support/in_memory_realtime_transport.dart';

void main() {
  late InMemoryRealtimeTransport transport;
  late RealtimeDatabaseClient client;

  setUp(() {
    transport = InMemoryRealtimeTransport();
    client = RealtimeDatabaseClient(transport);
  });

  tearDown(() async {
    await client.close();
  });

  group('capabilities', () {
    test('is a document client, not a SQL one', () {
      expect(client.supportsSql(), isFalse);
      expect(client.supportsDocuments(), isTrue);
    });

    test('SQL and transaction operations are rejected with a reason', () {
      expect(() => client.query('SELECT 1'), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.execute('DELETE FROM users'), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.getLastInsertId(), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.beginTransaction(), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.commitTransaction(), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.rollbackTransaction(), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.setReadOnly(true), throwsA(isA<UnsupportedOperationException>()));
      expect(() => client.createSavepoint('sp1'), throwsA(isA<UnsupportedOperationException>()));
    });
  });

  group('path operations', () {
    test('set and get round-trip, normalizing the path', () async {
      await client.set('/presence/ada/', {'online': true});

      final value = await client.get('presence/ada');
      expect(value, isA<Map<String, Object?>>());
      expect((value as Map<String, Object?>)['online'], true);
    });

    test('update merges keys without dropping siblings', () async {
      await client.set('presence/ada', {'online': true, 'since': 'morning'});
      await client.update('presence/ada', {'online': false});

      final value = await client.get('presence/ada') as Map<String, Object?>;
      expect(value['online'], false);
      expect(value['since'], 'morning');
    });

    test('push appends under a generated key', () async {
      final key = await client.push('messages', {'text': 'hello'});

      expect(key, isNotEmpty);
      final value = await client.get('messages/$key') as Map<String, Object?>;
      expect(value['text'], 'hello');
    });

    test('remove deletes a subtree and is idempotent', () async {
      await client.set('presence/ada', {'online': true});
      await client.remove('presence/ada');
      expect(await client.get('presence/ada'), isNull);

      await client.remove('presence/ada');
    });
  });

  group('streams', () {
    test('onValue emits the initial snapshot and later changes', () async {
      await client.set('presence/ada', {'online': true});

      final events = <RealtimeEvent>[];
      final settled = Completer<void>();
      final subscription = client.onValue('presence').listen((event) {
        events.add(event);
        if (events.length == 3 && !settled.isCompleted) settled.complete();
      });

      await client.set('presence/grace', {'online': true});
      await client.set('presence/ada', {'online': false});
      await settled.future.timeout(const Duration(seconds: 2));
      await subscription.cancel();

      expect(events.first.getValue(), isA<Map<String, Object?>>());
      final last = events.last.getValue() as Map<String, Object?>;
      expect((last['ada'] as Map<String, Object?>)['online'], false);
    });

    test('onChild reports added, changed and removed children', () async {
      await client.set('presence/ada', {'online': true});

      final events = <RealtimeChildEvent>[];
      final settled = Completer<void>();
      final subscription = client.onChild('presence').listen((event) {
        events.add(event);
        if (events.length == 4 && !settled.isCompleted) settled.complete();
      });

      await Future<void>.delayed(Duration.zero);
      await client.set('presence/grace', {'online': true});
      await client.set('presence/ada', {'online': false});
      await client.remove('presence/grace');
      await settled.future.timeout(const Duration(seconds: 2));
      await subscription.cancel();

      expect(events[0].getType(), RealtimeChildEventType.added);
      expect(events[0].getKey(), 'ada');
      expect(
        events.map((event) => event.getType()),
        containsAll([
          RealtimeChildEventType.added,
          RealtimeChildEventType.changed,
          RealtimeChildEventType.removed,
        ]),
      );
      final removed = events.firstWhere((event) => event.getType() == RealtimeChildEventType.removed);
      expect(removed.getKey(), 'grace');
      expect(removed.getValue(), isNull);
      expect(removed.getChildPath(), 'presence/grace');
    });
  });

  group('document view', () {
    test('insert returns the child key and find filters map children', () async {
      final inserted = await client.insertDocument('presence', {'online': true, 'name': 'Ada'});
      await client.insertDocument('presence', {'online': false, 'name': 'Grace'});

      expect(inserted[RealtimeDatabaseClient.DOCUMENT_ID_FIELD], isNotNull);
      final online = await client.findDocuments('presence', {'online': true});
      expect(online, hasLength(1));
      expect(online.single['name'], 'Ada');
    });

    test('find honours sort, limit and skip', () async {
      await client.insertDocument('people', {'name': 'Ada', 'age': 36});
      await client.insertDocument('people', {'name': 'Grace', 'age': 45});
      await client.insertDocument('people', {'name': 'Linus', 'age': 16});

      final page = await client.findDocuments(
        'people',
        {},
        sort: {'age': -1},
        limit: 2,
        skip: 1,
      );

      expect(page.map((document) => document['name']), ['Ada', 'Linus']);
    });

    test('update and delete apply to matching children', () async {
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

    test('count matches the filter', () async {
      await client.insertDocument('users', {'active': true});
      await client.insertDocument('users', {'active': true});
      await client.insertDocument('users', {'active': false});

      expect(await client.countDocuments('users', {'active': true}), 2);
    });
  });

  group('transport ownership', () {
    test('closing a factory lease leaves the shared transport open', () async {
      final shared = InMemoryRealtimeTransport();
      final factory = RealtimeConnectionFactory(shared);
      final lease = await factory.getConnection();
      final leasedClient = lease.getDelegate() as RealtimeDatabaseClient;

      await leasedClient.close();

      final second = await factory.getConnection();
      await second.insertDocument('presence', {'online': true});
      expect(await second.findDocuments('presence', {}), hasLength(1));

      await second.close();
      await lease.close();
      await factory.close();
    });

    test('closing a directly constructed client closes its transport', () async {
      final transport = InMemoryRealtimeTransport();
      final owned = RealtimeDatabaseClient(transport);

      await owned.close();

      await expectLater(transport.get('presence'), throwsA(isA<IllegalStateException>()));
    });
  });

  group('error handling and lifecycle', () {
    test('transport errors are translated to DataAccessException', () async {
      transport.failReads = true;
      await expectLater(client.get('presence'), throwsA(isA<DataAccessException>()));
    });

    test('a closed client rejects operations', () async {
      await client.close();
      expect(() => client.get('presence'), throwsA(isA<IllegalStateException>()));
    });

    test('close is idempotent', () async {
      await client.close();
      await client.close();
    });
  });
}
