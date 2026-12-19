import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:jetleaf_tools/src/aot/aot_data_proxy_writer.dart';
import 'package:jetleaf_tools/src/repository/resolver/repository_contract_resolver.dart';
import 'package:jetleaf_tools/src/repository/scanner/default_repository_source_scanner.dart';

void main() {
  group('AotDataProxyWriter', () {
    late Directory fixture;
    late List<String> logs;

    setUp(() {
      fixture = Directory.systemTemp.createTempSync('data_proxy_writer_test_');
      logs = [];

      _write(fixture, 'pubspec.yaml', '''
name: fixture_app
environment:
  sdk: ^3.13.0
''');
      _write(fixture, 'lib/repository.dart', '''
abstract class Repository<T, ID> {}

abstract class CrudRepository<T, ID> {}

abstract class JetleafRepository<T, ID> extends Repository<T, ID> {}
''');
      _write(fixture, 'lib/annotations.dart', '''
class Repository {
  final String? value;
  const Repository([this.value]);
}

class Named {
  final String name;
  const Named(this.name);
}

class Query {
  final String value;
  final bool nativeQuery;
  const Query(this.value, {this.nativeQuery = false});
}

class Param {
  final String name;
  const Param(this.name);
}

class Modifying {
  final bool clearAutomatically;
  const Modifying({this.clearAutomatically = false});
}
''');
      _write(fixture, 'lib/user.dart', 'class User {}\n');
    });

    tearDown(() => fixture.deleteSync(recursive: true));

    Future<int> emit() =>
        const AotDataProxyWriter().emitProjectDataProxies(
          projectRoot: fixture,
          packageName: 'fixture_app',
          log: logs.add,
          roots: const [
            ContractRoot(name: 'Repository'),
            ContractRoot(name: 'CrudRepository'),
            ContractRoot(name: 'JetleafRepository'),
          ],
        );

    test('emits a concrete implementation for an interface contract', () async {
      _write(fixture, 'lib/user_repository.dart', '''
import 'dart:async';

import 'annotations.dart' as a;
import 'repository.dart';
import 'user.dart';

@a.Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByActiveTrue();
  Future<int> countByActiveTrue();

  @a.Query('SELECT * FROM users WHERE email_address = :email', nativeQuery: true)
  Future<User?> findByEmailNative(@a.Param('email') String email);

  @a.Modifying(clearAutomatically: true)
  @a.Query('UPDATE users SET active = :active WHERE id = :id', nativeQuery: true)
  Future<int> setActive(@a.Param('id') String id, @a.Param('active') bool active);
}
''');

      final written = await emit();

      expect(written, 1, reason: logs.join('\n'));

      final generated = File(
        p.join(
          fixture.path,
          'lib/_jetleaf/proxies/data/user_repository_user_repository.proxy.dart',
        ),
      );
      expect(generated.existsSync(), isTrue);

      final source = generated.readAsStringSync();
      expect(source, contains("@Repository('userRepository')"));
      expect(source, contains(r'final class $$JLData$$UserRepository'));
      expect(source, contains('extends JetleafRepository<User, String>'));
      expect(source, contains('implements UserRepository'));
      expect(
        source,
        contains(
          'with Interceptable implements UserRepository, '
          'ClassGettable<UserRepository>',
        ),
      );
      expect(source, contains('when<User?>'));
      expect(source, contains('query<User?>()'));
      expect(source, contains('when<List<User>>'));
      expect(source, contains('queryList<User>()'));
      expect(source, contains('when<int>'));
      expect(
        source,
        contains(
          "@Query('SELECT * FROM users WHERE email_address = :email', nativeQuery: true)",
        ),
      );
      expect(source, contains("@Param('email') String email"));
      expect(source, contains('@Modifying(clearAutomatically: true)'));
    });

    test('writes a manifest for the generated artifacts', () async {
      _write(fixture, 'lib/user_repository.dart', '''
import 'dart:async';

import 'repository.dart';
import 'user.dart';

abstract interface class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);
}
''');

      expect(await emit(), 1);

      final manifest = File(
        p.join(
          fixture.path,
          '.jetleaf/proxy/repository_manifest.json',
        ),
      ).readAsStringSync();

      expect(manifest, contains('"generator": "jetleaf_data_proxy"'));
      expect(manifest, contains('"podName": "userRepository"'));
      expect(manifest, contains(r'"implementation": "$$JLData$$UserRepository"'));
    });

    test('rejects non-Future methods and writes nothing', () async {
      _write(fixture, 'lib/sync_repository.dart', '''
import 'repository.dart';
import 'user.dart';

abstract interface class SyncRepository extends JetleafRepository<User, String> {
  User? findByEmail(String email);
}
''');

      final written = await emit();

      expect(written, 0);
      expect(logs.join('\n'), contains('JDR301'));
    });

    test('rejects contracts with unresolved generic entity types', () async {
      _write(fixture, 'lib/generic_repository.dart', '''
import 'dart:async';

import 'repository.dart';

abstract interface class GenericRepository<T> extends JetleafRepository<T, String> {
  Future<T?> findOne();
}
''');

      final written = await emit();

      expect(written, 0);
      expect(logs.join('\n'), contains('JDR004'));
    });

    test('does not emit for concrete repository classes', () async {
      _write(fixture, 'lib/concrete_repository.dart', '''
import 'repository.dart';
import 'user.dart';

class ConcreteRepository extends JetleafRepository<User, String> {
  ConcreteRepository();
}
''');

      expect(await emit(), 0);
    });
  });

  group('DefaultRepositorySourceScanner', () {
    late Directory root;

    setUp(() {
      root = Directory.systemTemp.createTempSync('repository_scanner_test_');
    });

    tearDown(() => root.deleteSync(recursive: true));

    test('excludes generated output and sorts the results', () async {
      _write(root, 'lib/b.dart', '');
      _write(root, 'lib/a.dart', '');
      _write(root, 'lib/nested/c.dart', '');
      _write(root, 'lib/model.g.dart', '');
      _write(root, 'lib/freezed/model.freezed.dart', '');
      _write(root, 'lib/_jetleaf/proxies/x.proxy.dart', '');
      _write(root, 'lib/notes.txt', '');

      final libDir = Directory(p.join(root.path, 'lib'));
      final files = await const DefaultRepositorySourceScanner().scan(libDir);
      final relative =
          files.map((file) => p.relative(file, from: libDir.path)).toList();

      expect(relative, ['a.dart', 'b.dart', p.join('nested', 'c.dart')]);
    });
  });
}

void _write(Directory root, String relativePath, String content) {
  final file = File(p.join(root.path, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}
