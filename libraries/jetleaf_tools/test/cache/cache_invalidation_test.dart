import 'dart:io';

import 'package:jetleaf_tools/cache.dart';
import 'package:test/test.dart';

/// Regression tests for the cache manifest written by [CacheWriter].
///
/// The writer used to persist an empty file manifest, which made
/// [CacheManager.isValid] return true forever. These tests drive the real
/// writer and validator (no hand-built entries), so a regression fails here.
void main() {
  group('CacheWriter manifest', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('cache_invalidation_test_');
      Directory('${tempDir.path}/lib').createSync(recursive: true);
      File('${tempDir.path}/lib/a.dart').writeAsStringSync('class A {}\n');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    Future<void> writeCache() async {
      await CacheWriter(tempDir).writeWithComponents(
        components: const [],
        fingerprint: 'fp',
      );
    }

    bool isValid() =>
        CacheManager.isValid(tempDir, configFingerprint: 'fp');

    test('persists the source manifest', () async {
      await writeCache();

      final stored = CacheManager.load(tempDir, configFingerprint: 'fp');
      expect(stored, isNotNull);
      expect(stored!.fileEntries, isNotEmpty);
      expect(stored.fileEntries.keys, contains('lib/a.dart'));
    });

    test('is valid while sources are unchanged', () async {
      await writeCache();
      expect(isValid(), isTrue);
    });

    test('is invalidated when an existing file changes', () async {
      await writeCache();
      // Ensure a different mtime even on coarse filesystems.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      File('${tempDir.path}/lib/a.dart')
          .writeAsStringSync('class A { int x = 1; }\n');
      expect(isValid(), isFalse);
    });

    test('is invalidated when a file is added', () async {
      await writeCache();
      File('${tempDir.path}/lib/b.dart').writeAsStringSync('class B {}\n');
      expect(isValid(), isFalse);
    });

    test('is invalidated when a file is deleted', () async {
      await writeCache();
      File('${tempDir.path}/lib/a.dart').deleteSync();
      expect(isValid(), isFalse);
    });

    test('ignores generated files under lib/_jetleaf', () async {
      final generatedDir = Directory('${tempDir.path}/lib/_jetleaf/main');
      generatedDir.createSync(recursive: true);
      final registry = File('${generatedDir.path}/registry.g.dart')
        ..writeAsStringSync('// generated\n');

      await writeCache();
      expect(isValid(), isTrue);

      // The build rewrites generated artifacts after the cache snapshot; that
      // must not invalidate an otherwise fresh cache.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      registry.writeAsStringSync('// regenerated\n');
      expect(isValid(), isTrue);
    });
  });
}