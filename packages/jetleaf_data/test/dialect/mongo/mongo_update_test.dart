// test/dialect/mongo/mongo_update_test.dart

import 'package:jetleaf_data/src/dialect/mongo/mongo_update.dart';
import 'package:test/test.dart';

void main() {
  group('construction', () {
    test('the factory returns the default implementation', () {
      expect(MongoUpdate(), isA<DefaultMongoUpdate>());
    });

    test('an empty update builds an empty document', () {
      final update = MongoUpdate();

      expect(update.isEmpty(), isTrue);
      expect(update.build(), isEmpty);
    });
  });

  group('field operators', () {
    test('set and unset accumulate under their operators', () {
      final update = MongoUpdate()
          .set('name', 'Ada')
          .set('age', 36)
          .unset('legacy')
          .build();

      expect(update, {
        '\$set': {'name': 'Ada', 'age': 36},
        '\$unset': {'legacy': ''},
      });
    });

    test('inc, mul, min and max render numeric operators', () {
      final update = MongoUpdate()
          .inc('logins', 1)
          .inc('score', -2)
          .mul('factor', 3)
          .min('low', 5)
          .max('high', 10)
          .build();

      expect(update, {
        '\$inc': {'logins': 1, 'score': -2},
        '\$mul': {'factor': 3},
        '\$min': {'low': 5},
        '\$max': {'high': 10},
      });
    });

    test('rename and currentDate render their operators', () {
      final update = MongoUpdate()
          .rename('old', 'new')
          .currentDate('updatedAt')
          .currentDate('clock', timestamp: true)
          .build();

      expect(update, {
        '\$rename': {'old': 'new'},
        '\$currentDate': {
          'updatedAt': {'\$type': 'date'},
          'clock': {'\$type': 'timestamp'},
        },
      });
    });

    test('setOnInsert is kept separate from set', () {
      expect(MongoUpdate().set('a', 1).setOnInsert('b', 2).build(), {
        '\$set': {'a': 1},
        '\$setOnInsert': {'b': 2},
      });
    });
  });

  group('array operators', () {
    test('push, addToSet and pull accumulate', () {
      final update = MongoUpdate()
          .push('tags', 'math')
          .push('tags', 'code')
          .addToSet('roles', 'admin')
          .pull('tags', 'old')
          .build();

      expect(update, {
        '\$push': {'tags': 'code'},
        '\$addToSet': {'roles': 'admin'},
        '\$pull': {'tags': 'old'},
      });
    });

    test('pushEach and addToSetEach wrap values in \$each', () {
      final update = MongoUpdate()
          .pushEach('tags', ['a', 'b'])
          .addToSetEach('roles', ['admin', 'editor'])
          .build();

      expect(update, {
        '\$push': {
          'tags': {
            '\$each': ['a', 'b'],
          },
        },
        '\$addToSet': {
          'roles': {
            '\$each': ['admin', 'editor'],
          },
        },
      });
    });

    test('pullAll, popFirst and popLast render their operators', () {
      final update = MongoUpdate()
          .pullAll('tags', ['a', 'b'])
          .popFirst('queue')
          .popLast('stack')
          .build();

      expect(update, {
        '\$pullAll': {
          'tags': ['a', 'b'],
        },
        '\$pop': {'queue': -1, 'stack': 1},
      });
    });
  });

  group('raw and copying', () {
    test('raw merges operator documents', () {
      final update = MongoUpdate().set('a', 1).raw({
        '\$set': {'b': 2},
        '\$bit': {
          'flags': {'and': 1},
        },
      }).build();

      expect(update, {
        '\$set': {'a': 1, 'b': 2},
        '\$bit': {
          'flags': {'and': 1},
        },
      });
    });

    test('build returns an independent copy', () {
      final update = MongoUpdate().set('name', 'Ada');
      final built = update.build();
      (built['\$set'] as Map<String, Object?>)['name'] = 'Grace';
      built['\$inc'] = {'x': 1};

      expect(update.build(), {
        '\$set': {'name': 'Ada'},
      });
    });

    test('two updates with the same document are equal', () {
      expect(MongoUpdate().set('a', 1), MongoUpdate().set('a', 1));
      expect(MongoUpdate().set('a', 1), isNot(MongoUpdate().set('a', 2)));
    });
  });
}
