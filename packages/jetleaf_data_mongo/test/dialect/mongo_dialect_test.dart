// test/dialect/mongo_dialect_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:test/test.dart';

void main() {
  const dialect = MongoDialect();

  late EntityMetadata<Object> users;

  setUpAll(() {
    users = EntityMetadata<Object>(
      entityClass: Class<Object>(null, PackageNames.DATA),
      entityType: Object,
      simpleName: 'Users',
      tableName: 'users',
      columns: const [
        ColumnMetadata(name: '_id', property: 'id', fieldType: int, isId: true),
        ColumnMetadata(name: 'email_address', property: 'email', fieldType: String),
        ColumnMetadata(name: 'user_age', property: 'age', fieldType: int),
        ColumnMetadata(name: 'is_active', property: 'active', fieldType: bool),
        ColumnMetadata(name: 'version', property: 'version', fieldType: int, isVersion: true),
      ],
      relationships: const [],
      indexes: const [],
      fields: const {},
    );
  });

  group('identity', () {
    test('is a non-relational document dialect', () {
      expect(dialect.getName(), 'mongodb');
      expect(dialect.isRelational(), isFalse);
      expect(dialect.getTypeMapper(), isA<MongoTypeMapper>());
      expect(dialect, isA<AbstractDocumentDialect>());
    });
  });

  group('filter rendering', () {
    test('empty criteria renders an empty filter', () {
      final criteria = QueryCriteria.select(metadata: users);
      expect(dialect.buildFilterDocument(criteria), isEmpty);
    });

    test('equality renders {field: value}', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.equals)),
        values: ['ada@example.com'],
      );

      expect(dialect.buildFilterDocument(criteria), {'email_address': 'ada@example.com'});
    });

    test('gte/active conjunction renders a flat document', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: CompositeCriterion.and([
          PartCriterion(Part(property: 'age', operator_: PartOperator.greaterThanEqual)),
          PartCriterion(Part(property: 'active', operator_: PartOperator.isTrue)),
        ]),
        values: [36],
      );

      expect(dialect.buildFilterDocument(criteria), {
        'user_age': {'\$gte': 36},
        'is_active': true,
      });
    });

    test('disjunction wraps in \$or', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: CompositeCriterion.or([
          PartCriterion(Part(property: 'email', operator_: PartOperator.equals)),
          PartCriterion(Part(property: 'age', operator_: PartOperator.equals)),
        ]),
        values: ['a@example.com', 36],
      );

      expect(dialect.buildFilterDocument(criteria), {
        '\$or': [
          {'email_address': 'a@example.com'},
          {'user_age': 36},
        ],
      });
    });

    test('between renders \$gte/\$lte', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'age', operator_: PartOperator.between)),
        values: [18, 65],
      );

      expect(dialect.buildFilterDocument(criteria), {
        'user_age': {'\$gte': 18, '\$lte': 65},
      });
    });

    test('in renders \$in', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.in_)),
        values: [
          ['a@example.com', 'b@example.com'],
        ],
      );

      expect(dialect.buildFilterDocument(criteria), {
        'email_address': {
          '\$in': ['a@example.com', 'b@example.com'],
        },
      });
    });

    test('startingWith anchors a case-insensitive regex', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(
          Part(property: 'email', operator_: PartOperator.startingWith, ignoreCase: true),
        ),
        values: ['Ada'],
      );

      expect(dialect.buildFilterDocument(criteria), {
        'email_address': {'\$regex': '^Ada', '\$options': 'i'},
      });
    });

    test('containing escapes regex chars and expands binder wildcards', () {
      final escaped = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.containing)),
        values: ['ada.lovelace'],
      );
      final wildcard = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.containing)),
        values: ['%ada%'],
      );

      expect(dialect.buildFilterDocument(escaped), {
        'email_address': {'\$regex': 'ada\\.lovelace'},
      });
      expect(dialect.buildFilterDocument(wildcard), {
        'email_address': {'\$regex': '.*ada.*'},
      });
    });

    test('isNull and isNotNull render null comparisons', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: CompositeCriterion.and([
          PartCriterion(Part(property: 'email', operator_: PartOperator.isNull)),
          PartCriterion(Part(property: 'age', operator_: PartOperator.isNotNull)),
        ]),
      );

      expect(dialect.buildFilterDocument(criteria), {
        'email_address': null,
        'user_age': {'\$ne': null},
      });
    });

    test('near and within render geo operators', () {
      final near = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.near)),
        values: [const GeoCircle(GeoPoint(13.4, 52.5), 500)],
      );
      expect(dialect.buildFilterDocument(near), {
        'email_address': {
          '\$near': {
            '\$geometry': {
              'type': 'Point',
              'coordinates': [13.4, 52.5],
            },
            '\$maxDistance': 500.0,
          },
        },
      });

      final within = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.within)),
        values: [GeoBox(const GeoPoint(0, 0), const GeoPoint(1, 1))],
      );
      expect(dialect.buildFilterDocument(within), {
        'email_address': {
          '\$geoWithin': {
            '\$geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [0.0, 0.0],
                  [1.0, 0.0],
                  [1.0, 1.0],
                  [0.0, 1.0],
                  [0.0, 0.0],
                ],
              ],
            },
          },
        },
      });
    });
  });

  group('write documents', () {
    test('insert copies the values document', () {
      final values = {'email_address': 'ada@example.com'};
      final document = dialect.buildInsertDocument(users, values);

      expect(document, values);
      expect(document, isNot(same(values)));
    });

    test('update wraps values in \$set', () {
      expect(
        dialect.buildUpdateDocument(users, {'user_age': 37}),
        {
          '\$set': {'user_age': 37},
        },
      );
    });

    test('id filter includes the id and an optional version', () {
      expect(dialect.buildIdFilter(users, 7, null), {'_id': 7});
      expect(dialect.buildIdFilter(users, 7, 3), {'_id': 7, 'version': 3});
    });
  });

  group('sort and render', () {
    test('sort document uses 1/-1 directions', () {
      final sort = Sort.by([SortOrder.desc('age'), SortOrder.asc('email')]);
      expect(dialect.buildSortDocument(sort, users), {'user_age': -1, 'email_address': 1});
    });

    test('renderQuery produces a debug find() string and the filter document', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'active', operator_: PartOperator.isTrue)),
        sort: Sort.by([SortOrder.asc('email')]),
        limit: 5,
      );

      final rendered = dialect.renderQuery(criteria);
      expect(rendered.getDocument(), {'is_active': true});
      expect(rendered.getSql(), contains('db.users.find'));
      expect(rendered.getSql(), contains('.sort('));
      expect(rendered.getSql(), contains('.limit(5)'));
    });

    test('count renders countDocuments debug form', () {
      final criteria = QueryCriteria.count(
        metadata: users,
        predicate: PartCriterion(Part(property: 'active', operator_: PartOperator.isTrue)),
      );

      final rendered = dialect.renderQuery(criteria);
      expect(rendered.getSql(), startsWith('db.users.countDocuments'));
      expect(rendered.getDocument(), {'is_active': true});
    });
  });

  group('DDL debug renderings', () {
    test('createTable is a createCollection statement', () {
      expect(dialect.buildCreateTableQuery(users), 'db.createCollection("users")');
    });

    test('createIndex renders db.collection.createIndex', () {
      final ddl = dialect.buildCreateIndexQuery(
        users,
        const EntityIndex(name: 'idx_users_email', columnList: 'email_address', unique: true),
      );

      expect(ddl, contains('createIndex'));
      expect(ddl, contains('idx_users_email'));
      expect(ddl, contains('"unique": true'));
      expect(ddl, contains('"email_address": 1'));
    });

    test('createIndex understands text, geo and compound definitions', () {
      final text = dialect.buildCreateIndexQuery(
        users,
        const EntityIndex(
          name: 'idx_users_email_text',
          columnList: 'email_address text',
          options: {'weight': 5},
        ),
      );
      expect(text, contains('"email_address": "text"'));
      expect(text, contains('"weights"'));

      final geo = dialect.buildCreateIndexQuery(
        users,
        const EntityIndex(name: 'idx_users_geo', columnList: 'email_address 2dsphere'),
      );
      expect(geo, contains('"email_address": "2dsphere"'));

      final compound = dialect.buildCreateIndexQuery(
        users,
        const EntityIndex(
          name: 'idx_users_compound',
          columnList: "{'email_address': 1, 'user_age': -1}",
        ),
      );
      expect(compound, contains('"email_address": 1'));
      expect(compound, contains('"user_age": -1'));
    });
  });

  group('index options', () {
    test('weights apply only to text keys', () {
      final ddl = dialect.buildCreateIndexQuery(
        users,
        const EntityIndex(
          name: 'idx_search',
          columnList: 'email_address text, user_age text, is_active 1',
          options: {'weight': 3, 'sparse': true, 'expireAfterSeconds': 60},
        ),
      );

      expect(ddl, contains('"email_address": "text"'));
      expect(ddl, contains('"user_age": "text"'));
      expect(ddl, contains('"is_active": 1'));
      expect(ddl, contains('"weights": { "email_address": 3, "user_age": 3 }'));
      expect(ddl, contains('"sparse": true'));
      expect(ddl, contains('"expireAfterSeconds": 60'));
    });

    test('compound directions, unique, sparse and ttl all reach the statement', () {
      final ddl = dialect.buildCreateIndexQuery(
        users,
        const EntityIndex(
          name: 'idx_compound',
          columnList: "{'email_address': 1, 'user_age': -1}",
          unique: true,
          options: {'sparse': true, 'expireAfterSeconds': 30},
        ),
      );

      expect(ddl, contains('"email_address": 1'));
      expect(ddl, contains('"user_age": -1'));
      expect(ddl, contains('"unique": true'));
      expect(ddl, contains('"sparse": true'));
      expect(ddl, contains('"expireAfterSeconds": 30'));
      expect(ddl, isNot(contains('"weights"')));
    });

    test('geospatial keys honour explicit kinds and drop the spatial marker', () {
      final ddl = dialect.buildCreateIndexQuery(
        users,
        const EntityIndex(
          name: 'idx_geo',
          columnList: 'email_address',
          options: {'spatial': true, 'min': -180.0, 'max': 180.0, 'bits': 26},
        ),
      );

      expect(ddl, contains('"email_address": "2dsphere"'));
      expect(ddl, contains('"min": -180.0'));
      expect(ddl, contains('"bits": 26'));
      expect(ddl, isNot(contains('"spatial"')));
    });
  });

  group('document references', () {
    late EntityMetadata<Object> referenced;

    setUpAll(() {
      referenced = EntityMetadata<Object>(
        entityClass: Class<Object>(null, PackageNames.DATA),
        entityType: Object,
        simpleName: 'Referenced',
        tableName: 'referenced',
        columns: const [
          ColumnMetadata(name: '_id', property: 'id', fieldType: String, isId: true),
          ColumnMetadata(name: 'owner_id', property: 'owner', fieldType: Object),
        ],
        relationships: const [],
        indexes: const [],
        fields: const {},
        documentReferences: const {'owner': Object},
      );
    });

    test('the reference property resolves to its stored field', () {
      final criteria = QueryCriteria.select(
        metadata: referenced,
        predicate: PartCriterion(Part(property: 'owner', operator_: PartOperator.equals)),
        values: ['u-1'],
      );

      expect(dialect.buildFilterDocument(criteria), {'owner_id': 'u-1'});
    });

    test('owner.id resolves to the reference field', () {
      final criteria = QueryCriteria.select(
        metadata: referenced,
        predicate: PartCriterion(Part(property: 'owner.id', operator_: PartOperator.equals)),
        values: ['u-1'],
      );

      expect(dialect.buildFilterDocument(criteria), {'owner_id': 'u-1'});
    });

    test('navigating past the identifier is rejected', () {
      final criteria = QueryCriteria.select(
        metadata: referenced,
        predicate: PartCriterion(Part(property: 'owner.email', operator_: PartOperator.equals)),
        values: ['a@b.c'],
      );

      expect(
        () => dialect.buildFilterDocument(criteria),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('query hints', () {
    test('maps hint, comment and maxTimeMS onto find options', () {
      final options = dialect.buildFindOptions(
        QueryCriteria.select(
          metadata: users,
          queryHints: const {'hint': 'email_1', 'comment': 'login', 'maxTimeMS': '250'},
        ),
      );

      expect(options.getHints(), {'hint': 'email_1', 'comment': 'login', 'maxTimeMS': '250'});
      expect(options.getQueryTimeout(), const Duration(milliseconds: 250));
    });

    test('rejects a hint the MongoDB dialect does not support', () {
      expect(
        () => dialect.buildFindOptions(
          QueryCriteria.select(
            metadata: users,
            queryHints: const {'optimizer': 'fast'},
          ),
        ),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test('rejects a non-positive maxTimeMS', () {
      expect(
        () => dialect.buildFindOptions(
          QueryCriteria.select(
            metadata: users,
            queryHints: const {'maxTimeMS': '0'},
          ),
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('diagnostic document rendering', () {
    test('formats maps, lists, strings and dates', () {
      expect(
        AbstractDocumentDialect.formatDebugDocument({
          'age': {'\$gte': 18},
          'tags': ['a', 'b'],
          'when': DateTime.utc(2025, 1, 1),
          'active': true,
        }),
        '{ "age": { "\$gte": 18 }, "tags": [ "a", "b" ], '
        '"when": ISODate("2025-01-01T00:00:00.000Z"), "active": true }',
      );
      expect(AbstractDocumentDialect.debugDocument(null), 'null');
    });
  });
}