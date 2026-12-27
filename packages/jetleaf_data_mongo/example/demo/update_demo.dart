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

/// Demonstrates the fluent [MongoUpdate] update-document builder.
///
/// MongoDB update documents are maps of update operators to field/value maps.
/// The demo prints several of them, from a mixed field update to array and
/// numeric operators, so the nested shape is visible.
Future<void> runUpdateDemo() async {
  printHeading('MongoUpdate - fluent update builder');

  final profile = MongoUpdate()
      .set('displayName', 'Ada Lovelace')
      .inc('logins', 1)
      .push('tags', 'math')
      .addToSet('roles', 'admin')
      .unset('legacyFlag')
      .build();
  printDocument('set + inc + push + addToSet + unset', profile);

  final upsertDefaults = MongoUpdate()
      .set('status', 'active')
      .setOnInsert('createdAt', DateTime.utc(2026, 1, 15))
      .build();
  printDocument('setOnInsert applies only when an upsert inserts', upsertDefaults);

  final arrayOps = MongoUpdate()
      .pushEach('tags', ['dart', 'backend'])
      .pull('roles', 'guest')
      .popFirst('queue')
      .build();
  printDocument('pushEach + pull + popFirst', arrayOps);

  final numericOps = MongoUpdate().mul('score', 2).min('best', 10).max('worst', 10).build();
  printDocument('mul + min + max', numericOps);

  final renamed = MongoUpdate().rename('oldName', 'newName').currentDate('touchedAt').build();
  printDocument('rename + currentDate', renamed);

  final raw = MongoUpdate()
      .set('a', 1)
      .raw({
        r'$bit': {
          'flags': {r'and': 1},
        },
      })
      .build();
  printDocument('raw merges an operator document', raw);

  printEntry('isEmpty on a fresh builder', MongoUpdate().isEmpty());
}
