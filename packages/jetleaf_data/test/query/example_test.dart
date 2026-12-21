// test/query/example_test.dart
//
// Pure unit coverage for Query by Example. Metadata is built by hand so the
// tests do not depend on the generated AOT registry.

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
  ],
  relationships: const [],
  indexes: const [],
  fields: const {},
);

void main() {
  late EntityMetadata<Object> users;
  const builder = ExamplePredicateBuilder();

  setUp(() {
    users = _userMetadata();
  });

  group('example', () {
    test('of keeps the probe and defaults the matcher', () {
      final example = Example.of(42);
      expect(example.getProbe(), 42);
      expect(example.getMatcher().getMatchMode(), ExampleMatchMode.all);
      expect(example.getMatcher().isIgnoreCase(), isFalse);
      expect(example.getMatcher().isIncludeNullValues(), isFalse);
    });

    test('forValues copies the map into an unmodifiable probe', () {
      final values = <String, Object?>{'name': 'Ada'};
      final example = Example.forValues(values);
      values['name'] = 'Grace';

      expect(example.getProbe(), {'name': 'Ada'});
      expect(() => example.getProbe()['name'] = 'x', throwsUnsupportedError);
    });

    test('withMatcher returns a copy with the new matcher', () {
      final original = Example.forValues({'name': 'Ada'});
      final matcher = ExampleMatcher.matching().withIgnoreCase();
      final updated = original.withMatcher(matcher);

      expect(original.getMatcher().isIgnoreCase(), isFalse);
      expect(updated.getMatcher().isIgnoreCase(), isTrue);
      expect(updated.getProbe(), same(original.getProbe()));
    });

    test('equality considers probe and matcher', () {
      expect(
        Example.forValues({'name': 'Ada'}),
        Example.forValues({'name': 'Ada'}),
      );
      expect(
        Example.forValues({'name': 'Ada'}),
        isNot(Example.forValues({'name': 'Grace'})),
      );
      expect(
        Example.forValues({'name': 'Ada'}),
        isNot(
          Example.forValues({
            'name': 'Ada',
          }, matcher: ExampleMatcher.matching().withIgnoreCase()),
        ),
      );
    });
  });

  group('example matcher', () {
    test('with methods are immutable', () {
      final base = ExampleMatcher.matching();
      final changed = base.withIgnoreCase();

      expect(base.isIgnoreCase(), isFalse);
      expect(changed.isIgnoreCase(), isTrue);
      expect(changed, isNot(base));
    });

    test('withIgnorePaths merges paths', () {
      final matcher = ExampleMatcher.matching()
          .withIgnorePaths(['id'])
          .withIgnorePaths(['age']);

      expect(matcher.getIgnoredPaths(), {'id', 'age'});
    });

    test('withMatcher replaces an existing override', () {
      final matcher = ExampleMatcher.matching()
          .withMatcher('name', ExamplePropertyMatcher.exact())
          .withMatcher('name', ExamplePropertyMatcher.containing());

      expect(
        matcher.getPropertyMatchers()['name']!.getStringMatcher(),
        ExampleStringMatcher.containing,
      );
    });

    test('matchingAny selects the OR mode', () {
      expect(ExampleMatcher.matchingAny().getMatchMode().isAny(), isTrue);
      expect(ExampleMatcher.matching().getMatchMode().isAll(), isTrue);
    });
  });

  group('predicate builder', () {
    test('ANDs non-null probe values in column order', () {
      final predicate = builder.build(
        Example.forValues({'age': 36, 'name': 'Ada'}),
        users,
      );

      final criterion = predicate.getCriterion() as CompositeCriterion;
      expect(criterion.isAnd(), isTrue);
      expect(predicate.getValues(), ['Ada', 36]);

      final properties = criterion
          .getChildren()
          .cast<PartCriterion>()
          .map((child) => child.getPart().getProperty())
          .toList();
      expect(properties, ['name', 'age']);
    });

    test('ignores null probe values by default', () {
      final predicate = builder.build(Example.forValues({'name': null}), users);
      expect(predicate.hasCriterion(), isFalse);
      expect(predicate.getValues(), isEmpty);
    });

    test('includes null probe values when asked', () {
      final matcher = ExampleMatcher.matching().withIncludeNullValues();
      final predicate = builder.build(
        Example.forValues({'name': null}, matcher: matcher),
        users,
      );

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.getOperator(), PartOperator.isNull);
      expect(predicate.getValues(), isEmpty);
    });

    test('a map probe only considers keys it contains', () {
      final matcher = ExampleMatcher.matching().withIncludeNullValues();
      final predicate = builder.build(
        Example.forValues({'name': null}, matcher: matcher),
        users,
      );

      // Only "name" is present; absent "id" and "age" are not turned into
      // IS NULL conditions.
      expect(predicate.getCriterion(), isA<PartCriterion>());
    });

    test('ignored paths are dropped', () {
      final matcher = ExampleMatcher.matching().withIgnorePaths(['age']);
      final predicate = builder.build(
        Example.forValues({'name': 'Ada', 'age': 36}, matcher: matcher),
        users,
      );

      expect(predicate.getCriterion(), isA<PartCriterion>());
      expect(predicate.getValues(), ['Ada']);
    });

    test('string matcher applies to strings and equality to the rest', () {
      final matcher = ExampleMatcher.matching().withStringMatcher(
        ExampleStringMatcher.containing,
      );
      final predicate = builder.build(
        Example.forValues({'name': 'da', 'age': 36}, matcher: matcher),
        users,
      );

      final parts = (predicate.getCriterion() as CompositeCriterion)
          .getChildren()
          .cast<PartCriterion>()
          .map((child) => child.getPart())
          .toList();

      expect(parts[0].getOperator(), PartOperator.containing);
      expect(parts[1].getOperator(), PartOperator.equals);
    });

    test(
      'property matcher overrides the global string matcher and case flag',
      () {
        final matcher = ExampleMatcher.matching().withIgnoreCase().withMatcher(
          'name',
          ExamplePropertyMatcher.startingWith(ignoreCase: false),
        );
        final predicate = builder.build(
          Example.forValues({'name': 'Ada', 'age': 36}),
          users,
        );
        final overridden = builder.build(
          Example.forValues({'name': 'Ada', 'age': 36}, matcher: matcher),
          users,
        );

        final overriddenParts =
            (overridden.getCriterion() as CompositeCriterion)
                .getChildren()
                .cast<PartCriterion>()
                .map((child) => child.getPart())
                .toList();
        expect(overriddenParts[0].getOperator(), PartOperator.startingWith);
        expect(overriddenParts[0].isIgnoreCase(), isFalse);
        expect(overriddenParts[1].isIgnoreCase(), isTrue);

        // The global case flag is off by default.
        final plainParts = (predicate.getCriterion() as CompositeCriterion)
            .getChildren()
            .cast<PartCriterion>()
            .map((child) => child.getPart())
            .toList();
        expect(plainParts[0].isIgnoreCase(), isFalse);
      },
    );

    test('global ignore case applies when no property matcher exists', () {
      final matcher = ExampleMatcher.matching().withIgnoreCase();
      final predicate = builder.build(
        Example.forValues({'name': 'Ada'}, matcher: matcher),
        users,
      );

      final part = (predicate.getCriterion() as PartCriterion).getPart();
      expect(part.isIgnoreCase(), isTrue);
    });

    test('any mode combines property predicates with OR', () {
      final predicate = builder.build(
        Example.forValues({
          'name': 'Ada',
          'age': 36,
        }, matcher: ExampleMatcher.matchingAny()),
        users,
      );

      final criterion = predicate.getCriterion() as CompositeCriterion;
      expect(criterion.isOr(), isTrue);
      expect(predicate.getValues(), ['Ada', 36]);
    });

    test('an empty probe yields an unrestricted predicate', () {
      final predicate = builder.build(Example.forValues({}), users);
      expect(predicate.hasCriterion(), isFalse);
      expect(predicate.getValues(), isEmpty);
    });

    test('an unknown property matcher is rejected', () {
      final matcher = ExampleMatcher.matching().withMatcher(
        'missing',
        ExamplePropertyMatcher.exact(),
      );

      expect(
        () => builder.build(
          Example.forValues({'name': 'Ada'}, matcher: matcher),
          users,
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });

  group('example predicate bridge', () {
    test('toQueryCriteria carries the example predicate', () {
      final criteria = builder
          .build(Example.forValues({'name': 'Ada', 'age': 36}), users)
          .toQueryCriteria(users, sort: Sort.by([SortOrder('name')]), limit: 5);

      expect(criteria.getType(), QueryType.select);
      expect(criteria.getPredicate(), isA<CompositeCriterion>());
      expect(criteria.getValues(), ['Ada', 36]);
      expect(criteria.getLimit(), 5);
      expect(criteria.getSort().toList().single.getProperty(), 'name');
    });

    test('a default predicate is unrestricted', () {
      const predicate = ExamplePredicate();
      expect(predicate.hasCriterion(), isFalse);

      final criteria = predicate.toQueryCriteria(users);
      expect(criteria.getPredicate(), isNull);
      expect(criteria.getValues(), isEmpty);
    });
  });
}
