---
title: Queries
description: "Derive queries from method names, write JQL or native @Query statements, bind @Param values and mark mutations."
---

# Queries

Jetleaf defines a repository query in one of three ways:

1. **Derived queries** - the method name describes the predicate, ordering and
   result limit.
2. **Declared queries** - annotate the method with `@Query`, written in JQL
   (Jetleaf Query Language) or native SQL or document syntax.
3. **Named queries** - declare the statement once on the entity with
   `@NamedQuery` and reference it by name.

## How a method becomes a statement

When a repository method is invoked, the proxy hands its name and arguments to
the query engine. The name is parsed into a query model: subject, predicate
tree, ordering and limit. A `@Query` method skips parsing and uses the declared
statement.

The [dialect](./dialects.md) renders the model into a statement with
placeholders, the arguments are bound, the client executes it, and rows are
mapped to the declared return type.

Parsing happens at runtime on first invocation and the result is cached. For
**generated declarative repositories**, `jl build` also validates derived names
and parameter counts against the entity (`JDR101` / `JDR102`). Hand-written
repositories and dynamic proxies are not validated at build time, so a name
that cannot be parsed throws `QueryDerivationException` when the method is
called.

## Derived queries

In a **declarative repository contract** you write only the signature; the
generated implementation runs it:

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
Future<bool> existsByEmail(String email) async => (await query()) ?? false;
Future<int> countByActiveTrue() async => (await query()) ?? 0;
Future<int> deleteByActiveFalse() async => (await query()) ?? 0;
```

In a hand-written body `query<U>()` returns `Future<U?>`, so a non-nullable
return type needs `??` or `!`. Generated methods do not: the executor enforces
the declared cardinality.

### Subjects

| Subject | Result |
| --- | --- |
| `find…`, `read…`, `get…`, `query…` | Entities |
| `count…` | A number |
| `exists…` | A boolean |
| `delete…`, `remove…` | An affected-row count |

`search…` is not a subject; `searchByEmail` throws `QueryDerivationException`.

### Operators

A predicate part names a property and optionally an operator. Nested paths use
camel case: `findByAddressCity` resolves through a to-one `address`
association to its `city` property. Property matching is case-insensitive and
ignores `_` and `-`.

| Operator | Meaning | Arguments |
| --- | --- | --- |
| `Is` / `Equals` | Equality (the default). | 1 |
| `Not` / `IsNot` | Inequality. | 1 |
| `Like` / `NotLike` | `LIKE` pattern; no wildcards are added. | 1 |
| `StartingWith` / `EndingWith` | Prefix or suffix match (adds `%`). | 1 |
| `Containing` / `NotContaining` | Substring containment (adds `%`). | 1 |
| `Matches` | Regular-expression or engine pattern match. | 1 |
| `GreaterThan`, `GreaterThanEqual` | `>` and `>=`. | 1 |
| `LessThan`, `LessThanEqual` | `<` and `<=`. | 1 |
| `Before` / `After` | Temporal comparisons. | 1 |
| `Between` | Inclusive range. | 2 |
| `In` / `NotIn` | Membership in an `Iterable`. | 1 |
| `True` / `False` | Boolean property equality. | 0 |
| `IsNull` / `IsNotNull` | Null checks. | 0 |
| `IsEmpty` / `IsNotEmpty` | Collection emptiness. | 0 |
| `Exists` / `NotExists` | Association existence. | 0 |
| `Near` / `Within` | Geospatial predicates. | 1 |

Not every operator renders on every engine. The SQL renderer rejects
`IsEmpty`, `IsNotEmpty`, `Exists` and `NotExists` with `QueryDerivationException`
instead of emitting a wrong condition, because they need predicate subqueries it
does not generate. `Matches` needs a `REGEXP` function and is rejected on SQLite.
`Near` expects a `GeoCircle` and `Within` a `Geometry` or `GeoBox`; both render
engine-specific spatial functions (see [Geospatial support](./geospatial.md)).
Document stores render what their engine can express.

`IgnoreCase` is a suffix flag on a segment, allowed only for the like-family
operators and equality, and it must come last. `AllIgnoreCase` applies
case-insensitive matching to the whole predicate.

### Combining and ordering

- `And` / `Or` combine parts; `And` binds tighter than `Or`.
- `OrderBy` takes property names followed by `Asc` or `Desc` (default `Asc`). It
  does not consume `And`: write `OrderByFirstNameAscLastNameDesc`, not
  `OrderByFirstNameAscAndLastNameDesc`.
- `TopN` / `FirstN` limit the result. `Top` without a number, or `First`,
  limits to one.
- `Distinct` after the subject deduplicates results.
- A method that accepts a `Pageable` can return `Page<T>`; the page request adds
  paging and sorting.

Sort precedence is `Pageable.sort`, then an explicit `Sort` argument, then
`OrderBy`.

### Parameter binding

Derived query parameters bind positionally to predicate parts in the order they
appear in the method name. `Between` consumes two consecutive arguments, and
`In` binds one iterable argument (a non-iterable throws
`QueryDerivationException`).

## JQL queries

JQL is Jetleaf's SQL-like query language for declared statements. It is parsed
by `JqlTokenizer`, `JqlParser` and `JqlTranslator` in
`package:jetleaf_data/query.dart`, then translated to engine-specific output
through entity metadata.

```dart title="lib/user_repository.dart"
@Query('SELECT u FROM User u WHERE u.lastName = :name ORDER BY u.firstName ASC')
Future<List<User>> findOrdered(@Param('name') String name);

@Query('SELECT u FROM User u WHERE u.age BETWEEN :min AND :max')
Future<List<User>> findInAgeRange(@Param('min') int min, @Param('max') int max);

@Query('UPDATE User u SET u.active = :active WHERE u.email = :email')
@Modifying()
Future<int> updateActive(@Param('active') bool active, @Param('email') String email);

@Query('DELETE FROM User u WHERE u.active = false')
@Modifying()
Future<int> purgeInactive();
```

The supported grammar:

```text
statement    := select | update | delete
select       := SELECT [DISTINCT] projection FROM entity [alias]
                [WHERE expression] [ORDER BY order (',' order)*]
                [LIMIT number] [OFFSET number]
update       := UPDATE entity [alias] SET assignment (',' assignment)*
                [WHERE expression]
delete       := DELETE [FROM] entity [alias] [WHERE expression]
projection   := '*' | identifier
assignment   := path '=' value
order        := path [ASC | DESC]

expression   := orExpression
orExpression := andExpression (OR andExpression)*
andExpression:= notExpression (AND notExpression)*
notExpression:= NOT notExpression | primary
primary      := '(' expression ')' | predicate
predicate    := path comparison
comparison   := '=' value | '<>' value | '!=' value | '>' value
              | '>=' value | '<' value | '<=' value
              | [NOT] BETWEEN value AND value
              | [NOT] IN ('(' value (',' value)* ')' | value)
              | [NOT] LIKE value
              | IS [NOT] NULL
value        := parameter | string | number | TRUE | FALSE | NULL
parameter    := ':' identifier
```

What JQL does:

- Entity names such as `User` become their mapped table names.
- An alias bound to an entity (`u`) qualifies property references
  (`u.lastName`).
- Properties become quoted column names through entity metadata.
- Named parameters `:name` bind values supplied through `@Param('name')`.

What JQL does not support: joins, subqueries, function calls, grouping and
unions. The parser rejects them with a `QueryDerivationException` that names
the construct; it never falls back to a partial interpretation. Aggregates such
as `COUNT(...)` are function calls, so write a native query for them.

## Native queries

Set `nativeQuery: true` to send the statement to the engine with parameters
bound:

```dart title="lib/user_repository.dart"
@Query(
  'SELECT * FROM users WHERE email_address = :email',
  nativeQuery: true,
)
Future<User?> findByEmailNative(@Param('email') String email);

@Query(
  'SELECT u.* FROM users u JOIN orders o ON o.user_id = u.id WHERE o.status = :status',
  nativeQuery: true,
)
Future<List<User>> findByOrderStatus(@Param('status') String status);
```

Only `:name` placeholders are bound. The binder rewrites them to `?` or `$n`
for the dialect. If you write `?` or `$1` yourself, no placeholder is expanded
and the bound values are never sent to the client, so the statement executes
without parameters.

Prefer named parameters over string interpolation in every query; never
interpolate untrusted input into SQL text.

### Declared queries on a document store

On a document engine, JQL is translated to a filter, and a native `@Query` is a
JSON document. It can be:

- a plain filter: `{ "email_address": :email }`
- an envelope with `filter`, `sort`, `limit` and `skip`
- for a modifying query, `filter` plus `update`

```dart title="lib/article_repository.dart"
@Query('{ "filter": { "slug": :slug }, "limit": 1 }', nativeQuery: true)
Future<Article?> findBySlugJson(@Param('slug') String slug);
```

The JSON must be valid and bound values must be JSON-encodable.

## Named queries

Declare a query on the entity:

```dart title="lib/user.dart"
@Entity()
@NamedQueries([
  NamedQuery(name: 'User.findByEmail', query: 'SELECT u FROM User u WHERE u.email = :email'),
])
class User {
  @Id()
  @GeneratedValue()
  int? id;

  String email = '';

  User();
}
```

A repository method resolves `<EntityName>.<methodName>` first, then the bare
method name, and runs the named query as a declared query (its text is parsed
as JQL).

## `@Param`

`@Param('name')` binds a method argument to a `:name` placeholder. It is
optional: without it, the Dart parameter name is used. Duplicate names overwrite
each other in the binding map, and extra named bindings that the query does not
use are ignored. Missing arguments bind as `null`.

## Modifying queries

`@Modifying()` classifies a declared query as a mutation:

```dart title="lib/user_repository.dart"
@Modifying(flushAutomatically: true, clearAutomatically: true)
@Query('UPDATE User u SET u.active = :active WHERE u.email = :email')
Future<int> updateActive(@Param('active') bool active, @Param('email') String email);
```

- `@Modifying` is optional for statements that begin with `INSERT`, `UPDATE`,
  `DELETE` or `MERGE`; the query engine classifies those as modifying itself.
  Use it for other mutation forms and for intent.
- `flushAutomatically` flushes pending persistence-context changes before the
  statement runs (`false` by default).
- `clearAutomatically` clears the persistence context afterwards
  (`false` by default), so later reads reload from the database.
- The method's `int` return type receives the number of affected rows.
- Wrap modifying calls in [`@Transactional`](./transactions.md) when they belong
  to a larger unit of work.

## Advanced annotations

| Annotation | Effect |
| --- | --- |
| `@Lock(LockModeType.read)` or `LockModeType.write` | Adds a row lock (`FOR UPDATE` / `FOR SHARE` on relational engines). |
| `@EntityGraph(attributePaths: [...])` | Contributes fetch paths to the query. |
| `@QueryHint(name:, value:)` / `@QueryHints([...])` | Recognized during method lookup. No statement option is derived from them yet. |
| `@Procedure(procedureName: ...)` | Dispatches a stored-procedure call on relational dialects. It throws `UnsupportedOperationException` on document dialects and cannot return `Page` or `Slice`. |
| `@Query(countQuery: '...')` | Supplies the count statement for a paged `@Query`. |

## Result shapes

For generated declarative repositories:

| Declared | Behavior |
| --- | --- |
| `Future<User?>` | Nullable single: `null` when no row matches. |
| `Future<User>` | Required single: throws `EmptyResultDataAccessException` when no row matches, `IncorrectResultSizeDataAccessException` for more than one. |
| `Future<List<User>>`, `Set`, `Iterable` | Collection results. |
| `Future<Page<User>>`, `Future<Slice<User>>` | Paged results; `Page` also runs a count query. |
| `Future<int>` | Count, delete count or affected rows. |
| `Future<bool>` | Existence probe. |
| `Future<void>` | Runs the statement and discards the result. A select still selects; use `@Modifying` for mutations. |
| `Stream<User>` | A cursor-backed stream (see below). |
| Scalar type | First column of the first row. |

`@Query` methods declared to return `Page` or `Slice` throw
`UnsupportedOperationException`. The dynamic proxy keeps older behavior: a
single result returns `null` regardless of nullability, and a page defaults to
page 0, size 20 when no `Pageable` is passed.

### Streaming

`Stream<T>` repository methods open a `QueryCursor` through
`DatabaseClient.openCursor`, map rows as they arrive, and close the cursor when
the stream completes, fails or is cancelled. A driver without a native cursor
still works: `openCursor` materializes the result and the cursor walks it, so
memory use is that of the full result set. To-many collection hydration is
skipped while streaming because it needs every owner first.

Entity rows are mapped with `EntityRowMapper` and the entity's `TypeConverter`s.

## A complete application

```dart title="lib/article.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'articles')
class Article {
  @Id()
  @GeneratedValue()
  int? id;

  @Column(name: 'slug', unique: true)
  String slug = '';

  @Column(name: 'title')
  String title = '';

  @Column(name: 'published')
  bool published = false;

  Article();
}

@Repository()
abstract class ArticleRepository extends JetleafRepository<Article, int> {
  Future<Article?> findBySlug(String slug);

  Future<List<Article>> findByTitleContainingOrderByTitleAsc(String text);

  Future<int> countByPublishedTrue();

  @Query('SELECT a FROM Article a WHERE a.published = true')
  Future<List<Article>> findPublishedJql();

  @Query('SELECT * FROM articles WHERE slug = :slug', nativeQuery: true)
  Future<Article?> findNativeBySlug(@Param('slug') String slug);

  @Modifying(flushAutomatically: true, clearAutomatically: true)
  @Query('UPDATE Article a SET a.published = :published WHERE a.slug = :slug')
  Future<int> setPublished(
    @Param('published') bool published,
    @Param('slug') String slug,
  );
}
```

```dart title="lib/article_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import './article.dart';

@Service()
class ArticleService {
  ArticleService(this._articles);

  final ArticleRepository _articles;

  Future<Article> publish(String slug) async {
    final affected = await _articles.setPublished(true, slug);
    if (affected == 0) {
      throw IllegalStateException('no article with slug $slug');
    }
    return (await _articles.findBySlug(slug))!;
  }

  Future<List<Article>> search(String text) =>
      _articles.findByTitleContainingOrderByTitleAsc(text);
}
```

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

@Configuration()
class DataConfig {
  @Pod()
  DatabaseDialect databaseDialect() => const SqliteDialect();

  @Pod()
  DatabaseClient databaseClient() => SqliteDatabaseClient.open(
        SqliteConnectionConfig.file('.jetleaf/app.sqlite'),
      );
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/article_service.dart';
import 'package:my_app/data_config.dart';

@JetleafApplicationStarter()
class ArticleApplication implements CommandLineRunner {
  ArticleApplication(this._articles);

  final ArticleService _articles;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final matches = await _articles.search('Dart');
    print('matches: ${matches.length}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    ArticleApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

The repository and service snippets above are building blocks; this section
wires them into an application that boots, injects and runs.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Method cannot be derived | A typo, an unsupported subject or operator | Rename it or use `@Query` |
| Argument count mismatch | `Between` or `In` consumes a different number of arguments | Match the signature to the grammar |
| Cast error when reading | The return type does not match the rows, or a projection was requested | Return the entity, a scalar, or a projection type |
| Injection risk | Input interpolated into query text | Bind it with `@Param` |
| Modifying query returns 0 | The predicate matched nothing | Check the predicate and data |
| Native query runs without parameters | `?`/`$1` placeholders were written directly | Use `:name` placeholders |
| JQL fails on a join or count | JQL does not model joins, functions or aggregates | Write a native query |

For the entity side see [Entities](./entities.md); for the transaction boundary
around modifying queries see [Transactions](./transactions.md).
