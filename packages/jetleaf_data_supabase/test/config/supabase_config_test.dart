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

// test/config/supabase_config_test.dart
//
// Offline tests for SupabaseConfig: defaults, derived values, validation and
// value semantics. Nothing here opens a socket.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';
import 'package:test/test.dart';

void main() {
  group('SupabaseConfig', () {
    test('uses neutral defaults', () {
      const config = SupabaseConfig();

      expect(config.url, isEmpty);
      expect(config.anonKey, isEmpty);
      expect(config.serviceKey, isEmpty);
      expect(config.host, isEmpty);
      expect(config.port, 5432);
      expect(config.database, 'postgres');
      expect(config.username, 'postgres');
      expect(config.password, isEmpty);
      expect(config.ssl, isTrue);
      expect(config.schema, 'public');
      expect(config.maxConnections, 10);
      expect(config.connectionTimeout, const Duration(seconds: 30));
    });

    test('prefers the service key over the anon key', () {
      const config = SupabaseConfig(anonKey: 'anon', serviceKey: 'service');

      expect(config.getApiKey(), 'service');
      expect(config.copyWith(serviceKey: '').getApiKey(), 'anon');
    });

    test('builds the REST URL and trims trailing slashes', () {
      const config = SupabaseConfig(url: 'https://ref.supabase.co/');

      expect(config.getRestUrl(), 'https://ref.supabase.co/rest/v1');
      expect(const SupabaseConfig().getRestUrl(), '/rest/v1');
    });

    test('reports which surface is configured', () {
      const restOnly = SupabaseConfig(
        url: 'https://ref.supabase.co',
        anonKey: 'key',
      );
      const pgOnly = SupabaseConfig(host: 'db.ref.supabase.co');

      expect(restOnly.hasPostgrestCredentials(), isTrue);
      expect(restOnly.hasPostgresCredentials(), isFalse);
      expect(pgOnly.hasPostgrestCredentials(), isFalse);
      expect(pgOnly.hasPostgresCredentials(), isTrue);
    });

    test('validates PostgREST settings with IllegalArgumentException', () {
      expect(
        () => const SupabaseConfig().validateForPostgrest(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const SupabaseConfig(
          url: 'https://ref.supabase.co',
        ).validateForPostgrest(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const SupabaseConfig(
          url: 'https://ref.supabase.co',
          anonKey: 'key',
          schema: ' ',
        ).validateForPostgrest(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const SupabaseConfig(
          url: 'https://ref.supabase.co',
          anonKey: 'key',
        ).validateForPostgrest(),
        returnsNormally,
      );
    });

    test('validates Postgres settings with IllegalArgumentException', () {
      expect(
        () => const SupabaseConfig().validateForPostgres(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const SupabaseConfig(
          host: 'db.ref.supabase.co',
          port: 0,
        ).validateForPostgres(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const SupabaseConfig(
          host: 'db.ref.supabase.co',
          username: '',
        ).validateForPostgres(),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(
        () => const SupabaseConfig(
          host: 'db.ref.supabase.co',
        ).validateForPostgres(),
        returnsNormally,
      );
    });

    test('copyWith keeps untouched values and compares by value', () {
      const original = SupabaseConfig(host: 'db.ref.supabase.co', port: 5432);
      final copy = original.copyWith(port: 6543);

      expect(copy.host, original.host);
      expect(copy.port, 6543);
      expect(
        copy,
        equals(SupabaseConfig(host: 'db.ref.supabase.co', port: 6543)),
      );
      expect(copy, isNot(equals(original)));
      expect(copy.hashCode, isNot(equals(original.hashCode)));
    });
  });
}
