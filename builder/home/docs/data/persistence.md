---
title: Persistence context and unit of work
description: "Track entities across one unit of work: identity map, entity states, dirty checking, flush and lazy references."
---

# Persistence context and unit of work

The persistence context is a first-level cache with an identity map. It keeps
one instance per entity identity for the duration of a unit of work, records
what changed, and writes the changes in order when you flush. `UnitOfWork` binds
a context to a block of code.

It is not a second-level cache. It lives for one unit of work; cross-request
caching is [repository caching](./caching.md).

## Why a context exists

Without a context, each repository call is independent: two reads of the same
row produce two objects, and a mutation is written only when you call `save`
again. With a context:

- `findById` returns the same instance for the same identity.
- Mutating a managed entity is enough; no explicit `save` is needed before a
  flush.
- Inserts, updates and deletes are ordered so foreign keys resolve.
- A rollback clears the context, so no half-written state survives.

## The context hierarchy

```text
PersistenceContext
  └─ ConfigurablePersistenceContext
       └─ AbstractPersistenceContext
            └─ DefaultPersistenceContext
```

`PersistenceContext()` is a factory for `DefaultPersistenceContext`, optionally
taking a `metadataRegistry` and a `converters` registry.

## Entity states

`EntityState` has four values:

| State | Meaning |
| --- | --- |
| `pending` | Registered for insert, not written yet. |
| `managed` | Attached to the context and tracked for updates. |
| `detached` | Known but no longer managed. |
| `removed` | Registered for delete. |

`isPersistent()` is true for `managed` and `removed`.

Typical transitions:

```text
save(new)        → pending   → (flush) → managed
save(existing)   → managed
findById         → managed
delete           → removed   → (flush) → detached
clear()/rollback → detached
```

## Reading through the context

| Member | Purpose |
| --- | --- |
| `find(metadata, id)` | Returns the identity-mapped instance or `null`. |
| `getReference(metadata, id)` | Returns an id-only reference without loading. |
| `contains(entity)` | Whether the entity is tracked. |
| `getState(entity)` | The entity's `EntityState`. |
| `isDirty(entity)` | Whether its snapshot differs. |
| `getPendingInserts([metadata])` | Entities queued for insert. |
| `getDirtyEntities([metadata])` | Entities queued for update. |
| `getRemovedEntities([metadata])` | Entities queued for delete. |
| `getCollectionChanges([metadata])` | Recorded collection deltas. |
| `isFlushing()` | Whether a flush is in progress. |
| `getMetadataRegistry()` / `getConverters()` | The registries in use. |

The optional `metadata` filter restricts a queue to one entity type.

## Writing through the context

`ConfigurablePersistenceContext` adds the mutating side:

| Member | Purpose |
| --- | --- |
| `attachLoaded(metadata, entity)` | Track a row that was just read, capturing its snapshot. |
| `registerSave(metadata, entity, {required isNew})` | Queue an insert or mark for update, and cascade. |
| `registerRemoved(metadata, entity)` | Queue a delete. |
| `processCollectionChanges([metadata])` | Turn recorded collection deltas into linked or orphaned work. |
| `detach(entity)` | Stop tracking without deleting. |
| `clear()` | Drop everything. |
| `markInserted` / `markUpdated` / `markDeleted(entity)` | Transition a state explicitly. |
| `beginFlush()` / `endFlush()` | Bracket a flush. |

## Dirty checking

When an entity is loaded or saved, the context stores an `EntitySnapshot`:

- the mapped column values by property name;
- the element identities of each collection;
- the key/value entries of each map collection.

`EntitySnapshot.capture(metadata, entity)` builds it and `isDirty(metadata,
entity)` compares it with the live entity. On flush the context records ordered
deltas instead of re-diffing whole entities, so a field changed and changed back
is not written.

`refreshCollection` and `refreshMapCollection` update a snapshot after the
collection work has been processed, so the next flush sees no change.

## Unit of work

`UnitOfWork()` is a factory for `DefaultUnitOfWork`.

```dart
abstract interface class UnitOfWork {
  PersistenceContext getContext();

  Future<T> run<T>(Future<T> Function(PersistenceContext context) body);

  Future<T> runAndFlush<T>(
    Future<T> Function(PersistenceContext context) body,
    Future<void> Function() flush,
  );

  Future<T> runInTransaction<T>(
    PlatformTransactionManager transactionManager,
    Future<T> Function(PersistenceContext context) body,
    Future<void> Function() flush, {
    TransactionDefinition? definition,
  });
}
```

| Method | Behavior |
| --- | --- |
| `run(body)` | Runs `body` with a bound context; returns its result. |
| `runAndFlush(body, flush)` | Runs `body`, then `flush`. If `body` throws, `flush` is skipped. If `flush` throws, its error propagates instead of the result. |
| `runInTransaction(manager, body, flush, {definition})` | Binds the context inside a transaction, flushes, then commits; rolls back and clears the context when `body` or `flush` throws. |

Equality is based on the bound context, so two units of work over the same
context compare equal.

## A complete example

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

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
  ConnectionPool connectionPool() => DefaultConnectionPool(
        clientFactory: () async => SqliteDatabaseClient.open(
          SqliteConnectionConfig.file('.jetleaf/app.sqlite'),
        ),
      );
}
```

```dart title="lib/account_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/persistence.dart';

import './account.dart';

@Service()
class AccountService {
  AccountService(this._accounts, this._transactions, this._unitOfWork);

  final AccountRepository _accounts;
  final PlatformTransactionManager _transactions;
  final UnitOfWork _unitOfWork;

  @Transactional()
  Future<void> transfer(String fromId, String toId, int cents) {
    return _unitOfWork.run((context) async {
      final from = await _accounts.findById(fromId);
      final to = await _accounts.findById(toId);
      if (from == null || to == null || from.balance < cents) {
        throw InsufficientFundsException();
      }

      from.balance -= cents;
      to.balance += cents;
      // The context tracks both entities; flush writes the dirty updates.
      await _accounts.flush();
    });
  }
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/account_service.dart';
import 'package:my_app/data_config.dart';

@JetleafApplicationStarter()
class BankingApplication implements CommandLineRunner {
  BankingApplication(this._accounts);

  final AccountService _accounts;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await _accounts.transfer('a-1', 'a-2', 500);
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    BankingApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

`UnitOfWork` is injected as a pod. If your container does not register one,
construct it where it is used: `final unitOfWork = UnitOfWork();`.

## Binding a context directly

When you do not want a `UnitOfWork`, bind a context to the zone yourself:

```dart
final context = PersistenceContext();

await PersistenceContextHolder.run(context, () async {
  final user = await users.findById('1');
  user?.age = 37;
  await users.flush();
});
```

`PersistenceContextHolder.getCurrent()` returns the bound context or `null`,
`hasActiveContext()` checks for one, and `runSync(context, body)` is the
synchronous variant.

## Repository integration

Inside a bound context:

| Operation | Behavior |
| --- | --- |
| `save` / `saveAll` | Register inserts or updates instead of writing immediately. |
| `delete` / `deleteById` / `deleteAll` | Register removals. |
| `findById` | Returns the identity-mapped instance when present. |
| `getReferenceById` | Returns an id-only reference. |
| `flush` | Writes pending inserts, dirty updates, removals and collection changes in order. |

Outside a context the same calls write directly. The behavior of a repository
call therefore depends on whether a unit of work is active, so keep the boundary
explicit in a service method.

## Cascade and managed collections

`registerSave` cascades to relationship targets according to `CascadeType`:
`persist` (and `all`) saves children, and `remove` deletes them with the owner.
The context also links cascaded children's foreign keys.

For to-many relationships and element collections, the context snapshots element
identity and records `CollectionChange` entries:

| Member | Meaning |
| --- | --- |
| `getAdded()` / `getRemoved()` | Elements added or removed. |
| `getAddedEntries()` / `getRemovedEntries()` | Map entries added or removed. |
| `getUpdatedEntries()` | Map entries whose value changed (`MapEntryUpdate`). |
| `isReordered()` | Whether ordering changed. |
| `isEmpty()` | Whether anything changed. |

At flush, added children are persisted and linked to the owner, and removed
children are unlinked or deleted when the relationship declares
`orphanRemoval: true`.

## Lazy relationships

`@Lazy` on a relationship field tells the build plugin to generate async
accessors. `LazyReference<T>` holds the deferred value:

| Member | Purpose |
| --- | --- |
| `get()` | Loads once, caches and de-duplicates concurrent calls. |
| `peek()` | Returns the cached value without loading. |
| `isLoaded()` / `isLoading()` | State checks. |
| `cache(value)` / `clear()` | Replace or drop the cached value. |

```dart title="lib/article_service.dart"
final reference = article.commentsReference;

final comments = await reference.get(); // loads once and caches
final cached = reference.peek();        // no load
if (reference.isLoaded()) {
  reference.clear();                   // drop the cached value
}
```

`LazyLoader.loadOne` resolves a to-one relationship through the persistence
context or repository; `loadMany` resolves a to-many relationship with one
batched read. This is explicit async loading: a Dart getter cannot await database
I/O, so the generated extension methods are how you load.

## Interactions

| Feature | Interaction |
| --- | --- |
| Transactions | `runInTransaction` ties the context to a transaction and flushes before commit. |
| Repository cache | Independent layers; the context is per unit of work, the cache is cross-request. |
| Fetch joins | A to-one fetch path hydrates eagerly inside the same read. |
| Soft delete | Deletes become flag updates; the context tracks them like updates. |
| Reactive repositories | The reactive surface does not open a context for you. |

## Concurrency and scope

A context belongs to one zone and one unit of work. Do not share it between
concurrent requests: each request needs its own. The identity map is not
thread-safe by design because it is never meant to be shared.

## Caveats

- The context is first-level only. It does not survive a request.
- Detached entities are not merged automatically; saving re-attaches them.
- A flush writes the whole context, not only the calling repository's entity
  type, or cascade work would never be written.
- Collection delta tracking compares element identity, not equality.
- Rollback clears the context, so any entity reference you still hold is
  detached.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| A mutation is not written | No flush, or the entity is detached | Keep it managed and flush before the boundary ends |
| Two reads return different objects | No bound context | Wrap the work in `UnitOfWork.run` |
| Deleted children remain | `orphanRemoval` is false | Enable it or delete explicitly |
| Writes fail on a foreign key | Insert order was bypassed by direct writes | Let the context order the flush |
| Stale entity after a rollback | Expecting the context to keep state | The rollback clears it; start a new unit of work |
| Lazy field is null | It was never loaded | Call the generated `load<Property>()` or `get()` |
| A field changed and changed back is not written | Delta comparison | Expected |
