---
title: Query by example, specifications and Querydsl
description: "Build predicates with Example, Specification and QueryDsl, and render them as QueryCriteria."
---

# Query by example, specifications and Querydsl

Derived method names are static. When the predicate is assembled at runtime from
user input or optional filters, use one of the dynamic query APIs:

| API | Entry point | Produces |
| --- | --- | --- |
| Query by Example | `Example.of(probe, matcher: ...)` | A probe-based predicate, executable by `findAllByExample` |
| Specification | `DefaultSpecification<T>....` | A composable `SpecificationPredicate` or `QueryCriteria` |
| Querydsl | `QueryDsl<T>(metadata)` | A `QueryCriteria` from typed fields and predicates |

All three ultimately describe the same thing: a `Criterion` tree plus ordered
bind values, which a [dialect](./dialects.md) renders.

## Query by Example

A probe is an entity instance whose non-null properties form the predicate:

```dart title="lib/user_search.dart"
final example = Example.of(
  User()
    ..email = 'ada@example.com'
    ..active = true,
  matcher: ExampleMatcher.matching().withIgnorePaths(['id']),
);

final matches = await users.findAllByExample(example);
```

`Example.of(probe, {matcher})` defaults to `ExampleMatcher.matching()`.
`Example.forValues({...})` builds an example from a property map instead of an
object, and `withMatcher` returns a copy with a different matcher.

### How the probe becomes a predicate

`ExamplePredicateBuilder().build(example, metadata)` walks the entity's mapped
columns in metadata order:

1. A column whose property is in `getIgnoredPaths()` is skipped.
2. A map probe contributes only the keys it contains; a typed probe is read
   through `EntityMetadata.readAttribute`.
3. A `null` value is skipped unless `isIncludeNullValues()` is set; when it is
   set, the column becomes an `IS NULL` condition.
4. A non-null value becomes a part. The operator depends on the value and the
   effective string matcher:

| Probe value | Effective matcher | Operator |
| --- | --- | --- |
| `String` | `default_` or `exact` | `equals` |
| `String` | `starting` | `startingWith` |
| `String` | `ending` | `endingWith` |
| `String` | `containing` | `containing` |
| Anything else | any | `equals` |

The parts combine with `AND` for `ExampleMatchMode.all` or `OR` for
`ExampleMatchMode.any`. A probe that selects no property yields an unrestricted
predicate. A property matcher for a non-column path throws
`IllegalArgumentException`, because only top-level columns are supported.

### `ExampleMatcher`

| Factory or method | Effect |
| --- | --- |
| `ExampleMatcher.matching()` | `AND` mode, exact strings, case-sensitive, nulls ignored, no ignored paths. |
| `ExampleMatcher.matchingAny()` | `OR` mode with the same defaults. |
| `withStringMatcher(ExampleStringMatcher)` | Global string strategy: `default_`, `exact`, `starting`, `ending`, `containing`. |
| `withIgnoreCase([bool])` | Case-insensitive comparison. |
| `withIgnoreNullValues()` | Null probe values are skipped (the default). |
| `withIncludeNullValues()` | Null probe values become `IS NULL`. |
| `withIgnorePaths([...])` | Property paths excluded from the probe. |
| `withMatcher(property, ExamplePropertyMatcher)` | Per-property override. |

`ExamplePropertyMatcher.exact`, `.startingWith`, `.endingWith` and
`.containing` each accept `ignoreCase`.

### Turning an example into criteria

`ExamplePredicate` exposes `getCriterion()`, `getValues()`, `hasCriterion()` and
`toQueryCriteria(metadata, {type, sort, limit, offset, distinct, namedValues})`.
Use it when you want to render the example yourself, for example on a dialect
without a repository executor.

## Specifications

`Specification<T>` composes predicates:

```dart
abstract interface class Specification<T> {
  Specification<T> and(Specification<T> other);
  Specification<T> or(Specification<T> other);
  Specification<T> not();
  SpecificationPredicate toPredicate(EntityMetadata<T> metadata);
  QueryCriteria toQueryCriteria(
    EntityMetadata<T> metadata, {
    QueryType type = QueryType.select,
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
    Map<String, Object?> namedValues = const {},
  });
}
```

`DefaultSpecification<T>` supplies leaf factories:

| Factory | Predicate |
| --- | --- |
| `equal(property, value)` / `notEqual` | Equality and inequality |
| `like`, `startingWith`, `endingWith`, `containing` | Pattern matching |
| `greaterThan`, `greaterThanOrEqual`, `lessThan`, `lessThanOrEqual` | Comparisons |
| `between(property, lower, upper)` | Inclusive range |
| `inSet`, `notInSet` | Set membership |
| `isNull`, `isNotNull` | Null checks |
| `isTrue`, `isFalse` | Boolean literals |
| `alwaysTrue`, `alwaysFalse` | Unrestricted or impossible |
| `fromPredicate`, `fromCriterion` | Wrap an existing predicate or criterion |

```dart title="lib/user_search.dart"
final spec = DefaultSpecification<User>.equal('active', true)
    .and(DefaultSpecification<User>.greaterThan('age', 18))
    .and(DefaultSpecification<User>.containing('name', 'Ada').not());

final metadata = EntityMetadataRegistry.instance.get<User>();
final predicate = spec.toPredicate(metadata);

final criteria = spec.toQueryCriteria(
  metadata,
  sort: Sort.by([SortOrder.asc('name')]),
  limit: 50,
);
```

Combine specs with `and`, `or` and `not`, or fold a list:

```dart
final combined = specs.reduce((left, right) => left.and(right));
```

`SpecificationPredicate` has `and`, `or` and `negate`, and converts to criteria
with `toQueryCriteria`. `matchAll()` and `matchNone()` are its neutral and
impossible values; `isMatchAll()` and `isMatchNone()` report which one it is.
Negation rewrites the criterion tree, swapping composite operators and
inverting leaves.

A specification produces a `QueryCriteria`; no repository method in
`jetleaf_data` consumes one directly. Pass the criteria to a dialect's
`renderQuery`, or to your own execution path.

## Querydsl

`QueryDsl<T>(metadata, {metadataRegistry, metadataResolver})` resolves property
paths against entity metadata and returns typed `Field<V>` handles:

```dart title="lib/user_search.dart"
final q = QueryDsl<User>(metadata);

final email = q.field<String>('email');
final age = q.field<int>('age');

final predicate = email.eq('ada@example.com').and(age.gte(18));
final criteria = q.select(predicate, sort: Sort.by([SortOrder.asc('name')]));
```

| `Field<V>` member | Operator |
| --- | --- |
| `eq`, `ne` | Equality and inequality |
| `inList`, `notIn` | Set membership |
| `like` | Pattern match |
| `between` | Inclusive range |
| `gt`, `gte`, `lt`, `lte` | Comparisons |
| `isNull`, `isNotNull`, `isTrue`, `isFalse` | Null and boolean checks |
| `ignoreCase()` | Case-insensitive copy |
| `getProperty()`, `getMetadata()` | The resolved path and its metadata |

`Predicate` supports `and`, `or`, `not`, `toCriterion()`, `getValues()` and
`isEmpty()`. `QueryDsl` exposes:

| Method | Result |
| --- | --- |
| `field<V>(property)` | A typed field handle |
| `select(predicate, {sort, limit, offset, distinct, lockMode})` | Select criteria |
| `count(predicate)` | Count criteria |
| `exists(predicate)` | Exists criteria with limit one |
| `all()` | An empty predicate matching every entity |

A path may cross relationships: `q.field<String>('profile.address.city')`
resolves each segment and throws `QueryDerivationException` if a segment is
unknown or a non-relationship is followed.

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```dart title="lib/user.dart"
@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', unique: true)
  String email = '';

  String? name;
  int? age;
  bool active = true;

  User();
}

@Repository()
abstract class UserRepository extends JetleafRepository<User, String> {}
```

```dart title="lib/user_search_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import './user.dart';

@Service()
class UserSearchService {
  UserSearchService(this._users, this._dialect);

  final UserRepository _users;
  final DatabaseDialect _dialect;

  Future<List<User>> byEmail(String email) {
    return _users.findAllByExample(
      Example.of(
        User()..email = email,
        matcher: ExampleMatcher.matching().withIgnorePaths(['id', 'active']),
      ),
    );
  }

  /// Specifications and Querydsl stop at [QueryCriteria]; this renders them.
  RenderedQuery activeAdults(String? name) {
    final metadata = EntityMetadataRegistry.instance.get<User>();
    var spec = DefaultSpecification<User>.equal('active', true)
        .and(DefaultSpecification<User>.greaterThanOrEqual('age', 18));
    if (name != null) {
      spec = spec.and(DefaultSpecification<User>.containing('name', name));
    }
    return _dialect.renderQuery(spec.toQueryCriteria(metadata));
  }

  RenderedQuery typed(String email) {
    final metadata = EntityMetadataRegistry.instance.get<User>();
    final q = QueryDsl<User>(metadata);
    final criteria = q.select(q.field<String>('email').eq(email));
    return _dialect.renderQuery(criteria);
  }
}
```

The example is executable through `findAllByExample`. The other two APIs produce
a `QueryCriteria`, which this service renders with the dialect; executing it is
your choice (a raw client call, a custom repository method, or a declared
query).

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/user_search_service.dart';

@JetleafApplicationStarter()
class SearchApplication implements CommandLineRunner {
  SearchApplication(this._search);

  final UserSearchService _search;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final users = await _search.activeAdults('Ada');
    print('matched ${users.length}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    SearchApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

The `DataConfig` that provides the `DatabaseClient`, `DatabaseDialect` and the
repository is the same one shown in [Data overview](./overview.md).

## Choosing one

- Use Query by Example when the caller fills an object from a form.
- Use Specification when filters combine with `and`/`or`/`not` in code.
- Use Querydsl when you want a typed field handle and property names checked at
  the call site.

All three stop at criteria or a predicate; execution is the same repository or
dialect path as any other query.

## Caveats

- Query by Example only inspects top-level mapped columns, not embedded paths
  or relationships.
- A typed probe's fields that hold non-null defaults (such as `active = true`)
  become predicates unless you ignore them.
- `Specification` has no built-in static `where`/`allOf`/`anyOf` helpers despite
  what some source comments show; use `and`/`or` and `reduce`.
- `QueryDsl.field<V>` does not check `V` against the column type at runtime.
- None of these APIs validates that a property exists until the field or
  predicate is built.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Example matches nothing | The probe has non-null defaults | Set only the fields you filter on, or ignore paths |
| Nulls are ignored unexpectedly | `withIgnoreNullValues` is the default | Use `withIncludeNullValues()` |
| Specification returns everything | An empty or `alwaysTrue` leaf | Check the composed predicate |
| `QueryDerivationException` from `field` | Unknown property or a path through a non-relationship | Fix the path |
| `IllegalArgumentException` from the example builder | A property matcher names a non-column | Use a top-level column |
| Criteria renders but returns nothing | Values are not bound in predicate order | Use the criteria's `getValues()` |
