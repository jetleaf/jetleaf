// test/dialect/mongo/mongo_template_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:test/test.dart';

import '../../support/fake_database_client.dart';

/// A [MongoAggregationExecutor] that records its arguments and returns canned
/// documents.
final class _RecordingAggregationExecutor implements MongoAggregationExecutor {
  final List<Map<String, Object?>> result;

  String? collection;
  List<Map<String, Object?>>? pipeline;
  DatabaseClient? client;

  _RecordingAggregationExecutor([this.result = const []]);

  @override
  Future<List<Map<String, Object?>>> execute(
    String collection,
    List<Map<String, Object?>> pipeline,
    DatabaseClient client,
  ) async {
    this.collection = collection;
    this.pipeline = pipeline;
    this.client = client;
    return result;
  }
}

void main() {
  late FakeDatabaseClient client;
  late DefaultMongoTemplate template;

  setUp(() {
    client = FakeDatabaseClient();
    template = DefaultMongoTemplate(client);
  });

  group('construction', () {
    test('the factory returns the default implementation', () {
      expect(MongoTemplate(client), isA<DefaultMongoTemplate>());
    });

    test('exposes the client and the default executor', () {
      expect(template.getClient(), same(client));
      expect(
        template.getAggregationExecutor(),
        isA<InMemoryMongoAggregationExecutor>(),
      );
    });
  });

  group('insert and find', () {
    test('insert persists through the client', () async {
      final stored = await template.insert('users', {'name': 'Ada', 'age': 36});

      expect(stored['_id'], isNotNull);
      expect(client.collections['users'], hasLength(1));
    });

    test('find without criteria returns every document', () async {
      await template.insert('users', {'name': 'Ada'});
      await template.insert('users', {'name': 'Grace'});

      final documents = await template.find('users');

      expect(documents.map((document) => document['name']), ['Ada', 'Grace']);
    });

    test('find applies a criteria filter', () async {
      await template.insert('users', {'name': 'Ada', 'age': 36});
      await template.insert('users', {'name': 'Bob', 'age': 12});

      final documents = await template.find(
        'users',
        criteria: MongoCriteria().gte('age', 18),
      );

      expect(documents.map((document) => document['name']), ['Ada']);
    });

    test('find forwards sort, limit and skip', () async {
      await template.insert('users', {'name': 'Ada', 'age': 36});
      await template.insert('users', {'name': 'Bob', 'age': 12});
      await template.insert('users', {'name': 'Grace', 'age': 50});

      final documents = await template.find(
        'users',
        sort: {'age': -1},
        skip: 1,
        limit: 1,
      );

      expect(documents.map((document) => document['name']), ['Ada']);
    });

    test('findOne returns the first match or null', () async {
      await template.insert('users', {'name': 'Ada', 'age': 36});
      await template.insert('users', {'name': 'Grace', 'age': 50});

      final oldest = await template.findOne(
        'users',
        MongoCriteria().gte('age', 18),
        sort: {'age': -1},
      );
      final missing = await template.findOne(
        'users',
        MongoCriteria().gte('age', 99),
      );

      expect(oldest?['name'], 'Grace');
      expect(missing, isNull);
    });
  });

  group('update, delete and count', () {
    test('update applies the update document to matches', () async {
      await template.insert('users', {'name': 'Ada', 'age': 36});
      await template.insert('users', {'name': 'Bob', 'age': 12});

      final affected = await template.update(
        'users',
        MongoCriteria().eq('name', 'Ada'),
        MongoUpdate().set('age', 37),
      );

      expect(affected, 1);
      expect(client.collections['users']!.first['age'], 37);
      expect(client.collections['users']!.last['age'], 12);
    });

    test('delete removes matches', () async {
      await template.insert('users', {'name': 'Ada'});
      await template.insert('users', {'name': 'Bob'});

      final deleted = await template.delete('users', MongoCriteria().eq('name', 'Ada'));

      expect(deleted, 1);
      expect(client.collections['users']!.single['name'], 'Bob');
    });

    test('count uses the criteria', () async {
      await template.insert('users', {'age': 36});
      await template.insert('users', {'age': 12});
      await template.insert('users', {'age': 50});

      expect(await template.count('users'), 3);
      expect(await template.count('users', MongoCriteria().gte('age', 18)), 2);
    });
  });

  group('distinct', () {
    test('fetches and de-duplicates values in first-seen order', () async {
      await template.insert('users', {'city': 'London'});
      await template.insert('users', {'city': 'Paris'});
      await template.insert('users', {'city': 'London'});
      await template.insert('users', {'name': 'no city'});

      final cities = await template.distinct('users', 'city');

      expect(cities, ['London', 'Paris', null]);
    });

    test('honours a criteria filter', () async {
      await template.insert('users', {'city': 'London', 'active': true});
      await template.insert('users', {'city': 'Paris', 'active': false});

      final cities = await template.distinct(
        'users',
        'city',
        MongoCriteria().eq('active', true),
      );

      expect(cities, ['London']);
    });
  });

  group('aggregate', () {
    test('delegates the built pipeline to the injected executor', () async {
      final executor = _RecordingAggregationExecutor([
        {'_id': 'paid', 'count': 2},
      ]);
      final aggregating = DefaultMongoTemplate(client, executor: executor);

      final result = await aggregating.aggregate(
        'orders',
        MongoAggregation()
            .match(MongoCriteria().eq('status', 'paid'))
            .group('\$status', {'count': {'\$sum': 1}})
            .sort({'count': -1}),
      );

      expect(result, [
        {'_id': 'paid', 'count': 2},
      ]);
      expect(executor.collection, 'orders');
      expect(executor.client, same(client));
      expect(executor.pipeline, [
        {
          '\$match': {'status': 'paid'},
        },
        {
          '\$group': {
            '_id': '\$status',
            'count': {'\$sum': 1},
          },
        },
        {
          '\$sort': {'count': -1},
        },
      ]);
    });

    test('the default executor aggregates in memory', () async {
      await template.insert('orders', {'status': 'paid', 'total': 10});
      await template.insert('orders', {'status': 'paid', 'total': 5});
      await template.insert('orders', {'status': 'open', 'total': 7});

      final result = await template.aggregate(
        'orders',
        MongoAggregation()
            .match(MongoCriteria().eq('status', 'paid'))
            .group(r'$status', {
              'count': {r'$sum': 1},
              'total': {r'$sum': r'$total'},
            }),
      );

      expect(result, [
        {'_id': 'paid', 'count': 2, 'total': 15},
      ]);
    });

    test('an explicit unsupported executor rejects aggregation', () {
      final guarded = DefaultMongoTemplate(
        client,
        executor: const UnsupportedMongoAggregationExecutor(),
      );

      expect(
        () => guarded.aggregate('orders', MongoAggregation().limit(1)),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });
  });

  group('tailable', () {
    test('throws when the client cannot tail', () {
      expect(
        () => template.tail('logs'),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test('forwards the filter and options to a tailable client', () async {
      final tailable = _TailableClient();
      final tailing = DefaultMongoTemplate(tailable);

      final rows = await tailing
          .tail(
            'logs',
            criteria: MongoCriteria().eq('level', 'error'),
            awaitData: true,
            maxAwaitTimeMS: 25,
          )
          .toList();

      expect(rows, [
        {'_id': 't1'},
      ]);
      expect(tailable.collection, 'logs');
      expect(tailable.filter, {'level': 'error'});
      expect(tailable.awaitData, isTrue);
      expect(tailable.maxAwaitTimeMS, 25);
    });
  });
}

/// A fake document client that additionally supports tailable cursors.
final class _TailableClient extends FakeDatabaseClient implements TailableDocumentClient {
  String? collection;
  Map<String, Object?>? filter;
  bool? awaitData;
  int? maxAwaitTimeMS;

  @override
  Stream<Map<String, Object?>> tailDocuments(
    String collection,
    Map<String, Object?> filter, {
    bool awaitData = false,
    int? maxAwaitTimeMS,
  }) async* {
    this.collection = collection;
    this.filter = filter;
    this.awaitData = awaitData;
    this.maxAwaitTimeMS = maxAwaitTimeMS;
    yield {'_id': 't1'};
  }
}