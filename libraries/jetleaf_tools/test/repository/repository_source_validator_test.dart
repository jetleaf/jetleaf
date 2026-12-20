import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:jetleaf_tools/src/repository/validator/parse_repository_source_validator.dart';

void main() {
  group('ParseRepositorySourceValidator', () {
    late Directory fixture;

    setUp(() {
      fixture = Directory.systemTemp.createTempSync('source_validator_test_');
    });

    tearDown(() => fixture.deleteSync(recursive: true));

    String write(String name, String content) {
      final file = File(p.join(fixture.path, name))
        ..writeAsStringSync(content);
      return file.path;
    }

    test('accepts syntactically valid source', () async {
      final path = write('valid.dart', 'final class Valid { Valid(); }\n');

      final results = await const ParseRepositorySourceValidator().validate(
        projectRoot: fixture,
        sourcePaths: [path],
      );

      expect(results, hasLength(1));
      expect(results.single.sourcePath, path);
      expect(results.single.hasErrors, isFalse);
    });

    test('reports syntax errors with locations', () async {
      final path = write('invalid.dart', 'final class Broken {\n');

      final results = await const ParseRepositorySourceValidator().validate(
        projectRoot: fixture,
        sourcePaths: [path],
      );

      expect(results.single.hasErrors, isTrue);
      expect(results.single.diagnostics, isNotEmpty);
      expect(results.single.diagnostics.first.location?.line, greaterThan(0));
    });

    test('reports a missing file', () async {
      final results = await const ParseRepositorySourceValidator().validate(
        projectRoot: fixture,
        sourcePaths: [p.join(fixture.path, 'missing.dart')],
      );

      expect(results.single.hasErrors, isTrue);
    });
  });
}
