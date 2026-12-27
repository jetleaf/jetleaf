// test/_plugin/repository_fragment_composition_test.dart

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:jetleaf_data/_plugin/contract/repository_contract_model.dart';
import 'package:jetleaf_data/_plugin/contract/resolver/default_repository_contract_resolver.dart';
import 'package:jetleaf_data/_plugin/contract/resolver/repository_contract_resolver.dart';
import 'package:jetleaf_data/_plugin/extension/aot_data_proxy_writer.dart';

void main() {
  group('Repository fragments', () {
    late Directory fixture;

    setUp(() {
      fixture = Directory.systemTemp.createTempSync('repository_fragment_test_');
      _write(fixture, 'pubspec.yaml', '''
name: fixture_app
environment:
  sdk: ^3.13.0
''');
      _write(fixture, 'lib/repository.dart', '''
abstract class Repository<T, ID> {}

abstract class JetleafRepository<T, ID> extends Repository<T, ID> {}
''');
      _write(fixture, 'lib/user.dart', 'class User { String? email; }\n');
    });

    tearDown(() => fixture.deleteSync(recursive: true));

    Future<RepositoryContractModel> resolve(String className) async {
      final collection = AnalysisContextCollection(includedPaths: [fixture.path]);
      try {
        const path = 'lib/user_repository.dart';
        final filePath = p.join(fixture.path, path);
        final context = collection.contextFor(filePath);
        final result = await context.currentSession.getResolvedUnit(filePath);
        if (result is! ResolvedUnitResult) {
          fail('Expected a resolved unit, got $result');
        }

        final declaration = result.unit.declarations
            .whereType<ClassDeclaration>()
            .firstWhere((node) => node.namePart.typeName.lexeme == className);

        final resolution = const DefaultRepositoryContractResolver().resolve(
          declaration.declaredFragment!.element,
          typeSystem: result.typeSystem,
          roots: const [ContractRoot(name: 'Repository'), ContractRoot(name: 'JetleafRepository')],
        );

        expect(resolution.isValid, isTrue, reason: resolution.diagnostics.join('\n'));
        return resolution.model!;
      } finally {
        collection.dispose();
      }
    }

    final logs = <String>[];
    Future<int> emit() => const AotDataProxyWriter().emitProjectDataProxies(
          projectRoot: fixture,
          packageName: 'fixture_app',
          log: logs.add,
          roots: const [ContractRoot(name: 'Repository'), ContractRoot(name: 'JetleafRepository')],
        );

    test('inherited fragments are owned by the most derived fragment', () async {
      _write(fixture, 'lib/search_fragment.dart', '''
import 'user.dart';

abstract interface class SearchFragment {
  Future<List<User>> search(String term);
}
''');
      _write(fixture, 'lib/advanced_search_fragment.dart', '''
import 'search_fragment.dart';

abstract interface class AdvancedSearchFragment implements SearchFragment {
  Future<List<User>> searchByEmail(String email);
}
''');
      _write(fixture, 'lib/audit_fragment.dart', '''
abstract interface class AuditFragment {
  String? get lastAuditor;
  set lastAuditor(String? value);
  Future<void> audit();
}
''');
      _write(fixture, 'lib/user_repository.dart', '''
import 'dart:async';

import 'advanced_search_fragment.dart';
import 'audit_fragment.dart';
import 'repository.dart';
import 'user.dart';

abstract interface class UserRepository extends JetleafRepository<User, String>
    implements AdvancedSearchFragment, AuditFragment {
  Future<User?> findByEmail(String email);
}
''');

      final model = await resolve('UserRepository');
      final fragments = {
        for (final fragment in model.fragments) fragment.contract.name: fragment,
      };

      // AdvancedSearchFragment inherits SearchFragment's method, so the parent
      // contributes nothing and is not bound twice.
      expect(fragments.keys, containsAll(['AdvancedSearchFragment', 'AuditFragment']));
      expect(fragments.keys, isNot(contains('SearchFragment')));
      expect(
        fragments['AdvancedSearchFragment']!.inheritedFrom.map((id) => id.name),
        contains('SearchFragment'),
      );
      expect(
        fragments['AdvancedSearchFragment']!.methods.map((method) => method.name),
        containsAll(['search', 'searchByEmail']),
      );
      expect(
        fragments['AdvancedSearchFragment']!.getImplementationName(),
        'AdvancedSearchFragmentImpl',
      );
    });

    test('emits delegation for several fragments, accessors and inherited methods', () async {
      _write(fixture, 'lib/search_fragment.dart', '''
import 'user.dart';

abstract interface class SearchFragment {
  Future<List<User>> search(String term);
}
''');
      _write(fixture, 'lib/advanced_search_fragment.dart', '''
import 'search_fragment.dart';

abstract interface class AdvancedSearchFragment implements SearchFragment {
  Future<List<User>> searchByEmail(String email);
}
''');
      _write(fixture, 'lib/audit_fragment.dart', '''
abstract interface class AuditFragment {
  String? get lastAuditor;
  set lastAuditor(String? value);
  Future<void> audit();
}
''');
      _write(fixture, 'lib/fragment_repository.dart', '''
import 'dart:async';

import 'advanced_search_fragment.dart';
import 'audit_fragment.dart';
import 'repository.dart';
import 'user.dart';

abstract interface class FragmentRepository extends JetleafRepository<User, String>
    implements AdvancedSearchFragment, AuditFragment {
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

      expect(source, contains('final AdvancedSearchFragmentImpl _advancedSearchFragment;'));
      expect(source, contains('final AuditFragmentImpl _auditFragment;'));
      expect(
        source,
        contains(
          'FragmentRepository(AdvancedSearchFragmentImpl advancedSearchFragment, '
          'AuditFragmentImpl auditFragment)',
        ),
      );
      // Inherited method delegated once, through the derived fragment.
      expect(source, contains('_advancedSearchFragment.search(term)'));
      expect(source, contains('_advancedSearchFragment.searchByEmail(email)'));
      // Accessors delegate too.
      expect(source, contains('String? get lastAuditor => _auditFragment.lastAuditor;'));
      expect(source, contains('set lastAuditor(String? value) => _auditFragment.lastAuditor = value;'));
      expect(source, contains('_auditFragment.audit()'));
    });

    test('rejects same-name fragment members with different signatures', () async {
      _write(fixture, 'lib/first_fragment.dart', '''
abstract interface class FirstFragment {
  Future<String> label();
}
''');
      _write(fixture, 'lib/second_fragment.dart', '''
abstract interface class SecondFragment {
  Future<int> label(int id);
}
''');
      _write(fixture, 'lib/conflicting_repository.dart', '''
import 'dart:async';

import 'first_fragment.dart';
import 'repository.dart';
import 'second_fragment.dart';
import 'user.dart';

abstract interface class ConflictingRepository extends JetleafRepository<User, String>
    implements FirstFragment, SecondFragment {
  Future<User?> findByEmail(String email);
}
''');

      final logs = <String>[];
      final written = await const AotDataProxyWriter().emitProjectDataProxies(
        projectRoot: fixture,
        packageName: 'fixture_app',
        log: logs.add,
        roots: const [ContractRoot(name: 'Repository'), ContractRoot(name: 'JetleafRepository')],
      );

      expect(written, 0);
      expect(logs.join('\n'), contains('JDR201'));
    });
  });
}

void _write(Directory root, String relativePath, String content) {
  final file = File(p.join(root.path, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}
