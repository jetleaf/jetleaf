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

import 'package:jetleaf_data_postgres_driver/postgres.dart';
import 'package:test/test.dart';

void main() {
  group('PostgresConnectionConfig', () {
    test('uses sensible defaults', () {
      const config = PostgresConnectionConfig();

      expect(config.getHost(), 'localhost');
      expect(config.getPort(), 5432);
      expect(config.getDatabase(), 'postgres');
      expect(config.getUsername(), 'postgres');
      expect(config.getPassword(), isNull);
      expect(config.getSslMode(), PostgresSslMode.disable);
      expect(config.getApplicationName(), 'jetleaf');
      expect(config.getConnectTimeout(), const Duration(seconds: 15));
      expect(config.getMaxConnections(), 10);
      expect(config.getMinIdle(), 0);
      expect(config.getConnectionTimeout(), const Duration(seconds: 30));
      expect(config.getIdleTimeout(), const Duration(minutes: 10));
      expect(config.getMaxLifetime(), const Duration(minutes: 30));
    });

    test('is a value object', () {
      const left = PostgresConnectionConfig(host: 'db', database: 'app');
      const right = PostgresConnectionConfig(host: 'db', database: 'app');
      const different = PostgresConnectionConfig(host: 'db', database: 'other');

      expect(left, right);
      expect(left.hashCode, right.hashCode);
      expect(left, isNot(different));
    });

    test('copyWith replaces only the supplied values', () {
      const base = PostgresConnectionConfig(host: 'db', port: 6000, database: 'app');
      final copy = base.copyWith(port: 7000, sslMode: PostgresSslMode.verifyFull);

      expect(copy.getHost(), 'db');
      expect(copy.getPort(), 7000);
      expect(copy.getDatabase(), 'app');
      expect(copy.getSslMode(), PostgresSslMode.verifyFull);
      expect(base.getPort(), 6000);
    });

    test('projects pool settings onto a PoolConfiguration', () {
      const config = PostgresConnectionConfig(
        maxConnections: 4,
        minIdle: 2,
        connectionTimeout: Duration(seconds: 5),
        idleTimeout: Duration(seconds: 60),
        maxLifetime: Duration(seconds: 120),
      );

      final pool = config.toPoolConfiguration();

      expect(pool.getMaxConnections(), 4);
      expect(pool.getMinIdle(), 2);
      expect(pool.getConnectionTimeout(), const Duration(seconds: 5));
      expect(pool.getIdleTimeout(), const Duration(seconds: 60));
      expect(pool.getMaxLifetime(), const Duration(seconds: 120));
    });
  });
}
