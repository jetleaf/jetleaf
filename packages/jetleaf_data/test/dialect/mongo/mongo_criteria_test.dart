// test/dialect/mongo/mongo_criteria_test.dart

import 'package:jetleaf_data/src/dialect/mongo/mongo_criteria.dart';
import 'package:test/test.dart';

void main() {
  group('construction', () {
    test('the factory returns the default implementation', () {
      expect(MongoCriteria(), isA<DefaultMongoCriteria>());
    });

    test('an empty criteria builds an empty filter', () {
      final criteria = MongoCriteria();

      expect(criteria.isEmpty(), isTrue);
      expect(criteria.build(), isEmpty);
    });
  });

  group('field conditions', () {
    test('equality renders a bare value', () {
      expect(MongoCriteria().eq('email', 'ada@example.com').build(), {
        'email': 'ada@example.com',
      });
    });

    test('null equality is preserved', () {
      expect(MongoCriteria().eq('deletedAt', null).build(), {'deletedAt': null});
    });

    test('operator conditions merge under one field', () {
      final filter = MongoCriteria()
          .gte('age', 18)
          .lt('age', 65)
          .build();

      expect(filter, {
        'age': {'\$gte': 18, '\$lt': 65},
      });
    });

    test('between renders an inclusive range', () {
      expect(MongoCriteria().between('age', 18, 65).build(), {
        'age': {'\$gte': 18, '\$lte': 65},
      });
    });

    test('inequality operators render their BSON counterparts', () {
      expect(
        MongoCriteria()
            .ne('status', 'banned')
            .gt('score', 10)
            .lte('rank', 3)
            .build(),
        {
          'status': {'\$ne': 'banned'},
          'score': {'\$gt': 10},
          'rank': {'\$lte': 3},
        },
      );
    });

    test('a second equality on the same field wins', () {
      expect(MongoCriteria().eq('name', 'Ada').eq('name', 'Grace').build(), {
        'name': 'Grace',
      });
    });

    test('equality after an operator condition becomes \$eq', () {
      expect(MongoCriteria().gt('age', 18).eq('age', 21).build(), {
        'age': {'\$gt': 18, '\$eq': 21},
      });
    });
  });

  group('list and presence conditions', () {
    test('in and nin materialize iterables', () {
      final filter = MongoCriteria()
          .inList('role', {'admin', 'editor'})
          .notIn('status', ['banned'])
          .build();

      expect(filter, {
        'role': {'\$in': ['admin', 'editor']},
        'status': {'\$nin': ['banned']},
      });
    });

    test('exists defaults to true and accepts false', () {
      expect(MongoCriteria().exists('nickname').build(), {
        'nickname': {'\$exists': true},
      });
      expect(MongoCriteria().exists('nickname', false).build(), {
        'nickname': {'\$exists': false},
      });
    });

    test('isNull and isNotNull render null comparisons', () {
      expect(MongoCriteria().isNull('deletedAt').isNotNull('email').build(), {
        'deletedAt': null,
        'email': {'\$ne': null},
      });
    });
  });

  group('pattern conditions', () {
    test('regex stores the pattern and options', () {
      expect(MongoCriteria().regex('email', '^ada', options: 'i').build(), {
        'email': {'\$regex': '^ada', '\$options': 'i'},
      });
    });

    test('regex without options omits \$options', () {
      expect(MongoCriteria().regex('email', '^ada').build(), {
        'email': {'\$regex': '^ada'},
      });
    });

    test('contains escapes metacharacters', () {
      expect(MongoCriteria().contains('email', 'ada.lovelace').build(), {
        'email': {'\$regex': 'ada\\.lovelace'},
      });
    });

    test('contains can ignore case', () {
      expect(MongoCriteria().contains('name', 'ada', ignoreCase: true).build(), {
        'name': {'\$regex': 'ada', '\$options': 'i'},
      });
    });

    test('startsWith and endsWith anchor the pattern', () {
      expect(MongoCriteria().startsWith('name', 'Ad').build(), {
        'name': {'\$regex': '^Ad'},
      });
      expect(MongoCriteria().endsWith('name', 'a').build(), {
        'name': {'\$regex': 'a\$'},
      });
    });
  });

  group('composition', () {
    test('and merges documents flat', () {
      final filter = MongoCriteria()
          .eq('active', true)
          .and(MongoCriteria().gte('age', 18))
          .build();

      expect(filter, {
        'active': true,
        'age': {'\$gte': 18},
      });
    });

    test('and unions operator maps for the same field', () {
      final filter = MongoCriteria()
          .gte('age', 18)
          .and(MongoCriteria().lte('age', 65))
          .build();

      expect(filter, {
        'age': {'\$gte': 18, '\$lte': 65},
      });
    });

    test('and keeps incompatible conditions in \$and', () {
      final filter = MongoCriteria()
          .isNull('a')
          .and(MongoCriteria().eq('a', 5))
          .build();

      expect(filter, {
        '\$and': [
          {'a': null},
          {'a': 5},
        ],
      });
    });

    test('or wraps both sides in \$or', () {
      final filter = MongoCriteria()
          .eq('status', 'active')
          .or(MongoCriteria().eq('status', 'pending'))
          .build();

      expect(filter, {
        '\$or': [
          {'status': 'active'},
          {'status': 'pending'},
        ],
      });
    });

    test('repeated or appends clauses instead of nesting', () {
      final filter = MongoCriteria()
          .eq('a', 1)
          .or(MongoCriteria().eq('b', 2))
          .or(MongoCriteria().eq('c', 3))
          .build();

      expect(filter, {
        '\$or': [
          {'a': 1},
          {'b': 2},
          {'c': 3},
        ],
      });
    });

    test('raw merges an arbitrary filter', () {
      expect(
        MongoCriteria().eq('active', true).raw({
          'tags': {'\$all': ['math', 'code']},
        }).build(),
        {
          'active': true,
          'tags': {'\$all': ['math', 'code']},
        },
      );
    });
  });

  group('copying and equality', () {
    test('build returns an independent copy', () {
      final criteria = MongoCriteria().gte('age', 18);
      final built = criteria.build();
      (built['age'] as Map<String, Object?>)['\$gte'] = 99;
      built['extra'] = true;

      expect(criteria.build(), {
        'age': {'\$gte': 18},
      });
    });

    test('two criteria with the same filter are equal', () {
      expect(MongoCriteria().eq('a', 1), MongoCriteria().eq('a', 1));
      expect(MongoCriteria().eq('a', 1), isNot(MongoCriteria().eq('a', 2)));
    });
  });
}