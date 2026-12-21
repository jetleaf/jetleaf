import 'package:test/test.dart';

import './support/extension_test_support.dart';

void main() {
  group('PluginExtensionCatalog', () {
    test('lists the built-in ids', () {
      expect(PluginExtensionCatalog.readIds(), contains('build-summary'));
    });

    test('creates a requested extension', () {
      final extensions = PluginExtensionCatalog.create(['build-summary']);

      expect(extensions.single, isA<BuildSummaryExtension>());
    });

    test('rejects an unknown id with the available list', () {
      expect(
        () => PluginExtensionCatalog.create(['missing']),
        throwsA(
          isA<PluginMissingException>().having(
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
        createTestContext(artifacts: artifacts, mode: PluginMode.test),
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