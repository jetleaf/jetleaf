import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:jetleaf_data/_plugin/contract/repository_contract_model.dart';
import 'package:jetleaf_data/_plugin/contract/resolver/repository_contract_resolver.dart';
import 'package:jetleaf_data/_plugin/contract/resolver/default_repository_contract_resolver.dart';
import 'package:jetleaf_data/_plugin/contract/repository_diagnostic.dart';

void main() {
  group('RepositoryContractResolver', () {
    late Directory fixture;

    setUp(() {
      fixture = Directory.systemTemp.createTempSync('repository_resolver_test_');
      _write(fixture, 'pubspec.yaml', '''
name: fixture_app
environment:
  sdk: ^3.13.0
''');
      _write(fixture, 'lib/repository.dart', '''
abstract class Repository<T, ID> {}

abstract class CrudRepository<T, ID> {}

abstract class JetleafRepository<T, ID> extends Repository<T, ID> {}

abstract class BaseRepository<T, ID> extends JetleafRepository<T, ID> {}
''');
      _write(fixture, 'lib/annotations.dart', '''
class Named {
  final String name;
  const Named(this.name);
}

class Repository {
  final String? value;
  const Repository([this.value]);
}
''');
      _write(fixture, 'lib/user.dart', 'class User {}\n');
      _write(fixture, 'lib/account.dart', 'class Account {}\n');
    });

    tearDown(() => fixture.deleteSync(recursive: true));

    Future<RepositoryContractResolution> resolve(
      String relativePath,
      String className,
    ) async {
      final collection = AnalysisContextCollection(
        includedPaths: [fixture.path],
      );
      try {
        final filePath = p.join(fixture.path, relativePath);
        final context = collection.contextFor(filePath);
        final result = await context.currentSession.getResolvedUnit(filePath);
        if (result is! ResolvedUnitResult) {
          fail('Expected a resolved unit for $relativePath, got $result');
        }

        final declaration = result.unit.declarations
            .whereType<ClassDeclaration>()
            .firstWhere((node) => node.namePart.typeName.lexeme == className);

        const resolver = DefaultRepositoryContractResolver();

        return resolver.resolve(
          declaration.declaredFragment!.element,
          typeSystem: result.typeSystem,
          roots: const [
            ContractRoot(name: 'Repository'),
            ContractRoot(name: 'CrudRepository'),
            ContractRoot(name: 'JetleafRepository'),
          ],
          location: SourceLocation.fromNode(
            node: declaration,
            lineInfo: result.lineInfo,
            uri: relativePath,
          ),
        );
      } finally {
        collection.dispose();
      }
    }

    void writeRepository(String relativePath, String source) =>
        _write(fixture, relativePath, source);

    test('resolves a direct repository contract', () async {
      writeRepository('lib/user_repository.dart', '''
import 'dart:async';

import 'annotations.dart' as annotations;
import 'repository.dart';
import 'user.dart';

@annotations.Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByActiveTrue();
  Future<int> countByActiveTrue();
}
''');

      final resolution =
          await resolve('lib/user_repository.dart', 'UserRepository');

      expect(resolution.isValid, isTrue,
          reason: resolution.diagnostics.join('\n'));
      final model = resolution.model!;
      expect(model.entityType.displayName, 'User');
      expect(model.idType.displayName, 'String');
      expect(model.podName, 'userRepository');
      expect(model.baseKind, RepositoryBaseKind.jetleafRepository);
      expect(
        model.methods.map((method) => method.name),
        containsAll(['findByEmail', 'findByActiveTrue', 'countByActiveTrue']),
      );
    });

    test('resolves a transitive contract with generic substitution', () async {
      writeRepository('lib/account_repository.dart', '''
import 'account.dart';
import 'repository.dart';

abstract interface class AccountRepository extends BaseRepository<Account, int> {}
''');

      final resolution =
          await resolve('lib/account_repository.dart', 'AccountRepository');

      expect(resolution.isValid, isTrue,
          reason: resolution.diagnostics.join('\n'));
      expect(resolution.model!.entityType.displayName, 'Account');
      expect(resolution.model!.idType.displayName, 'int');
      expect(resolution.model!.baseKind, RepositoryBaseKind.jetleafRepository);
    });

    test('rejects conflicting identifier types across roots', () async {
      writeRepository('lib/conflict_repository.dart', '''
import 'repository.dart';
import 'user.dart';

abstract interface class ConflictRepository
    implements CrudRepository<User, String>, JetleafRepository<User, int> {}
''');

      final resolution =
          await resolve('lib/conflict_repository.dart', 'ConflictRepository');

      expect(resolution.isValid, isFalse);
      expect(
        resolution.diagnostics.map((diagnostic) => diagnostic.code),
        contains(RepositoryDiagnosticCodes.CONFLICTING_ID_TYPE),
      );
    });

    test('rejects a declaration without a repository contract', () async {
      writeRepository('lib/plain.dart', '''
abstract interface class Plain {
  Future<void> ping();
}
''');

      final resolution = await resolve('lib/plain.dart', 'Plain');

      expect(resolution.isValid, isFalse);
      expect(
        resolution.diagnostics.map((diagnostic) => diagnostic.code),
        contains(RepositoryDiagnosticCodes.NOT_A_REPOSITORY_CONTRACT),
      );
    });

    test('rejects raw generic supertypes', () async {
      writeRepository('lib/raw_repository.dart', '''
import 'repository.dart';

abstract interface class RawRepository extends JetleafRepository {}
''');

      final resolution =
          await resolve('lib/raw_repository.dart', 'RawRepository');

      expect(resolution.isValid, isFalse);
      expect(
        resolution.diagnostics.map((diagnostic) => diagnostic.code),
        containsAll([
          RepositoryDiagnosticCodes.NON_CONCRETE_ENTITY_TYPE,
          RepositoryDiagnosticCodes.NON_CONCRETE_ID_TYPE,
        ]),
      );
    });

    test('rejects a nullable entity type', () async {
      writeRepository('lib/nullable_repository.dart', '''
import 'repository.dart';
import 'user.dart';

abstract interface class NullableRepository
    extends JetleafRepository<User?, String> {}
''');

      final resolution =
          await resolve('lib/nullable_repository.dart', 'NullableRepository');

      expect(resolution.isValid, isFalse);
      expect(
        resolution.diagnostics.map((diagnostic) => diagnostic.code),
        contains(RepositoryDiagnosticCodes.NON_CONCRETE_ENTITY_TYPE),
      );
    });

    test('rejects a final class', () async {
      writeRepository('lib/final_repository.dart', '''
import 'repository.dart';
import 'user.dart';

final class FinalRepository extends JetleafRepository<User, String> {}
''');

      final resolution =
          await resolve('lib/final_repository.dart', 'FinalRepository');

      expect(resolution.isValid, isFalse);
      expect(
        resolution.diagnostics.map((diagnostic) => diagnostic.code),
        contains(RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE),
      );
    });

    test('@Named takes precedence over @Repository for the pod name', () async {
      writeRepository('lib/named_repository.dart', '''
import 'annotations.dart' as annotations;
import 'repository.dart';
import 'user.dart';

@annotations.Named('namedRepo')
@annotations.Repository('otherRepo')
abstract interface class NamedRepository
    extends JetleafRepository<User, String> {}
''');

      final resolution =
          await resolve('lib/named_repository.dart', 'NamedRepository');

      expect(resolution.isValid, isTrue,
          reason: resolution.diagnostics.join('\n'));
      expect(resolution.model!.podName, 'namedRepo');
    });

    test('defaults the pod name to the camel-cased contract name', () async {
      writeRepository('lib/default_name_repository.dart', '''
import 'repository.dart';
import 'user.dart';

abstract interface class DefaultNameRepository
    extends JetleafRepository<User, String> {}
''');

      final resolution = await resolve(
        'lib/default_name_repository.dart',
        'DefaultNameRepository',
      );

      expect(resolution.isValid, isTrue,
          reason: resolution.diagnostics.join('\n'));
      expect(resolution.model!.podName, 'defaultNameRepository');
    });
  });
}

void _write(Directory root, String relativePath, String content) {
  final file = File(p.join(root.path, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}