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

// test/postgres/supabase_postgres_dialect_test.dart
//
// Offline tests for the Supabase Postgres dialect contribution: the registry
// gets PostgreSQL under the names and URL patterns Supabase users expect, and
// the package name is registered with DataPackageNames.

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:jetleaf_data_supabase/jetleaf_data_supabase.dart';
import 'package:test/test.dart';

void main() {
  group('SupabasePostgresDialectContributor', () {
    test('registers PostgreSQL under postgres, postgresql and supabase', () {
      final registry = DefaultDialectRegistry.defaults(
        contributors: [const SupabasePostgresDialectContributor()],
      );

      expect(registry.supports('postgresql'), isTrue);
      expect(registry.supports('postgres'), isTrue);
      expect(registry.supports('supabase'), isTrue);
      expect(registry.getDialect('supabase'), isA<PostgreSqlDialect>());
    });

    test('resolves Supabase and Postgres connection URLs', () {
      final registry = DefaultDialectRegistry.defaults(
        contributors: [const SupabasePostgresDialectContributor()],
      );

      expect(
        registry.getDialectForUrl(
          'postgresql://db.ref.supabase.co:5432/postgres',
        ),
        isA<PostgreSqlDialect>(),
      );
      expect(
        registry.getDialectForUrl(
          'postgres://postgres.ref@aws-0-eu.pooler.supabase.com:6543/postgres',
        ),
        isA<PostgreSqlDialect>(),
      );
    });

    test('registers the package name with DataPackageNames', () {
      const SupabasePostgresDialectContributor().contribute(
        DefaultDialectRegistry(),
      );

      expect(DataPackageNames.isRegistered(SupabasePackageNames.KEY), isTrue);
      expect(
        DataPackageNames.get(SupabasePackageNames.KEY),
        SupabasePackageNames.PACKAGE,
      );
    });

    test('reports a stable contributor name', () {
      expect(
        const SupabasePostgresDialectContributor().getName(),
        'supabase-postgres',
      );
    });
  });
}
