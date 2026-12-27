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
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:test/test.dart';

void main() {
  group('FirestoreOrder', () {
    test('encodes direction as 1 or -1', () {
      expect(FirestoreOrder('name').getDirection(), 1);
      expect(FirestoreOrder('name', descending: true).getDirection(), -1);
    });

    test('rejects a blank field', () {
      expect(() => FirestoreOrder('  '), throwsA(isA<IllegalArgumentException>()));
    });
  });

  group('FirestoreQuery', () {
    test('copies the filter and orders clauses', () {
      final filter = <String, Object?>{'active': true};
      final query = FirestoreQuery('users', filter: filter);

      filter['active'] = false;

      expect(query.getFilter(), {'active': true});
      expect(() => query.getFilter()['active'] = false, throwsA(isA<UnsupportedError>()));
    });

    test('rejects negative bounds and a blank path', () {
      expect(() => FirestoreQuery('users', limit: -1), throwsA(isA<IllegalArgumentException>()));
      expect(() => FirestoreQuery('users', offset: -1), throwsA(isA<IllegalArgumentException>()));
      expect(() => FirestoreQuery('  '), throwsA(isA<IllegalArgumentException>()));
    });

    test('fromSortDocument turns 1/-1 into ascending/descending clauses', () {
      final query = FirestoreQuery.fromSortDocument(
        'users',
        sort: {'name': 1, 'age': -1},
        limit: 5,
      );

      expect(query.getOrderBy().map((order) => order.getField()), ['name', 'age']);
      expect(query.getOrderBy().map((order) => order.isDescending()), [false, true]);
      expect(query.getLimit(), 5);
    });

    test('equal content is equal regardless of filter key order', () {
      final left = FirestoreQuery(
        'users',
        filter: {
          'active': true,
          'age': {'\$gte': 18},
          'tags': ['a', 'b'],
        },
        orderBy: [FirestoreOrder('name'), FirestoreOrder('age', descending: true)],
        limit: 5,
        offset: 2,
      );
      final right = FirestoreQuery(
        'users',
        filter: {
          'tags': ['a', 'b'],
          'age': {'\$gte': 18},
          'active': true,
        },
        orderBy: [FirestoreOrder('name'), FirestoreOrder('age', descending: true)],
        limit: 5,
        offset: 2,
      );

      expect(left, right);
      expect(left.hashCode, right.hashCode);
    });

    test('any different component makes queries unequal', () {
      final base = FirestoreQuery(
        'users',
        filter: {'active': true},
        orderBy: [FirestoreOrder('name')],
        limit: 5,
      );

      expect(base, isNot(FirestoreQuery('other', filter: {'active': true}, orderBy: [FirestoreOrder('name')], limit: 5)));
      expect(base, isNot(FirestoreQuery('users', filter: {'active': false}, orderBy: [FirestoreOrder('name')], limit: 5)));
      expect(
        base,
        isNot(FirestoreQuery('users', filter: {'active': true}, orderBy: [FirestoreOrder('name', descending: true)], limit: 5)),
      );
      expect(base, isNot(FirestoreQuery('users', filter: {'active': true}, orderBy: [FirestoreOrder('name')], limit: 6)));
      expect(
        base,
        isNot(FirestoreQuery('users', filter: {'active': true}, orderBy: [FirestoreOrder('name')], limit: 5, offset: 1)),
      );
    });

    test('list filter values keep their order', () {
      expect(
        FirestoreQuery('users', filter: {'tags': ['a', 'b']}),
        FirestoreQuery('users', filter: {'tags': ['a', 'b']}),
      );
      expect(
        FirestoreQuery('users', filter: {'tags': ['a', 'b']}),
        isNot(FirestoreQuery('users', filter: {'tags': ['b', 'a']})),
      );
    });
  });

  group('realtime events', () {
    test('value events expose removal and value equality', () {
      const removed = RealtimeEvent('presence/ada', null);
      const present = RealtimeEvent('presence/ada', {'online': true});

      expect(removed.isRemoved(), isTrue);
      expect(present.isRemoved(), isFalse);
      expect(present, const RealtimeEvent('presence/ada', {'online': true}));
      expect(present, isNot(removed));
    });

    test('child events resolve the child path from root and trailing slashes', () {
      const root = RealtimeChildEvent(RealtimeChildEventType.added, '/', 'ada', {'online': true});
      const nested = RealtimeChildEvent(RealtimeChildEventType.changed, 'presence/', 'ada', {'online': false});

      expect(root.getChildPath(), '/ada');
      expect(nested.getChildPath(), 'presence/ada');
    });
  });
}
