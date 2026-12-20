import 'package:jetleaf_tools/jetleaf_tools.dart';
import 'package:test/test.dart';

import 'support/extension_test_support.dart';

void main() {
  group('DefaultBuildExtensionOrderResolver', () {
    const resolver = DefaultBuildExtensionOrderResolver();

    test('orders dependencies before dependents', () {
      final extensions = [
        RecordingExtension(id: 'c', executions: [], dependencies: const ['b']),
        RecordingExtension(id: 'a', executions: []),
        RecordingExtension(id: 'b', executions: [], dependencies: const ['a']),
      ];

      final ordered = resolver.resolve(extensions)[BuildPhase.generation]!;

      expect(ordered.map((extension) => extension.obtainId()), ['a', 'b', 'c']);
    });

    test('uses priority then id as tie-breakers', () {
      final extensions = [
        RecordingExtension(id: 'm', executions: [], priority: 1),
        RecordingExtension(id: 'z', executions: [], priority: 5),
        RecordingExtension(id: 'a', executions: [], priority: 5),
      ];

      final ordered = resolver.resolve(extensions)[BuildPhase.generation]!;

      expect(ordered.map((extension) => extension.obtainId()), ['a', 'z', 'm']);
    });

    test('groups extensions by phase', () {
      final extensions = [
        RecordingExtension(
          id: 'analyze',
          executions: [],
          phases: const {BuildPhase.analysis},
        ),
        RecordingExtension(id: 'generate', executions: []),
      ];

      final ordered = resolver.resolve(extensions);

      expect(ordered[BuildPhase.analysis]!.single.obtainId(), 'analyze');
      expect(ordered[BuildPhase.generation]!.single.obtainId(), 'generate');
      expect(ordered[BuildPhase.discovery], isEmpty);
    });

    test('rejects cycles with the full path', () {
      final extensions = [
        RecordingExtension(id: 'a', executions: [], dependencies: const ['b']),
        RecordingExtension(id: 'b', executions: [], dependencies: const ['c']),
        RecordingExtension(id: 'c', executions: [], dependencies: const ['a']),
      ];

      expect(
        () => resolver.resolve(extensions),
        throwsA(
          isA<BuildExtensionCycleException>().having(
            (error) => error.message,
            'message',
            contains('a -> b -> c -> a'),
          ),
        ),
      );
    });

    test('rejects unknown dependencies and lists known ids', () {
      final extensions = [
        RecordingExtension(
          id: 'a',
          executions: [],
          dependencies: const ['missing'],
        ),
      ];

      expect(
        () => resolver.resolve(extensions),
        throwsA(
          isA<BuildExtensionUnknownDependencyException>().having(
            (error) => error.message,
            'message',
            allOf(contains('missing'), contains('a')),
          ),
        ),
      );
    });

    test('rejects duplicate ids', () {
      final extensions = [
        RecordingExtension(id: 'a', executions: []),
        RecordingExtension(id: 'a', executions: []),
      ];

      expect(
        () => resolver.resolve(extensions),
        throwsA(isA<BuildExtensionDuplicateIdException>()),
      );
    });
  });
}
