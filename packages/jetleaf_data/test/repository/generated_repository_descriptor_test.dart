import 'package:jetleaf_data/repository.dart';
import 'package:test/test.dart';

void main() {
  group('GeneratedRepositoryDescriptor', () {
    test('accepts the current descriptor version', () {
      expect(
        () => GeneratedRepositoryDescriptor.ensureCompatible(
          GeneratedRepositoryDescriptor.CURRENT_VERSION,
        ),
        returnsNormally,
      );
    });

    test('rejects a stale descriptor version', () {
      expect(
        () => GeneratedRepositoryDescriptor.ensureCompatible(
          GeneratedRepositoryDescriptor.CURRENT_VERSION + 1,
        ),
        throwsA(isA<RepositoryMetadataVersionException>()),
      );
    });
  });
}
