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

final class _TestWriter extends AotSubRegistrarWriter {
  const _TestWriter();
}

void main() {
  const writer = _TestWriter();

  group('packageNameFromUri', () {
    test('extracts the package from a package URI', () {
      expect(
        AotSubRegistrarWriter.packageNameFromUri('package:jetleaf_core/lang.dart'),
        'jetleaf_core',
      );
    });

    test('returns null for anything that is not a package URI', () {
      expect(AotSubRegistrarWriter.packageNameFromUri('dart:core'), isNull);
      expect(AotSubRegistrarWriter.packageNameFromUri('file:///tmp/a.dart'), isNull);
      expect(AotSubRegistrarWriter.packageNameFromUri('package:foo'), isNull);
      expect(AotSubRegistrarWriter.packageNameFromUri('package:/foo.dart'), isNull);
    });
  });

  group('escapeDartStringLiteral', () {
    test('escapes backslash, single quote and dollar', () {
      expect(writer.escapeDartStringLiteral(r"it's $5"), r"it\'s \$5");
      expect(writer.escapeDartStringLiteral(r'a\b'), r'a\\b');
    });

    test('leaves a plain string untouched', () {
      expect(writer.escapeDartStringLiteral('plain text'), 'plain text');
    });
  });

  group('isValidDartIdentifier', () {
    test('accepts legal identifiers', () {
      for (final name in ['foo', '_bar', r'$baz', 'a1']) {
        expect(writer.isValidDartIdentifier(name), isTrue, reason: name);
      }
    });

    test('rejects operators, empty strings and leading digits', () {
      for (final name in ['', '1a', 'a-b', '[]', '+', 'with space']) {
        expect(writer.isValidDartIdentifier(name), isFalse, reason: name);
      }
    });

    test('does not filter reserved words', () {
      expect(writer.isValidDartIdentifier('class'), isTrue);
    });
  });

  group('sanitizePackageIdentifier', () {
    test('replaces every invalid character with an underscore', () {
      expect(writer.sanitizePackageIdentifier('jetleaf-core.v2'), 'jetleaf_core_v2');
    });

    test('keeps already valid names', () {
      expect(writer.sanitizePackageIdentifier(r'my_pkg$1'), r'my_pkg$1');
    });
  });

  group('camelCase', () {
    test('lowercases only the first character', () {
      expect(writer.camelCase('UserService'), 'userService');
      expect(writer.camelCase('HTTPClient'), 'hTTPClient');
    });

    test('returns an empty string unchanged', () {
      expect(writer.camelCase(''), '');
    });
  });

  group('isPrimitiveType', () {
    test('recognises primitives and built-in collections', () {
      for (final name in ['int', 'String', 'bool', 'List', 'Map', 'dynamic', 'void']) {
        expect(writer.isPrimitiveType(name), isTrue, reason: name);
      }
    });

    test('rejects parameterized and user-defined types', () {
      expect(writer.isPrimitiveType('List<String>'), isFalse);
      expect(writer.isPrimitiveType('User'), isFalse);
    });
  });

  group('skippedMemberNames', () {
    test('contains the members inherited from Object', () {
      expect(
        AotSubRegistrarWriter.skippedMemberNames,
        containsAll(<String>['toString', 'hashCode', 'noSuchMethod', 'runtimeType']),
      );
    });
  });

  group('header writers', () {
    test('root header is a part of the root registry', () {
      final buffer = StringBuffer();
      writer.writeRootPartHeader(buffer);

      final output = buffer.toString();
      expect(output, contains('// ignore_for_file: type=lint'));
      expect(output, contains("part of 'registry.g.dart';"));
      expect(output, endsWith('\n'));
    });

    test('nested header points at the parent registry', () {
      final buffer = StringBuffer();
      writer.writeNestedPartHeader(buffer, 'Custom Sub-Registry');

      final output = buffer.toString();
      expect(output, contains("part of '../registry.g.dart';"));
      expect(output, contains('Custom Sub-Registry'));
    });

    test('omits the part directive when no target is given', () {
      final buffer = StringBuffer();
      writer.writeGeneratedHeader(buffer, 'Standalone');

      final output = buffer.toString();
      expect(output, contains('Standalone'));
      expect(output, isNot(contains("part of '")));
    });

    test('appends a custom part target', () {
      final buffer = StringBuffer();
      writer.writeGeneratedHeader(buffer, 'Custom', partOf: 'custom.dart');

      expect(buffer.toString(), contains("part of 'custom.dart';"));
    });
  });
}
