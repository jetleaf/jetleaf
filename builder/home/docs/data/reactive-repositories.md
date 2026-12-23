---
title: Reactive repositories
description: "Use ReactiveCrudRepository and ReactivePagingAndSortingRepository for stream-shaped reads and paging."
---

# Reactive repositories

`package:jetleaf_data/reactive.dart` exports a stream-oriented repository
surface. It is useful when a caller wants to consume a large result set
incrementally with a Dart `Stream` instead of awaiting a full list. It is not a
separate database stack: it adapts the ordinary repository executor and keeps
the same client, dialect and transaction machinery underneath.

## What the surface contains

| Library | Types |
| --- | --- |
| `reactive.dart` | `ReactiveCrudRepository`, `ReactivePagingAndSortingRepository`, `ReactiveRepositoryExecutor`, `DefaultReactiveRepositoryExecutor`, `SimpleReactiveRepository` |

The hierarchy mirrors the classic one:

```text
Repository<T, ID>
  └─ ReactiveCrudRepository<T, ID>
       └─ ReactivePagingAndSortingRepository<T, ID>
            └─ SimpleReactiveRepository<T, ID>
```

`ReactiveCrudRepository` extends the root `Repository<T, ID>`, so a reactive
repository also has the classic `query()` entry points and the `executor` field.
`SimpleReactiveRepository` attaches its executor's delegate to that field so
both styles share one execution path.

## `ReactiveCrudRepository`

```dart title="lib/user_repository.dart"
import 'package:jetleaf_data/reactive.dart';

abstract class UserReactiveRepository extends ReactiveCrudRepository<User, int> {
  Stream<User> findActive();
}
```

| Method | Signature | Default when no executor is attached |
| --- | --- | --- |
| `findById` | `Future<T?> findById(ID id)` | `null` |
| `existsById` | `Future<bool> existsById(ID id)` | `false` |
| `count` | `Future<int> count()` | `0` |
| `findAll` | `Stream<T> findAll()` | empty stream |
| `findAllById` | `Stream<T> findAllById(Iterable<ID> ids)` | empty stream |
| `save` | `Future<S> save<S extends T>(S entity)` | the entity unchanged |
| `saveAll` | `Stream<S> saveAll<S extends T>(Iterable<S> entities)` | empty stream |
| `delete` | `Future<void> delete(T entity)` | no-op |
| `deleteById` | `Future<void> deleteById(ID id)` | no-op |
| `deleteAllById` | `Future<void> deleteAllById(Iterable<ID> ids)` | no-op |
| `deleteAll` | `Future<void> deleteAll([Iterable<T>? entities])` | no-op |

The defaults are deliberate: a partially implemented executor returns neutral
values instead of throwing. That makes a missing executor look like an empty
repository, so verify wiring before trusting an empty result.

## `ReactivePagingAndSortingRepository`

```dart
abstract class ReactivePagingAndSortingRepository<T, ID> extends ReactiveCrudRepository<T, ID> {
  Stream<T> findAll([Sort? sort]);
  Future<Page<T>> findPage(Pageable pageable);
}
```

`findAll(sort)` overrides the unsorted stream when a `Sort` is given.
`findPage` runs the query and a count query and returns a `Page<T>` with the
request's `Pageable`. Both are useful for keyset-style readers that want a
bounded window.

```dart title="lib/report_service.dart"
final page = await users.findPage(
  PageRequest(0, 100, Sort.by([SortOrder.asc('id')])),
);
print('${page.getNumberOfElements()} of ${page.getTotalElements()}');

await for (final user in users.findAll(Sort.by([SortOrder.desc('createdAt')]))) {
  await process(user);
}
```

## `ReactiveRepositoryExecutor`

`ReactiveRepositoryExecutor` is the extension point. Every method has a neutral
default and is documented as such.

| Method | Purpose |
| --- | --- |
| `getDelegate()` | The classic executor behind this one, or `null`. |
| `findById(id, repository)` | One entity by id. |
| `existsById(id, repository)` | Existence probe. |
| `getCount(repository)` | Total count. |
| `findAll(repository)` | Stream every entity. |
| `findAllById(ids, repository)` | Stream matching entities. |
| `findAllSorted(sort, repository)` | Stream sorted entities. |
| `save(entity, repository)` | Persist one entity. |
| `saveAll(entities, repository)` | Stream persisted entities. |
| `deleteById(id, repository)` | Delete one id. |
| `deleteEntity(entity, repository)` | Delete one instance. |
| `deleteAllById(ids, repository)` | Delete by ids. |
| `deleteAllEntities(entities, repository)` | Delete instances. |
| `deleteAll(repository)` | Delete everything. |
| `findPage(pageable, repository)` | One page. |

Register an implementation as a pod to change dispatch, for example to add
metrics around each stream:

```dart title="lib/metrics_executor.dart"
@Pod()
ReactiveRepositoryExecutor reactiveExecutor(RepositoryExecutor delegate) =>
    MetricsReactiveExecutor(DefaultReactiveRepositoryExecutor(delegate));

final class MetricsReactiveExecutor extends ReactiveRepositoryExecutor {
  MetricsReactiveExecutor(this._delegate);

  final ReactiveRepositoryExecutor _delegate;

  @override
  RepositoryExecutor? getDelegate() => _delegate.getDelegate();

  @override
  Stream<T> findAll<T, ID>(Repository<T, ID> repository) {
    metrics.increment('repository.stream.all');
    return _delegate.findAll(repository);
  }

  @override
  Future<T?> findById<T, ID>(ID id, Repository<T, ID> repository) =>
      _delegate.findById(id, repository);

  // ...forward the remaining members...
}
```

Forward `getDelegate()`, or `SimpleReactiveRepository` cannot attach the classic
executor and classic query methods stop working.

## `DefaultReactiveRepositoryExecutor`

The supplied implementation adapts a `RepositoryExecutor`:

```dart
DefaultReactiveRepositoryExecutor(
  delegate, {
  int batchSize = RepositoryExecutor.DEFAULT_STREAM_BATCH_SIZE,
})
```

`batchSize` is the number of entities read per streamed page. A larger value
means fewer round trips; a smaller one means less loaded at once and earlier
cancellation. It must be greater than zero, or the constructor throws
`IllegalArgumentException`. `getBatchSize()` exposes it.

Reads become `streamAll`, `streamAllById` and `streamAllSorted` with the batch
size. Writes delegate to the ordinary `save`, `delete` and count methods.

## `SimpleReactiveRepository`

```dart title="lib/report_service.dart"
// From a reactive executor:
final executor = DefaultReactiveRepositoryExecutor(repositoryExecutor, batchSize: 256);
final reactive = SimpleReactiveRepository<User, int>(executor);

// Or adapt an ordinary executor directly:
final adapted = SimpleReactiveRepository<User, int>.fromExecutor(
  repositoryExecutor,
  batchSize: 256,
);
```

| Constructor | Behavior |
| --- | --- |
| `SimpleReactiveRepository(executor)` | Uses the executor and attaches its delegate, if any, to `Repository.executor`. |
| `SimpleReactiveRepository.fromExecutor(executor, {batchSize})` | Wraps a classic executor in `DefaultReactiveRepositoryExecutor` and attaches it. |

`getReactiveExecutor()` returns the executor.

## What "reactive" means here

The surface is asynchronous and stream-shaped, not a push-based reactive
streams implementation with backpressure operators. There is no scheduler, no
`Mono`/`Flux` type and no reactive operator chain; use Dart `Stream`
transformations and `await for`.

- Reads stream from the underlying cursor with a configurable batch size.
- Writes are ordinary futures, except `saveAll`, which is a stream.
- Cancelling the subscription stops reading, as it does for any cursor-backed
  stream.
- The executor does not create a transaction. Wrap calls in
  [`@Transactional`](./transactions.md) or `TransactionTemplate` when a stream
  and its writes must share one.
- The persistence context is not opened for you. Use
  [`UnitOfWork`](./persistence.md) when identity and dirty tracking matter.

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```dart title="lib/user.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue()
  int? id;

  @Column(name: 'email_address')
  String email = '';

  User();
}
```

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/reactive.dart';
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

  @Pod()
  RepositoryFactorySupport repositoryFactorySupport(
    DatabaseClient client,
    DatabaseDialect dialect,
  ) =>
      RepositoryFactorySupport(client: client, dialect: dialect);

  @Pod()
  ReactiveRepositoryExecutor reactiveExecutor(RepositoryFactorySupport factory) =>
      DefaultReactiveRepositoryExecutor(DefaultRepositoryExecutor(factory));
}
```

```dart title="lib/user_stream_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/reactive.dart';

import './user.dart';

@Service()
class UserStreamService {
  UserStreamService(ReactiveRepositoryExecutor executor)
      : _users = SimpleReactiveRepository<User, int>(executor);

  final SimpleReactiveRepository<User, int> _users;

  Stream<User> all() => _users.findAll(Sort.by([SortOrder.asc('id')]));

  Future<Page<User>> page(int number) =>
      _users.findPage(PageRequest(number, 100));
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/user_stream_service.dart';

@JetleafApplicationStarter()
class StreamApplication implements CommandLineRunner {
  StreamApplication(this._users);

  final UserStreamService _users;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await for (final user in _users.all()) {
      print(user.email);
    }
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    StreamApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

## Interactions

| Feature | Effect |
| --- | --- |
| Paging | `findPage` returns a full `Page`; `findAll(sort)` streams without a count. |
| Cursors | Streaming uses `DatabaseClient.openCursor` through the delegate; a driver without a native cursor materializes the result. |
| Collections | To-many collection hydration is skipped while streaming. |
| Transactions | Inherited from the ambient transaction or executor; the reactive layer adds none. |
| Caching | The stream bypasses `CachingDatabaseClient` cursor paths. |

## Caveats

- `findAll()` is a stream, but a driver without a native cursor materializes the
  result first.
- A stream holds a cursor until it completes or is cancelled; do not leave
  subscriptions open.
- The default executor's neutral values can hide a missing implementation.
- `saveAll` streams results as they are saved; it is not atomic by itself.
- There is no reactive query derivation separate from the classic one; the
  repository's classic methods still do the parsing.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Every stream is empty | No executor attached | Construct with an executor |
| Memory still grows with a large read | Driver has no native cursor | Accept the materialized cost or use a cursor-capable driver |
| Writes do not stream | Expected: writes are futures | Await `save`, or use `saveAll` for a stream |
| Rows missing during a stream | Collection hydration is skipped | Fetch collections after the stream completes |
| `IllegalArgumentException` at construction | `batchSize <= 0` | Pass a positive batch size |
| Classic query methods return nothing | The executor's delegate was not attached | Forward `getDelegate()` |
