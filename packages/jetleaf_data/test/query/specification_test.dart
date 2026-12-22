// test/query/specification_test.dart
//
// Pure unit coverage for the dynamic Specification API. Metadata is built by
// hand so the tests do not depend on the generated AOT registry.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

EntityMetadata<Object> _userMetadata() => EntityMetadata<Object>(
  entityClass: Class<Object>(),
  entityType: Object,
  simpleName: 'User',
  tableName: 'users',
  columns: const [
    ColumnMetadata(
      name: 'id',
      property: 'id',
      fieldType: int,
      nullable: false,
      isId: true,
    ),
    ColumnMetadata(name: 'name', property: 'name', fieldType: String),
    ColumnMetadata(name: 'age', property: 'age', fieldType: int),
    ColumnMetadata(name: 'active', property: 'active', fieldType: bool),
  ],
  relationships: const [],
  indexes: const [],
  fields: const {},
);

void main() {
  late EntityMetadata<Object> users;

  setUp(() {
    users = _userMetadata();
  });

  group('leaf specifications', () {
    test('equal builds one part and binds its value', () {
      final predicate = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).toPredicate(users);

      expect(predicate.getValues(), ['Ada']);
      expect(predicate.hasCriterion(), isTrue);

      final criterion = predicate.getCriterion() as PartCriterion;
      expect(criterion.getPart().getProperty(), 'name');
      expect(criterion.getPart().getOperator(), PartOperator.equals);
      expect(criterion.getPart().isIgnoreCase(), isFalse);
    });

    test('equal honors ignoreCase', () {
      final predicate = DefaultSpecification<Object>.equal(
        'name',
        'ada',
        ignoreCase: true,
      ).toPredicate(users);

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.isIgnoreCase(), isTrue);
    });

    test('between binds both bounds in order', () {
      final predicate = DefaultSpecification<Object>.between(
        'age',
        18,
        65,
      ).toPredicate(users);

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.getOperator(), PartOperator.between);
      expect(part.getParameterCount(), 2);
      expect(predicate.getValues(), [18, 65]);
    });

    test('inSet snapshots the iterable into one value', () {
      final predicate = DefaultSpecification<Object>.inSet('id', [
        1,
        2,
        3,
      ]).toPredicate(users);

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.getOperator(), PartOperator.in_);
      expect(predicate.getValues(), [
        [1, 2, 3],
      ]);
    });

    test('isNull consumes no value', () {
      final predicate = DefaultSpecification<Object>.isNull(
        'name',
      ).toPredicate(users);

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.getOperator(), PartOperator.isNull);
      expect(predicate.getValues(), isEmpty);
    });

    test('isTrue consumes no value', () {
      final predicate = DefaultSpecification<Object>.isTrue(
        'active',
      ).toPredicate(users);

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.getOperator(), PartOperator.isTrue);
      expect(predicate.getValues(), isEmpty);
    });
  });

  group('composition', () {
    test('and builds an AND composite with values in binding order', () {
      final specification = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).and(DefaultSpecification<Object>.greaterThan('age', 30));

      final predicate = specification.toPredicate(users);
      final criterion = predicate.getCriterion() as CompositeCriterion;

      expect(criterion.isAnd(), isTrue);
      expect(criterion.getChildren(), hasLength(2));
      expect(predicate.getValues(), ['Ada', 30]);
    });

    test('or builds an OR composite with values in binding order', () {
      final specification = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).or(DefaultSpecification<Object>.lessThan('age', 10));

      final predicate = specification.toPredicate(users);
      final criterion = predicate.getCriterion() as CompositeCriterion;

      expect(criterion.isOr(), isTrue);
      expect(criterion.getChildren(), hasLength(2));
      expect(predicate.getValues(), ['Ada', 10]);
    });

    test('not inverts a leaf operator and keeps its value', () {
      final predicate = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).not().toPredicate(users);

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.getOperator(), PartOperator.notEquals);
      expect(part.getProperty(), 'name');
      expect(predicate.getValues(), ['Ada']);
    });

    test('not applies De Morgan to an AND composite', () {
      final specification = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).and(DefaultSpecification<Object>.greaterThan('age', 30));

      final criterion =
          specification.not().toPredicate(users).getCriterion()
              as CompositeCriterion;

      expect(criterion.isOr(), isTrue);
      final operators = criterion
          .getChildren()
          .cast<PartCriterion>()
          .map((child) => child.getPart().getOperator())
          .toList();
      expect(operators, [PartOperator.notEquals, PartOperator.lessThanEqual]);
    });

    test('not of between becomes an OR of the excluded bounds', () {
      final predicate = DefaultSpecification<Object>.between(
        'age',
        18,
        65,
      ).not().toPredicate(users);

      final criterion = predicate.getCriterion() as CompositeCriterion;
      expect(criterion.isOr(), isTrue);
      expect(criterion.getChildren(), hasLength(2));

      final operators = criterion
          .getChildren()
          .cast<PartCriterion>()
          .map((child) => child.getPart().getOperator())
          .toList();
      expect(operators, [PartOperator.lessThan, PartOperator.greaterThan]);
      expect(predicate.getValues(), [18, 65]);
    });

    test('not of startingWith rewrites the LIKE wildcard', () {
      final predicate = DefaultSpecification<Object>.startingWith(
        'name',
        'Ad',
      ).not().toPredicate(users);

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.getOperator(), PartOperator.notLike);
      expect(predicate.getValues(), ['Ad%']);
    });

    test('not of inSet becomes notIn with the same iterable value', () {
      final predicate = DefaultSpecification<Object>.inSet('id', [
        1,
        2,
      ]).not().toPredicate(users);

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.getOperator(), PartOperator.notIn);
      expect(predicate.getValues(), [
        [1, 2],
      ]);
    });
  });

  group('logical constants', () {
    test('match all has no criterion and no values', () {
      final predicate = SpecificationPredicate.matchAll();
      expect(predicate.isMatchAll(), isTrue);
      expect(predicate.isMatchNone(), isFalse);
      expect(predicate.getCriterion(), isNull);
      expect(predicate.getValues(), isEmpty);
    });

    test('match all is the identity of and', () {
      final leaf = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).toPredicate(users);

      expect(SpecificationPredicate.matchAll().and(leaf), leaf);
      expect(leaf.and(SpecificationPredicate.matchAll()), leaf);
    });

    test('match all is the identity of or', () {
      final leaf = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).toPredicate(users);

      expect(SpecificationPredicate.matchAll().or(leaf), leaf);
      expect(leaf.or(SpecificationPredicate.matchAll()), leaf);
    });

    test('match none absorbs and', () {
      final leaf = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).toPredicate(users);

      expect(
        SpecificationPredicate.matchNone().and(leaf).isMatchNone(),
        isTrue,
      );
      expect(
        leaf.and(SpecificationPredicate.matchNone()).isMatchNone(),
        isTrue,
      );
    });

    test('negating an unrestricted specification matches nothing', () {
      final predicate = Specification.where<Object>(
        null,
      ).not().toPredicate(users);
      expect(predicate.isMatchNone(), isTrue);
    });

    test('double negation returns to matching everything', () {
      final predicate = Specification.where<Object>(
        null,
      ).not().not().toPredicate(users);
      expect(predicate.isMatchAll(), isTrue);
    });

    test('a match-none predicate renders a portable false leaf', () {
      final predicate = Specification.where<Object>(
        null,
      ).not().toPredicate(users);
      final criteria = predicate.toQueryCriteria(users);

      expect(criteria.getPredicate(), isA<CompositeCriterion>());
      expect(criteria.getValues(), isEmpty);
    });
  });

  group('Spring-style helpers', () {
    test('where(null) matches everything', () {
      final predicate = Specification.where<Object>(null).toPredicate(users);
      expect(predicate.isMatchAll(), isTrue);
    });

    test('where(specification) returns that specification', () {
      final specification = DefaultSpecification<Object>.equal('name', 'Ada');
      expect(
        Specification.where<Object>(specification).toPredicate(users),
        specification.toPredicate(users),
      );
    });

    test('allOf folds with AND', () {
      final predicate = Specification.allOf<Object>([
        DefaultSpecification<Object>.equal('name', 'Ada'),
        DefaultSpecification<Object>.greaterThan('age', 30),
      ]).toPredicate(users);

      final criterion = predicate.getCriterion() as CompositeCriterion;
      expect(criterion.isAnd(), isTrue);
      expect(predicate.getValues(), ['Ada', 30]);
    });

    test('anyOf folds with OR', () {
      final predicate = Specification.anyOf<Object>([
        DefaultSpecification<Object>.equal('name', 'Ada'),
        DefaultSpecification<Object>.greaterThan('age', 30),
      ]).toPredicate(users);

      final criterion = predicate.getCriterion() as CompositeCriterion;
      expect(criterion.isOr(), isTrue);
      expect(predicate.getValues(), ['Ada', 30]);
    });

    test('allOf of an empty iterable matches everything', () {
      expect(
        Specification.allOf<Object>(const []).toPredicate(users).isMatchAll(),
        isTrue,
      );
    });

    test('anyOf of an empty iterable matches everything', () {
      expect(
        Specification.anyOf<Object>(const []).toPredicate(users).isMatchAll(),
        isTrue,
      );
    });
  });

  group('query criteria bridge', () {
    test('toQueryCriteria carries predicate, values and shaping', () {
      final criteria = DefaultSpecification<Object>.equal('name', 'Ada')
          .toQueryCriteria(
            users,
            sort: Sort.by([SortOrder('name')]),
            limit: 10,
            offset: 5,
            distinct: true,
          );

      expect(criteria.getType(), QueryType.select);
      expect(criteria.getMetadata(), same(users));
      expect(criteria.getPredicate(), isA<PartCriterion>());
      expect(criteria.getValues(), ['Ada']);
      expect(criteria.getLimit(), 10);
      expect(criteria.getOffset(), 5);
      expect(criteria.isDistinct(), isTrue);
      expect(criteria.getSort().toList().single.getProperty(), 'name');
    });

    test('honors an explicit query type', () {
      final criteria = DefaultSpecification<Object>.equal(
        'name',
        'Ada',
      ).toQueryCriteria(users, type: QueryType.count);

      expect(criteria.getType(), QueryType.count);
      expect(criteria.getValues(), ['Ada']);
    });
  });
}