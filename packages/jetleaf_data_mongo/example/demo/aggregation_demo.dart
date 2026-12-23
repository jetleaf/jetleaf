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

import 'package:jetleaf_data_mongo/mongo.dart';

import '../support/console.dart';

/// Demonstrates the [MongoAggregation] pipeline builder.
///
/// A pipeline is an ordered list of single-entry stage documents. The demo
/// builds a realistic reporting pipeline, prints every stage in order, and
/// then shows the shorthand forms and the empty-pipeline state.
Future<void> runAggregationDemo() async {
  printHeading('MongoAggregation - pipeline builder');

  final pipeline = MongoAggregation()
      .match(MongoCriteria().eq('status', 'paid'))
      .group(r'$customerId', {
        'orders': {r'$sum': 1},
        'total': {r'$sum': r'$amount'},
      })
      .sort({'total': -1})
      .skip(5)
      .limit(10)
      .project({'total': 1, 'orders': 1})
      .unwind(r'$items', includeArrayIndex: 'index', preserveNullAndEmptyArrays: true)
      .lookup(from: 'customers', as: 'customer', localField: 'customerId', foreignField: '_id')
      .addStage(r'$out', 'summary')
      .build();

  printEntry('stages', pipeline.length);
  for (var index = 0; index < pipeline.length; index++) {
    printDocument('stage ${index + 1}', pipeline[index]);
  }

  final shorthand = MongoAggregation().unwind('tags').build();
  printDocument('unwind shorthand normalizes the path', shorthand.single);

  final matched = MongoAggregation().match({'active': true}).build();
  printDocument('match also accepts a plain filter document', matched.single);

  final empty = MongoAggregation();
  printEntry('isEmpty on a fresh pipeline', empty.isEmpty());
  printEntry('size', empty.size());
}
