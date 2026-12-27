// test/dialect/mongo/in_memory_mongo_aggregation_executor_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo/testing.dart';
import 'package:test/test.dart';

void main() {
  late InMemoryDocumentClient client;
  late InMemoryMongoAggregationExecutor executor;

  setUp(() {
    client = InMemoryDocumentClient();
    executor = const InMemoryMongoAggregationExecutor();
    client.seed('orders', [
      {'_id': 'o1', 'customer': 'ada', 'status': 'paid', 'total': 10, 'items': ['a', 'b']},
      {'_id': 'o2', 'customer': 'ada', 'status': 'paid', 'total': 5, 'items': []},
      {'_id': 'o3', 'customer': 'bob', 'status': 'open', 'total': 7, 'items': ['c']},
      {'_id': 'o4', 'customer': 'bob', 'status': 'paid', 'total': 20, 'items': ['d']},
    ]);
    client.seed('customers', [
      {'_id': 'ada', 'name': 'Ada'},
      {'_id': 'bob', 'name': 'Bob'},
    ]);
  });

  Future<List<Map<String, Object?>>> run(List<Map<String, Object?>> pipeline) =>
      executor.execute('orders', pipeline, client);

  group('basic stages', () {
    test('an empty pipeline returns every document', () async {
      final result = await run(const []);

      expect(result, hasLength(4));
    });

    test('match, sort, skip and limit compose in order', () async {
      final result = await run([
        {
          '\$match': {'status': 'paid'},
        },
        {
          '\$sort': {'total': -1},
        },
        {'\$skip': 1},
        {'\$limit': 2},
      ]);

      expect(result.map((document) => document['_id']), ['o1', 'o2']);
    });

    test('negative limit and skip are rejected', () async {
      expect(() => run([{'\$limit': -1}]), throwsA(isA<IllegalArgumentException>()));
      expect(() => run([{'\$skip': -1}]), throwsA(isA<IllegalArgumentException>()));
    });
  });

  group('projection and fields', () {
    test('projects included fields and keeps _id by default', () async {
      final result = await run([
        {'\$match': {'_id': 'o1'}},
        {
          '\$project': {'customer': 1, 'total': 1},
        },
      ]);

      expect(result.single, {'_id': 'o1', 'customer': 'ada', 'total': 10});
    });

    test('projects exclusions', () async {
      final result = await run([
        {'\$match': {'_id': 'o1'}},
        {
          '\$project': {'items': 0, '_id': 0},
        },
      ]);

      expect(result.single, {'customer': 'ada', 'status': 'paid', 'total': 10});
    });

    test('computes fields with expressions in \$project and \$addFields', () async {
      final result = await run([
        {'\$match': {'_id': 'o1'}},
        {
          '\$project': {
            '_id': 0,
            'label': {r'$concat': [r'$customer', '-', r'$status']},
          },
        },
        {
          '\$addFields': {'double': {r'$multiply': [r'$total', 2]}},
        },
      ]);

      expect(result.single['label'], 'ada-paid');
      expect(result.single['double'], 20);
    });

    test('rejects mixing inclusion and exclusion', () async {
      expect(
        () => run([
          {
            '\$project': {'customer': 1, 'items': 0},
          },
        ]),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('unset removes fields', () async {
      final result = await run([
        {'\$match': {'_id': 'o1'}},
        {
          '\$unset': ['items', 'status'],
        },
      ]);

      expect(result.single.containsKey('items'), isFalse);
      expect(result.single.containsKey('status'), isFalse);
    });
  });

  group('group and unwind', () {
    test('groups by a field with common accumulators', () async {
      final result = await run([
        {
          '\$match': {'status': 'paid'},
        },
        {
          '\$group': {
            '_id': r'$customer',
            'orders': {r'$sum': 1},
            'total': {r'$sum': r'$total'},
            'average': {r'$avg': r'$total'},
            'ids': {r'$push': r'$_id'},
          },
        },
        {
          '\$sort': {'_id': 1},
        },
      ]);

      expect(result, [
        {'_id': 'ada', 'orders': 2, 'total': 15, 'average': 7.5, 'ids': ['o1', 'o2']},
        {'_id': 'bob', 'orders': 1, 'total': 20, 'average': 20, 'ids': ['o4']},
      ]);
    });

    test('unwinds array fields, preserving empty arrays on request', () async {
      final dropped = await run([
        {'\$match': {'_id': 'o1'}},
        {'\$unwind': r'$items'},
      ]);
      expect(dropped.map((document) => document['items']), ['a', 'b']);

      final preserved = await run([
        {'\$match': {'_id': 'o2'}},
        {'\$unwind': {'path': r'$items', 'preserveNullAndEmptyArrays': true}},
      ]);
      expect(preserved, hasLength(1));
      expect(preserved.single['items'], isEmpty);
    });

    test('count collapses to one document', () async {
      expect(await run([{'\$count': 'total'}]), [
        {'total': 4},
      ]);
      expect(await run([
        {'\$match': {'status': 'missing'}},
        {'\$count': 'total'},
      ]), isEmpty);
    });
  });

  group('lookup', () {
    test('joins an equality lookup', () async {
      final result = await run([
        {'\$match': {'_id': 'o1'}},
        {
          '\$lookup': {
            'from': 'customers',
            'localField': 'customer',
            'foreignField': '_id',
            'as': 'owner',
          },
        },
      ]);

      expect(result.single['owner'], [
        {'_id': 'ada', 'name': 'Ada'},
      ]);
    });

    test('runs a lookup sub-pipeline', () async {
      final result = await run([
        {'\$match': {'_id': 'o1'}},
        {
          '\$lookup': {
            'from': 'customers',
            'as': 'owners',
            'pipeline': [
              {'\$match': {'_id': 'ada'}},
              {
                '\$project': {'name': 1},
              },
            ],
          },
        },
      ]);

      expect(result.single['owners'], [
        {'_id': 'ada', 'name': 'Ada'},
      ]);
    });
  });

  group('errors', () {
    test('unsupported stages name the stage', () async {
      expect(
        () => run([
          {'\$facet': {'a': []}},
        ]),
        throwsA(
          isA<UnsupportedOperationException>().having(
            (error) => error.message,
            'message',
            contains(r'$facet'),
          ),
        ),
      );
    });

    test('malformed stages are rejected', () async {
      expect(
        () => run([
          {'\$match': 'not-a-document'},
        ]),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => run([
          {'\$sort': 1, '\$limit': 1},
        ]),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('template default', () {
    test('MongoTemplate aggregates offline without an injected executor', () async {
      final template = MongoTemplate(client);

      final result = await template.aggregate(
        'orders',
        MongoAggregation()
            .match(MongoCriteria().eq('status', 'paid'))
            .group(r'$customer', {'total': {r'$sum': r'$total'}})
            .sort({'_id': 1}),
      );

      expect(result, [
        {'_id': 'ada', 'total': 15},
        {'_id': 'bob', 'total': 20},
      ]);
    });
  });
}
