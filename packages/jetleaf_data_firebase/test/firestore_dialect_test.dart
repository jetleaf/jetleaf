// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_firebase/firestore.dart';
import 'package:test/test.dart';

void main() {
  const dialect = FirestoreDialect();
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
      expect(dialect.getName(), 'firestore');
      expect(dialect.isRelational(), isFalse);
      expect(dialect.getTypeMapper(), isA<FirestoreTypeMapper>());
    });
  });

  group('filter rendering', () {
    test('empty criteria renders an empty filter', () {
      expect(dialect.buildFilterDocument(QueryCriteria.select(metadata: users)), isEmpty);
    });

    test('equality renders {field: value}', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.equals)),
        values: ['ada@example.com'],
      );

      expect(dialect.buildFilterDocument(criteria), {'email_address': 'ada@example.com'});
    });

    test('range and boolean conjunction renders a flat document', () {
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

    test('between renders \$gte and \$lte on one field', () {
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
  });

  group('unsupported operators', () {
    test('pattern matching is rejected with a reason', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.startingWith)),
        values: ['Ada'],
      );

      expect(
        () => dialect.buildFilterDocument(criteria),
        throwsA(
          isA<QueryDerivationException>().having(
            (error) => error.toString(),
            'message',
            contains('Firestore cannot render operator'),
          ),
        ),
      );
    });

    test('case-insensitive equality is rejected', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(
          Part(property: 'email', operator_: PartOperator.equals, ignoreCase: true),
        ),
        values: ['ada@example.com'],
      );

      expect(() => dialect.buildFilterDocument(criteria), throwsA(isA<QueryDerivationException>()));
    });

    test('geo predicates are rejected', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'email', operator_: PartOperator.near)),
        values: [const GeoCircle(GeoPoint(13.4, 52.5), 500)],
      );

      expect(() => dialect.buildFilterDocument(criteria), throwsA(isA<QueryDerivationException>()));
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
      expect(dialect.buildUpdateDocument(users, {'user_age': 37}), {
        '\$set': {'user_age': 37},
      });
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

    test('renderQuery produces a diagnostic string and the filter document', () {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'active', operator_: PartOperator.isTrue)),
        sort: Sort.by([SortOrder.asc('email')]),
        limit: 5,
        offset: 10,
      );

      final rendered = dialect.renderQuery(criteria);
      expect(rendered.getDocument(), {'is_active': true});
      expect(rendered.getSql(), contains('firestore.collection("users")'));
      expect(rendered.getSql(), contains('.where('));
      expect(rendered.getSql(), contains('.orderBy('));
      expect(rendered.getSql(), contains('.limit(5)'));
      expect(rendered.getSql(), contains('.offset(10)'));
    });

    test('count appends the count stage', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.count(
          metadata: users,
          predicate: PartCriterion(Part(property: 'active', operator_: PartOperator.isTrue)),
        ),
      );

      expect(rendered.getSql(), contains('.count()'));
      expect(rendered.getDocument(), {'is_active': true});
    });
  });

  group('DDL limitations', () {
    test('create, index and drop have no document-transport statement', () {
      expect(() => dialect.buildCreateTableQuery(users), throwsA(isA<UnsupportedOperationException>()));
      expect(
        () => dialect.buildCreateIndexQuery(users, const EntityIndex(name: 'idx', columnList: 'email_address')),
        throwsA(isA<UnsupportedOperationException>()),
      );
      expect(() => dialect.buildDropTableQuery(users), throwsA(isA<UnsupportedOperationException>()));
    });
  });

  group('contributor', () {
    test('registers both dialect names and the package name', () {
      DataPackageNames.register(FirestoreDialectContributor.PACKAGE_KEY, 'cleared_for_test');
      final registry = DefaultDialectRegistry();

      const FirestoreDialectContributor().contribute(registry);

      expect(registry.getDialect('firestore'), isA<FirestoreDialect>());
      expect(registry.getDialect('firebase'), isA<FirestoreDialect>());
      expect(registry.getDialectForUrl('https://firestore.googleapis.com/v1'), isA<FirestoreDialect>());
      expect(
        DataPackageNames.get(FirestoreDialectContributor.PACKAGE_KEY),
        FirestoreDialectContributor.PACKAGE_NAME,
      );
    });
  });
}
