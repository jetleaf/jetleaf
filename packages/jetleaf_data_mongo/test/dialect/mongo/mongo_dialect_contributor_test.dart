// test/dialect/mongo/mongo_dialect_contributor_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:test/test.dart';

void main() {
  group('MongoDialectContributor', () {
    DefaultDialectRegistry registry() => DefaultDialectRegistry.defaults(
      contributors: const [MongoDialectContributor()],
    );

    test('registers mongodb and its mongo alias', () {
      final dialects = registry();

      expect(dialects.supports('mongodb'), isTrue);
      expect(dialects.supports('mongo'), isTrue);
      expect(dialects.get('mongodb'), isA<MongoDialect>());
    });

    test('infers the dialect from a mongodb URL', () {
      expect(
        registry().forUrl('mongodb://localhost:27017/app').getName(),
        'mongodb',
      );
    });

    test('unknown URLs still throw an IllegalArgumentException', () {
      expect(
        () => registry().forUrl('redis://localhost'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
