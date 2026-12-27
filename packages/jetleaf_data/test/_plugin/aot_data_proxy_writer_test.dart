import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:jetleaf_data/_plugin/extension/aot_data_proxy_writer.dart';
import 'package:jetleaf_data/_plugin/contract/resolver/repository_contract_resolver.dart';
import 'package:jetleaf_data/_plugin/scanner/default_repository_source_scanner.dart';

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

class Primary {
  const Primary();
}

class Lazy {
  final bool value;
  const Lazy([this.value = true]);
}

class Scope {
  final String value;
  const Scope(this.value);
}

class Profile {
  final List<String> profiles;
  final bool negate;
  const Profile(this.profiles, {this.negate = false});
}
''');
      _write(
        fixture,
        'lib/user.dart',
        'class User {\n'
            '  int? id;\n'
            '  String? email;\n'
            '  String? name;\n'
            '  bool? active;\n'
            '  int? age;\n'
            '  String? lastName;\n'
            '}\n',
      );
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

    test('skips generic base contracts silently', () async {
      _write(fixture, 'lib/generic_repository.dart', '''
import 'dart:async';

import 'repository.dart';

abstract interface class GenericRepository<T> extends JetleafRepository<T, String> {
  Future<T?> findOne();
}
''');

      final written = await emit();

      expect(written, 0);
      expect(logs, isEmpty);
    });

    test('emits for a concrete subinterface of a generic base', () async {
      _write(fixture, 'lib/generic_repository.dart', '''
import 'dart:async';

import 'repository.dart';
import 'user.dart';

abstract interface class GenericRepository<T, ID> extends JetleafRepository<T, ID> {
  Future<T?> findByEmail(String email);
}

abstract interface class UserRepository extends GenericRepository<User, String> {
  Future<User?> findByName(String name);
}
''');

      final written = await emit();

      expect(written, 1, reason: logs.join('\n'));
    });

    test('emits an interface projection implementation', () async {
      _write(fixture, 'lib/user.dart', 'class User { String? email; }\n');
      _write(fixture, 'lib/user_view.dart', '''
abstract interface class UserView {
  String? get email;
}
''');
      _write(fixture, 'lib/projection_repository.dart', '''
import 'dart:async';

import 'repository.dart';
import 'user.dart';
import 'user_view.dart';

abstract interface class ProjectionRepository extends JetleafRepository<User, String> {
  Future<UserView> getByEmail(String email);
}
''');

      final written = await emit();

      expect(written, 1, reason: logs.join('\n'));
      final source = File(
        p.join(
          fixture.path,
          'lib/_jetleaf/proxies/data/projection_repository_projection_repository.proxy.dart',
        ),
      ).readAsStringSync();
      expect(
        source,
        contains(r'final class $$JLData$$Projection_UserView implements UserView'),
      );
      expect(source, contains('String? get email => _entity.email;'));
      expect(source, contains(r'$$JLData$$Projection_UserView(entity)'));
    });

    test('rejects derived methods with unknown properties', () async {
      _write(fixture, 'lib/invalid_query_repository.dart', '''
import 'dart:async';

import 'repository.dart';
import 'user.dart';

abstract interface class InvalidQueryRepository extends JetleafRepository<User, String> {
  Future<User?> findByUnknownProperty(String value);
}
''');

      final written = await emit();

      expect(written, 0);
      expect(logs.join('\n'), contains('JDR101'));
    });

    test('rejects derived methods with mismatched parameter counts', () async {
      _write(fixture, 'lib/arity_repository.dart', '''
import 'dart:async';

import 'repository.dart';
import 'user.dart';

abstract interface class ArityRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail();
}
''');

      final written = await emit();

      expect(written, 0);
      expect(logs.join('\n'), contains('JDR102'));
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

    test('forwards constructors of extendable abstract contracts', () async {
      _write(fixture, 'lib/settings.dart', 'class Settings { const Settings(); }\n');
      _write(fixture, 'lib/account_repository.dart', '''
import 'dart:async';

import 'repository.dart';
import 'settings.dart';
import 'user.dart';

abstract class AccountRepository extends JetleafRepository<User, String> {
  AccountRepository(this.settings);

  final Settings settings;

  Future<User?> findByEmail(String email);
}
''');

      final written = await emit();

      expect(written, 1, reason: logs.join('\n'));
      final source = File(
        p.join(
          fixture.path,
          'lib/_jetleaf/proxies/data/account_repository_account_repository.proxy.dart',
        ),
      ).readAsStringSync();
      expect(source, contains('extends AccountRepository'));
      expect(source, contains(r'$$JLData$$AccountRepository(super.settings);'));
      expect(source, contains('_createImplClass'));
      expect(source, contains('DESCRIPTOR_VERSION'));
    });

    test('propagates pod semantics to the generated implementation', () async {
      _write(fixture, 'lib/scoped_repository.dart', '''
import 'dart:async';

import 'annotations.dart' as a;
import 'repository.dart';
import 'user.dart';

@a.Repository('scopedRepository')
@a.Primary()
@a.Lazy()
@a.Scope('prototype')
@a.Profile(['dev'])
abstract interface class ScopedRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);
}
''');

      final written = await emit();

      expect(written, 1, reason: logs.join('\n'));
      final source = File(
        p.join(
          fixture.path,
          'lib/_jetleaf/proxies/data/scoped_repository_scoped_repository.proxy.dart',
        ),
      ).readAsStringSync();
      expect(source, contains('@Primary()'));
      expect(source, contains('@Lazy()'));
      expect(source, contains("@Scope('prototype')"));
      expect(source, contains("@Profile(['dev'])"));
    });

    test('delegates repository fragment methods', () async {
      _write(fixture, 'lib/user_search_fragment.dart', '''
import 'user.dart';

abstract interface class UserSearchFragment {
  Future<List<User>> search(String term);
  T pick<T extends User>(T value);
}

class UserSearchFragmentImpl implements UserSearchFragment {
  @override
  Future<List<User>> search(String term) async => [];

  @override
  T pick<T extends User>(T value) => value;
}
''');
      _write(fixture, 'lib/fragment_repository.dart', '''
import 'dart:async';

import 'repository.dart';
import 'user.dart';
import 'user_search_fragment.dart';

abstract interface class FragmentRepository extends JetleafRepository<User, String>
    implements UserSearchFragment {
  Future<User?> findByEmail(String email);
}
''');

      final written = await emit();

      expect(written, 1, reason: logs.join('\n'));
      final source = File(
        p.join(
          fixture.path,
          'lib/_jetleaf/proxies/data/fragment_repository_fragment_repository.proxy.dart',
        ),
      ).readAsStringSync();
      expect(source, contains('final UserSearchFragmentImpl _userSearchFragment;'));
      expect(
        source,
        contains(
          'FragmentRepository(UserSearchFragmentImpl userSearchFragment)',
        ),
      );
      expect(source, contains('_userSearchFragment.search(term)'));
      expect(source, contains('T pick<T extends User>(T value) =>'));
      expect(source, contains('_userSearchFragment.pick<T>(value);'));
    });

    test('rejects interface projections with non-getter members', () async {
      _write(fixture, 'lib/user_view.dart', '''
abstract interface class UserView {
  String? get email;
  String? name();
}
''');
      _write(fixture, 'lib/bad_projection_repository.dart', '''
import 'dart:async';

import 'repository.dart';
import 'user.dart';
import 'user_view.dart';

abstract interface class BadProjectionRepository extends JetleafRepository<User, String> {
  Future<UserView> getByEmail(String email);
}
''');

      final written = await emit();

      expect(written, 0);
      expect(logs.join('\n'), contains('JDR301'));
    });

    test('maps named DTO projection parameters', () async {
      _write(fixture, 'lib/named_summary.dart', '''
class NamedSummary {
  final String? email;
  const NamedSummary({required this.email});
}
''');
      _write(fixture, 'lib/named_projection_repository.dart', '''
import 'dart:async';

import 'named_summary.dart';
import 'repository.dart';
import 'user.dart';

abstract interface class NamedProjectionRepository extends JetleafRepository<User, String> {
  Future<NamedSummary> getByEmail(String email);
}
''');

      final written = await emit();

      expect(written, 1, reason: logs.join('\n'));
      final source = File(
        p.join(
          fixture.path,
          'lib/_jetleaf/proxies/data/'
          'named_projection_repository_named_projection_repository.proxy.dart',
        ),
      ).readAsStringSync();
      expect(source, contains('NamedSummary(email: entity.email)'));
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