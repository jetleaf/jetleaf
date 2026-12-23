import 'dart:io';

import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:test/test.dart';

import '../src/workspace_discovery.dart';

void main() {
  group('WorkspaceDiscovery', () {
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('jetleaf_publish_discovery_');
    });

    tearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    void write(String relativePath, String content) {
      final file = File('${temp.path}/$relativePath');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    test(
      'discovers the root package and members, marking publish_to: none',
      () {
        write('pubspec.yaml', '''
name: jetleaf
version: 2.1.4
workspace:
  - libraries/jetleaf_core
  - sample_projects/ultimate
''');
        write('libraries/jetleaf_core/pubspec.yaml', '''
name: jetleaf_core
version: 2.2.0
resolution: workspace
dependencies:
  meta: ^1.18.0
''');
        write('sample_projects/ultimate/pubspec.yaml', '''
name: ultimate
version: 1.0.0
publish_to: none
resolution: workspace
dependencies:
  jetleaf_core: any
''');

        final workspace = WorkspaceDiscovery(temp.path).discover();

        expect(workspace.root.name, 'jetleaf');
        expect(workspace.root.isWorkspaceRoot, isTrue);
        expect(workspace.root.directory, '.');
        expect(workspace.members.map((member) => member.name), [
          'jetleaf_core',
          'ultimate',
        ]);
        expect(workspace.publishablePackages.map((package) => package.name), [
          'jetleaf',
          'jetleaf_core',
        ]);
        expect(workspace.packageNamed('ultimate')!.isPublishable, isFalse);
        expect(
          workspace.packageNamed('ultimate')!.dependencies['jetleaf_core'],
          'any',
        );
      },
    );

    test('keeps declaration order for deterministic ordering', () {
      write('pubspec.yaml', '''
name: jetleaf
version: 2.1.4
workspace:
  - packages/zeta
  - packages/alpha
''');
      write('packages/zeta/pubspec.yaml', 'name: zeta\nversion: 1.0.0\n');
      write('packages/alpha/pubspec.yaml', 'name: alpha\nversion: 1.0.0\n');

      final workspace = WorkspaceDiscovery(temp.path).discover();

      expect(workspace.members.map((member) => member.name), ['zeta', 'alpha']);
    });

    test('fails with a Jetleaf exception when a member has no pubspec', () {
      write('pubspec.yaml', '''
name: jetleaf
version: 2.1.4
workspace:
  - packages/missing
''');

      expect(
        () => WorkspaceDiscovery(temp.path).discover(),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('fails with a Jetleaf exception on duplicate package names', () {
      write('pubspec.yaml', '''
name: jetleaf
version: 2.1.4
workspace:
  - packages/one
  - packages/two
''');
      write('packages/one/pubspec.yaml', 'name: duplicate\nversion: 1.0.0\n');
      write('packages/two/pubspec.yaml', 'name: duplicate\nversion: 1.0.0\n');

      expect(
        () => WorkspaceDiscovery(temp.path).discover(),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });
}
