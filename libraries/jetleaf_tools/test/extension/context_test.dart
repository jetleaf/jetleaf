import 'package:jetleaf_tools/jetleaf_tools.dart';
import 'package:test/test.dart';

import 'support/extension_test_support.dart';

void main() {
  group('BuildContextBuilder', () {
    test('rejects a context without collaborators', () {
      expect(
        () => BuildContextBuilder().build(),
        throwsA(isA<BuildExtensionException>()),
      );
    });

    test('derives isForTests from the mode', () {
      final production = createTestContext();
      final tests = createTestContext(mode: BuildMode.test);

      expect(production.isForTests(), isFalse);
      expect(tests.isForTests(), isTrue);
      expect(tests.resolveMode(), BuildMode.test);
    });

    test('exposes the configured services', () {
      final context = createTestContext();

      expect(context.readApiVersion(), BuildApiVersion.CURRENT);
      expect(context.resolvePackageName(), 'test_app');
      expect(context.readArguments(), isEmpty);
      expect(context.readPackages().readPackageNames(), isEmpty);
    });
  });
}
