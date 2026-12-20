import 'package:jetleaf_tools/jetleaf_tools.dart';
import 'package:test/test.dart';

import 'support/extension_test_support.dart';

void main() {
  group('BuildExtensionCatalog', () {
    test('lists the built-in ids', () {
      expect(BuildExtensionCatalog.readIds(), contains('build-summary'));
    });

    test('creates a requested extension', () {
      final extensions = BuildExtensionCatalog.create(['build-summary']);

      expect(extensions.single, isA<BuildSummaryExtension>());
    });

    test('rejects an unknown id with the available list', () {
      expect(
        () => BuildExtensionCatalog.create(['missing']),
        throwsA(
          isA<BuildExtensionMissingException>().having(
            (error) => error.message,
            'message',
            allOf(contains('missing'), contains('build-summary')),
          ),
        ),
      );
    });
  });

  group('BuildSummaryExtension', () {
    test('writes the summary through the artifact sink', () async {
      final artifacts = InMemoryArtifactSink();

      await const BuildSummaryExtension().run(
        createTestContext(artifacts: artifacts, mode: BuildMode.test),
      );

      final content = artifacts.read('.jetleaf/build/build_summary.txt');
      expect(content, isNotNull);
      expect(content, contains('package: test_app'));
      expect(content, contains('mode: test'));
      expect(content, contains('forTests: true'));
      expect(artifacts.listOwned('build-summary'),
          {'.jetleaf/build/build_summary.txt'});
    });
  });
}
