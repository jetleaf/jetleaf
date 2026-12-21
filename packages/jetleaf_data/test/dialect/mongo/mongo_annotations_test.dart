// test/dialect/mongo/mongo_annotations_test.dart

import 'package:jetleaf_data/src/annotation/mongo.dart' as mongo;
import 'package:test/test.dart';

void main() {
  group('Document', () {
    test('stores the collection and exposes it through the getter', () {
      const annotation = mongo.Document('users');

      expect(annotation.collection, 'users');
      expect(annotation.getCollection(), 'users');
      expect(annotation.annotationType, mongo.Document);
      expect(mongo.Document.CLASS, isNotNull);
    });

    test('collection is optional', () {
      const annotation = mongo.Document();

      expect(annotation.getCollection(), isNull);
    });

    test('has value equality', () {
      expect(const mongo.Document('users'), const mongo.Document('users'));
      expect(
        const mongo.Document('users'),
        isNot(const mongo.Document('accounts')),
      );
      expect(
        const mongo.Document('users').hashCode,
        const mongo.Document('users').hashCode,
      );
    });
  });

  group('DBField', () {
    test('stores the field name', () {
      const annotation = mongo.DBField('email_address');

      expect(annotation.name, 'email_address');
      expect(annotation.getName(), 'email_address');
      expect(annotation.annotationType, mongo.DBField);
      expect(mongo.DBField.CLASS, isNotNull);
    });

    test('name is optional', () {
      expect(const mongo.DBField().getName(), isNull);
    });

    test('has value equality', () {
      expect(const mongo.DBField('a'), const mongo.DBField('a'));
      expect(const mongo.DBField('a'), isNot(const mongo.DBField('b')));
    });
  });

  group('DBRef', () {
    test('is a const marker with value equality', () {
      const annotation = mongo.DBRef();

      expect(annotation.annotationType, mongo.DBRef);
      expect(mongo.DBRef.CLASS, isNotNull);
      expect(annotation, const mongo.DBRef());
    });
  });

  group('Indexed', () {
    test('defaults to a plain ascending index', () {
      const annotation = mongo.Indexed();

      expect(annotation.name, isNull);
      expect(annotation.unique, isFalse);
      expect(annotation.sparse, isFalse);
      expect(annotation.expireAfterSeconds, isNull);
      expect(annotation.annotationType, mongo.Indexed);
      expect(mongo.Indexed.CLASS, isNotNull);
    });

    test('stores every option', () {
      const annotation = mongo.Indexed(
        name: 'idx_token',
        unique: true,
        sparse: true,
        expireAfterSeconds: 3600,
      );

      expect(annotation.name, 'idx_token');
      expect(annotation.unique, isTrue);
      expect(annotation.sparse, isTrue);
      expect(annotation.expireAfterSeconds, 3600);
    });

    test('has value equality over every option', () {
      expect(
        const mongo.Indexed(name: 'a', unique: true),
        const mongo.Indexed(name: 'a', unique: true),
      );
      expect(
        const mongo.Indexed(name: 'a', unique: true),
        isNot(const mongo.Indexed(name: 'a', unique: false)),
      );
    });
  });

  group('CompoundIndex', () {
    test('stores name, definition and uniqueness', () {
      const annotation = mongo.CompoundIndex(
        name: 'idx_name',
        def: "{'lastName': 1, 'firstName': -1}",
        unique: true,
      );

      expect(annotation.name, 'idx_name');
      expect(annotation.def, "{'lastName': 1, 'firstName': -1}");
      expect(annotation.unique, isTrue);
      expect(annotation.annotationType, mongo.CompoundIndex);
      expect(mongo.CompoundIndex.CLASS, isNotNull);
    });

    test('has value equality', () {
      expect(
        const mongo.CompoundIndex(def: 'a:1'),
        const mongo.CompoundIndex(def: 'a:1'),
      );
      expect(
        const mongo.CompoundIndex(def: 'a:1'),
        isNot(const mongo.CompoundIndex(def: 'a:-1')),
      );
    });
  });

  group('TextIndexed', () {
    test('defaults the weight to one', () {
      const annotation = mongo.TextIndexed();

      expect(annotation.weight, 1);
      expect(annotation.getWeight(), 1);
      expect(annotation.annotationType, mongo.TextIndexed);
      expect(mongo.TextIndexed.CLASS, isNotNull);
    });

    test('stores a custom weight', () {
      expect(const mongo.TextIndexed(5).getWeight(), 5);
    });

    test('rejects non-positive weights', () {
      expect(() => mongo.TextIndexed(0), throwsA(isA<AssertionError>()));
    });

    test('has value equality', () {
      expect(const mongo.TextIndexed(2), const mongo.TextIndexed(2));
      expect(const mongo.TextIndexed(2), isNot(const mongo.TextIndexed(3)));
    });
  });

  group('GeoSpatialIndexed', () {
    test('is a const marker with value equality', () {
      const annotation = mongo.GeoSpatialIndexed();

      expect(annotation.annotationType, mongo.GeoSpatialIndexed);
      expect(mongo.GeoSpatialIndexed.CLASS, isNotNull);
      expect(annotation, const mongo.GeoSpatialIndexed());
    });
  });

  group('Tailable', () {
    test('is a const marker with value equality', () {
      const annotation = mongo.Tailable();

      expect(annotation.annotationType, mongo.Tailable);
      expect(mongo.Tailable.CLASS, isNotNull);
      expect(annotation, const mongo.Tailable());
    });
  });
}
