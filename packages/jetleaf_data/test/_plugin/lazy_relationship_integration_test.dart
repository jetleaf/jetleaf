import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:jetleaf_data/_plugin/lazy/lazy_relationship_writer.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('LazyRelationshipWriter integration', () {
    test(
      'generates an extension that analyzes against the real jetleaf_data API',
      () async {
        final fixture = Directory.systemTemp.createTempSync(
          'lazy_integration_',
        );
        try {
          _write(fixture, 'pubspec.yaml', '''
name: fixture_app
environment:
  sdk: ^3.13.0
''');
          _write(fixture, 'lib/profile.dart', '''
import 'package:jetleaf_data/annotation.dart';

@Entity()
class Profile {
  @Id()
  String? id;

  Profile();
}
''');
          _write(fixture, 'lib/order.dart', '''
import 'package:jetleaf_data/annotation.dart';

@Entity()
class Order {
  @Id()
  String? id;

  String? customerId;

  Order();
}
''');
          _write(fixture, 'lib/user.dart', '''
import 'package:jetleaf_data/annotation.dart';

import 'order.dart';
import 'profile.dart';

@Entity()
class User {
  @Id()
  String? id;

  @Lazy(foreignKey: 'profileId')
  @OneToOne(joinColumn: 'profile_id')
  Profile? profile;

  String? profileId;

  @Lazy(mappedBy: 'customerId')
  @OneToMany(mappedBy: 'customerId')
  List<Order> orders = [];

  User();
}
''');

          await _writePackageConfig(fixture);

          final logs = <String>[];
          final written = await const LazyRelationshipWriter()
              .emitProjectLazyAccessors(
                projectRoot: fixture,
                packageName: 'fixture_app',
                log: logs.add,
              );
          expect(written, 1, reason: logs.join('\n'));

          final generated = File(
            p.join(
              fixture.path,
              'lib/_jetleaf/proxies/data/lazy/user.lazy.dart',
            ),
          );
          expect(generated.existsSync(), isTrue);

          final result = await Process.run(Platform.resolvedExecutable, [
            'analyze',
            fixture.path,
          ], workingDirectory: fixture.path);
          expect(
            result.exitCode,
            0,
            reason:
                '${result.stdout}\n${result.stderr}\n'
                '${generated.readAsStringSync()}',
          );
        } finally {
          fixture.deleteSync(recursive: true);
        }
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });
}

/// Writes a package config for [fixture] that can resolve both the fixture
/// package and every package of the running workspace.
Future<void> _writePackageConfig(Directory fixture) async {
  final configUri = await Isolate.packageConfig;
  if (configUri == null) {
    fail('No package config available for the test process.');
  }

  final configFile = File.fromUri(configUri);
  final config =
      jsonDecode(await configFile.readAsString()) as Map<String, dynamic>;
  final configDirectory = configFile.parent.uri;

  final packages = <Map<String, dynamic>>[];
  for (final entry in config['packages'] as List<dynamic>) {
    final package = Map<String, dynamic>.from(entry as Map);
    final rootUri = package['rootUri'] as String;
    if (!rootUri.startsWith('file:')) {
      package['rootUri'] = configDirectory.resolve(rootUri).toString();
    }
    packages.add(package);
  }

  packages.add({
    'name': 'fixture_app',
    'rootUri': fixture.absolute.uri.toString(),
    'packageUri': 'lib/',
    'languageVersion': '3.13',
  });

  _write(
    fixture,
    '.dart_tool/package_config.json',
    jsonEncode({'configVersion': 2, 'packages': packages}),
  );
}

void _write(Directory root, String relativePath, String content) {
  final file = File(p.join(root.path, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}
