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

import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_data_mysql_driver/mysql.dart';
import 'package:mysql1/mysql1.dart' show CharacterSet;
import 'package:test/test.dart';

void main() {
  group('MySqlConnectionConfig', () {
    test('applies the documented defaults', () {
      const config = MySqlConnectionConfig();

      expect(config.getHost(), 'localhost');
      expect(config.getPort(), 3306);
      expect(config.getDatabase(), isNull);
      expect(config.getUsername(), isNull);
      expect(config.getPassword(), isNull);
      expect(config.isSecure(), isFalse);
      expect(config.getTimeout(), const Duration(seconds: 30));
      expect(config.getCharacterSet(), CharacterSet.UTF8MB4);
      expect(config.getPoolMaxConnections(), 10);
      expect(config.getPoolMinIdle(), 0);
      expect(config.getPoolConnectionTimeout(), const Duration(seconds: 30));
      expect(config.getPoolIdleTimeout(), const Duration(minutes: 10));
      expect(config.getPoolMaxLifetime(), const Duration(minutes: 30));
    });

    test('compares by value across every setting', () {
      const left = MySqlConnectionConfig(
        host: 'db',
        port: 3307,
        database: 'app',
        poolMaxConnections: 4,
      );
      const right = MySqlConnectionConfig(
        host: 'db',
        port: 3307,
        database: 'app',
        poolMaxConnections: 4,
      );
      const different = MySqlConnectionConfig(
        host: 'db',
        port: 3307,
        database: 'app',
        poolMaxConnections: 5,
      );

      expect(left, equals(right));
      expect(left.hashCode, equals(right.hashCode));
      expect(left, isNot(equals(different)));
    });

    test('copyWith replaces only the supplied settings', () {
      const base = MySqlConnectionConfig(
        host: 'db',
        port: 3307,
        database: 'app',
      );
      final copy = base.copyWith(port: 3308, secure: true);

      expect(copy.getHost(), 'db');
      expect(copy.getPort(), 3308);
      expect(copy.getDatabase(), 'app');
      expect(copy.isSecure(), isTrue);
      expect(base.getPort(), 3307);
      expect(base.isSecure(), isFalse);
    });

    test(
      'fromEnvironment reads MYSQL_* values and keeps defaults for the rest',
      () {
        final config = MySqlConnectionConfig.fromEnvironment({
          'MYSQL_HOST': 'db.internal',
          'MYSQL_PORT': '3307',
          'MYSQL_DATABASE': 'app',
          'MYSQL_USER': 'app',
          'MYSQL_PASSWORD': 'secret',
          'MYSQL_SECURE': 'yes',
          'MYSQL_TIMEOUT_SECONDS': '12',
          'MYSQL_POOL_MAX_CONNECTIONS': '4',
          'MYSQL_POOL_MIN_IDLE': '2',
        });

        expect(config.getHost(), 'db.internal');
        expect(config.getPort(), 3307);
        expect(config.getDatabase(), 'app');
        expect(config.getUsername(), 'app');
        expect(config.getPassword(), 'secret');
        expect(config.isSecure(), isTrue);
        expect(config.getTimeout(), const Duration(seconds: 12));
        expect(config.getPoolMaxConnections(), 4);
        expect(config.getPoolMinIdle(), 2);
        expect(config.getPoolIdleTimeout(), const Duration(minutes: 10));
      },
    );

    test('fromEnvironment treats blank values as absent', () {
      final config = MySqlConnectionConfig.fromEnvironment({
        'MYSQL_HOST': '  ',
        'MYSQL_DATABASE': '',
        'MYSQL_USER': ' ',
      });

      expect(config.getHost(), 'localhost');
      expect(config.getDatabase(), isNull);
      expect(config.getUsername(), isNull);
    });

    test('fromEnvironment rejects a malformed number', () {
      expect(
        () =>
            MySqlConnectionConfig.fromEnvironment({'MYSQL_PORT': 'not-a-port'}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('fromEnvironment rejects a malformed boolean', () {
      expect(
        () => MySqlConnectionConfig.fromEnvironment({'MYSQL_SECURE': 'maybe'}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('getPoolConfiguration mirrors the pool settings', () {
      const config = MySqlConnectionConfig(
        poolMaxConnections: 4,
        poolMinIdle: 2,
        poolConnectionTimeout: Duration(seconds: 5),
        poolIdleTimeout: Duration(minutes: 1),
        poolMaxLifetime: Duration(minutes: 2),
      );

      final pool = config.getPoolConfiguration();
      expect(pool.getMaxConnections(), 4);
      expect(pool.getMinIdle(), 2);
      expect(pool.getConnectionTimeout(), const Duration(seconds: 5));
      expect(pool.getIdleTimeout(), const Duration(minutes: 1));
      expect(pool.getMaxLifetime(), const Duration(minutes: 2));
      expect(pool.shouldValidateOnCheckout(), isTrue);
      expect(pool.getValidationQuery(), 'SELECT 1');
    });
  });
}
