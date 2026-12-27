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

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mysql_driver/mysql.dart';
import 'package:jetleaf_data_sql/mysql.dart' show MySqlDialect;
import 'package:test/test.dart';

void main() {
  group('MySqlDriverDialectContributor', () {
    test('registers the mysql and mariadb dialects', () {
      final registry = DefaultDialectRegistry();
      const MySqlDriverDialectContributor().contribute(registry);

      expect(registry.getDialect('mysql'), isA<MySqlDialect>());
      expect(registry.getDialect('mariadb'), isA<MySqlDialect>());
      expect(registry.supports('MySQL'), isTrue);
    });

    test('registers the driver package name', () {
      const MySqlDriverDialectContributor().contribute(
        DefaultDialectRegistry(),
      );

      expect(
        DataPackageNames.get('data_mysql_driver'),
        'jetleaf_data_mysql_driver',
      );
    });

    test('resolves a mysql connection url to the mysql dialect', () {
      final registry = DefaultDialectRegistry();
      const MySqlDriverDialectContributor().contribute(registry);

      expect(
        registry.getDialectForUrl('mysql://localhost:3306/app'),
        isA<MySqlDialect>(),
      );
      expect(
        registry.getDialectForUrl('jdbc:mariadb://localhost:3306/app'),
        isA<MySqlDialect>(),
      );
    });

    test('reports a stable contributor name', () {
      expect(const MySqlDriverDialectContributor().getName(), 'mysql');
    });
  });
}
