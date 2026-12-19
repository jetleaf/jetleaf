---
title: Queries
description: Derive queries from method names, write JQL or native @Query statements, bind @Param values, and mark modifying queries.
---

# Queries

Jetleaf supports two ways to define queries on a repository:

1. **Derived queries** — the method name itself describes the predicate, ordering, and result limit.
2. **Declared queries** — annotate the method with `@Query`, written in JQL (Jetleaf Query Language) or native SQL/document syntax.

## How a method becomes a statement

When a repository method is invoked, the proxy hands its name and arguments to the query engine. The name is parsed into a query model: subject, predicate tree, ordering and limit. A `@Query` method skips parsing and uses the declared statement, in JQL or native form.

The [dialect](./dialects.md) renders the model into a statement with placeholders, the arguments are bound, the client executes it, and rows are mapped to the declared return type. Derived queries are resolved at build time, so a name that cannot be parsed is a build error rather than a runtime surprise.

## Derived queries

A derived query starts with a subject keyword, followed by the predicate and optional ordering or limiting clauses:

```dart title="lib/user_repository.dart"
Future<User?> findByEmail(String email) async => query();
Future<List<User>> findByLastNameAndFirstName(String lastName, String firstName) async => queryList();
Future<List<User>> findByAgeGreaterThanEqualAndActiveTrue(int minAge) async => queryList();
Future<List<User>> findTop3ByLastNameOrderByFirstNameAsc(String lastName) async => queryList();
Future<bool> existsByEmail(String email) async => query();
Future<int> countByActiveTrue() async => query();
Future<int> deleteByActiveFalse() async => query();
```

### Subjects

`find…`, `read…`, `get…`, `query…`, and `search…` select rows and map them to the declared return element type. `count…` returns a count, `exists…` returns a boolean, and `delete…`/`remove…` delete matching rows and return the affected count.

### Property expressions

A predicate part names a property and optionally an operator. Nested paths use camel case: `findByAddressCity` resolves through a `@ManyToOne` or `@OneToOne` `address` association to its `city` property.

| Operator | Meaning |
| --- | --- |
| `Is` / `Equals` | Equality (default when no operator is given). |
| `Not` / `IsNot` | Inequality. |
| `Like` / `NotLike` | SQL `LIKE` pattern. |
| `StartingWith` / `EndingWith` | Prefix or suffix match. |
| `Containing` / `NotContaining` | Substring containment. |
| `GreaterThan`, `GreaterThanEqual` | `>` and `>=`. |
| `LessThan`, `LessThanEqual` | `<` and `<=`. |
| `Before` / `After` | Temporal comparisons. |
| `Between` | Inclusive range (takes two arguments). |
| `In` / `NotIn` | Membership in a collection. |
| `True` / `False` | Boolean property equality. |
| `IsNull` / `IsNotNull` | Null checks. |
| `IgnoreCase` | Case-insensitive comparison (can be combined with text operators). |

### Combining and ordering

- `And` / `Or` combine parts. `And` binds tighter than `Or`.
- `OrderBy` takes property names followed by `Asc` or `Desc`, chained with `And` if needed.
- `TopN` / `FirstN` limit the result. `Top` without a number, or `First`, limits to one.
- `Distinct` after the subject deduplicates results.
- Derived queries that accept a `Pageable` can return `Page<T>`; pass the page request to add paging and sorting to the generated query.

### Parameter binding

Derived query parameters bind positionally to predicate parts in the order they appear in the method name. A `Between` operator consumes two consecutive arguments, and an `In` operator binds the whole iterable argument.

## JQL queries

JQL is a compact, portable query syntax for declared queries. It deliberately supports only entity mapping, conditions, ordering, and basic aggregates:

```dart title="lib/user_repository.dart"
@Query('SELECT u FROM User u WHERE u.lastName = :name ORDER BY u.firstName ASC')
Future<List<User>> findOrdered(@Param('name') String name) async => queryList();

@Query('SELECT COUNT(u) FROM User u WHERE u.active = :active')
Future<int> countActive(@Param('active') bool active) async => query();

@Query('DELETE FROM User u WHERE u.active = false')
@Modifying()
Future<int> purgeInactive() async => query();
```

In JQL:

- Entity names such as `User` are translated to their mapped table names.
- An alias bound to an entity (`u`) qualifies property references (`u.lastName`).
- Properties are translated to their quoted column names through entity metadata.
- Named parameters `:name` bind values supplied through `@Param('name')`.

JQL intentionally does not support joins or engine-specific functions. When a query needs those, write a native query.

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

Use the placeholder style supported by your dialect or let the binder normalize named parameters. Prefer named parameters over string interpolation in every query; never interpolate untrusted input into SQL text.

## Modifying queries

Annotate `INSERT`, `UPDATE`, and `DELETE` declared queries with `@Modifying()`:

```dart title="lib/user_repository.dart"
@Modifying(clearAutomatically: true)
@Query(
  'UPDATE User u SET u.active = :active WHERE u.email = :email',
)
Future<int> updateActive(
  @Param('active') bool active,
  @Param('email') String email,
) async => query();
```

- `clearAutomatically` clears cached or tracked state after the statement so subsequent reads see fresh values.
- The method's `int` return type receives the number of affected rows.
- Wrap modifying calls in [`@Transactional`](./transactions.md) when they belong to a larger unit of work.

## `@Param`

`@Param('name')` binds a method argument to a `:name` placeholder in a `@Query` statement. Each parameter in the declaration needs a matching placeholder and unique name. Parameters can be optional when the query uses them in a nullable-safe way.

## Projections

A native query can return a subset of columns instead of an entity. Return `Map<String, Object?>`, a Dart record, or a projection class whose fields match the selected columns.

Entity returns use the entity metadata and its type converters. Projections do not: the column names and Dart types must match what the query selects.

## Reading query results

- Return `T?` for a single optional result, `T` when missing rows should error, or `List<T>` / `Set<T>` for collections.
- Use `query()` for single values, `queryList()` for lists, and `queryIterable()` for lazy iterables where supported.
- Entity rows are mapped using `EntityRowMapper` and the entity's `TypeConverter`s.
- Return `Map<String, Object?>` or a Dart record/projection class when you need a subset of columns from a native query.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Method cannot be derived | A typo or an unsupported operator | Rename it or use `@Query` |
| Argument count mismatch | `Between` or `In` consumes a different number of arguments | Match the method signature to the grammar |
| Cast error when reading | The return type does not match the selected rows | Correct the return type |
| Injection risk | Input interpolated into SQL text | Bind it with `@Param` |
| Modifying query returns 0 | No transaction, or the filter matched nothing | Wrap it in `@Transactional` and check the predicate |
| Stale data after an update | Tracked state not cleared | `@Modifying(clearAutomatically: true)` |
| JQL join fails | JQL does not support joins | Write a native query |

For the entity side see [Entities](./entities.md), and for the transaction boundary around modifying queries see [Transactions](./transactions.md).
