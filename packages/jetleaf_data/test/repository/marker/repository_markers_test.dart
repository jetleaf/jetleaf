import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/annotation/repository_markers.dart';
import 'package:test/test.dart';

void main() {
  group('NoRepositoryPod', () {
    test('is a valueless marker annotation', () {
      const annotation = NoRepositoryPod();

      expect(annotation.annotationType, NoRepositoryPod);
      expect(NoRepositoryPod.CLASS, isNotNull);
    });

    test('uses value equality', () {
      expect(const NoRepositoryPod(), const NoRepositoryPod());
    });
  });

  group('RepositoryDefinition', () {
    test('carries the domain and id types', () {
      final annotation = RepositoryDefinition(String, int);

      expect(annotation.domainType, String);
      expect(annotation.idType, int);
      expect(annotation.annotationType, RepositoryDefinition);
      expect(RepositoryDefinition.CLASS, isNotNull);
    });

    test('uses value equality over both types', () {
      final left = RepositoryDefinition(String, int);
      final right = RepositoryDefinition(String, int);
      final differentId = RepositoryDefinition(String, bool);

      expect(left, right);
      expect(left.hashCode, right.hashCode);
      expect(left, isNot(differentId));
    });
  });
}
