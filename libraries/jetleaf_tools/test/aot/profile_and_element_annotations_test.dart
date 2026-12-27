import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_tools/jetleaf_tools.dart';
import 'package:jetleaf_tools/src/aot/aot_registrar_writer.dart';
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
  group('AOT profile gating and element annotation parity', () {
    late Directory fixture;
    late Directory libDir;

    setUp(() {
      fixture = Directory.systemTemp.createTempSync('aot_profile_annotations_test_');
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

    test('generated registrar accepts active profiles and emits negated guards', () async {
      writeFile('app.dart', '''
import 'package:jetleaf_core/annotation.dart';

class MyService {
  @Marker('field-guard')
  String label = 'x';

  @Marker('method-guard')
  String greet(@Marker('param-guard') String who) => who;
}

@JetleafApplicationStarter()
@EnableMethodSecurity(securedEnabled: true, jsr250Enabled: true)
class MyApp {}

@Configuration()
@Profile.not(['custom'])
class DefaultConfig {
  @Pod()
  MyService myService() => MyService();
}

@Configuration()
@Profile(['custom'])
class CustomConfig {
  @Pod()
  MyService customMyService() => MyService();
}
''');

      final components = await _componentsOf(fixture, 'app');
      final master = await AotRegistrarWriter(projectRoot: fixture, packageName: 'app')
          .writeAotRegistrar(components: components);

      final masterContent = master.readAsStringSync();
      // The registrar contract carries profiles into pod registration, so a
      // negated `@Profile.not(['custom'])` block is evaluated against the
      // environment's active profiles instead of an implicit empty set.
      expect(masterContent, contains('bool? force = false, Set<String>? activeProfiles'));
      expect(masterContent, contains('activeProfiles ?? const <String>{}'));
      expect(masterContent, contains('return negate ? !matches : matches;'));

      final annotationsFile = File('${master.parent.path}/registry_annotations.g.dart');
      expect(annotationsFile.existsSync(), isTrue);
      final annotations = annotationsFile.readAsStringSync();
      expect(annotations, contains('MaterializedLibrary.registerElementAnnotations'));
      expect(annotations, contains("'EnableMethodSecurity'"));
      expect(annotations, contains("'securedEnabled': true"));
      expect(annotations, contains("'jsr250Enabled': true"));
      expect(annotations, contains('method:'));
      expect(annotations, contains("'method-guard'"));
      expect(annotations, contains("'field-guard'"));
      expect(annotations, contains("'param-guard'"));
    });

    test('generated-style registrar narrows to ProfiledAotRegistrar with profiles', () async {
      Set<String>? delivered;
      Future<void> generatedStyle([DefaultListablePodFactory? factory, bool? force = false, Set<String>? activeProfiles]) async {
        delivered = activeProfiles;
      }

      Future<void> legacyStyle([DefaultListablePodFactory? factory]) async {}

      final AotRegistrar generated = generatedStyle;
      final AotRegistrar legacy = legacyStyle;

      expect(generated is ProfiledAotRegistrar, isTrue);
      expect(legacy is ProfiledAotRegistrar, isFalse);

      if (generated case ProfiledAotRegistrar profiled) {
        await profiled(null, false, {'custom'});
      }
      expect(delivered, {'custom'});
    });

    test('negated profile guard excludes default pods under custom and includes under default', () {
      // Mirrors the generated `_matchesProfile` semantics emitted by
      // AotRegistrarWriter (verified textually above): negated profiles
      // match only when none of the listed profiles is active.
      bool matchesProfile(Set<String> activeProfiles, List<String> profiles, bool negate) {
        if (profiles.isEmpty) return true;
        final matches = profiles.any(activeProfiles.contains);
        return negate ? !matches : matches;
      }

      expect(matchesProfile({'custom'}, ['custom'], true), isFalse);
      expect(matchesProfile(<String>{}, ['custom'], true), isTrue);
      expect(matchesProfile({'custom'}, ['custom'], false), isTrue);
      expect(matchesProfile(<String>{}, ['custom'], false), isFalse);
    });
  });
}
