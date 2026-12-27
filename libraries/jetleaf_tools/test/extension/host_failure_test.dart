import 'package:test/test.dart';

import './support/extension_test_support.dart';

void main() {
  group('DefaultBuildExtensionHost failure policy', () {
    PluginExtensionHost hostWith(List<PluginExtension> extensions) =>
        DefaultBuildExtensionHost(
          DefaultBuildExtensionRegistry(extensions),
          const DefaultBuildExtensionOrderResolver(),
        );

    test('best-effort failure is reported and later extensions still run',
        () async {
      final executions = <String>[];
      final diagnostics = CollectingDiagnosticSink();
      final host = hostWith([
        RecordingExtension(
          id: 'a',
          executions: executions,
          fail: true,
          bestEffort: true,
        ),
        RecordingExtension(id: 'b', executions: executions),
      ]);

      final outcome = await host.run(createTestContext(diagnostics: diagnostics));

      expect(executions, ['a', 'b']);
      expect(diagnostics.hasErrors(), isTrue);
      expect(outcome.hasFailures(), isTrue);
    });

    test('fatal failure stops the build', () async {
      final executions = <String>[];
      final host = hostWith([
        RecordingExtension(id: 'a', executions: executions, fail: true),
        RecordingExtension(id: 'b', executions: executions),
      ]);

      await expectLater(
        host.run(createTestContext()),
        throwsA(isA<PluginExecutionException>()),
      );
      expect(executions, ['a']);
    });

    test('records a run per executed extension', () async {
      final executions = <String>[];
      final host = hostWith([
        RecordingExtension(id: 'a', executions: executions),
        RecordingExtension(id: 'b', executions: executions),
      ]);

      final outcome = await host.run(createTestContext());

      expect(outcome.runs.map((run) => run.extensionId), ['a', 'b']);
      expect(outcome.runs.every((run) => run.isSuccess), isTrue);
    });

    test('reports run start and end for each extension', () async {
      final executions = <String>[];
      final started = <String>[];
      final finished = <String>[];
      final host = DefaultBuildExtensionHost(
        DefaultBuildExtensionRegistry([
          RecordingExtension(id: 'a', executions: executions),
          RecordingExtension(id: 'b', executions: executions),
        ]),
        const DefaultBuildExtensionOrderResolver(),
        onRunStart: (extension, phase) =>
            started.add('${extension.obtainId()}:${phase.name}'),
        onRunEnd: (run) => finished.add(run.extensionId),
      );

      await host.run(createTestContext());

      expect(started, ['a:generation', 'b:generation']);
      expect(finished, ['a', 'b']);
    });
  });
}