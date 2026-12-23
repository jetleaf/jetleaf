---
title: MongoDB document engine
description: Use the MongoDB document dialect, builders, MongoTemplate, index specs and in-memory test client.
---

# MongoDB document engine

`jetleaf_data_mongo` is the document engine of Jetleaf Data. It supplies the MongoDB dialect, fluent filter, update and aggregation builders, a document template, index specifications, a document migration platform and an in-memory client for tests.

It is a document and dialect package, not a driver. It knows how to shape MongoDB commands, but it does not open a socket to a MongoDB server. A driver package such as `jetleaf_data_mongo_driver` supplies the `DatabaseClient` that executes them. The driver is covered in [MongoDB driver](./mongo_driver.md).

This page is for application and library authors who already use the Jetleaf Data programming model and want to target MongoDB, or who want to test document repositories without a server.

## What this package provides

| Area | Main types |
| --- | --- |
| Document dialect contracts | `DocumentDialect`, `DocumentTypeMapper`, `RenderedQuery` (from `jetleaf_data`), `AbstractDocumentDialect` |
| MongoDB dialect | `MongoDialect`, `MongoTypeMapper`, `MongoDialectContributor` |
| Fluent builders | `MongoCriteria`, `MongoUpdate`, `MongoAggregation` |
| Template and aggregation | `MongoTemplate`, `AbstractMongoTemplate`, `DefaultMongoTemplate`, `MongoAggregationExecutor`, `InMemoryMongoAggregationExecutor`, `UnsupportedMongoAggregationExecutor` |
| Index documents | `MongoIndexSpecification` |
| References and cursors | `DBRef`, `Tailable`, `MongoDocumentReferenceConverter`, `MongoReferenceResolver`, `TailableDocumentClient` |
| Wiring and migration | `MongoAutoConfiguration`, `MongoDataConfigurer`, `MongoMigrationPlatform` |
| Testing | `InMemoryDocumentClient`, `DocumentOperationRecorder`, `RecordedDocumentOperation` |

:::warning
The package ships no live MongoDB client. `InMemoryDocumentClient` is a test double backed by Dart collections, not a MongoDB server. A production application must provide a real `DatabaseClient`.
:::

## When to use it

Use `jetleaf_data_mongo` when:

- your application stores documents in MongoDB and you want the dialect that renders repository queries as BSON-shaped filters;
- you want to build filters, updates or aggregation pipelines in Dart instead of hand-writing nested maps;
- you need the key and option documents for a MongoDB index;
- you want to run `MongoTemplate` against a client without a server;
- you want to unit-test repositories and templates with an in-memory document store.

Do not use it as a replacement for a driver, and do not use it for relational SQL. The SQL engines live in `jetleaf_data_sql`; document contracts live in `jetleaf_data/document.dart`.

## Installation

```yaml title="pubspec.yaml"
dependencies:
  jetleaf_data: ^2.4.0
  jetleaf_data_mongo: ^1.0.0

dev_dependencies:
  test: ^1.29.0
```

```sh
dart pub get
```

Add the driver when you need a real connection:

```yaml title="pubspec.yaml"
dependencies:
  jetleaf_data_mongo_driver: ^1.0.0
```

### Which library to import

| Import | Contains |
| --- | --- |
| `package:jetleaf_data_mongo/document.dart` | The engine-neutral document contracts plus `AbstractDocumentDialect`. |
| `package:jetleaf_data_mongo/mongo.dart` | `document.dart`, selected driver types, document annotations and the MongoDB implementation. |
| `package:jetleaf_data_mongo/jetleaf_data.dart` | The whole `package:jetleaf_data/jetleaf_data.dart` API. |
| `package:jetleaf_data_mongo/jetleaf_data_mongo.dart` | `document.dart` and `mongo.dart`. |
| `package:jetleaf_data_mongo/testing.dart` | `InMemoryDocumentClient`, `DocumentOperationRecorder` and `RecordedDocumentOperation`. |

Most examples on this page import `mongo.dart`; tests also import `testing.dart`.

## How it fits with Jetleaf Data

```text
jetleaf_data_mongo  ->  jetleaf_data  ->  jetleaf_core
```

`jetleaf_data` owns the engine-neutral contracts: `DatabaseDialect`, `RenderedQuery`, `DocumentDialect`, `DocumentTypeMapper`, entity metadata, repositories, paging, transactions, the migration engine and the document annotations. `jetleaf_data_mongo` implements the MongoDB-specific parts. `jetleaf_data` never imports `jetleaf_data_mongo`.

A **dialect** is the database-specific part of `jetleaf_data`. A `DocumentDialect` extends `DatabaseDialect`, returns `false` from `isRelational()`, and renders query models as document maps instead of SQL strings. A `RenderedQuery` still carries both: `getSql()` is a shell-like diagnostic statement, and `getDocument()` is the filter or update a document engine executes.

The driver is a separate layer. It owns connection configuration, a `DatabaseClient` implementation and pooling. The dialect decides the shape of the command; the driver decides how it reaches the server. See [Dialects, clients, and pooling](../dialects.md) for the general execution model and [MongoDB](../mongodb.md) for the document path in the data model.

## Document dialect and MongoDB dialect

`AbstractDocumentDialect` is the shared base for document dialects. It provides:

- `formatDebugDocument(Object?)` and its alias `debugDocument(Object?)`, which render maps, lists, strings and dates in a MongoDB-shell-like form for logs and error messages;
- `buildDropTableQuery`, whose document-store form is `db.<collection>.drop()`.

`MongoDialect` extends it. Its name is `mongodb`, its type mapper is `MongoTypeMapper`, and it translates a `QueryCriteria` into filter, sort, insert and update documents. Property paths are resolved against `EntityMetadata`: a relationship segment contributes its join column and the walk continues on the target entity's metadata.

The executable output is the document map. The statement string is diagnostic only and is not meant to be sent to the server.

`MongoTypeMapper` extends `DocumentTypeMapper`. It adds no behavior of its own; it is the engine-named mapper the dialect returns, so BSON-specific conversions can be specialized later without changing the dialect contract.

## Criteria, update and aggregation builders

The three builders are mutable, chainable and independent of entity metadata. Each method returns `this`, and `build()` returns a copy so later changes to the builder do not mutate a document you already built.

The examples in this section are standalone builder snippets: they run as plain Dart with `dart run` and do not need a Jetleaf application context. Later sections wrap the same builders in a complete application.

### Filters with `MongoCriteria`

`MongoCriteria` supports `eq`, `ne`, `gt`, `gte`, `lt`, `lte`, `between`, `inList`, `notIn`, `exists`, `regex`, `contains`, `startsWith`, `endsWith`, `isNull`, `isNotNull`, `and`, `or`, `raw`, `build` and `isEmpty`.

```dart title="lib/filters.dart"
import 'package:jetleaf_data_mongo/mongo.dart';

void main() {
  final filter = MongoCriteria()
      .eq('status', 'active')
      .gte('age', 18)
      .lt('age', 65)
      .inList('role', ['admin', 'editor'])
      .exists('token')
      .build();

  print(filter);
  // {status: active, age: {$gte: 18, $lt: 65},
  //  role: {$in: [admin, editor]}, token: {$exists: true}}
}
```

Conditions on the same field merge into one operator document. A scalar equality followed by an operator becomes an explicit `$eq` next to that operator. `or` wraps the accumulated clauses in `$or`, and repeated `or` calls append rather than nest. `raw` merges an already-shaped filter for operators the fluent methods do not cover, such as `$expr` or `$elemMatch`.

Two reminders about MongoDB null semantics: `eq(field, null)` and `isNull(field)` also match documents where the field is missing. Use `exists(field, false)` or `isNotNull(field)` when presence matters.

### Updates with `MongoUpdate`

`MongoUpdate` supports `set`, `setOnInsert`, `unset`, `inc`, `mul`, `min`, `max`, `rename`, `currentDate`, `push`, `pushEach`, `addToSet`, `addToSetEach`, `pull`, `pullAll`, `popFirst`, `popLast`, `raw`, `build` and `isEmpty`.

```dart title="lib/updates.dart"
import 'package:jetleaf_data_mongo/mongo.dart';

void main() {
  final update = MongoUpdate()
      .set('lastSeen', DateTime.utc(2026, 1, 15))
      .inc('logins', 1)
      .push('tags', 'math')
      .addToSet('roles', 'admin')
      .unset('legacyFlag')
      .build();

  print(update);
}
```

The result nests each field under its operator:

```text
{$set: {lastSeen: 2026-01-15 00:00:00.000Z}, $inc: {logins: 1},
 $push: {tags: math}, $addToSet: {roles: admin}, $unset: {legacyFlag: }}
```

An empty update document is not valid on its own. Guard with `isEmpty()` before sending it to MongoDB.

### Pipelines with `MongoAggregation`

`MongoAggregation` supports `match`, `group`, `sort`, `limit`, `skip`, `project`, `unwind`, `lookup`, `addStage`, `build`, `isEmpty` and `size`. Stages stay in call order.

```dart title="lib/pipeline.dart"
import 'package:jetleaf_data_mongo/mongo.dart';

void main() {
  final pipeline = MongoAggregation()
      .match(MongoCriteria().eq('status', 'paid'))
      .group(r'$customerId', {
        'orders': {r'$sum': 1},
        'total': {r'$sum': r'$amount'},
      })
      .sort({'total': -1})
      .skip(5)
      .limit(10)
      .project({'total': 1, 'orders': 1})
      .unwind(
        r'$items',
        includeArrayIndex: 'index',
        preserveNullAndEmptyArrays: true,
      )
      .lookup(
        from: 'customers',
        localField: 'customerId',
        foreignField: '_id',
        as: 'customer',
      )
      .build();

  print(pipeline.length); // 8
}
```

`match` accepts a `MongoCriteria` or a plain filter map. `lookup` accepts either `localField`/`foreignField` or a `pipeline`, not both, and throws `IllegalArgumentException` when neither form is complete. `limit` and `skip` reject negative counts.

Use `addStage` for stages without a typed method, such as `$facet`, `$bucket` or `$out`.

## MongoTemplate

`MongoTemplate` is the high-level document API over a `DatabaseClient`. It accepts the fluent builders and forwards the built documents to the client's document capability. `MongoTemplate(client)` creates one; `MongoTemplate(client, executor: myExecutor)` also supplies an aggregation executor.

| Method | Result |
| --- | --- |
| `insert(collection, document)` | The stored document, including fields the client added such as `_id`. |
| `find(collection, {criteria, sort, limit, skip})` | Matching documents. |
| `findOne(collection, criteria, {sort})` | The first match, or `null`. |
| `update(collection, criteria, update)` | Number of modified documents. |
| `delete(collection, criteria)` | Number of deleted documents. |
| `count(collection, [criteria])` | Number of matches. |
| `distinct(collection, field, [criteria])` | Distinct values of one field. |
| `aggregate(collection, pipeline)` | Output documents from the aggregation executor. |
| `tail(collection, {criteria, awaitData, maxAwaitTimeMS})` | A stream from a tailable cursor. |
| `getClient()` | The client the template delegates to. |
| `getAggregationExecutor()` | The executor used by `aggregate`. |

`update` and `delete` behave like `updateMany` and `deleteMany`: `DocumentCapableClient` has no single-document variants. An empty criteria updates or deletes every document in the collection.

`distinct` is implemented by fetching every matching document and de-duplicating in memory. It transfers whole documents, uses Dart equality (so two structurally equal maps or lists are still distinct), does not reproduce BSON numeric equality, and reads a dotted field path as one literal key. Use a driver-backed aggregation executor when those limits matter.

### Using MongoTemplate in an application

The template is a pod like any other collaborator. The configuration below provides the MongoDB dialect, a document client and the template. This runnable version uses `InMemoryDocumentClient` so it needs no server; in production, replace `databaseClient()` with your driver's client.

```dart title="lib/people_application.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo/testing.dart';

@JetleafApplicationStarter()
class PeopleApplication {}

@Configuration()
class MongoConfig {
  @Pod()
  MongoDialect mongoDialect() => const MongoDialect();

  @Pod()
  DatabaseClient databaseClient() => InMemoryDocumentClient();

  @Pod()
  MongoTemplate mongoTemplate(DatabaseClient client) => MongoTemplate(client);
}
```

A service receives the template by constructor injection. The runner is another pod, so the container also injects the service into it.

```dart title="lib/people_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

@Service()
class PeopleService {
  final MongoTemplate _template;

  PeopleService(this._template);

  Future<void> seed() async {
    await _template.insert('people', {'name': 'Ada', 'age': 36, 'role': 'admin'});
    await _template.insert('people', {'name': 'Bob', 'age': 20, 'role': 'editor'});
  }

  Future<List<Map<String, Object?>>> admins() => _template.find(
        'people',
        criteria: MongoCriteria().eq('role', 'admin'),
        sort: {'age': -1},
      );

  Future<int> promoteAdmins() => _template.update(
        'people',
        MongoCriteria().eq('role', 'admin'),
        MongoUpdate().inc('age', 1).push('tags', 'promoted'),
      );

  Future<int> count() => _template.count('people');

  Future<List<Object?>> roles() => _template.distinct('people', 'role');

  Future<int> removeOlderThan(int age) =>
      _template.delete('people', MongoCriteria().gte('age', age));

  Future<List<Map<String, Object?>>> roleCounts() => _template.aggregate(
        'people',
        MongoAggregation().group(null, {'count': {r'$sum': 1}}),
      );
}

@Service()
@Order(10)
class PeopleRunner implements CommandLineRunner {
  final PeopleService _people;

  PeopleRunner(this._people);

  @override
  Future<void> run(List<String> args) async {
    await _people.seed();
    print('admins: ${await _people.admins()}');
    print('updated: ${await _people.promoteAdmins()}');
    print('count: ${await _people.count()}');
    print('roles: ${await _people.roles()}');
    print('deleted: ${await _people.removeOlderThan(30)}');
    print('aggregation: ${await _people.roleCounts()}');
  }

  @override
  int getOrder() => 10;
}
```

The entry point starts the application. `JetleafApplication.run` creates the context, invokes the runners and returns the context.

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:mongo_people/people_application.dart';

@JetleafEntry()
Future<void> main(List<String> args) async {
  await JetleafApplication.run(PeopleApplication(), args);
}
```

Run it with `dart run bin/main.dart`. The output shows the filter results, the updated count, the distinct roles, the deleted count and the aggregation document.

### Aggregation executors

`DatabaseClient` has no aggregation entry point because the pipeline language is driver-specific. `MongoTemplate.aggregate` therefore delegates to a `MongoAggregationExecutor`.

- `InMemoryMongoAggregationExecutor` is the default. It fetches the collection and runs the pipeline in Dart.
- `UnsupportedMongoAggregationExecutor` rejects every pipeline with `UnsupportedOperationException`.
- A driver adapter can implement `MongoAggregationExecutor` on top of the server's native `aggregate` command and inject it: `MongoTemplate(client, executor: myExecutor)`.

:::note
The in-memory executor supports `$match`, `$sort`, `$skip`, `$limit`, `$project`, `$unset`, `$addFields`/`$set`, `$group`, `$unwind`, `$count` and `$lookup`, plus a documented expression subset. Other stages throw `UnsupportedOperationException`. Inject a driver-backed executor for full server-side aggregation.
:::

## Index specifications

`MongoIndexSpecification` turns MongoDB index annotations into the two documents `createIndex` expects: the key specification and the options. `render()` produces a diagnostic `db.<collection>.createIndex(...)` string for logs, migration scripts and review.

The specification is a value object, so an application can expose it as a pod and inject it wherever an index statement is needed. Add this pod to the configuration from the previous section:

```dart title="lib/catalog_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

@Configuration()
class CatalogConfig {
  @Pod()
  MongoIndexSpecification userEmailIndex() => MongoIndexSpecification.indexed(
        'users',
        'email',
        const Indexed(name: 'idx_email', unique: true, sparse: true),
      );
}
```

A service receives the specification and the template by constructor injection:

```dart title="lib/catalog_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

@Service()
class CatalogService {
  final MongoTemplate _template;
  final MongoIndexSpecification _userEmailIndex;

  CatalogService(this._template, this._userEmailIndex);

  Future<Map<String, Object?>> seed() =>
      _template.insert('users', {'email': 'ada@example.com'});

  Map<String, Object?> keys() => _userEmailIndex.getKeys();

  Map<String, Object?> options() => _userEmailIndex.toOptions();

  String statement() => _userEmailIndex.render();
}
```

The rendered statement for this index is:

```text
db.users.createIndex({ "email": 1 }, { "name": "idx_email", "unique": true, "sparse": true })
```

The factories are:

| Factory | From |
| --- | --- |
| `MongoIndexSpecification.indexed(collection, field, [Indexed])` | A single-field ascending index. |
| `MongoIndexSpecification.compound(collection, CompoundIndex)` | A parsed `CompoundIndex.def`. |
| `MongoIndexSpecification.text(collection, {field: TextIndexed}, {name})` | A text index with per-field weights. |
| `MongoIndexSpecification.geoSpatial(collection, field, [GeoSpatialIndexed])` | A `2dsphere` index. |

Read the result with `getCollection()`, `getKeys()`, `getName()`, `isUnique()`, `isSparse()`, `getExpireAfterSeconds()`, `getWeights()` and `toOptions()`. `getDiagnostic()` is an alias for `render()`. `MongoIndexSpecification.parseCompoundDef(String)` parses the same `field: direction` grammar the compound factory uses and throws `IllegalArgumentException` for malformed definitions.

An index specification is data. Creating the index on a server is a separate step for your driver or a migration. Jetleaf does not apply entity indexes automatically for document dialects. See [Migrations](../migrations.md) for applying them as a versioned change.

## Repository flow with the in-memory testing client

A repository is declared the same way for MongoDB as for a relational engine. The entity carries the document annotations, and the repository extends `JetleafRepository`.

```dart title="lib/session.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'sessions')
@Document('sessions')
class Session {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @DBField('user_id')
  String? userId;

  @Indexed(expireAfterSeconds: 3600)
  DateTime? expiresAt;

  Session();
}

@Repository()
abstract class SessionRepository extends JetleafRepository<Session, String> {
  Future<List<Session>> findByUserId(String userId);
}
```

The dialect and client from the configuration in the template example are all the repository needs. The generated repository proxy is injected into a service:

```dart title="lib/session_service.dart"
import 'package:jetleaf/jetleaf.dart';

import 'session.dart';

@Service()
class SessionService {
  final SessionRepository _sessions;

  SessionService(this._sessions);

  Future<Session> start(String userId) =>
      _sessions.save(Session()..userId = userId);

  Future<Session?> load(String id) => _sessions.findById(id);

  Future<List<Session>> forUser(String userId) =>
      _sessions.findByUserId(userId);
}
```

The repository proxy is generated by `jl build`. Run it before starting the application, and the container resolves `SessionRepository` from the generated manifest.

The in-memory client also lets you assert what the repository sent, not only what came back. `client.recorder` keeps every `RecordedDocumentOperation`, with `kind`, `collection`, `filter`, `document`, `sort`, `limit`, `skip` and `extra`. Use `ofKind`, `onCollection`, `last`, `discardWhere`, `clear` and the `violations` list for contract checks.

`InMemoryDocumentClient` supports document CRUD, the offline filter language (equality and array containment, `$eq`, `$ne`, `$gt`, `$gte`, `$lt`, `$lte`, `$in`, `$nin`, `$exists`, `$regex`/`$options`, `$not`, `$all`, `$size`, `$elemMatch`, `$and`/`$or`/`$nor` and dotted paths), update operators, sorts, limits, skips, cursors, tailable streams and transactions with savepoints. It rejects SQL through `query` and `execute`. It does not model indexes.

## Document references and tailable cursors

`@DBRef` marks a property that stores a reference to another document instead of embedding it. The annotation has `field`, `lazy` (default `true`) and `collection`. `MongoDocumentReferenceConverter` writes the target's identifier into the reference column and rebuilds a stub on read. `MongoReferenceResolver` builds a `LazyReference` that loads the full target through a `LazyLoader`, checking the active `PersistenceContext` first and then the repository.

The stored column is `<snake_case property>_id` by default. A read returns an identifier-only stub; it does not embed the target document.

`@Tailable` marks a query method that should use a tailable cursor, with `awaitData` and `maxAwaitTimeMS`. `MongoTemplate.tail` routes to a client that implements `TailableDocumentClient` and throws `UnsupportedOperationException` otherwise. The repository proxy does not consult the annotation yet, so a derived stream method is not tailable only because it is annotated.

## Auto-configuration and migration

`MongoAutoConfiguration` is the MongoDB auto-configuration pod. Its name is `jetleaf.data.mongo.configuration`. It registers:

| Pod | Pod name | Condition |
| --- | --- | --- |
| `mongoDialectContributor` | `jetleaf.data.mongoDialectContributor` | No existing `MongoDialectContributor`. |
| `mongoTemplate` | `jetleaf.data.mongoTemplate` | No existing `MongoTemplate`, and both `MongoDialect` and `DatabaseClient` are present. |
| `mongoMigrationPlatform` | `jetleaf.data.mongoMigrationPlatform` | `MongoDialect` is present. |
| `mongoDataConfigurer` | Derived from the method name | `MongoDialect` is present. |

`MongoDialectContributor` registers `mongodb` and its `mongo` alias with a `ConfigurableDialectRegistry`, registers a URL pattern matching `mongo`, and registers the package name `data_mongo` with `DataPackageNames`.

`MongoMigrationPlatform` implements `MigrationPlatform` for any `DocumentDialect`. It supplies a `DocumentMigrationHistoryRepository` stored in the collection named by `MigrationProperties.table`, a no-op lock manager, no entity-driven generator and no SQL initialization. History is therefore stored as documents, and concurrent migration runs are not serialized by the platform itself.

## Configuration

The package has no configuration properties of its own. You configure it through pods:

| Pod type | Purpose |
| --- | --- |
| `MongoDialect` (as `DatabaseDialect`) | Selects the MongoDB engine for repositories. `MongoDialectContributor` can also register it in the dialect registry. |
| `DatabaseClient` | Executes the rendered document operations. Use a driver in production and `InMemoryDocumentClient` in tests. |
| `MongoTemplate` | The document API your services inject. Optional when `MongoAutoConfiguration` can create it from the dialect and client. |
| `MongoAggregationExecutor` | Optional strategy passed to `MongoTemplate` when the default in-memory executor is not what you want. |

The `MongoConfig`, `CatalogConfig` and `SessionConfig` classes in the examples above show the three required pods. Registering a `DatabaseDialect` pod is how repositories select the MongoDB engine. Without one, the repository factory falls back to SQLite, as described in [Dialects, clients, and pooling](../dialects.md).

Connection settings such as the URI, database name, pool size and timeouts belong to the driver, not to this package. The MongoDB driver binds them under `jetleaf.data.mongo`.

## Extension points

| Extend or implement | To |
| --- | --- |
| `AbstractDocumentDialect` | Build another document dialect, or a MongoDB variant with different rendering. `MongoDialect` itself is `final`. |
| `DocumentTypeMapper` / `MongoTypeMapper` | Supply different value conversions. |
| `MongoAggregationExecutor` | Run pipelines on a server, or wrap another strategy. |
| `TailableDocumentClient` | Add tailable-cursor support to a client. |
| `DatabaseClient` (document capability) | Connect the template and repositories to a real store. |
| `DataConfigurer` | Register converters at startup; `MongoDataConfigurer` does this for `@DBRef`. |
| `MigrationPlatform` | Offer a different migration history or locking strategy. |

## Capabilities and limitations

| Capability | Detail |
| --- | --- |
| Dialect rendering | Filters, sorts, insert/update documents, id filters, diagnostic DDL and `createIndex` strings. |
| Query execution | Through a `DatabaseClient`; the template adds document operations, not transport. |
| Aggregation | In-memory by default; inject an executor for server-side behavior. |
| Indexes | Rendered as key and option documents; not applied automatically. |
| References | `@DBRef` stores the target identifier and reads back a stub; resolve it with `MongoReferenceResolver`. |
| Tailable cursors | Available only when the client implements `TailableDocumentClient`. |
| Transactions | A client capability. The in-memory client models begin, commit, rollback and savepoints. |
| Migration | Document history, no-op locking, no generator, no SQL initialization. |
| Field naming | `@Column` wins over `@DBField` when both are present. |
| Lazy loading | `@Lazy` drives generated accessors; a plain document read stays eager. |

A few limits are easy to hit:

- `@DBRef` reads do not embed the target. Only the identifier is stored.
- `@Transactional` needs the generated interception proxy. Without it, the annotation has no effect and the method runs without a transaction.
- Lazy collections are not hydrated by a plain read. Use `fetchCollections` or the generated accessors.
- Declared native document queries must decode to a JSON object: a filter, an envelope with `filter`/`sort`/`limit`/`skip`, or `filter` plus `update` for `@Modifying`. Bound values without a JSON representation throw `IllegalArgumentException`.

## Testing

Run the package suite:

```sh
dart test
```

The suite covers the dialect, criteria, update, aggregation, template, index specification, reference mapping, auto-configuration and the in-memory client. It needs no MongoDB server.

Run the offline tour:

```sh
dart run example/main.dart
```

The example runs the criteria, update, aggregation, template and index demos and exits with code `1` if any demo fails.

For application tests, `InMemoryDocumentClient` is the reusable double. It is deterministic, keeps documents in insertion order, records every operation, and exposes `collections`, `documentsOf(collection)`, `sizeOf(collection)`, `seed`, `reset`, `beginCount`, `commitCount`, `rollbackCount`, `closeCount`, `readOnlyFlag`, `inTransaction` and `savepointNames` for assertions.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| Repositories behave like SQLite | No `DatabaseDialect` pod registered | Register `MongoDialect`. |
| `UnsupportedOperationException` on a document call | The client does not implement the document capability | Implement it in the driver adapter. |
| `UnsupportedOperationException` from `aggregate` | The pipeline uses a stage the executor does not support, or the executor is `UnsupportedMongoAggregationExecutor` | Inject a driver-backed `MongoAggregationExecutor`. |
| `UnsupportedOperationException` from `tail` | The client does not implement `TailableDocumentClient` | Use a client with tailable-cursor support. |
| Filter matches more documents than expected | `eq(field, null)` or `isNull` also matches a missing field | Add `exists(field)` or use `isNotNull`. |
| `Owner` reference has only an id | `@DBRef` stores the identifier, not the target | Resolve it with `MongoReferenceResolver`. |
| Update throws `IllegalArgumentException` | Empty update document | Guard with `MongoUpdate.isEmpty()`. |
| Index never appears in MongoDB | The specification was rendered but not applied | Create the index through the driver or a migration. |
| Migration runs overlap | The migration platform uses a no-op lock manager | Serialize runs in your deployment. |
| Wrong values after a read | A converter is missing for a custom type | Register a `TypeConverter` through a `DataConfigurer`. |

For the driver side, including connection configuration and pooling, see [MongoDB driver](./mongo_driver.md). For the data model behind these APIs, see [MongoDB](../mongodb.md), [Repositories](../repositories.md), [Queries](../queries.md), [Migrations](../migrations.md) and [Transactions](../transactions.md).
