---
title: Repositories
description: Use JetleafRepository, CrudRepository, and paging interfaces, define derived and declared query methods, and page and sort results.
---

# Repositories

A repository is the entry point to an entity's persistence operations. Declare one by annotating a class with `@Repository()` and extending one of the repository contracts. Jetleaf supplies the behavior at runtime: the pod is discovered by component scan, a proxy dispatches each call, and the executor resolves the query against the entity's `DatabaseClient` and `DatabaseDialect`.

## The repository proxy

A repository is a class (or interface) in your code and a runtime proxy in the container. The proxy records which method was called and with which arguments. The executor then decides between a CRUD operation, a derived query parsed from the method name, or a `@Query` declaration.

That is why the method body is `query()` or `queryList()`: the body is not where the query is written. It is the typed entry point that lets the proxy capture the call. Match the declared return type: `query()` returns `Future<T?>`, `queryList()` a `Future<List<T>>`, and `querySet()` a `Future<Set<T>>`.

The entity generic `T` tells the proxy which `EntityMetadata` to use. The identifier generic `ID` is the id type; it does not select the [dialect](./dialects.md), which comes from the repository factory configuration.

## Repository hierarchy

| Contract | Adds |
| --- | --- |
| `Repository<T, ID>` | Root contract with `query()`, `queryIterable()`, `queryList()`, `querySet()`, and type accessors. |
| `CrudRepository<T, ID>` | `findById`, `findByProperty`, `existsById`, `findAll`, `findAllById`, `getCount`/`count`, `save`, `saveAll`, `deleteById`, `delete`, `deleteAllById`, `deleteAllByEntities`, `deleteAll`. |
| `ListCrudRepository<T, ID>` | `CrudRepository` with `List`-returning `findAll`, `findAllById`, and `saveAll`. |
| `PagingAndSortRepository<T, ID>` | Adds `findAllSorted(Sort)` and `findPage(Pageable)`. |
| `ListPagingAndSortRepository<T, ID>` | Makes `findAllSorted` list-returning; `findPage` still returns `Page<T>`. |
| `JetleafRepository<T, ID>` | Combines list CRUD and paging with `flush`, `saveAndFlush`, `saveAllAndFlush`, and `deleteAllInBatch`. |

Most application repositories extend `JetleafRepository<T, ID>`.

## Declaring a repository

```dart title="lib/user_repository.dart"
@Repository()
class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email) async => query();

  Future<List<User>> findByActiveTrueOrderByNameAsc() async => queryList();

  Future<int> countByActiveTrue() async => (await query()) ?? 0;

  @Query('UPDATE users SET active = :active WHERE id = :id', nativeQuery: true)
  @Modifying()
  Future<int> setActive(@Param('id') String id, @Param('active') bool active) async =>
      (await query()) ?? 0;
}
```

- The method body calls `query()` or `queryList()`. The repository interceptor records the invoked method and its arguments, and the executor decides whether to run a derived query, a `@Query` declaration, or a CRUD operation based on the method name and annotations.
- `T` identifies the entity whose `EntityMetadata` is used; `ID` is the identifier type.
- `@Repository()` classes are discovered by `DataAutoConfiguration`'s component scan.
- A method that cannot be derived throws `QueryDerivationException` when called, not at build time.

### Interface and abstract-class repositories

Instead of writing method bodies, declare the contract and let the build generate the implementation:

```dart title="lib/user_repository.dart"
@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByActiveTrueOrderByNameAsc();
  Future<int> countByActiveTrue();

  @Query('UPDATE users SET active = :active WHERE id = :id', nativeQuery: true)
  @Modifying(clearAutomatically: true)
  Future<int> setActive(@Param('id') String id, @Param('active') bool active);
}
```

`jl build` resolves the contract, validates every derived method with the same parser the runtime uses, and emits a concrete implementation under `lib/_jetleaf/proxies/data/`. The generated class is registered as one pod for the contract, so inject it normally:

```dart
final users = await context.get(Class<UserRepository>());
```

Rules and capabilities:

- The contract must extend `Repository<T, ID>`, directly or through another interface.
- Entity and ID types must be concrete and consistent across every inherited root.
- `Future` results may be single, nullable single, `List`, `Set`, `Iterable`, `Page`, `Slice`, count, exists or `void`; `Stream<T>` methods are also generated.
- DTO projections use a class constructor; interface projections use getters.
- Repository fragments are interface methods implemented by `<Interface>FragmentImpl` in the same library.
- Constructor dependencies of an extendable abstract class are forwarded to the generated implementation.
- `@Scope`, `@Lazy`, `@Primary` and `@Profile` are propagated; profile-scoped pods still depend on AOT conditional registration.
- Unsupported declarations fail the build with a `JDR...` diagnostic instead of producing broken code.

### Dynamic proxies for tests

The dynamic proxy remains available for `dynamic` call sites and tests:

```dart title="lib/user_query_contract.dart"
abstract interface class UserQueryContract implements Repository<User, String> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByAgeGreaterThanEqual(int age);
  @Query('SELECT * FROM users WHERE email_address = :email', nativeQuery: true)
  Future<User?> findByEmailNative(@Param('email') String email);
}

final users = RepositoryFactorySupport(
  client: client,
  dialect: const PostgreSqlDialect(),
).createDynamic<UserQueryContract>(UserQueryContract);

final ada = await users.findByEmail('ada@example.com');
```

The contract must extend or implement a generic repository type so the factory can infer the entity; otherwise `createDynamic` throws `EntityMappingException`.

The dynamic proxy implements `noSuchMethod` and dispatches to the same derivation and query engine, but it is intended for dynamic call sites or tests. For production AOT builds, use the generated contract repositories above.

## CRUD operations

| Method | Behavior |
| --- | --- |
| `findById(id)` | Returns the entity or `null`. |
| `findByProperty(property, [ignoreCase, value])` | Finds a single entity by a property value. |
| `existsById(id)` | Returns whether a row with the ID exists. |
| `findAll()` / `findAllById(ids)` | Returns all entities or those matching the IDs. |
| `count()` / `getCount()` | Returns the number of entities. |
| `save(entity)` | Inserts when the ID is unset, updates when present; returns the saved entity. |
| `saveAll(entities)` | Saves each entity and returns them. |
| `delete(entity)` / `deleteById(id)` | Deletes one entity or by identifier. |
| `deleteAllById(ids)` | Deletes by identifiers. |
| `deleteAll([entities])` | Deletes the given entities or all entities. |
| `deleteAllByEntities(entities)` | Deletes an explicit collection of entities. |
| `flush()` | Reserved for flushing pending changes. It is currently a no-op in `SimpleJetleafRepository`. |
| `saveAndFlush(entity)` / `saveAllAndFlush(entities)` | Saves and then flushes; equivalent to `save` while `flush` is a no-op. |
| `deleteAllInBatch(entities)` | Deletes entities in one batch statement. |

`save` handles auditing annotations (`@CreatedDate`, `@LastModifiedDate`, `@CreatedBy`, `@LastModifiedBy`) and optimistic locking (`@DataVersion`) automatically.

## Save semantics

`save` inserts when the identifier is unset and updates when it is set. Before writing, the runtime applies the auditing fields and increments `@DataVersion`. A versioned update that matches no row throws `OptimisticLockException`.

`flush()` is currently a no-op, so `saveAndFlush` behaves like `save`. `deleteAllInBatch` issues one statement instead of one per entity.

A non-versioned update that matches no row silently returns the entity. Only a versioned update or delete throws `OptimisticLockException` when no row is affected.

## Paging and sorting

Use `PageRequest` and `Sort` with `findPage` and `findAllSorted`:

```dart title="lib/user_service.dart"
final page = await users.findPage(
  PageRequest(0, 20, Sort.by([SortOrder.desc('createdAt')])),
);

print(page.getContent());        // this page's rows
print(page.getTotalElements());  // total matching rows
print(page.getTotalPages());     // total page count
print(page.getNumber());         // zero-based page index
print(page.getSize());           // page size
```

`PageRequest.of(0, 20, SortDirection.DESC, ['createdAt'])` is a shorthand for the same request. `Pageable.unpaged()` requests all rows.

`Sort` composes orders:

```dart title="lib/user_service.dart"
Sort.by([
  SortOrder.desc('active'),
  SortOrder.asc('name'),
]);
```

`SortOrder.by(property)` defaults to ascending, and `SortOrder.desc(property)` / `SortOrder.asc(property)` set the direction explicitly. There is no built-in handler argument resolver for `Pageable`: construct the `PageRequest` where you need it, and keep `size` bounded to protect the database.

## Derived query methods

Any non-CRUD method declared on the repository is treated as a derived query based on its name:

| Prefix | Meaning |
| --- | --- |
| `find…`, `read…`, `get…`, `query…` | Select entities. |
| `count…` | Return an `int` count. |
| `exists…` | Return a `bool`. |
| `delete…`, `remove…` | Delete matching rows and return the affected count. |

Properties, operators, `And`/`Or`, `OrderBy`, `Top`/`First` limits, `Distinct`, and `IgnoreCase` are parsed from the rest of the name. See [Queries](./queries.md) for the full grammar and examples.

```dart title="lib/user_repository.dart"
Future<User?> findByEmail(String email) async => query();
Future<List<User>> findByLastNameAndActiveTrue(String lastName) async => queryList();
Future<List<User>> findTop5ByOrderByCreatedAtDesc() async => queryList();
Future<int> countByActiveTrue() async => (await query()) ?? 0;
Future<bool> existsByEmail(String email) async => (await query()) ?? false;
```

## Custom executors and manual wiring

By default `DefaultRepositoryExecutor` delegates to `SimpleJetleafRepository`, which executes queries directly against the active `DatabaseClient`. For tests, custom caching, or non-standard stores you can register your own `RepositoryExecutor` subclass as a pod. `RepositoryFactorySupport` can also build a standalone repository manually:

```dart title="test/user_repository_test.dart"
final repo = RepositoryFactorySupport(
  client: client,
  dialect: const SqliteDialect(),
).createSimple<User, String>();

final users = await repo.findAll();
```

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Method missing at runtime | It is not declared on a scanned `@Repository` type, or the entity type is not registered | Check the declaration, the `@Repository` annotation and the scan |
| Method cannot be derived | The name does not parse | Rename it or add `@Query` |
| Type error in the method body | `query()` versus `queryList()` mismatch | Match the declared return type |
| `OptimisticLockException` | The entity is stale | Reload it and retry |
| Page is empty | Wrong sort property or page index | Check names and the zero-based index |
| Dynamic proxy fails in AOT | It relies on `noSuchMethod` | Use an annotated `@Repository` class |
| Custom executor is ignored | It is not a registered pod | Register it in configuration |

Repository methods are covered further in [Queries](./queries.md), entity mapping in [Entities](./entities.md), and transaction boundaries in [Transactions](./transactions.md).
