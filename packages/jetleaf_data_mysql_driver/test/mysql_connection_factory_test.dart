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

import 'package:jetleaf_data/jetleaf_data.dart'
    show CannotGetDatabaseConnectionException;
import 'package:jetleaf_data_mysql_driver/mysql.dart';
import 'package:test/test.dart';

void main() {
  group('MySqlConnectionFactory', () {
    test('does not impose a connection ceiling', () {
      expect(
        MySqlConnectionFactory(
          const MySqlConnectionConfig(),
        ).getMaxConnections(),
        isNull,
      );
    });

    test('rejects checkouts after it is closed', () async {
      final factory = MySqlConnectionFactory(const MySqlConnectionConfig());
      await factory.close();

      await expectLater(
        factory.getConnection(),
        throwsA(isA<CannotGetDatabaseConnectionException>()),
      );
    });

    test('close is idempotent', () async {
      final factory = MySqlConnectionFactory(const MySqlConnectionConfig());
      await factory.close();
      await factory.close();
    });
  });
}
