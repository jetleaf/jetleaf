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

// test/mysql_auto_configuration_test.dart
//
// Offline tests for MySqlAutoConfiguration: canonical values and duration
// parsing. The pod method is called directly, as the container calls it after
// resolving the @Value parameters from `jetleaf.data.mysql.*` properties.

import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_data_mysql_driver/mysql.dart';
import 'package:test/test.dart';

MySqlConnectionConfig build({
  String timeout = '30s',
  String poolConnectionTimeout = '30s',
  String poolIdleTimeout = '10m',
  String poolMaxLifetime = '30m',
}) =>
    MySqlAutoConfiguration().mySqlConnectionConfig(
      'db.internal',
      3307,
      'app',
      'app',
      'secret',
      true,
      timeout,
      45,
      4,
      2,
      poolConnectionTimeout,
      poolIdleTimeout,
      poolMaxLifetime,
    );

void main() {
  group('MySqlAutoConfiguration', () {
    test('maps the resolved values onto the configuration', () {
      final config = build();

      expect(config.getHost(), 'db.internal');
      expect(config.getPort(), 3307);
      expect(config.getDatabase(), 'app');
      expect(config.getUsername(), 'app');
      expect(config.getPassword(), 'secret');
      expect(config.isSecure(), isTrue);
      expect(config.getTimeout(), const Duration(seconds: 30));
      expect(config.getCharacterSet(), 45);
      expect(config.getPoolMaxConnections(), 4);
      expect(config.getPoolMinIdle(), 2);
      expect(config.getPoolConnectionTimeout(), const Duration(seconds: 30));
      expect(config.getPoolIdleTimeout(), const Duration(minutes: 10));
      expect(config.getPoolMaxLifetime(), const Duration(minutes: 30));
    });

    test('parses duration strings with units and clock form', () {
      expect(build(timeout: '500ms').getTimeout(), const Duration(milliseconds: 500));
      expect(build(timeout: '2h').getTimeout(), const Duration(hours: 2));
      expect(build(timeout: '1:30').getTimeout(), const Duration(minutes: 1, seconds: 30));
      expect(build(timeout: '12').getTimeout(), const Duration(seconds: 12));
    });

    test('rejects a malformed duration instead of falling back', () {
      expect(() => build(timeout: 'soon'), throwsA(isA<IllegalArgumentException>()));
      expect(
        () => build(poolMaxLifetime: ''),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
