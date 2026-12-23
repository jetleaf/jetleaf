// test/dialect/mongo/mongo_marker_annotations_test.dart
//
// Engine-specific MongoDB marker annotations live in jetleaf_data_mongo.

import 'package:jetleaf_data/annotation.dart' show DocumentReference, TailableQuery;
import 'package:jetleaf_data_mongo/mongo.dart' as mongo;
import 'package:test/test.dart';

void main() {
  group('DBRef', () {
    test('is a const marker with value equality', () {
      const annotation = mongo.DBRef();

      expect(annotation.annotationType, mongo.DBRef);
      expect(mongo.DBRef.CLASS, isNotNull);
      expect(annotation, const mongo.DBRef());
    });

    test('implements the engine-neutral reference contract', () {
      const annotation = mongo.DBRef();
      expect(annotation, isA<DocumentReference>());
      expect(annotation.isLazy(), isTrue);
      expect((const mongo.DBRef(lazy: false)).isLazy(), isFalse);
      expect(annotation.getCollection(), isNull);
    });
  });

  group('Tailable', () {
    test('is a const marker with value equality', () {
      const annotation = mongo.Tailable();

      expect(annotation.annotationType, mongo.Tailable);
      expect(mongo.Tailable.CLASS, isNotNull);
      expect(annotation, const mongo.Tailable());
    });

    test('implements the engine-neutral tailable contract', () {
      const annotation = mongo.Tailable(awaitData: true, maxAwaitTimeMS: 100);
      expect(annotation, isA<TailableQuery>());
      expect(annotation.isAwaitData(), isTrue);
      expect(annotation.getMaxAwaitTimeMS(), 100);
    });
  });
}