import 'dart:io';

import 'package:jetleaf_tools/src/cache/indexer/declaration_builder.dart';
import 'package:jetleaf_tools/src/cache/indexer/file_discovery.dart';
import 'package:jetleaf_tools/src/plugin/project/project_extension_snapshot.dart';
import 'package:test/test.dart';

import '../helpers/aot_test_setup.dart' show ensureTestAotRegisteredSync;

void main() {
  ensureTestAotRegisteredSync();

  group('ProjectExtensionSnapshot', () {
    late Directory projectRoot;

    setUp(() {
      projectRoot = Directory.systemTemp.createTempSync('snapshot_test_');
      Directory('${projectRoot.path}/lib').createSync(recursive: true);
      File('${projectRoot.path}/lib/a.dart').writeAsStringSync('class A {}\n');
    });

    tearDown(() {
      if (projectRoot.existsSync()) projectRoot.deleteSync(recursive: true);
    });

    test('round-trips discovered files and declarations', () async {
      final files = await FileDiscovery(projectRoot).discover(
        skipTests: false,
        packagesToExclude: const [],
        packagesToScan: const [],
        filesToExclude: const [],
      );
      final components = await DeclarationBuilder().build(
        files: files,
        packageName: 'snapshot_test',
      );

      final snapshot = await ProjectExtensionSnapshot.write(
        projectRoot: projectRoot,
        files: files,
        components: components,
      );

      final restored = await snapshot.read();
      expect(restored, isNotNull);
      expect(
        restored!.files.dartFiles.map((file) => file.path),
        contains('${projectRoot.path}/lib/a.dart'),
      );
      expect(restored.files.packageUris, files.packageUris);
      expect(restored.files.packageNames, files.packageNames);
      expect(
        restored.components.map((component) => component.getName()),
        contains('A'),
      );

      final fromArguments =
          ProjectExtensionSnapshot.fromArguments([snapshot.argument]);
      expect(fromArguments, isNotNull);
      expect(fromArguments!.directory.path, snapshot.directory.path);

      await snapshot.delete();
      expect(snapshot.directory.existsSync(), isFalse);
    });

    test('returns null when the snapshot is missing', () async {
      final snapshot =
          ProjectExtensionSnapshot(Directory('${projectRoot.path}/missing'));
      expect(await snapshot.read(), isNull);
      expect(ProjectExtensionSnapshot.fromArguments(const []), isNull);
    });
  });
}
