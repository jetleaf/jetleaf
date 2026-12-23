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

import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:test/test.dart';

void main() {
  group('PluginApiVersionRange.includes', () {
    const range = PluginApiVersionRange(minimum: 1, maximum: 2);

    test('accepts both bounds inclusively', () {
      expect(range.includes(1), isTrue);
      expect(range.includes(2), isTrue);
    });

    test('rejects versions outside the bounds', () {
      expect(range.includes(0), isFalse);
      expect(range.includes(3), isFalse);
    });

    test('matches nothing when the bounds are inverted', () {
      const inverted = PluginApiVersionRange(minimum: 5, maximum: 4);

      expect(inverted.includes(4), isFalse);
      expect(inverted.includes(5), isFalse);
    });
  });

  group('PluginApiVersion', () {
    test('advertises a current version and a matching range', () {
      expect(PluginApiVersion.CURRENT, 1);
      expect(
        PluginApiVersion.CURRENT_RANGE.includes(PluginApiVersion.CURRENT),
        isTrue,
      );
      expect(
        PluginApiVersion.CURRENT_RANGE.includes(PluginApiVersion.CURRENT + 1),
        isFalse,
      );
    });
  });

  group('PluginApiVersionRange equality', () {
    test('is value based', () {
      const a = PluginApiVersionRange(minimum: 1, maximum: 3);
      const b = PluginApiVersionRange(minimum: 1, maximum: 3);
      const c = PluginApiVersionRange(minimum: 1, maximum: 4);

      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(c)));
      expect(a, isNot(equals(Object())));
    });
  });
}
