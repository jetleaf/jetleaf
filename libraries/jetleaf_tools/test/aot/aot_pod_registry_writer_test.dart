import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_tools/src/aot/aot_pod_registry_writer.dart';
import 'package:jetleaf_tools/src/cache/indexer/declaration_builder.dart';
import 'package:jetleaf_tools/src/cache/indexer/file_discovery.dart';
import 'package:test/test.dart';

Future<List<ClassDeclaration>> _componentsOf(Directory root, String packageName) async {
  final discovery = FileDiscovery(root);
  final files = await discovery.discover(
    skipTests: true,
    packagesToExclude: const [],
    packagesToScan: const [],
    filesToExclude: const [],
  );
  return DeclarationBuilder().build(files: files, packageName: packageName);
}

void main() {
  group('AotPodRegistryWriter profile conditions', () {
    late Directory fixture;
    late Directory libDir;

    setUp(() {
      fixture = Directory.systemTemp.createTempSync('aot_pod_registry_writer_test_');
      libDir = Directory('${fixture.path}/lib')..createSync(recursive: true);
    });

    tearDown(() {
      fixture.deleteSync(recursive: true);
    });

    void writeFile(String relativePath, String content) {
      final file = File('${libDir.path}/$relativePath');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    test('emits negated profile for Profile.not named constructor', () async {
      writeFile('config.dart', '''
import 'package:jetleaf_core/annotation.dart';

class MyService {}

@Configuration()
@Profile.not(['custom'])
class DefaultConfig {
  @Pod()
  MyService myService() => MyService();
}
''');

      final components = await _componentsOf(fixture, 'app');
      final classByName = <String, ClassDeclaration>{};
      for (final c in components) {
        classByName[c.getName()] = c;
      }

      final libraryAliases = <String, String>{};
      final classToPrefix = <String, String>{};
      var next = 0;
      for (final c in components) {
        final uri = c.getLibrary().getUri();
        if (uri.isEmpty) continue;
        libraryAliases.putIfAbsent(uri, () => 'p${next++}');
        classToPrefix[c.getName()] = '${libraryAliases[uri]}.';
        classToPrefix[c.getQualifiedName()] = '${libraryAliases[uri]}.';
      }

      final outDir = Directory('${fixture.path}/out')..createSync(recursive: true);
      final fn = await const AotPodRegistryWriter().write(
        packageDir: outDir,
        packageName: 'app',
        components: components,
        libraryAliases: libraryAliases,
        classToPrefix: classToPrefix,
        usedPodNames: <String>{},
        classByName: classByName,
      );

      expect(fn, isNotNull);
      final content = File('${outDir.path}/registry_pods.g.dart').readAsStringSync();
      expect(content, contains("_matchesProfile(activeProfiles, ['custom'], true)"));
      expect(content, isNot(contains("_matchesProfile(activeProfiles, ['custom'], false)")));
    });

    test('keeps explicit negate false for regular Profile', () async {
      writeFile('config.dart', '''
import 'package:jetleaf_core/annotation.dart';

class MyService {}

@Configuration()
@Profile(['custom'])
class CustomConfig {
  @Pod()
  MyService myService() => MyService();
}
''');

      final components = await _componentsOf(fixture, 'app');
      final classByName = <String, ClassDeclaration>{};
      for (final c in components) {
        classByName[c.getName()] = c;
      }

      final libraryAliases = <String, String>{};
      final classToPrefix = <String, String>{};
      var next = 0;
      for (final c in components) {
        final uri = c.getLibrary().getUri();
        if (uri.isEmpty) continue;
        libraryAliases.putIfAbsent(uri, () => 'p${next++}');
        classToPrefix[c.getName()] = '${libraryAliases[uri]}.';
        classToPrefix[c.getQualifiedName()] = '${libraryAliases[uri]}.';
      }

      final outDir = Directory('${fixture.path}/out')..createSync(recursive: true);
      final fn = await const AotPodRegistryWriter().write(
        packageDir: outDir,
        packageName: 'app',
        components: components,
        libraryAliases: libraryAliases,
        classToPrefix: classToPrefix,
        usedPodNames: <String>{},
        classByName: classByName,
      );

      expect(fn, isNotNull);
      final content = File('${outDir.path}/registry_pods.g.dart').readAsStringSync();
      expect(content, contains("_matchesProfile(activeProfiles, ['custom'], false)"));
    });
  });
}
