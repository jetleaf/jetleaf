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
  group('PluginSourceLocation', () {
    const location = PluginSourceLocation(
      uri: 'lib/user.dart',
      offset: 42,
      length: 3,
      line: 5,
      column: 7,
    );

    test('renders as uri:line:column', () {
      expect(location.render(), 'lib/user.dart:5:7');
    });

    test('compares by value across every field', () {
      const same = PluginSourceLocation(
        uri: 'lib/user.dart',
        offset: 42,
        length: 3,
        line: 5,
        column: 7,
      );
      const differentColumn = PluginSourceLocation(
        uri: 'lib/user.dart',
        offset: 42,
        length: 3,
        line: 5,
        column: 8,
      );

      expect(location, equals(same));
      expect(location.hashCode, same.hashCode);
      expect(location, isNot(equals(differentColumn)));
    });
  });

  group('PluginDiagnostic.format', () {
    test('omits the location when there is none', () {
      const diagnostic = PluginDiagnostic(
        code: 'GEN001',
        severity: PluginDiagnosticSeverity.warning,
        message: 'no entities found',
      );

      expect(diagnostic.format(), 'GEN001 (warning): no entities found');
    });

    test('includes the rendered location when present', () {
      const diagnostic = PluginDiagnostic(
        code: 'GEN001',
        severity: PluginDiagnosticSeverity.error,
        message: 'unknown type',
        location: PluginSourceLocation(
          uri: 'lib/user.dart',
          offset: 42,
          length: 3,
          line: 5,
          column: 7,
        ),
      );

      expect(
        diagnostic.format(),
        'GEN001 (error) at lib/user.dart:5:7: unknown type',
      );
    });
  });

  group('PluginDiagnostic equality', () {
    test('includes the location', () {
      const a = PluginDiagnostic(
        code: 'GEN001',
        severity: PluginDiagnosticSeverity.info,
        message: 'hello',
      );
      const b = PluginDiagnostic(
        code: 'GEN001',
        severity: PluginDiagnosticSeverity.info,
        message: 'hello',
      );
      const c = PluginDiagnostic(
        code: 'GEN001',
        severity: PluginDiagnosticSeverity.info,
        message: 'hello',
        location: PluginSourceLocation(
          uri: 'lib/user.dart',
          offset: 0,
          length: 1,
          line: 1,
          column: 1,
        ),
      );

      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(c)));
    });
  });
}
