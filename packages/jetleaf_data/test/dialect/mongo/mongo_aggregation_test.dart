// test/dialect/mongo/mongo_aggregation_test.dart

import 'package:jetleaf_data/src/dialect/mongo/mongo_aggregation.dart';
import 'package:jetleaf_data/src/dialect/mongo/mongo_criteria.dart';
import 'package:test/test.dart';
import 'package:jetleaf_core/lang.dart';

void main() {
  group('construction', () {
    test('the factory returns the default implementation', () {
      expect(MongoAggregation(), isA<DefaultMongoAggregation>());
    });

    test('an empty pipeline builds an empty list', () {
      final pipeline = MongoAggregation();

      expect(pipeline.isEmpty(), isTrue);
      expect(pipeline.size(), 0);
      expect(pipeline.build(), isEmpty);
    });
  });

  group('matching', () {
    test('match accepts a MongoCriteria', () {
      final pipeline = MongoAggregation()
          .match(MongoCriteria().eq('status', 'paid').gte('total', 10))
          .build();

      expect(pipeline, [
        {
          '\$match': {
            'status': 'paid',
            'total': {'\$gte': 10},
          },
        },
      ]);
    });

    test('match accepts a raw filter document', () {
      final pipeline = MongoAggregation().match({'active': true}).build();

      expect(pipeline, [
        {
          '\$match': {'active': true},
        },
      ]);
    });

    test('match rejects other values', () {
      expect(() => MongoAggregation().match(42), throwsA(isA<IllegalArgumentException>()));
    });
  });

  group('stages', () {
    test('group prefixes the id and copies accumulators', () {
      final accumulators = {
        'total': {'\$sum': '\$amount'},
        'count': {'\$sum': 1},
      };
      final pipeline = MongoAggregation().group('\$customerId', accumulators).build();

      expect(pipeline, [
        {
          '\$group': {
            '_id': '\$customerId',
            'total': {'\$sum': '\$amount'},
            'count': {'\$sum': 1},
          },
        },
      ]);

      (pipeline.first['\$group'] as Map<String, Object?>)['total'] = {'\$avg': 1};
      expect(accumulators['total'], {'\$sum': '\$amount'});
    });

    test('sort, limit, skip and project keep their order', () {
      final pipeline = MongoAggregation()
          .sort({'total': -1, 'name': 1})
          .skip(5)
          .limit(10)
          .project({'name': 1, 'total': 1, '_id': 0})
          .build();

      expect(pipeline, [
        {
          '\$sort': {'total': -1, 'name': 1},
        },
        {'\$skip': 5},
        {'\$limit': 10},
        {
          '\$project': {'name': 1, 'total': 1, '_id': 0},
        },
      ]);
    });

    test('negative limit and skip are rejected', () {
      expect(() => MongoAggregation().limit(-1), throwsA(isA<IllegalArgumentException>()));
      expect(() => MongoAggregation().skip(-1), throwsA(isA<IllegalArgumentException>()));
    });

    test('unwind renders a bare path', () {
      expect(MongoAggregation().unwind('tags').build(), [
        {'\$unwind': '\$tags'},
      ]);
    });

    test('unwind keeps a leading dollar and renders options', () {
      expect(
        MongoAggregation()
            .unwind('\$items', includeArrayIndex: 'position', preserveNullAndEmptyArrays: true)
            .build(),
        [
          {
            '\$unwind': {
              'path': '\$items',
              'includeArrayIndex': 'position',
              'preserveNullAndEmptyArrays': true,
            },
          },
        ],
      );
    });
  });

  group('lookup', () {
    test('renders an equality join', () {
      expect(
        MongoAggregation()
            .lookup(from: 'users', localField: 'ownerId', foreignField: '_id', as: 'owner')
            .build(),
        [
          {
            '\$lookup': {
              'from': 'users',
              'as': 'owner',
              'localField': 'ownerId',
              'foreignField': '_id',
            },
          },
        ],
      );
    });

    test('renders a pipeline join', () {
      expect(
        MongoAggregation()
            .lookup(
              from: 'orders',
              as: 'recent',
              pipeline: [
                {'\$match': {'paid': true}},
              ],
            )
            .build(),
        [
          {
            '\$lookup': {
              'from': 'orders',
              'as': 'recent',
              'pipeline': [
                {'\$match': {'paid': true}},
              ],
            },
          },
        ],
      );
    });

    test('rejects a join without both equality fields', () {
      expect(
        () => MongoAggregation().lookup(from: 'users', as: 'owner', localField: 'ownerId'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects mixing pipeline and equality fields', () {
      expect(
        () => MongoAggregation().lookup(
          from: 'users',
          as: 'owner',
          localField: 'ownerId',
          foreignField: '_id',
          pipeline: [
            {'\$limit': 1},
          ],
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('raw stages and copying', () {
    test('addStage normalizes the leading dollar', () {
      expect(MongoAggregation().addStage('facet', {'a': 1}).build(), [
        {
          '\$facet': {'a': 1},
        },
      ]);
      expect(MongoAggregation().addStage('\$out', 'archive').build(), [
        {'\$out': 'archive'},
      ]);
    });

    test('build returns an independent copy', () {
      final pipeline = MongoAggregation().match({'active': true});
      final built = pipeline.build();
      (built.first['\$match'] as Map<String, Object?>)['active'] = false;
      built.add({'\$limit': 1});

      expect(pipeline.build(), [
        {
          '\$match': {'active': true},
        },
      ]);
    });

    test('two pipelines with the same stages are equal', () {
      expect(
        MongoAggregation().limit(1),
        MongoAggregation().limit(1),
      );
      expect(
        MongoAggregation().limit(1),
        isNot(MongoAggregation().limit(2)),
      );
    });
  });
}
