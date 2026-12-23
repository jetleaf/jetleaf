// test/dialect/mongo/mongo_index_specification_test.dart

import 'package:jetleaf_data/annotation.dart' as mongo;
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:test/test.dart';
import 'package:jetleaf_core/lang.dart';

void main() {
  group('indexed', () {
    test('renders a plain ascending index', () {
      final spec = MongoIndexSpecification.indexed('users', 'email');

      expect(spec.getCollection(), 'users');
      expect(spec.getKeys(), {'email': 1});
      expect(spec.getName(), isNull);
      expect(spec.isUnique(), isFalse);
      expect(spec.isSparse(), isFalse);
      expect(spec.getExpireAfterSeconds(), isNull);
      expect(spec.toOptions(), isEmpty);
      expect(spec.render(), 'db.users.createIndex({ "email": 1 })');
      expect(spec.getDiagnostic(), spec.render());
    });

    test('renders every option', () {
      final spec = MongoIndexSpecification.indexed(
        'sessions',
        'token',
        const mongo.Indexed(
          name: 'idx_token',
          unique: true,
          sparse: true,
          expireAfterSeconds: 3600,
        ),
      );

      expect(spec.toOptions(), {
        'name': 'idx_token',
        'unique': true,
        'sparse': true,
        'expireAfterSeconds': 3600,
      });
      expect(
        spec.render(),
        'db.sessions.createIndex({ "token": 1 }, '
        '{ "name": "idx_token", "unique": true, "sparse": true, "expireAfterSeconds": 3600 })',
      );
    });
  });

  group('compound options', () {
    test('carries sparse and ttl options', () {
      final spec = MongoIndexSpecification.compound(
        'events',
        const mongo.CompoundIndex(
          name: 'idx_event',
          def: 'a:1,b:-1',
          unique: true,
          sparse: true,
          expireAfterSeconds: 120,
        ),
      );

      expect(spec.getKeys(), {'a': 1, 'b': -1});
      expect(spec.toOptions(), {
        'name': 'idx_event',
        'unique': true,
        'sparse': true,
        'expireAfterSeconds': 120,
      });
    });
  });

  group('compound', () {
    test('parses the shell-like definition', () {
      final spec = MongoIndexSpecification.compound(
        'users',
        const mongo.CompoundIndex(
          name: 'idx_name',
          def: "{'lastName': 1, 'firstName': -1}",
          unique: true,
        ),
      );

      expect(spec.getKeys(), {'lastName': 1, 'firstName': -1});
      expect(
        spec.render(),
        'db.users.createIndex({ "lastName": 1, "firstName": -1 }, '
        '{ "name": "idx_name", "unique": true })',
      );
    });

    test('accepts the short unquoted form', () {
      expect(
        MongoIndexSpecification.parseCompoundDef('lastName:1,firstName:-1'),
        {'lastName': 1, 'firstName': -1},
      );
    });

    group('parseCompoundDef', () {
      test('accepts braces, quotes and text directions', () {
        expect(
          MongoIndexSpecification.parseCompoundDef("{'a': 1, \"b\": 'text'}"),
          {'a': 1, 'b': 'text'},
        );
      });

      test('normalizes bare words to lower case', () {
        expect(
          MongoIndexSpecification.parseCompoundDef('a:1,b:2DSphere,c:Hashed'),
          {'a': 1, 'b': '2dsphere', 'c': 'hashed'},
        );
      });

      test('parses fractional directions', () {
        expect(
          MongoIndexSpecification.parseCompoundDef('a:1.5'),
          {'a': 1.5},
        );
      });

      test('rejects malformed definitions', () {
        expect(
          () => MongoIndexSpecification.parseCompoundDef('noColon'),
          throwsA(isA<IllegalArgumentException>()),
        );
        expect(
          () => MongoIndexSpecification.parseCompoundDef('a:'),
          throwsA(isA<IllegalArgumentException>()),
        );
        expect(
          () => MongoIndexSpecification.parseCompoundDef(''),
          throwsA(isA<IllegalArgumentException>()),
        );
      });
    });
  });

  group('text', () {
    test('builds a text index with weights', () {
      final spec = MongoIndexSpecification.text(
        'articles',
        const {
          'title': mongo.TextIndexed(5),
          'body': mongo.TextIndexed(),
        },
        name: 'idx_search',
      );

      expect(spec.getKeys(), {'title': 'text', 'body': 'text'});
      expect(spec.getWeights(), {'title': 5, 'body': 1});
      expect(
        spec.render(),
        'db.articles.createIndex({ "title": "text", "body": "text" }, '
        '{ "name": "idx_search", "weights": { "title": 5, "body": 1 } })',
      );
    });

    test('rejects an empty field map', () {
      expect(
        () => MongoIndexSpecification.text('articles', const {}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('geospatial', () {
    test('renders a 2dsphere index', () {
      final spec = MongoIndexSpecification.geoSpatial('places', 'location');

      expect(spec.getKeys(), {'location': '2dsphere'});
      expect(spec.render(), 'db.places.createIndex({ "location": "2dsphere" })');
    });

    test('carries the geospatial options', () {
      final spec = MongoIndexSpecification.geoSpatial(
        'places',
        'location',
        const mongo.GeoSpatialIndexed(name: 'idx_geo', sparse: true, min: -180.0, max: 180.0, bits: 26),
      );

      expect(spec.getName(), 'idx_geo');
      expect(spec.isSparse(), isTrue);
      expect(spec.toOptions(), {
        'name': 'idx_geo',
        'sparse': true,
        'min': -180.0,
        'max': 180.0,
        'bits': 26,
      });
    });
  });

  group('value semantics', () {
    test('getters return copies', () {
      final spec = MongoIndexSpecification.indexed('users', 'email');
      spec.getKeys()['email'] = -1;

      expect(spec.getKeys(), {'email': 1});
    });

    test('specifications with the same data are equal', () {
      expect(
        MongoIndexSpecification.indexed('users', 'email', const mongo.Indexed(unique: true)),
        MongoIndexSpecification.indexed('users', 'email', const mongo.Indexed(unique: true)),
      );
      expect(
        MongoIndexSpecification.indexed('users', 'email'),
        isNot(MongoIndexSpecification.indexed('users', 'name')),
      );
    });

    test('an empty key specification is rejected', () {
      expect(
        () => MongoIndexSpecification(collection: 'users', keys: const {}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}