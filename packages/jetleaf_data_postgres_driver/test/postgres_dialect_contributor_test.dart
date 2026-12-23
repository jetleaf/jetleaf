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
import 'package:jetleaf_data_postgres_driver/postgres.dart';
import 'package:jetleaf_data_sql/postgres.dart' show PostgreSqlDialect;
import 'package:test/test.dart';

void main() {
  group('PostgresDriverDialectContributor', () {
    test('registers the PostgreSQL dialect and its alias', () {
      final registry = DefaultDialectRegistry();
      const contributor = PostgresDriverDialectContributor();

      contributor.contribute(registry);

      expect(contributor.getName(), 'postgresql');
      expect(registry.supports('postgresql'), isTrue);
      expect(registry.supports('postgres'), isTrue);
      expect(registry.getDialect('postgresql'), isA<PostgreSqlDialect>());
      expect(registry.getDialect('postgres'), isA<PostgreSqlDialect>());
    });

    test('registers a URL pattern for PostgreSQL connection strings', () {
      final registry = DefaultDialectRegistry();
      const PostgresDriverDialectContributor().contribute(registry);

      expect(registry.getDialectForUrl('postgresql://localhost:5432/app'), isA<PostgreSqlDialect>());
    });

    test('announces the driver package to the data family', () {
      DataPackageNames.register('data_postgres_driver', 'jetleaf_data_postgres_driver');
      const PostgresDriverDialectContributor().contribute(DefaultDialectRegistry());

      expect(DataPackageNames.get('data_postgres_driver'), 'jetleaf_data_postgres_driver');
    });
  });
}
