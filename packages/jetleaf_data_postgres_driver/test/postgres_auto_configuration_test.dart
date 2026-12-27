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

// test/postgres_auto_configuration_test.dart
//
// Offline tests for PostgresAutoConfiguration reading canonical
// `jetleaf.data.postgres.*` keys from an Environment.

import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_core/property.dart';
import 'package:jetleaf_data_postgres_driver/postgres.dart';
import 'package:test/test.dart';

GlobalEnvironment environmentWith(Map<String, Object> values) {
  final environment = GlobalEnvironment();
  environment.getPropertySources().addFirst(MapPropertySource('test', values));
  return environment;
}

PostgresConnectionConfig read(Map<String, Object> values) =>
    PostgresAutoConfiguration().postgresConnectionConfig(environmentWith(values));

void main() {
  group('PostgresAutoConfiguration', () {
    test('reads the canonical keys without a pool segment', () {
      final config = read({
        'jetleaf.data.postgres.host': 'db.internal',
        'jetleaf.data.postgres.port': '6000',
        'jetleaf.data.postgres.database': 'orders',
        'jetleaf.data.postgres.username': 'orders_app',
        'jetleaf.data.postgres.password': 'secret',
        'jetleaf.data.postgres.ssl-mode': 'verifyFull',
        'jetleaf.data.postgres.application-name': 'orders',
        'jetleaf.data.postgres.connect-timeout': '5s',
        'jetleaf.data.postgres.max-connections': '4',
        'jetleaf.data.postgres.min-idle': '2',
        'jetleaf.data.postgres.connection-timeout': '45s',
        'jetleaf.data.postgres.idle-timeout': '1m',
        'jetleaf.data.postgres.max-lifetime': '2h',
      });

      expect(config.getHost(), 'db.internal');
      expect(config.getPort(), 6000);
      expect(config.getDatabase(), 'orders');
      expect(config.getUsername(), 'orders_app');
      expect(config.getPassword(), 'secret');
      expect(config.getSslMode(), PostgresSslMode.verifyFull);
      expect(config.getApplicationName(), 'orders');
      expect(config.getConnectTimeout(), const Duration(seconds: 5));
      expect(config.getMaxConnections(), 4);
      expect(config.getMinIdle(), 2);
      expect(config.getConnectionTimeout(), const Duration(seconds: 45));
      expect(config.getIdleTimeout(), const Duration(minutes: 1));
      expect(config.getMaxLifetime(), const Duration(hours: 2));
    });

    test('ignores the legacy pool-prefixed keys', () {
      final config = read({
        'jetleaf.data.postgres.pool.max-connections': '4',
        'jetleaf.data.postgres.pool.connection-timeout': '45s',
      });

      expect(config.getMaxConnections(), 10);
      expect(config.getConnectionTimeout(), const Duration(seconds: 30));
    });

    test('rejects a malformed duration instead of falling back', () {
      expect(
        () => read({'jetleaf.data.postgres.connection-timeout': 'soon'}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
