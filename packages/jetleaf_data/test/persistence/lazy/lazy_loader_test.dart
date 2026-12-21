import 'package:jetleaf_data/jetleaf_data.dart' show DataAccessException;
import 'package:jetleaf_data/persistence.dart';
import 'package:jetleaf_data/repository.dart';
import 'package:test/test.dart';

void main() {
  group('DefaultLazyLoader', () {
    late Object owner;

    setUp(() => owner = Object());

    test('caches an absent to-one when the foreign key is null', () async {
      final repository = _FakeRepository();
      final reference = LazyReference<Object>(
        owner: owner,
        loader: () async => null,
      );

      final value = await const DefaultLazyLoader().loadOne<Object>(
        owner: owner,
        property: 'profile',
        reference: reference,
        foreignKey: null,
        repository: repository,
      );

      expect(value, isNull);
      expect(reference.isLoaded(), isTrue);
      expect(repository.findByIdCalls, 0);
    });

    test('loads a to-one by foreign key and caches it', () async {
      final entity = Object();
      final repository = _FakeRepository(entity: entity);
      final reference = LazyReference<Object>(
        owner: owner,
        loader: () async => null,
      );

      final value = await const DefaultLazyLoader().loadOne<Object>(
        owner: owner,
        property: 'profile',
        reference: reference,
        foreignKey: 'profile-1',
        repository: repository,
      );

      expect(value, same(entity));
      expect(reference.peek(), same(entity));
      expect(repository.findByIdCalls, 1);
    });

    test('throws a data access exception without a repository', () async {
      final reference = LazyReference<Object>(
        owner: owner,
        loader: () async => null,
      );

      await expectLater(
        const DefaultLazyLoader().loadOne<Object>(
          owner: owner,
          property: 'profile',
          reference: reference,
          foreignKey: 'profile-1',
        ),
        throwsA(isA<DataAccessException>()),
      );
    });

    test('caches an empty to-many for an unsaved owner', () async {
      final repository = _FakeRepository();
      final reference = LazyReference<List<Object>>(
        owner: owner,
        loader: () async => const [],
      );

      final values = await const DefaultLazyLoader().loadMany<Object>(
        owner: owner,
        property: 'orders',
        reference: reference,
        ownerId: null,
        mappedBy: 'customerId',
        repository: repository,
      );

      expect(values, isEmpty);
      expect(reference.isLoaded(), isTrue);
      expect(repository.findAllCalls, 0);
    });

    test('throws when the inverse property is unknown', () async {
      final reference = LazyReference<List<Object>>(
        owner: owner,
        loader: () async => const [],
      );

      await expectLater(
        const DefaultLazyLoader().loadMany<Object>(
          owner: owner,
          property: 'orders',
          reference: reference,
          ownerId: 'user-1',
          repository: _FakeRepository(),
        ),
        throwsA(isA<DataAccessException>()),
      );
    });

    test('throws a data access exception without a repository', () async {
      final reference = LazyReference<List<Object>>(
        owner: owner,
        loader: () async => const [],
      );

      await expectLater(
        const DefaultLazyLoader().loadMany<Object>(
          owner: owner,
          property: 'orders',
          reference: reference,
          ownerId: 'user-1',
          mappedBy: 'customerId',
        ),
        throwsA(isA<DataAccessException>()),
      );
    });
  });
}

final class _FakeRepository extends CrudRepository<Object, Object> {
  final Object? entity;

  int findByIdCalls = 0;
  int findAllCalls = 0;

  _FakeRepository({this.entity});

  @override
  Future<Object?> findById(Object id) async {
    findByIdCalls++;
    return entity;
  }

  @override
  Future<Iterable<Object>> findAll() async {
    findAllCalls++;
    return const [];
  }
}
