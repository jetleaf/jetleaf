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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

import '../harness.dart';
import '../support/fixtures.dart';

/// {@template bench_mongo_suite}
/// Measures MongoDB document construction and rendering.
///
/// Three layers are covered: the fluent [MongoCriteria], [MongoUpdate] and
/// [MongoAggregation] builders; their `build()` copy step; and the
/// [MongoDialect] translation of a [QueryCriteria] tree into BSON. No server is
/// involved.
///
/// ### See Also
/// - [BenchFixtures]
/// {@endtemplate}
BenchmarkSuite mongoSuite(BenchFixtures fixtures) {
  final user = fixtures.userMetadata;
  const dialect = MongoDialect();

  final complexCriteria = QueryCriteria.select(
    metadata: user,
    predicate: CompositeCriterion.and([
      PartCriterion(
        const Part(property: 'age', operator_: PartOperator.greaterThanEqual),
      ),
      PartCriterion(
        const Part(property: 'age', operator_: PartOperator.lessThan),
      ),
      PartCriterion(
        const Part(property: 'active', operator_: PartOperator.isTrue),
      ),
      CompositeCriterion.or([
        PartCriterion(
          const Part(
            property: 'email',
            operator_: PartOperator.containing,
            ignoreCase: true,
          ),
        ),
        PartCriterion(
          const Part(
            property: 'lastName',
            operator_: PartOperator.startingWith,
          ),
        ),
      ]),
    ]),
    values: const [18, 65, 'ada', 'Lov'],
  );

  final sort = Sort.by([
    SortOrder.desc('createdAt'),
    SortOrder.asc('lastName'),
  ]);
  final values = {'email': 'ada@example.com', 'age': 36, 'active': true};

  return BenchmarkSuite(
    name: 'mongo',
    description:
        'MongoDB filter, update and aggregation construction and rendering.',
    benchmarks: [
      Benchmark(
        'mongo.criteria.eq',
        () => MongoCriteria().eq('email', 'ada@example.com'),
        description: 'Adds one equality condition.',
      ),
      Benchmark(
        'mongo.criteria.operators',
        () => MongoCriteria()
            .gte('age', 18)
            .lt('age', 65)
            .inList('role', {'admin', 'editor'})
            .notIn('status', ['banned'])
            .exists('nickname')
            .isNull('deletedAt')
            .between('score', 10, 20),
        description: 'Adds seven operator conditions.',
      ),
      Benchmark(
        'mongo.criteria.patterns',
        () => MongoCriteria()
            .contains('email', 'ada.lovelace', ignoreCase: true)
            .startsWith('name', 'Ad')
            .endsWith('name', 'a')
            .regex('sku', '^FX-[0-9]+'),
        description: 'Adds four pattern conditions.',
      ),
      Benchmark(
        'mongo.criteria.composition',
        () => MongoCriteria()
            .eq('active', true)
            .and(MongoCriteria().gte('age', 18))
            .or(MongoCriteria().eq('status', 'pending'))
            .raw({
              'tags': {
                '\$all': ['math', 'code'],
              },
            }),
        description: 'Composes AND, OR and a raw fragment.',
      ),
      Benchmark(
        'mongo.criteria.build',
        () => MongoCriteria()
            .gte('age', 18)
            .lt('age', 65)
            .inList('role', {'admin', 'editor'})
            .contains('email', 'ada')
            .build(),
        description: 'Builds an independent copy of the filter document.',
      ),
      Benchmark(
        'mongo.update.field_operators',
        () => MongoUpdate()
            .set('name', 'Ada')
            .set('age', 36)
            .unset('legacy')
            .inc('logins', 1)
            .mul('factor', 3)
            .min('low', 5)
            .max('high', 10)
            .rename('old', 'new')
            .currentDate('updatedAt'),
        description: 'Appends nine field operators.',
      ),
      Benchmark(
        'mongo.update.array_operators',
        () => MongoUpdate()
            .push('tags', 'math')
            .addToSet('roles', 'admin')
            .pull('tags', 'old')
            .pushEach('tags', ['a', 'b'])
            .addToSetEach('roles', ['admin', 'editor'])
            .pullAll('tags', ['a', 'b'])
            .popFirst('queue')
            .popLast('stack'),
        description: 'Appends eight array operators.',
      ),
      Benchmark(
        'mongo.update.build',
        () => MongoUpdate()
            .set('name', 'Ada')
            .inc('age', 1)
            .push('tags', 'math')
            .build(),
        description: 'Builds an independent copy of the update document.',
      ),
      Benchmark(
        'mongo.aggregation.match',
        () => MongoAggregation()
            .match(MongoCriteria().eq('status', 'paid').gte('total', 10))
            .build(),
        description: 'Builds a match stage from criteria.',
      ),
      Benchmark(
        'mongo.aggregation.pipeline',
        () => MongoAggregation()
            .match(MongoCriteria().eq('active', true))
            .lookup(
              from: 'users',
              localField: 'ownerId',
              foreignField: '_id',
              as: 'owner',
            )
            .unwind('items')
            .group(r'$customerId', {
              'total': {r'$sum': r'$amount'},
              'count': {r'$sum': 1},
            })
            .sort({'total': -1})
            .skip(5)
            .limit(10)
            .project({'name': 1, 'total': 1, '_id': 0})
            .build(),
        description: 'Builds an eight-stage aggregation pipeline.',
      ),
      Benchmark(
        'mongo.aggregation.build',
        () => MongoAggregation().sort({'total': -1}).skip(5).limit(10).build(),
        description: 'Builds an independent copy of the pipeline.',
      ),
      Benchmark(
        'mongo.dialect.filter_document',
        () => dialect.buildFilterDocument(complexCriteria),
        description: 'Translates a nested criterion tree to BSON.',
      ),
      Benchmark(
        'mongo.dialect.sort_document',
        () => dialect.buildSortDocument(sort, user),
        description: 'Translates a sort to a BSON sort spec.',
      ),
      Benchmark(
        'mongo.dialect.insert_document',
        () => dialect.buildInsertDocument(user, values),
        description: 'Shapes an insert payload.',
      ),
      Benchmark(
        'mongo.dialect.update_document',
        () => dialect.buildUpdateDocument(user, values),
        description: 'Shapes a \$set update payload.',
      ),
      Benchmark(
        'mongo.dialect.id_filter',
        () => dialect.buildIdFilter(user, 7, 3),
        description: 'Builds an id plus version filter.',
      ),
      Benchmark(
        'mongo.dialect.render_query',
        () => dialect.renderQuery(complexCriteria),
        description: 'Packs the filter into a rendered statement.',
      ),
    ],
  );
}
