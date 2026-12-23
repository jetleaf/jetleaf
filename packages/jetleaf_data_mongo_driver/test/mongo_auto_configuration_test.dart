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

// test/mongo_auto_configuration_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo_driver/jetleaf_data_mongo_driver.dart';
import 'package:test/test.dart';

void main() {
  group('MongoDriverAutoConfiguration', () {
    test('registers the driver package name', () {
      DataPackageNames.register(
        MongoDriverAutoConfiguration.PACKAGE_KEY,
        'cleared_for_test',
      );

      MongoDriverAutoConfiguration();

      expect(
        DataPackageNames.get(MongoDriverAutoConfiguration.PACKAGE_KEY),
        MongoDriverAutoConfiguration.PACKAGE_NAME,
      );
      expect(
        DataPackageNames.get('data_mongo_driver'),
        'jetleaf_data_mongo_driver',
      );
    });

    test('owns a stable pod name', () {
      expect(
        MongoDriverAutoConfiguration.NAME,
        'jetleaf.data.mongo.driver.configuration',
      );
    });
  });
}
