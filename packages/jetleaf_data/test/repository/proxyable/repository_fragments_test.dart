// test/repository/proxyable/repository_fragments_test.dart

import 'package:test/test.dart';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

import '../../support/ensure_registry.dart';
import '../../support/fake_database_client.dart';
import '../../support/test_entities.dart';

/// Fragment interface with an ordinary method.
abstract interface class GreetingFragment {
  String greet(String name);
}

/// Implementation of [GreetingFragment].
class GreetingFragmentImpl implements GreetingFragment {
  @override
  String greet(String name) => 'Hello $name';
}

/// Fragment interface with a getter/setter pair.
abstract interface class CounterFragment {
  int get count;
  set count(int value);
}

/// Implementation of [CounterFragment].
class CounterFragmentImpl implements CounterFragment {
  int _count = 0;

  @override
  int get count => _count;

  @override
  set count(int value) => _count = value;
}

/// Fragment that also inherits [GreetingFragment].
abstract interface class CombinedFragment implements GreetingFragment {
  String farewell();
}

/// Implementation of [CombinedFragment].
class CombinedFragmentImpl implements CombinedFragment {
  @override
  String greet(String name) => 'Hi $name';

  @override
  String farewell() => 'Bye';
}

/// Repository contract whose `greet` method is supplied by a fragment.
abstract interface class GreetingRepositoryContract {
  String greet(String name);
}

void main() {
  setUpAll(ensureAotRegistered);

  group('RepositoryFragments', () {
    test('dispatches a method to its implementation', () {
      final fragments = RepositoryFragments([GreetingFragmentImpl()]);

      expect(fragments.handles('greet'), isTrue);
      expect(fragments.invoke('greet', ['Ada']), 'Hello Ada');
    });

    test('dispatches accessors', () {
      final implementation = CounterFragmentImpl();
      final fragments = RepositoryFragments([implementation]);

      fragments.invoke('count=', [5]);

      expect(implementation.count, 5);
      expect(fragments.invoke('count', const []), 5);
    });

    test('first implementation wins', () {
      final fragments = RepositoryFragments([
        CombinedFragmentImpl(),
        GreetingFragmentImpl(),
      ]);

      expect(fragments.invoke('greet', ['Ada']), 'Hi Ada');
    });

    test('never dispatches Object members', () {
      final fragments = RepositoryFragments([GreetingFragmentImpl()]);

      expect(fragments.handles('toString'), isFalse);
      expect(
        () => fragments.invoke('toString', const []),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test('rejects an unhandled member', () {
      final fragments = RepositoryFragments([GreetingFragmentImpl()]);

      expect(fragments.handles('missing'), isFalse);
      expect(
        () => fragments.invoke('missing', const []),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test('an empty composition handles nothing', () {
      final fragments = RepositoryFragments(const []);

      expect(fragments.isEmpty(), isTrue);
      expect(fragments.handles('greet'), isFalse);
    });

    test('ProxyableRepository dispatches to composed fragments', () async {
      final repository = ProxyableRepository(
        repositoryClass: Class<GreetingRepositoryContract>(),
        metadata: EntityMetadataRegistry.instance.get<TestUser>(),
        client: FakeDatabaseClient(),
        dialect: const SqliteDialect(),
        fragments: RepositoryFragments([GreetingFragmentImpl()]),
      );

      final method = Class<GreetingRepositoryContract>().getMethod('greet')!;

      expect(await repository.invokeMethod(method, ['Ada']), 'Hello Ada');
    });
  });
}
