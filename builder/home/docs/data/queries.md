---
title: Queries
description: Derive queries from method names, write JQL or native @Query statements, bind @Param values, and mark modifying queries.
---

# Queries

Jetleaf supports two ways to define queries on a repository:

1. **Derived queries** - the method name itself describes the predicate, ordering, and result limit.
2. **Declared queries** - annotate the method with `@Query`, written in JQL (Jetleaf Query Language) or native SQL/document syntax.

## How a method becomes a statement

When a repository method is invoked, the proxy hands its name and arguments to the query engine. The name is parsed into a query model: subject, predicate tree, ordering and limit. A `@Query` method skips parsing and uses the declared statement.

The [dialect](./dialects.md) renders the model into a statement with placeholders, the arguments are bound, the client executes it, and rows are mapped to the declared return type.

Parsing happens at runtime on first invocation and the result is cached. For
**generated declarative repositories**, `jl build` also validates derived names
and parameter counts against the entity (`JDR101` / `JDR102`). Hand-written
repositories and dynamic proxies are not validated at build time, so a name
that cannot be parsed throws `QueryDerivationException` when the method is
called.

## Derived queries

In a **declarative repository contract** you write only the signature; the generated implementation runs it:

```dart title="lib/user_repository.dart"
Future<User?> findByEmail(String email);
Future<List<User>> findByLastNameAndFirstName(String lastName, String firstName);
Future<List<User>> findByAgeGreaterThanEqualAndActiveTrue(int minAge);
Future<List<User>> findTop3ByLastNameOrderByFirstNameAsc(String lastName);
Future<bool> existsByEmail(String email);
Future<int> countByActiveTrue();
Future<int> deleteByActiveFalse();
```

In a **hand-written repository** the body is the typed entry point:

```dart title="lib/user_repository.dart"
Future<User?> findByEmail(String email) async => query();
Future<List<User>> findByLastNameAndFirstName(String lastName, String firstName) async => queryList();
Future<List<User>> findByAgeGreaterThanEqualAndActiveTrue(int minAge) async => queryList();
Future<List<User>> findTop3ByLastNameOrderByFirstNameAsc(String lastName) async => queryList();
Future<bool> existsByEmail(String email) async => (await query()) ?? false;
Future<int> countByActiveTrue() async => (await query()) ?? 0;
Future<int> deleteByActiveFalse() async => (await query()) ?? 0;
```

In a hand-written body `query<U>()` returns `Future<U?>`, so a non-nullable return type needs `??` or `!`. Generated methods do not: the executor enforces the declared cardinality.

### Subjects

`find…`, `read…`, `get…` and `query…` select rows and map them to the declared return element type. `count…` returns a count, `exists…` returns a boolean, and `delete…`/`remove…` delete matching rows and return the affected count.

`search…` is **not** a supported subject; `searchByEmail` throws `QueryDerivationException`.

### Property expressions

A predicate part names a property and optionally an operator. Nested paths use camel case: `findByAddressCity` resolves through a `@ManyToOne` or `@OneToOne` `address` association to its `city` property. Property matching is case-insensitive and ignores `_` and `-`.

| Operator | Meaning | Arguments |
| --- | --- | --- |
| `Is` / `Equals` | Equality (the default). | 1 |
| `Not` / `IsNot` | Inequality. | 1 |
| `Like` / `NotLike` | SQL `LIKE` pattern. | 1 |
| `StartingWith` / `EndingWith` | Prefix or suffix match (adds `%`). | 1 |
| `Containing` / `NotContaining` | Substring containment (adds `%`). | 1 |
| `GreaterThan`, `GreaterThanEqual` | `>` and `>=`. | 1 |
| `LessThan`, `LessThanEqual` | `<` and `<=`. | 1 |
| `Before` / `After` | Temporal comparisons. | 1 |
| `Between` | Inclusive range. | 2 |
| `In` / `NotIn` | Membership in an `Iterable`. | 1 |
| `True` / `False` | Boolean property equality. | 0 |
| `IsNull` / `IsNotNull` | Null checks. | 0 |

`IgnoreCase` is not an operator: it is a suffix flag on a segment, allowed only for the like-family operators and `equals`/`notEquals`, and it must come last.

### Combining and ordering

- `And` / `Or` combine parts; `And` binds tighter than `Or`.
- `OrderBy` takes property names followed by `Asc` or `Desc` (default `Asc`). It does **not** consume `And`: write `OrderByFirstNameAscLastNameDesc`, not `OrderByFirstNameAscAndLastNameDesc`.
- `TopN` / `FirstN` limit the result. `Top` without a number, or `First`, limits to one.
- `Distinct` after the subject deduplicates results.
- A method that accepts a `Pageable` can return `Page<T>`; the page request adds paging and sorting.

Sort precedence is `Pageable.sort`, then an explicit `Sort` argument, then `OrderBy`.

### Parameter binding

Derived query parameters bind positionally to predicate parts in the order they appear in the method name. `Between` consumes two consecutive arguments, and `In` binds one iterable argument (a non-iterable throws `QueryDerivationException`).

## JQL queries

JQL is a compact query syntax for declared queries. It is a regex-based rewrite into SQL, not a parsed language, and it only works with a SQL dialect:

```dart title="lib/user_repository.dart"
@Query('SELECT u FROM User u WHERE u.lastName = :name ORDER BY u.firstName ASC')
Future<List<User>> findOrdered(@Param('name') String name) async => queryList();

@Query('SELECT * FROM users WHERE is_active = :active')
Future<List<User>> findActive(@Param('active') bool active) async => queryList();

@Query('DELETE FROM User u WHERE u.active = false')
@Modifying()
Future<int> purgeInactive() async => (await query()) ?? 0;
```

In JQL:

- Entity names such as `User` are translated to their mapped table names.
- An alias bound to an entity (`u`) qualifies property references (`u.lastName`).
- Properties are translated to their quoted column names through entity metadata.
- Named parameters `:name` bind values supplied through `@Param('name')`.

JQL does not model joins, functions or aggregates. `SELECT COUNT(u) ...` is translated incorrectly, because the alias in the projection is expanded to the full column list. Use a native query for aggregates, joins and engine-specific functions.

## Native queries

Set `nativeQuery: true` to send the statement to the engine with parameters bound:

```dart title="lib/user_repository.dart"
@Query(
  'SELECT * FROM users WHERE email_address = :email',
  nativeQuery: true,
)
Future<User?> findByEmailNative(@Param('email') String email) async => query();

@Query(
  'SELECT u.* FROM users u JOIN orders o ON o.user_id = u.id WHERE o.status = :status',
  nativeQuery: true,
)
Future<List<User>> findByOrderStatus(@Param('status') String status) async => queryList();
```

Only `:name` placeholders are bound. The binder rewrites them to `?` or `$n` for the dialect. If you write `?` or `$1` yourself, no placeholder is expanded and the bound values are never sent to the client, so the statement executes without parameters.

Prefer named parameters over string interpolation in every query; never interpolate untrusted input into SQL text.

## Modifying queries

`@Modifying()` classifies a declared query as a mutation:

```dart title="lib/user_repository.dart"
@Modifying()
@Query(
  'UPDATE User u SET u.active = :active WHERE u.email = :email',
)
Future<int> updateActive(
  @Param('active') bool active,
  @Param('email') String email,
) async => (await query()) ?? 0;
```

- `@Modifying` is optional for statements that begin with `INSERT`, `UPDATE`, `DELETE` or `MERGE`; the query engine classifies those as modifying itself. Use it for other mutation forms and for intent.
- `clearAutomatically` is accepted but has no effect: nothing in the execution path reads it, and there is no persistence context to clear.
- The method's `int` return type receives the number of affected rows.
- Wrap modifying calls in [`@Transactional`](./transactions.md) when they belong to a larger unit of work.

## `@Param`

`@Param('name')` binds a method argument to a `:name` placeholder. It is optional: without it, the Dart parameter name is used. Duplicate names overwrite each other in the binding map, and extra named bindings that the query does not use are ignored. Missing arguments bind as `null`.

## Projections

Generated declarative repositories can return a projection instead of the
entity:

- **DTO projection**: a class with a constructor whose parameter names match
  entity properties.
- **Interface projection**: an interface with getters matching entity
  properties. The generator emits a wrapper implementation.

```dart
class UserSummary {
  final String? email;
  final String? name;
  const UserSummary(this.email, this.name);
}

abstract interface class UserView {
  String? get email;
  String? get name;
}

Future<UserSummary> getByAge(int age);
Future<List<UserSummary>> findByAgeLessThan(int age);
Future<UserView> getById(int id);
Future<Page<UserView>> findByAgeIsNotNull(Pageable pageable);
```

Hand-written `@Repository` classes and the dynamic proxy still map every
declared-query return to an entity, except count, exists, scalar (first column)
and void. See [Repositories](./repositories.md#projections) for details.

## Reading query results

For generated declarative repositories:

- A nullable single result returns `null` when no row matches.
- A **required** single result (`Future<T>`) throws
  `EmptyResultDataAccessException` when no row matches.
- More than one row for a single result throws
  `IncorrectResultSizeDataAccessException`.
- Collection methods return the declared collection (`List`, `Set`,
  `Iterable`).
- `Page` and `Slice` results are strongly typed; `Page` also runs a count query.
- `Stream<T>` methods execute the query as a collection and yield the rows as a
  client-side stream.
- `scalar` return types run a count query. `void` return types run a **delete**
  query even for a `find…` subject, so avoid declaring `Future<void>` for a
  select.
- `@Query` methods declared to return `Page` or `Slice` throw
  `UnsupportedOperationException`.
- `queryIterable()` is eager, not lazy.

The dynamic proxy keeps the older behavior: a single result returns `null`
regardless of nullability, and a page defaults to page 0, size 20 when no
`Pageable` is passed.

Entity rows are mapped using `EntityRowMapper` and the entity's
`TypeConverter`s.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Method cannot be derived | A typo, an unsupported subject or operator | Rename it or use `@Query` |
| Argument count mismatch | `Between` or `In` consumes a different number of arguments | Match the method signature to the grammar |
| Cast error when reading | The return type does not match the selected rows, or a projection was requested | Return the entity or a scalar type |
| Injection risk | Input interpolated into SQL text | Bind it with `@Param` |
| Modifying query returns 0 | The predicate matched nothing, or the statement affected no rows | Check the predicate and data |
| Native query runs without parameters | `?`/`$1` placeholders were written directly | Use `:name` placeholders |
| JQL join or count fails | JQL does not model joins or aggregates | Write a native query |

For the entity side see [Entities](./entities.md), and for the transaction boundary around modifying queries see [Transactions](./transactions.md).
