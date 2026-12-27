// test/mapping/mongo_reference_resolver_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:test/test.dart';

void main() {
  group('MongoReferenceResolver', () {
    test('lazy loads once and caches the value', () async {
      final loader = _RecordingLoader();
      final resolver = MongoReferenceResolver(loader);
      final reference = resolver.lazy<String>(
        owner: Object(),
        property: 'owner',
        foreignKey: 'u-1',
      );

      expect(reference.peek(), isNull, reason: 'nothing is loaded yet');
      expect(await reference.get(), 'loaded-u-1');
      expect(await reference.get(), 'loaded-u-1');
      expect(loader.calls, 1, reason: 'the result is cached');
      expect(loader.lastForeignKey, 'u-1');
    });

    test('a missing foreign key resolves to null', () async {
      final loader = _RecordingLoader();
      final resolver = MongoReferenceResolver(loader);
      final reference = resolver.lazy<String>(
        owner: Object(),
        property: 'owner',
        foreignKey: null,
      );

      expect(await reference.get(), isNull);
      expect(loader.lastForeignKey, isNull);
    });

    test('two resolvers with the same loader are equal', () {
      final loader = _RecordingLoader();

      expect(MongoReferenceResolver(loader), MongoReferenceResolver(loader));
    });
  });
}

/// A [LazyLoader] that records calls and caches a derived string value.
final class _RecordingLoader implements LazyLoader {
  int calls = 0;
  Object? lastForeignKey;

  @override
  Future<T?> loadOne<T>({
    required Object owner,
    required String property,
    required LazyReference<T> reference,
    Object? foreignKey,
    PersistenceContext? context,
    CrudRepository<dynamic, dynamic>? repository,
  }) async {
    calls++;
    lastForeignKey = foreignKey;
    final value = foreignKey == null ? null : 'loaded-$foreignKey' as T;
    reference.cache(value);
    return value;
  }

  @override
  Future<List<T>> loadMany<T>({
    required Object owner,
    required String property,
    required LazyReference<List<T>> reference,
    Object? ownerId,
    String? mappedBy,
    PersistenceContext? context,
    CrudRepository<dynamic, dynamic>? repository,
  }) async {
    const empty = <Never>[];
    reference.cache(empty);
    return empty;
  }
}
