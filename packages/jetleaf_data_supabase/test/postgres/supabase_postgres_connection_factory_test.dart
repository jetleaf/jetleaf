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

// test/postgres/supabase_postgres_connection_factory_test.dart
//
// Offline lifecycle tests for SupabasePostgresConnectionFactory. They never
// open a socket: the factory is created, inspected and closed.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_supabase/postgres.dart';
import 'package:test/test.dart';

void main() {
  group('SupabasePostgresConnectionFactory', () {
    test('rejects an incomplete configuration', () {
      expect(
        () => SupabasePostgresConnectionFactory(const SupabaseConfig()),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('exposes its configuration and connection ceiling', () {
      final factory = SupabasePostgresConnectionFactory(
        const SupabaseConfig(host: 'db.ref.supabase.co', maxConnections: 3),
      );

      expect(factory.getConfig().host, 'db.ref.supabase.co');
      expect(factory.getMaxConnections(), 3);
      expect(factory.isClosed(), isFalse);
    });

    test('closes once and rejects later checkouts', () async {
      final factory = SupabasePostgresConnectionFactory(
        const SupabaseConfig(host: 'db.ref.supabase.co'),
      );

      await factory.close();
      await factory.close();

      expect(factory.isClosed(), isTrue);
      await expectLater(
        factory.getConnection(),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });
}
