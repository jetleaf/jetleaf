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

// test/config/supabase_auto_configuration_test.dart
//
// Offline tests for configuration-properties binding. SupabaseConfig is
// registered as a @ConfigurationProperty pod, so the binder converts
// `supabase.*` values with the shared conversion service instead of a pile of
// @Value parameters. These tests cover the two halves without a container: the
// pod method has no parameters, and the duration converter handles the field's
// Duration type.

import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_data_supabase/jetleaf_data_supabase.dart';
import 'package:test/test.dart';

void main() {
  group('SupabaseAutoConfiguration', () {
    test('registers a default configuration pod without @Value parameters', () {
      final config = SupabaseAutoConfiguration().supabaseConfig();

      expect(config, const SupabaseConfig());
    });
  });

  group('SupabaseConfig Duration binding', () {
    final converter = StringToDurationConverter();

    test('parses the canonical connection-timeout forms', () {
      expect(converter.convert('30s'), const Duration(seconds: 30));
      expect(converter.convert('500ms'), const Duration(milliseconds: 500));
      expect(converter.convert('10m'), const Duration(minutes: 10));
      expect(converter.convert('2h'), const Duration(hours: 2));
      expect(converter.convert('1d'), const Duration(days: 1));
      expect(converter.convert('1:30'), const Duration(minutes: 1, seconds: 30));
      expect(
        converter.convert('1:30:45.500'),
        const Duration(hours: 1, minutes: 30, seconds: 45, milliseconds: 500),
      );
      expect(converter.convert('15'), const Duration(seconds: 15));
      expect(converter.convert('PT30S'), const Duration(seconds: 30));
    });

    test('rejects a malformed duration instead of falling back', () {
      expect(
        () => converter.convert('not-a-duration'),
        throwsA(isA<ConversionFailedException>()),
      );
      expect(
        () => converter.convert(''),
        throwsA(isA<ConversionFailedException>()),
      );
    });
  });
}
