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

// test/mongo_connection_factory_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo_driver/mongo.dart';
import 'package:test/test.dart';

void main() {
  final config = MongoConnectionConfig(
    uri: 'mongodb://localhost:27017',
    databaseName: 'shop',
    poolSize: 4,
    connectTimeout: const Duration(seconds: 7),
  );

  group('MongoConnectionFactory', () {
    test('reports the configured pool size', () {
      expect(MongoConnectionFactory(config).getMaxConnections(), 4);
    });

    test('refuses to open a connection after close', () async {
      final factory = MongoConnectionFactory(config);
      await factory.close();

      await expectLater(
        factory.getConnection(),
        throwsA(isA<CannotGetDatabaseConnectionException>()),
      );
    });
  });

  group('MongoConnectionPoolFactory', () {
    test('seeds the pool from the MongoDB configuration', () async {
      final pool = MongoConnectionPoolFactory(config: config).create(
        clientFactory: () async => throw UnsupportedOperationException(
          'the pool is not used in this test',
        ),
      );

      expect(pool.getMaxConnections(), 4);
      expect(pool, isA<ConfigurableConnectionPool>());
      expect(
        (pool as ConfigurableConnectionPool)
            .getConfiguration()
            .getConnectionTimeout(),
        const Duration(seconds: 7),
      );

      await pool.close();
    });

    test('honours an explicit pool configuration', () async {
      final pool = MongoConnectionPoolFactory(config: config).create(
        clientFactory: () async => throw UnsupportedOperationException(
          'the pool is not used in this test',
        ),
        configuration: const PoolConfiguration(maxConnections: 2),
      );

      expect(pool.getMaxConnections(), 2);

      await pool.close();
    });
  });
}
