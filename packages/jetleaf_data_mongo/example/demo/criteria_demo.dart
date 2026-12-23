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

/// Demonstrates the fluent [MongoCriteria] filter builder.
///
/// Each block builds a filter, renders it with `build()` and prints the
/// resulting MongoDB filter document, showing how chained calls accumulate
/// into one BSON-shaped map.
Future<void> runCriteriaDemo() async {
  printHeading('MongoCriteria - fluent filter builder');

  final filter = MongoCriteria()
      .eq('status', 'active')
      .gte('age', 18)
      .lt('age', 65)
      .inList('role', ['admin', 'editor'])
      .exists('token')
      .build();
  printDocument('eq + gte/lt + inList + exists', filter);

  final merged = MongoCriteria().gte('age', 18).lte('age', 65).eq('age', 30).build();
  printDocument('operators merge per field; eq becomes \$eq', merged);

  final patterns = MongoCriteria()
      .contains('displayName', 'a.b', ignoreCase: true)
      .startsWith('email', 'ada@')
      .build();
  printDocument('contains (escaped, ignore case) + startsWith', patterns);

  final either = MongoCriteria().eq('status', 'active').or(MongoCriteria().gte('age', 65)).build();
  printDocument('or wraps the clauses in \$or', either);

  final composed = MongoCriteria()
      .eq('tenant', 'acme')
      .and(MongoCriteria().inList('plan', ['pro', 'enterprise']))
      .raw({
        r'$expr': {
          r'$gt': [r'$revenue', 1000],
        },
      })
      .build();
  printDocument('and + raw escape hatch', composed);

  final empty = MongoCriteria();
  printEntry('isEmpty on a fresh builder', empty.isEmpty());
  empty.eq('id', 7);
  printEntry('isEmpty after one condition', empty.isEmpty());
}
