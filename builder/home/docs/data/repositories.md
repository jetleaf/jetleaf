---
title: Repositories
description: "Define repository contracts or hand-written classes, and use derived queries, projections, paging and streaming."
---

# Repositories

A repository is the entry point to an entity's persistence operations. You
declare what you need, and Jetleaf turns it into working data access.

There are two ways to declare a repository:

1. **Declarative contract** (recommended): write an interface or abstract class
   with method signatures only. `jl build` generates the implementation.
2. **Hand-written class**: extend a repository contract and call `query()` /
   `queryList()` in each method body.

Both forms end up in the same runtime: the repository executor parses the
method (or reads `@Query`), binds the arguments, renders a statement through the
dialect and maps the rows back to entities.

## Two ways to define a repository

### 1. Declarative contract

```dart title="lib/user_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, int> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByActiveTrueOrderByNameAsc();
  Future<int> countByActiveTrue();
}
```

Nothing else is required. Run `jl build`, then inject the repository by its
contract type:

```dart title="lib/user_service.dart"
@Service()
class UserService {
  UserService(this._users);

  final UserRepository _users;

  Future<User?> loadByEmail(String email) => _users.findByEmail(email);
}
```

The generated class is registered as one pod named `userRepository`. It is
injectable as `UserRepository` (and as `JetleafRepository<User, int>`).

### 2. Hand-written class

```dart title="lib/user_repository.dart"
@Repository('userRepository')
class UserRepository extends JetleafRepository<User, int> {
  Future<User?> findByEmail(String email) async => query();

  Future<List<User>> findByActiveTrueOrderByNameAsc() async => queryList();

  Future<int> countByActiveTrue() async => (await query()) ?? 0;
}
```

The body is the typed entry point, not where the query is written. The
repository interceptor records the invoked method and its arguments, and the
executor derives or reads the query from that metadata. Use this form when a
method needs Dart logic around the call.

## The repository hierarchy

| Contract | Adds |
| --- | --- |
| `Repository<T, ID>` | Root contract: `query()`, `queryIterable()`, `queryList()`, `querySet()`, `createPage()` and type accessors. |
| `CrudRepository<T, ID>` | `findById`, `findByProperty`, `existsById`, `findAll`, `findAllById`, `getCount`/`count`, `save`, `saveAll`, `deleteById`, `delete`, `deleteAllById`, `deleteAllByEntities`, `deleteAll`. |
| `ListCrudRepository<T, ID>` | CRUD with `List`-returning bulk operations. |
| `PagingAndSortRepository<T, ID>` | `findAllSorted(Sort)` and `findPage(Pageable)`. |
| `ListPagingAndSortRepository<T, ID>` | List-returning paging and sorting variants. |
| `JetleafRepository<T, ID>` | Combines list CRUD and paging with `flush`, `saveAndFlush`, `saveAllAndFlush` and `deleteAllInBatch`. |

Most application repositories extend `JetleafRepository<T, ID>`.

## Declarative contracts in detail

A contract must extend `Repository<T, ID>` directly or through another
interface. The entity type `T` and identifier type `ID` must be concrete and
consistent across every inherited root.

### Interface form

```dart title="lib/account_repository.dart"
@Repository('accountRepository')
abstract interface class AccountRepository extends JetleafRepository<Account, String> {
  Future<Account?> findByEmail(String email);
}
```

Use this when the repository has no state and no default method bodies.

### Abstract class form

```dart title="lib/account_repository.dart"
@Repository('accountRepository')
abstract class AccountRepository extends JetleafRepository<Account, String> {
  AccountRepository(this.settings);

  final RepositorySettings settings;

  Future<Account?> findByEmail(String email);

  /// Concrete default method: inherited by the generated implementation.
  Future<List<Account>> findActiveAccounts() => findAll();
}
```

Use this when you need constructor dependencies or shared helper methods.

### What gets generated

`jl build` writes a concrete implementation to:

```text
lib/_jetleaf/proxies/data/<source-file>_<class-name>.proxy.dart
```

and records it in `.jetleaf/proxy/repository_manifest.json`. The generated
class:

- extends `JetleafRepository<Entity, Id>` (or the abstract contract),
- implements the contract,
- is `Interceptable` so method interception is attached,
- delegates query methods to the executor,
- delegates fragment methods to their implementations,
- constructs projections,
- validates a descriptor version at first use.

Generated files are build output. Do not edit them; change the contract and
rebuild.

### Using the repository

```dart
final users = await context.get(Class<UserRepository>());
final ada = await users.findByEmail('ada@example.com');
```

## Result shapes

The declared return type decides how the executor shapes the result.

| Declared | Behavior |
| --- | --- |
| `Future<User?>` | Nullable single: `null` when no row matches. |
| `Future<User>` | Required single: throws `EmptyResultDataAccessException` when no row matches, `IncorrectResultSizeDataAccessException` for more than one. |
| `Future<List<User>>`, `Future<Set<User>>`, `Future<Iterable<User>>` | Collection results. |
| `Future<Page<User>>`, `Future<Slice<User>>` | Paged results; `Page` also runs a count query. |
| `Future<int>` | Count, delete count or modifying-query affected rows. |
| `Future<bool>` | Existence probe. |
| `Future<void>` | Runs the statement and returns nothing. |
| `Stream<User>` | A cursor-backed stream that closes on completion, failure or cancellation. |

```dart title="lib/user_repository.dart"
Future<User?> findByEmail(String email);   // nullable
Future<User> getByEmail(String email);     // required
Future<List<User>> findByActiveTrue();     // list
Future<Set<User>> findDistinctByActiveTrue();
Future<Page<User>> findByActiveTrue(Pageable pageable);
Future<Slice<User>> findByAgeGreaterThan(int age, Pageable pageable);
Stream<User> findByNameIsNotNull();
```

Streaming is cursor-backed: the executor opens a `QueryCursor` through
`DatabaseClient.openCursor`, maps rows as they arrive, and closes the cursor when
the stream completes, fails or is cancelled. A driver without a native cursor
still works, but it materializes the result set before the cursor walks it.
To-many collection hydration is skipped while streaming.

## Derived queries

Any method that is not CRUD, not a fragment and has no `@Query` is derived from
its name.

| Prefix | Meaning |
| --- | --- |
| `find…`, `read…`, `get…`, `query…` | Select rows. |
| `count…` | Return a count. |
| `exists…` | Return a boolean. |
| `delete…`, `remove…` | Delete matching rows and return the count. |

Properties, operators, `And`/`Or`, `OrderBy`, `Top`/`First`, `Distinct` and
`IgnoreCase` are parsed from the rest of the name. See [Queries](./queries.md)
for the complete grammar.

```dart
Future<User?> findByEmail(String email);
Future<List<User>> findByLastNameAndActiveTrue(String lastName);
Future<List<User>> findTop5ByOrderByCreatedAtDesc();
Future<List<User>> findByAgeGreaterThanEqual(int age);
Future<List<User>> findByEmailIn(Set<String> emails);
Future<List<User>> findByAddressCity(String city); // nested relationship
```

### Build-time validation

Declarative repositories are validated by `jl build`. The generator reuses the
same `PartTree` parser as the runtime, so an unknown property or a wrong
parameter count fails the build with `JDR101` / `JDR102` instead of failing on
the first call.

Hand-written `@Repository` classes still derive at runtime, so a bad method
name there throws `QueryDerivationException` when called.

## Declared queries

When a name is not expressive enough, write the query.

```dart title="lib/user_repository.dart"
@Query('SELECT * FROM users WHERE email_address = :email', nativeQuery: true)
Future<User?> findByEmailNative(@Param('email') String email);

@Query('SELECT u FROM User u WHERE u.email = :email')
Future<List<User>> findByEmailJql(@Param('email') String email);

@Modifying(clearAutomatically: true)
@Query('UPDATE users SET active = :active WHERE id = :id', nativeQuery: true)
Future<int> setActive(@Param('id') int id, @Param('active') bool active);

@Modifying()
@Query('DELETE FROM users WHERE active = :active', nativeQuery: true)
Future<void> deleteInactive(@Param('active') bool active);
```

- `nativeQuery: true` sends the statement to the driver as written.
- Otherwise the statement is JQL: entity names become tables and
  `alias.property` becomes a quoted column.
- `@Param('name')` binds a Dart parameter to `:name`.
- `@Modifying` marks `UPDATE`/`DELETE`/`INSERT`; the result may be the affected
  count or `void`.

## Projections

Sometimes a query should return a shape, not the whole entity.

### DTO projection

```dart title="lib/user_summary.dart"
class UserSummary {
  final String? email;
  final String? name;

  const UserSummary(this.email, this.name);
}
```

```dart
Future<UserSummary> getByAge(int age);
Future<List<UserSummary>> findByAgeLessThan(int age);
```

The generated method queries the entity and calls
`UserSummary(entity.email, entity.name)`. Constructor parameter names must
match entity properties; named parameters are supported.

### Interface projection

```dart title="lib/user_view.dart"
abstract interface class UserView {
  String? get email;
  String? get name;
}
```

```dart
Future<UserView> getById(int id);
Future<Page<UserView>> findByAgeIsNotNull(Pageable pageable);
```

The generator emits a wrapper implementing the interface and forwarding each
getter to the entity. Only getters are allowed.

## Fragments

A fragment lets a repository inherit behavior implemented elsewhere.

```dart title="lib/user_search_fragment.dart"
import 'user.dart';

abstract interface class UserSearchFragment {
  Future<List<User>> searchByDomain(String domain);
}

@Component()
class UserSearchFragmentImpl implements UserSearchFragment {
  @override
  Future<List<User>> searchByDomain(String domain) async => [];
}
```

```dart title="lib/user_repository.dart"
@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, int> implements UserSearchFragment {
  Future<User?> findByEmail(String email);
}
```

Conventions:

- the interface is `<Name>Fragment`,
- the implementation is `<Name>FragmentImpl`,
- both live in the same library,
- the implementation is a pod (for example `@Component()`).

The generated repository receives the implementation through its constructor
and delegates the fragment methods. Fragment methods take precedence over a
derived query with the same name.

## Constructor dependencies and pod semantics

An extendable abstract contract may declare constructor dependencies. They are
forwarded to the generated implementation and resolved as pods:

```dart
@Repository('accountRepository')
abstract class AccountRepository extends JetleafRepository<Account, String> {
  AccountRepository(this.settings);

  final RepositorySettings settings;

  Future<Account?> findByEmail(String email);
}

@Configuration()
class DataConfig {
  @Pod()
  RepositorySettings repositorySettings() => const RepositorySettings('runtime');
}
```

Pod annotations on the contract are copied to the generated definition:

```dart
@Repository('accountRepository')
@Scope('prototype')   // a new instance per lookup
@Primary()           // wins when several candidates exist
abstract class AccountRepository extends JetleafRepository<Account, String> {
  // ...
}
```

`@Profile` is read from the contract as well, but conditional pod registration
in AOT builds is still limited; see [Build extensions](../tooling/build-extensions.md)
for the current state.

## Paging and sorting

```dart title="lib/user_service.dart"
final page = await users.findPage(PageRequest(0, 20, Sort.by([SortOrder.desc('createdAt')])));

print(page.getContent());
print(page.getTotalElements());
print(page.getTotalPages());
print(page.getNumber());
print(page.getSize());
```

`PageRequest.of(0, 20, SortDirection.DESC, ['createdAt'])` is shorthand.
`Pageable.unpaged()` requests all rows. A `Pageable` or `Sort` argument on a
derived method is consumed as request metadata rather than bound as a value.

Keep `size` bounded; it is passed to the database.

## CRUD operations

| Method | Behavior |
| --- | --- |
| `findById(id)` | Returns the entity or `null`. |
| `findByProperty(property, [ignoreCase, value])` | Finds one entity by a property. |
| `existsById(id)` | Whether a row with the id exists. |
| `findAll()` / `findAllById(ids)` | All entities or those matching ids. |
| `count()` / `getCount()` | Number of entities. |
| `save(entity)` | Insert when the id is unset, update when set. |
| `saveAll(entities)` | Saves each entity. |
| `delete(entity)` / `deleteById(id)` | Deletes one entity or by id. |
| `deleteAllById(ids)` | Deletes by ids. |
| `deleteAll([entities])` | Deletes the given entities or everything. |
| `deleteAllByEntities(entities)` | Deletes an explicit collection. |
| `flush()` | Sends buffered writes where the store supports it. |
| `saveAndFlush(entity)` / `saveAllAndFlush(entities)` | Save then flush. |
| `deleteAllInBatch(entities)` | One batch statement. |

`save` applies auditing annotations and optimistic locking automatically.

## Save semantics

`save` inserts when the identifier is unset and updates when it is set.
Before writing it stamps `@CreatedDate`, `@LastModifiedDate`, `@CreatedBy`,
`@LastModifiedBy` and increments `@DataVersion`.

A versioned update that matches no row throws `OptimisticLockException`.
Without a version column, a SQL update that matches no row silently returns
the entity.

## Dynamic proxy for tests

For `dynamic` call sites and tests, `RepositoryFactorySupport` can build a
`noSuchMethod`-based proxy without code generation:

```dart
abstract interface class UserQueryContract implements Repository<User, String> {
  Future<User?> findByEmail(String email);
}

final users = RepositoryFactorySupport(
  client: client,
  dialect: const SqliteDialect(),
).createDynamic<UserQueryContract>(UserQueryContract);
```

The contract must extend or implement a generic repository type so the factory
can infer the entity. This path is not AOT-friendly; use generated contracts
for production.

## A complete example

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```dart title="lib/user.dart"
@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  @Column(name: 'email_address', unique: true)
  String? email;

  String? name;
  bool? active;

  User();
}
```

```dart title="lib/user_repository.dart"
@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, int> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByActiveTrueOrderByNameAsc();
  Future<int> countByActiveTrue();
  Future<Page<User>> findByActiveTrue(Pageable pageable);

  @Query('UPDATE users SET active = :active WHERE id = :id', nativeQuery: true)
  @Modifying(clearAutomatically: true)
  Future<int> setActive(@Param('id') int id, @Param('active') bool active);
}
```

```dart title="lib/user_service.dart"
@Service()
class UserService {
  UserService(this._users);

  final UserRepository _users;

  Future<List<User>> activeUsers() => _users.findByActiveTrueOrderByNameAsc();

  Future<void> deactivate(int id) => _users.setActive(id, false);
}
```

```dart title="lib/data_config.dart"
@Configuration()
class DataConfig {
  @Pod()
  DatabaseClient databaseClient() => SqliteDatabaseClient.open(
    SqliteConnectionConfig.file('app.db'),
  );

  @Pod()
  DatabaseDialect databaseDialect() => const SqliteDialect();
}
```

The client comes from `jetleaf_data_sqlite_driver`; the dialect from
`jetleaf_data_sql/sqlite.dart`. See [Drivers](./drivers/index.md) for the
driver-specific setup.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/user_service.dart';

@JetleafApplicationStarter()
class UserApplication implements CommandLineRunner {
  UserApplication(this._users);

  final UserService _users;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final active = await _users.activeUsers();
    print('active users: ${active.length}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    UserApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

## Paging and sorting reference

| Type | Key members |
| --- | --- |
| `Sort` | `Sort.by([...])`, `Sort.UNSORTED`, `ascending()`, `descending()`, `and(other)`, `reverse()`, `getFor(property)` |
| `SortOrder` | `SortOrder.asc(property)`, `SortOrder.desc(property)`, `getProperty()`, `getDirection()`, `withIgnoreCase()`, `reverse()` |
| `SortDirection` | `ASC`, `DESC`, `fromString(value)` |
| `Pageable` | `getPageNumber()`, `getPageSize()`, `getOffset()`, `getSort()`, `getNext()`, `getPreviousOrFirst()`, `getFirst()`, `withPage(n)`, `toLimit()`, `toScrollPosition()` |
| `PageRequest` | `PageRequest(pageNumber, pageSize, [Sort])`, `PageRequest.of(n, size, direction, properties)`, `PageRequest.ofSize(size)` |
| `Unpaged` | `Unpaged.UNSORTED`, `Unpaged.sorted(sort)`, `Pageable.unpaged()` |
| `Page<T>` | Everything on `Slice`, plus `getTotalPages()`, `getTotalElements()`, `Page.empty()` |
| `Slice<T>` | `getContent()`, `getNumber()`, `getSize()`, `getNumberOfElements()`, `hasNext()`, `hasPrevious()`, `isFirst()`, `isLast()`, `nextPageable()`, `previousPageable()` |
| `Limit` | `Limit.of(max)`, `Limit.unlimited()`, `max()`, `isLimited()` |
| `ScrollPosition` | `KeysetScrollPosition` (`forward`/`backward` maps) and `OffsetScrollPosition` (an integer offset) |

`Pageable.unpaged()` has no page number, size or offset: calling those throws
`IllegalStateException`. Always check `isPaged()` first.

A `Pageable` or `Sort` argument on a derived method is consumed as request
metadata rather than bound as a value. Sort precedence is `Pageable.sort`, then
an explicit `Sort` argument, then `OrderBy` in the method name.

## Repository markers

| Annotation or type | Purpose |
| --- | --- |
| `@NoRepositoryPod()` | Registers no pod for the repository, for contracts implemented elsewhere. |
| `@RepositoryDefinition(domainType, idType)` | Declares the entity and id types without a generic supertype. Both arguments are positional. |
| `Persistable<T>` | An entity that reports `isNew()` and `getId()`, so save does not rely on a null id. |
| `Streamable<T>` | A lazy collection wrapper with `filter`, `stream`, `toList` and `toSet`. |
| `Window<T>` | A batch of results with position and `hasNext`. |

`@Repository` itself comes from `jetleaf_core`.

## Where the runtime lives

| Concern | Page |
| --- | --- |
| Method-name grammar | [Queries](./queries.md) |
| Entity mapping | [Entities](./entities.md) |
| Transaction boundary | [Transactions](./transactions.md) |
| Identity map and flush | [Persistence and unit of work](./persistence.md) |
| Result caching | [Caching](./caching.md) |
| Stream-shaped contracts | [Reactive repositories](./reactive-repositories.md) |
| Projection and fragment details | [Projections and fragments](./projections-and-fragments.md) |

## Build requirements

- Run `jl build` (or `dart run jetleaf_tools:jl build`) after adding or changing
  entities, repository contracts or `@Query` methods.
- Generated repositories live under `lib/_jetleaf/proxies/data/` and are
  committed by the build pipeline, not by hand.
- The test registry is generated with `jl build --test`.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| `JDR101` at build time | Derived method names an unknown property or operator | Rename the method or add `@Query` |
| `JDR102` at build time | Predicate count and parameter count differ | Match the parameters to the operators |
| `JDR001` | Contract does not inherit a repository root | Extend `Repository<T, ID>` |
| `JDR002` / `JDR003` | Inherited roots disagree on entity or id | Keep one consistent pair |
| `JDR004` / `JDR005` | Entity or id is `dynamic`, nullable or a type parameter | Use a concrete, non-nullable type |
| `EmptyResultDataAccessException` | Required single result matched no row | Use `Future<T?>` or handle the absence |
| `OptimisticLockException` | Stale `@DataVersion` | Reload and retry |
| `QueryDerivationException` on a hand-written repository | Bad method name at runtime | Fix the name or add `@Query` |

See [Queries](./queries.md) for the grammar, [Entities](./entities.md) for
mapping, and [Transactions](./transactions.md) for boundaries.