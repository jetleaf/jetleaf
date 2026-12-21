import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:jetleaf_data/_plugin/extension/aot_data_proxy_writer.dart';
import 'package:jetleaf_data/_plugin/validator/analysis_context_repository_source_validator.dart';

void main() {
  group('AotDataProxyWriter integration', () {
    test(
      'generates a repository that analyzes against the real jetleaf_data API',
      () async {
        final fixture =
            Directory.systemTemp.createTempSync('aot_data_integration_');
        try {
          _write(fixture, 'pubspec.yaml', '''
name: fixture_app
environment:
  sdk: ^3.13.0
''');
          _write(fixture, 'lib/user.dart', '''
import 'package:jetleaf_data/annotation.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  @Column(name: 'email_address', unique: true)
  String? email;

  String? name;
  bool? active;

  User();
}
''');
          _write(fixture, 'lib/user_repository.dart', '''
import 'dart:async';

import 'package:jetleaf_data/annotation.dart';
import 'package:jetleaf_data/paging.dart';
import 'package:jetleaf_data/repository.dart' hide Repository;

import 'user.dart';

@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByActiveTrueOrderByNameAsc();
  Future<int> countByActiveTrue();
  Future<Page<User>> findByActiveTrue(Pageable pageable);
  Future<Slice<User>> findByEmailIsNotNull(Pageable pageable);
  Stream<User> findByEmailIsNull();

  @Query('SELECT * FROM users WHERE email_address = :email', nativeQuery: true)
  Future<User?> findByEmailNative(@Param('email') String email);

  @Modifying(clearAutomatically: true)
  @Query('UPDATE users SET active = :active WHERE id = :id', nativeQuery: true)
  Future<int> setActive(@Param('id') String id, @Param('active') bool active);
}
''');

          await _writePackageConfig(fixture);

          final written =
              await const AotDataProxyWriter(
                validator: AnalysisContextRepositorySourceValidator(),
              ).emitProjectDataProxies(
            projectRoot: fixture,
            packageName: 'fixture_app',
            log: print,
          );
          expect(written, 1);

          final generated = File(
            p.join(
              fixture.path,
              'lib/_jetleaf/proxies/data/'
              'user_repository_user_repository.proxy.dart',
            ),
          );
          expect(generated.existsSync(), isTrue);

          final generatedSource = generated.readAsStringSync();
          expect(
            RegExp(r"import 'package:[^']+/src/").hasMatch(generatedSource),
            isFalse,
            reason: 'generated code must not import implementation libraries',
          );

          final result = await Process.run(
            Platform.resolvedExecutable,
            ['analyze', fixture.path],
            workingDirectory: fixture.path,
          );
          expect(
            result.exitCode,
            0,
            reason: '${result.stdout}\n${result.stderr}',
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

/// Writes [content] to [relativePath] under [root], creating directories.
void _write(Directory root, String relativePath, String content) {
  final file = File(p.join(root.path, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}