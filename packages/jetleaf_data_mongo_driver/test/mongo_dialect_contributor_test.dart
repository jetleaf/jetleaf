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

// test/mongo_dialect_contributor_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo_driver/jetleaf_data_mongo_driver.dart';
import 'package:test/test.dart';

void main() {
  group('MongoDriverDialectContributor', () {
    DefaultDialectRegistry registry() {
      final registry = DefaultDialectRegistry();
      const MongoDriverDialectContributor().contribute(registry);
      return registry;
    }

    test('registers mongodb and its mongo alias', () {
      final dialects = registry();

      expect(dialects.supports('mongodb'), isTrue);
      expect(dialects.supports('mongo'), isTrue);
      expect(dialects.getDialect('mongodb'), isA<MongoDialect>());
      expect(dialects.getDialect('mongo'), isA<MongoDialect>());
    });

    test('infers the MongoDB dialect from a connection URL', () {
      expect(
        registry().getDialectForUrl('mongodb://localhost:27017/app').getName(),
        'mongodb',
      );
    });

    test('reports the engine family as its name', () {
      expect(const MongoDriverDialectContributor().getName(), 'mongodb');
    });
  });
}
