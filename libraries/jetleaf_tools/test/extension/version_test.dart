import 'package:test/test.dart';

import './support/extension_test_support.dart';

void main() {
  group('PluginExtensionHost version validation', () {
    PluginExtensionHost hostWith(List<PluginExtension> extensions) =>
        DefaultBuildExtensionHost(
          DefaultBuildExtensionRegistry(extensions),
          const DefaultBuildExtensionOrderResolver(),
        );

    test('rejects an extension with an unsupported SPI range', () async {
      final executions = <String>[];
      final host = hostWith([
        RecordingExtension(
          id: 'future',
          executions: executions,
          range: const PluginApiVersionRange(minimum: 99, maximum: 100),
        ),
      ]);

      await expectLater(
        host.run(createTestContext()),
        throwsA(
          isA<PluginUnsupportedApiVersionException>().having(
            (error) => error.message,
            'message',
            allOf(contains('future'), contains('99..100'), contains('1')),
          ),
        ),
      );
      expect(executions, isEmpty);
    });

    test('runs an extension whose range includes the host version', () async {
      final executions = <String>[];
      final host = hostWith([
        RecordingExtension(
          id: 'current',
          executions: executions,
          range: const PluginApiVersionRange(minimum: 1, maximum: 5),
        ),
      ]);

      final outcome = await host.run(createTestContext());

      expect(executions, ['current']);
      expect(outcome.hasFailures(), isFalse);
    });
  });
}