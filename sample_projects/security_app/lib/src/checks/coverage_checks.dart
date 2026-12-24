import '../coverage/coverage_manifest.dart';
import 'check.dart';

/// Validates the generated public-surface coverage manifest.
///
/// The manifest is produced by `tool/coverage.dart` from the package barrels,
/// so a type that is neither exercised nor explicitly excused fails the build
/// of the manifest and this check.
class CoverageChecks implements CheckGroup {
  @override
  String obtainName() => 'Public surface coverage';

  @override
  Future<void> run(CheckRunner runner) async {
    await runner.check('every exported type is covered or explicitly not applicable', () {
      final uncovered = COVERAGE
          .where((entry) => entry.status != 'covered' && entry.status != 'not-applicable')
          .map((entry) => entry.type)
          .toList();
      runner.ensure(uncovered.isEmpty, 'uncovered: ${uncovered.join(', ')}');
    });

    await runner.check('the manifest enumerates the package surface', () {
      runner.ensure(COVERAGE.length > 100, 'the surface is large');
      runner.ensure(
        COVERAGE.every((entry) => entry.type.isNotEmpty && entry.reference.isNotEmpty),
        'every entry names a type and a reference',
      );
      runner.ensure(
        COVERAGE.map((entry) => entry.type).toSet().length == COVERAGE.length,
        'type names are unique',
      );
    });
  }
}
