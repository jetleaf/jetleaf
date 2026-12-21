import 'package:jetleaf_data/_plugin/extension/data_repository_extension.dart';
import 'package:jetleaf_data/_plugin/extension/lazy_relationship_extension.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:test/test.dart';

void main() {
  group('LazyRelationshipExtension', () {
    const extension = LazyRelationshipExtension();

    test('has a stable id', () {
      expect(extension.obtainId(), 'jetleaf.data.lazy');
    });

    test('runs in the generation phase', () {
      expect(extension.resolvePhases(), {PluginPhase.generation});
    });

    test('runs after the repository proxy extension', () {
      expect(extension.resolveRunsAfter(), [DataRepositoryExtension.ID]);
      expect(extension.resolvePriority(), greaterThan(0));
    });
  });
}
