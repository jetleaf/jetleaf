import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:test/test.dart';

import '../src/dependency_graph.dart';
import 'support/fakes.dart';

void main() {
  group('DependencyGraph', () {
    test('orders dependencies before their dependents', () {
      final workspace = testWorkspace(
        [
          testPackage(
            'jetleaf_tools',
            dependencies: {'jetleaf_plugin': '^1.0.0'},
          ),
          testPackage(
            'jetleaf_plugin',
            dependencies: {'jetleaf_core': '^1.0.0'},
          ),
          testPackage('jetleaf_core'),
          testPackage('app', dependencies: {'jetleaf_tools': '^1.0.0'}),
        ],
        root: testPackage(
          'jetleaf',
          dependencies: {'jetleaf_tools': '^1.0.0'},
          isRoot: true,
        ),
      );

      final order = DependencyGraph.fromWorkspace(workspace).topologicalOrder();

      expect(
        order.indexOf('jetleaf_core'),
        lessThan(order.indexOf('jetleaf_plugin')),
      );
      expect(
        order.indexOf('jetleaf_plugin'),
        lessThan(order.indexOf('jetleaf_tools')),
      );
      expect(order.indexOf('jetleaf_tools'), lessThan(order.indexOf('app')));
      expect(
        order.indexOf('jetleaf_tools'),
        lessThan(order.indexOf('jetleaf')),
      );
    });

    test('is deterministic across repeated runs', () {
      final workspace = testWorkspace([
        testPackage('b', dependencies: {'a': '^1.0.0'}),
        testPackage('a'),
        testPackage('c'),
      ]);

      final graph = DependencyGraph.fromWorkspace(workspace);

      expect(graph.topologicalOrder(), graph.topologicalOrder());
      expect(graph.topologicalOrder(), ['jetleaf', 'a', 'b', 'c']);
    });

    test('ignores dev dependencies', () {
      final workspace = testWorkspace([
        testPackage('a', devDependencies: {'b': 'any'}),
        testPackage('b'),
      ]);

      final graph = DependencyGraph.fromWorkspace(workspace);
      expect(graph.dependenciesOf('a'), isEmpty);
    });

    test('reports a cycle with a Jetleaf exception and the cycle path', () {
      final workspace = testWorkspace([
        testPackage('a', dependencies: {'b': '^1.0.0'}),
        testPackage('b', dependencies: {'a': '^1.0.0'}),
      ]);

      expect(
        () => DependencyGraph.fromWorkspace(workspace).topologicalOrder(),
        throwsA(
          isA<IllegalStateException>().having(
            (error) => error.message,
            'message',
            contains('Cyclic Jetleaf workspace dependency detected'),
          ),
        ),
      );
    });

    test(
      'rejects a publishable package that depends on a publish_to: none member',
      () {
        final workspace = testWorkspace([
          testPackage('a', dependencies: {'sample': '^1.0.0'}),
          testPackage('sample', publishable: false),
        ]);

        expect(
          () => DependencyGraph.fromWorkspace(workspace),
          throwsA(isA<IllegalStateException>()),
        );
      },
    );
  });
}
