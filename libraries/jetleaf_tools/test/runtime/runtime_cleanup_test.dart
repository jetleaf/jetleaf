import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_tools/src/cache/indexer/declaration_builder.dart';
import 'package:jetleaf_tools/src/cache/indexer/file_discovery.dart';
import 'package:test/test.dart';

/// Regression tests for re-registering runtime declarations after a reload.
///
/// `registerCachedDeclarations` only merges, so a deleted class used to stay
/// in the runtime forever. The generated dev stub now clears the declaration
/// caches (`resetRuntimeDeclarations`) before re-registering; this test pins
/// that behavior.
void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('runtime_cleanup_test_');
    Directory('${tempDir.path}/lib').createSync(recursive: true);
  });

  tearDown(() {
    Runtime.cleanup();
    tempDir.deleteSync(recursive: true);
  });

  Future<void> scanAndRegister() async {
    final files = await FileDiscovery(tempDir).discover(
      skipTests: true,
      packagesToExclude: [],
      packagesToScan: [],
      filesToExclude: [],
    );
    final components = await DeclarationBuilder().build(
      files: files,
      packageName: 'repro',
    );
    registerCachedDeclarations(components);
  }

  Set<String> knownNames() => Runtime.getAllClasses()
      .map((declaration) => declaration.getName())
      .where((name) => name == 'A' || name == 'B')
      .toSet();

  test('merge alone keeps deleted classes registered', () async {
    File('${tempDir.path}/lib/a.dart').writeAsStringSync('class A {}\n');
    File('${tempDir.path}/lib/b.dart').writeAsStringSync('class B {}\n');
    await scanAndRegister();
    expect(knownNames(), {'A', 'B'});

    File('${tempDir.path}/lib/b.dart').deleteSync();
    await scanAndRegister();
    // Documents the defect the cleanup call exists to fix.
    expect(knownNames(), contains('B'));
  });

  test('cleanup before re-registering drops deleted classes', () async {
    File('${tempDir.path}/lib/a.dart').writeAsStringSync('class A {}\n');
    File('${tempDir.path}/lib/b.dart').writeAsStringSync('class B {}\n');
    await scanAndRegister();
    expect(knownNames(), {'A', 'B'});

    File('${tempDir.path}/lib/b.dart').deleteSync();
    File('${tempDir.path}/lib/a.dart')
        .writeAsStringSync('class A { int x = 1; }\n');
    Runtime.cleanup();
    await scanAndRegister();

    expect(knownNames(), {'A'});
  });
}
