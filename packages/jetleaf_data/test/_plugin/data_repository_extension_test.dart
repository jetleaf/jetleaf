import 'package:jetleaf_data/_plugin/extension/data_repository_extension.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:test/test.dart';

void main() {
  group('DataRepositoryExtension', () {
    const extension = DataRepositoryExtension();

    test('has a stable id', () {
      expect(extension.obtainId(), 'jetleaf.data.repository');
    });

    test('runs in the generation phase at priority 0', () {
      expect(extension.resolvePhases(), {PluginPhase.generation});
      expect(extension.resolvePriority(), 0);
    });
  });
}
