// test/repository/querydsl/query_dsl_test.dart

import 'package:test/test.dart';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/src/repository/querydsl/query_dsl.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

/// Metadata for a small `User` entity, built by hand so the test does not
/// depend on the AOT registry.
EntityMetadata<Object> _userMetadata() => EntityMetadata<Object>(
      entityClass: Class<Object>(),
      entityType: Object,
      simpleName: 'User',
      tableName: 'users',
      columns: const [
        ColumnMetadata(name: 'id', property: 'id', fieldType: int, isId: true),
        ColumnMetadata(name: 'email_address', property: 'email', fieldType: String),
        ColumnMetadata(name: 'last_name', property: 'lastName', fieldType: String),
        ColumnMetadata(name: 'user_age', property: 'age', fieldType: int),
        ColumnMetadata(name: 'is_active', property: 'active', fieldType: bool),
      ],
      relationships: const [],
      indexes: const [],
      fields: const {},
    );

void main() {
  group('QueryDsl field handles', () {
    late EntityMetadata<Object> metadata;
    late QueryDsl<Object> q;

    setUp(() {
      metadata = _userMetadata();
      q = QueryDsl(metadata);
    });

    test('resolves property names to the metadata spelling', () {
      expect(q.field<String>('last_name').getProperty(), 'lastName');
      expect(q.field<String>('LASTNAME').getProperty(), 'lastName');
      expect(q.field<int>('age').getProperty(), 'age');
    });

    test('rejects unknown properties', () {
      expect(
        () => q.field<String>('nickname'),
        throwsA(isA<QueryDerivationException>()),
      );
    });

    test('rejects navigation through a non-relationship', () {
      expect(
        () => q.field<String>('lastName.first'),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('QueryDsl predicate composition', () {
    late EntityMetadata<Object> metadata;
    late QueryDsl<Object> q;

    setUp(() {
      metadata = _userMetadata();
      q = QueryDsl(metadata);
    });

    test('and produces the same criterion as a derived query', () {
      final tree = PartTree.parse(
        'findByLastNameAndAgeGreaterThanEqual',
        metadata: metadata,
      );
      final predicate = q
          .field<String>('lastName')
          .eq('Lovelace')
          .and(q.field<int>('age').gte(30));

      expect(predicate.toCriterion(), tree.getPredicate());
    });

    test('or produces the same criterion as a derived query', () {
      final tree = PartTree.parse(
        'findByLastNameOrAgeGreaterThan',
        metadata: metadata,
      );
      final predicate = q
          .field<String>('lastName')
          .eq('Lovelace')
          .or(q.field<int>('age').gt(30));

      expect(predicate.toCriterion(), tree.getPredicate());
    });

    test('and binds tighter than or', () {
      final tree = PartTree.parse(
        'findByEmailAndActiveTrueOrLastName',
        metadata: metadata,
      );
      final predicate = q
          .field<String>('email')
          .eq('ada@example.com')
          .and(q.field<bool>('active').isTrue())
          .or(q.field<String>('lastName').eq('Lovelace'));

      expect(predicate.toCriterion(), tree.getPredicate());
    });

    test('values keep part order', () {
      final predicate = q
          .field<String>('lastName')
          .eq('Lovelace')
          .and(q.field<int>('age').between(20, 40))
          .and(q.field<String>('email').inList(['a@x', 'b@x']));

      expect(predicate.getValues(), [
        'Lovelace',
        20,
        40,
        ['a@x', 'b@x'],
      ]);
      final parts = predicate.toCriterion()!.getParts().toList();
      expect(parts, hasLength(3));
      expect(
        parts.fold<int>(0, (sum, part) => sum + part.getParameterCount()),
        predicate.getValues().length,
      );
    });

    test('not negates a leaf', () {
      final predicate = q.field<int>('age').gte(18).not();

      expect(
        predicate.toCriterion(),
        PartCriterion(
          const Part(property: 'age', operator: PartOperator.lessThan),
        ),
      );
    });

    test('not applies De Morgan to a group', () {
      final predicate = q
          .field<String>('lastName')
          .eq('Lovelace')
          .and(q.field<bool>('active').isTrue())
          .not();

      final criterion = predicate.toCriterion() as CompositeCriterion;
      expect(criterion.isOr(), isTrue);
      expect(criterion.getChildren(), hasLength(2));
      expect(
        criterion.getChildren().map((child) => (child as PartCriterion).getPart().getOperator()),
        [PartOperator.notEquals, PartOperator.isFalse],
      );
    });

    test('not expands between into a range exclusion', () {
      final predicate = q.field<int>('age').between(20, 40).not();

      final criterion = predicate.toCriterion() as CompositeCriterion;
      expect(criterion.isOr(), isTrue);
      expect(predicate.getValues(), [20, 40]);
    });

    test('all is a neutral predicate', () {
      expect(q.all().toCriterion(), isNull);
      expect(q.all().getValues(), isEmpty);
      expect(
        q.all().and(q.field<int>('age').gt(1)).toCriterion(),
        q.field<int>('age').gt(1).toCriterion(),
      );
    });
  });

  group('QueryDsl criteria', () {
    late EntityMetadata<Object> metadata;
    late QueryDsl<Object> q;

    setUp(() {
      metadata = _userMetadata();
      q = QueryDsl(metadata);
    });

    test('select carries predicate, values and shaping', () {
      final predicate = q.field<bool>('active').eq(true);
      final criteria = q.select(
        predicate,
        sort: Sort.by([SortOrder('lastName', direction: SortDirection.DESC)]),
        limit: 10,
        offset: 20,
        distinct: true,
      );

      expect(criteria.getType(), QueryType.select);
      expect(criteria.getPredicate(), predicate.toCriterion());
      expect(criteria.getValues(), [true]);
      expect(criteria.getLimit(), 10);
      expect(criteria.getOffset(), 20);
      expect(criteria.isDistinct(), isTrue);
      expect(criteria.getSort().isSorted(), isTrue);
    });

    test('count and exists build their criteria kinds', () {
      final predicate = q.field<int>('age').isNotNull();

      expect(q.count(predicate).getType(), QueryType.count);
      expect(q.exists(predicate).getType(), QueryType.exists);
      expect(q.exists(predicate).getLimit(), 1);
    });
  });

  group('QueryDsl rendering', () {
    late EntityMetadata<Object> metadata;
    late QueryDsl<Object> q;

    setUp(() {
      metadata = _userMetadata();
      q = QueryDsl(metadata);
    });

    test('renders through a SQL dialect', () {
      final predicate = q
          .field<String>('lastName')
          .eq('Lovelace')
          .and(q.field<int>('age').between(20, 40));
      final criteria = q.select(predicate, limit: 5);

      final rendered = const SqliteDialect().renderQuery(criteria);

      expect(rendered.getSql(), contains('"last_name" = ?'));
      expect(rendered.getSql(), contains('"user_age" BETWEEN ? AND ?'));
      expect(rendered.getSql(), contains('LIMIT 5'));
      expect(rendered.getParameters(), ['Lovelace', 20, 40]);
    });

    test('renders OR groups with parentheses', () {
      final predicate = q
          .field<String>('lastName')
          .eq('Lovelace')
          .or(q.field<int>('age').gt(30));
      final rendered = const SqliteDialect().renderQuery(q.select(predicate));

      expect(rendered.getSql(), contains('"last_name" = ? OR "user_age" > ?'));
      expect(rendered.getParameters(), ['Lovelace', 30]);
    });

    test('a LIKE predicate adds no wildcards', () {
      final criteria = q.select(q.field<String>('lastName').like('Love%'));
      final rendered = const SqliteDialect().renderQuery(criteria);

      expect(rendered.getSql(), contains('"last_name" LIKE ?'));
      expect(rendered.getParameters(), ['Love%']);
    });

    test('a negated predicate renders the complemented operator', () {
      final criteria = q.select(q.field<int>('age').gte(18).not());
      final rendered = const SqliteDialect().renderQuery(criteria);

      expect(rendered.getSql(), contains('"user_age" < ?'));
      expect(rendered.getParameters(), [18]);
    });
  });

}
