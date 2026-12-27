---
title: MongoDB
description: "Use the document engine: collection mapping, filter and update builders, MongoTemplate and indexes."
---

# MongoDB

MongoDB is supported through the document engine in `jetleaf_data_mongo`. The
programming model does not change: entities, repositories, derived queries and
transactions are the same. What changes is the engine underneath. Tables become
collections, rows become documents, and SQL DDL no longer applies.

This page covers the document path and its boundaries.

## Documents instead of tables

An `@Entity` maps a Dart class to a collection document. `MongoDialect` renders
repository query models as document filters and uses collection names in place
of table names. `MongoTypeMapper` maps Dart types to BSON-friendly values.

The relational features that depend on DDL mostly do not apply:

- Automatic schema synchronization is skipped for document dialects, so
  `ddl-auto` has no effect.
- `MongoDialect` can still render commands: `buildCreateTableQuery` returns
  `db.createCollection(...)`, `buildDropTableQuery` returns a drop, and
  `buildCreateIndexQuery` returns a real `createIndex(...)`. A `SchemaGenerator`
  or a migration can apply them; `AutoSchemaSynchronizer` does not.
- Entity indexes are not applied automatically. Render them with
  `MongoIndexSpecification` or create them in MongoDB yourself.
- Migrations use the same engine: `MigrationOperations` also exposes document
  operations, and the history is stored as documents. The migration path has no
  transaction on document clients.

## Register the dialect

```dart title="lib/mongo_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

@Configuration()
class MongoConfig {
  @Pod()
  DatabaseDialect dialect() => const MongoDialect();
}
```

`MongoAutoConfiguration` is the MongoDB auto-configuration pod. When it is
active it registers `MongoDialectContributor`, creates a `MongoTemplate` when a
`MongoDialect` and a `DatabaseClient` exist, and exposes the migration platform.
`MongoDialectContributor` registers `mongodb`/`mongo` and the URL pattern with a
`ConfigurableDialectRegistry`.

Registering a `DatabaseDialect` pod is the selection mechanism. Without one,
the repository factory asks the shared registry for `sqlite`, so with
`jetleaf_data_sql` active repositories run SQLite; register `MongoDialect` to
use MongoDB.

## Implement the document client

The dialect renders filters. The client executes them. Extend `DatabaseClient`
and implement the document operations:

- `insertDocument`
- `findDocuments`
- `updateDocuments`
- `deleteDocuments`
- `countDocuments`

Their default implementations throw `UnsupportedOperationException`, so an
incomplete client fails clearly rather than silently. `findDocuments` accepts
`sort`, `limit` and `skip`. A driver package such as `mongo_dart` supplies the
connection (a URL like `mongodb://host:27017/db`); the adapter belongs to your
application, as it does for every database. The dialect's `getSql()` output is a
shell-style diagnostic string; `getDocument()` is the filter that actually
executes.

For tests and examples, `package:jetleaf_data_mongo/testing.dart` exports
`InMemoryDocumentClient`, a `DatabaseClient` and `TailableDocumentClient` backed
by Dart collections. It supports document CRUD, filters, sorts, limits,
cursors, tailable streams, transactions and savepoints, exposes `collections`,
`documentsOf(collection)` and `sizeOf(collection)`, and records operations
through `DocumentOperationRecorder` and `RecordedDocumentOperation`.

## Document annotations

A document entity uses the same `@Entity` mapping as a relational entity, plus
document annotations:

| Annotation | Defined in | Purpose |
| --- | --- | --- |
| `@Document(collection)` | `jetleaf_data` | Names the collection. Used when neither `@Table` nor `@Entity(tableName:)` supplies a name. |
| `@DBField(name)` | `jetleaf_data` | Names the stored document field. |
| `@Indexed(name:, unique:, sparse:, expireAfterSeconds:)` | `jetleaf_data` | Single-field index. |
| `@CompoundIndex(def:, unique:, sparse:, expireAfterSeconds:)` | `jetleaf_data` | Multi-field index; `def` is a string such as `"{'lastName': 1, 'firstName': -1}"`. |
| `@TextIndexed(weight)` | `jetleaf_data` | Text index field and its weight. |
| `@GeoSpatialIndexed(min:, max:, bits:, sparse:, name:)` | `jetleaf_data` | Geospatial index. |
| `@DBRef(field:, lazy:, collection:)` | `jetleaf_data_mongo` | Stores a reference to another document. |
| `@Tailable(awaitData:, maxAwaitTimeMS:)` | `jetleaf_data_mongo` | Marks a query method as a tailable cursor. |

`@DBRef` stores the target identifier in a reference column
(`<snake_case property>_id` by default) and rebuilds an identifier-only stub on
read. `MongoReferenceResolver` resolves the full target lazily through the
persistence layer. `MongoDocumentReferenceConverter` handles the identifier
conversion.

```dart title="lib/article.dart"
@Entity()
@Document('articles')
@CompoundIndex(def: "{'slug': 1, 'publishedAt': -1}")
class Article {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @DBField('headline')
  String title = '';

  @Indexed(unique: true)
  String slug = '';

  @GeoSpatialIndexed()
  GeoPoint? location;

  @CreatedDate()
  DateTime? createdAt;

  Article();
}
```

## Entities and repositories

```dart title="lib/article_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Repository()
abstract class ArticleRepository extends JetleafRepository<Article, String> {
  Future<Article?> findBySlug(String slug);

  Future<List<Article>> findByTitleContaining(String text);

  @Tailable()
  Stream<Article> watchPublished();
}
```

The [query grammar](./queries.md) is the same. The dialect turns the resulting
predicate into a document filter. A declared query on a document store is
translated from JQL to a filter, or executed as JSON when `nativeQuery: true`.

## Builders

The three fluent builders are mutable and return `this` from each call.
`build()` returns an independent copy.

### `MongoCriteria`

`eq`, `ne`, `gt`, `gte`, `lt`, `lte`, `between`, `inList`, `notIn`, `exists`,
`regex`, `contains`, `startsWith`, `endsWith`, `isNull`, `isNotNull`, `and`,
`or`, `raw`, then `build()`. Conditions on the same field merge into one
operator document.

```dart title="lib/filters.dart"
final filter = MongoCriteria()
    .eq('status', 'active')
    .gte('age', 18)
    .lt('age', 65)
    .inList('role', ['admin', 'editor'])
    .exists('token')
    .build();
// {status: active, age: {$gte: 18, $lt: 65}, role: {$in: [...]}, token: {$exists: true}}
```

`contains`, `startsWith` and `endsWith` escape the value and can ignore case.
`or` wraps the clauses in `$or`; `and` deep-merges. `raw` is the escape hatch for
operators the builder does not model.

### `MongoUpdate`

`set`, `setOnInsert`, `unset`, `inc`, `mul`, `min`, `max`, `rename`,
`currentDate`, `push`, `pushEach`, `addToSet`, `addToSetEach`, `pull`, `pullAll`,
`popFirst`, `popLast`, `raw`, then `build()`.

```dart title="lib/updates.dart"
final update = MongoUpdate()
    .set('lastSeen', DateTime.now())
    .inc('logins', 1)
    .push('tags', 'math')
    .addToSet('roles', 'admin')
    .unset('legacyFlag')
    .build();
```

### `MongoAggregation`

`match`, `group`, `sort`, `limit`, `skip`, `project`, `unwind`, `lookup`,
`addStage`, then `build()`, which returns the ordered list of stage documents.

```dart title="lib/pipeline.dart"
final pipeline = MongoAggregation()
    .match(MongoCriteria().eq('status', 'paid').build())
    .group(r'$customerId', {
      'orders': {r'$sum': 1},
      'total': {r'$sum': r'$amount'},
    })
    .sort({'total': -1})
    .limit(10)
    .build();
```

## Rendering query criteria

`MongoDialect.renderQuery` accepts the same `QueryCriteria` as a SQL dialect
and fills the document instead of the SQL text:

```dart title="lib/render.dart"
final metadata = EntityMetadataRegistry.instance.get<AppUser>();
const dialect = MongoDialect();

final criteria = QueryCriteria.select(
  metadata: metadata,
  predicate: CompositeCriterion.and([
    PartCriterion(const Part(property: 'status', operator: PartOperator.equals)),
    PartCriterion(const Part(property: 'age', operator: PartOperator.greaterThanEqual)),
  ]),
  values: ['active', 18],
  sort: Sort.by([SortOrder.desc('age')]),
  limit: 20,
);

final rendered = dialect.renderQuery(criteria);
print(rendered.getSql());      // diagnostic statement
print(rendered.getDocument()); // {status: active, age: {$gte: 18}}
```

## `MongoTemplate`

`MongoTemplate(client, {executor})` is the document CRUD facade:

```dart title="lib/people.dart"
final client = InMemoryDocumentClient();
final template = MongoTemplate(client);

await template.insert('people', {'name': 'Ada', 'age': 36, 'role': 'admin'});

final admins = await template.find(
  'people',
  criteria: MongoCriteria().eq('role', 'admin'),
  sort: {'age': -1},
);

final updated = await template.update(
  'people',
  MongoCriteria().eq('role', 'admin'),
  MongoUpdate().set('role', 'owner').inc('age', 1),
);

final removed = await template.delete('people', MongoCriteria().gte('age', 40));
```

| Method | Purpose |
| --- | --- |
| `insert(collection, document)` | Inserts and returns the stored document. |
| `find(collection, {criteria, sort, limit, skip})` | Reads matching documents. |
| `findOne(collection, criteria, {sort})` | Reads one document or `null`. |
| `update(collection, criteria, update)` | Updates and returns the affected count. |
| `delete(collection, criteria)` | Deletes and returns the affected count. |
| `count(collection, [criteria])` | Counts documents. |
| `distinct(collection, field, [criteria])` | Distinct values. |
| `aggregate(collection, pipeline)` | Runs a pipeline through the aggregation executor. |
| `tail(collection, {criteria, awaitData, maxAwaitTimeMS})` | Tailable stream. |

`MongoAggregationExecutor` runs a pipeline. `InMemoryMongoAggregationExecutor`
is the default and supports `$match`, `$sort`, `$skip`, `$limit`, `$project`,
`$unset`, `$addFields`/`$set`, `$group`, `$unwind`, `$count`, `$lookup` and a
documented expression subset. `UnsupportedMongoAggregationExecutor` rejects
aggregation explicitly when a driver must not run it.

## Index specifications

`MongoIndexSpecification` turns annotations into the key and option documents
that `createIndex` expects:

```dart title="lib/indexes.dart"
final spec = MongoIndexSpecification.compound(
  'articles',
  CompoundIndex(def: "{'slug': 1, 'publishedAt': -1}", unique: true),
);

print(spec.getKeys());    // {slug: 1, publishedAt: -1}
print(spec.toOptions());   // {unique: true}
print(spec.render());     // db.articles.createIndex({...}, {...})
```

The factories are `indexed`, `compound`, `text` and `geoSpatial`. `parseCompoundDef`
turns the `def` string into a key document.

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

This example runs without a MongoDB server by using `InMemoryDocumentClient`
from `package:jetleaf_data_mongo/testing.dart`.

```dart title="lib/article.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Document('articles')
class Article {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @DBField('headline')
  String title = '';

  @Indexed(unique: true)
  String slug = '';

  Article();
}

@Repository()
abstract class ArticleRepository extends JetleafRepository<Article, String> {
  Future<Article?> findBySlug(String slug);
}
```

```dart title="lib/article_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

import './article.dart';

@Service()
class ArticleService {
  ArticleService(this._articles, this._template);

  final ArticleRepository _articles;
  final MongoTemplate _template;

  Future<Article> create(String slug, String title) {
    return _articles.save(Article()
      ..slug = slug
      ..title = title);
  }

  Future<List<Map<String, Object?>>> recent() => _template.find(
        'articles',
        criteria: MongoCriteria().exists('slug'),
        sort: {'slug': 1},
        limit: 20,
      );
}
```

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo/testing.dart';

@Configuration()
class DataConfig {
  @Pod()
  DatabaseDialect databaseDialect() => const MongoDialect();

  @Pod()
  DatabaseClient databaseClient() => InMemoryDocumentClient();

  @Pod()
  MongoTemplate mongoTemplate(DatabaseClient client) => MongoTemplate(client);
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/article_service.dart';
import 'package:my_app/data_config.dart';

@JetleafApplicationStarter()
class MongoApplication implements CommandLineRunner {
  MongoApplication(this._articles);

  final ArticleService _articles;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    await _articles.create('hello', 'Hello');
    print(await _articles.recent());
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    MongoApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

Replace `InMemoryDocumentClient` with your MongoDB-backed `DatabaseClient` in
production. The dialect, repository and template stay the same.

## What changes in practice

| Concern | Relational | MongoDB |
| --- | --- | --- |
| Schema | Tables, columns, DDL | Collections, documents, no DDL |
| Joins | Supported by JQL and native SQL | Not applicable; embed or duplicate data for the read |
| Migrations | Applied to the schema inside a transaction | `up()` can run SQL or document operations; bookkeeping is stored as documents, without a transaction |
| Transactions | Managed by the transaction manager | Depends on the deployment and the client |
| Indexes | Entity metadata and migrations | Rendered by `MongoIndexSpecification`, not applied automatically |

Transactions are the important caveat. MongoDB transactions require a
deployment that supports them (replica sets or sharded clusters) and a client
that implements the transaction methods. Check both before relying on
`@Transactional` for the document path. See [Transactions](./transactions.md)
for the interceptor model.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Repositories silently use SQLite | No `MongoDialect` pod registered | Register `MongoDialect` |
| `UnsupportedOperationException` | The client does not implement document operations | Implement them in your adapter |
| Query returns nothing | Wrong collection name or filter field | Check the entity and property names |
| Nested data is missing | The document shape differs from the entity fields | Align the entity with the stored shape |
| Rollback does nothing | Deployment or driver lacks transaction support | Use a transaction-capable deployment and client |
| Slow queries | No indexes in MongoDB | Create indexes on the queried fields |
| Aggregation rejected | The executor is `UnsupportedMongoAggregationExecutor` | Inject a supporting executor |

For entity mapping see [Entities](./entities.md). For geospatial values and
indexes see [Geospatial support](./geospatial.md). For the execution contracts
see [Dialects](./dialects.md).
