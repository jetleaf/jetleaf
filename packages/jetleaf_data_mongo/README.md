# Jetleaf Data Mongo

[![pub package](https://img.shields.io/pub/v/jetleaf_data_mongo.svg?logo=dart&logoColor=white)](https://pub.dev/packages/jetleaf_data_mongo)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](https://github.com/jetleaf/jetleaf/blob/main/LICENSE)

The document engine of Jetleaf Data: the MongoDB dialect, fluent criteria,
update and aggregation builders, a document template, index specifications and
an in-memory document client for tests.

## Contents

- [What this package is](#what-this-package-is)
- [Package relationship](#package-relationship)
- [Installation](#installation)
- [Quick start](#quick-start)
- [Core concepts](#core-concepts)
- [Examples](#examples)
- [Caveats and limitations](#caveats-and-limitations)
- [Testing](#testing)
- [Resources](#resources)
- [License](#license)

## What this package is

`jetleaf_data_mongo` implements the document side of `jetleaf_data`. It renders
`QueryCriteria` into BSON-shaped filter and update documents, maps Dart field
types to BSON types, builds aggregation pipelines, executes document CRUD
through `MongoTemplate`, and turns MongoDB index annotations into key and option
documents.

It ships no live MongoDB driver. `InMemoryDocumentClient` in
`package:jetleaf_data_mongo/testing.dart` is a `DatabaseClient` backed by Dart
collections for tests and examples.

## Package relationship

```text
jetleaf_data_mongo  →  jetleaf_data  →  jetleaf_core
```

- `jetleaf_data` owns the engine-neutral contracts (`DatabaseDialect`,
  `RenderedQuery`, `DocumentDialect`, `DocumentTypeMapper`, entity metadata,
  repositories, paging, transactions, migration engine) and the document
  annotations.
- `jetleaf_data_mongo` supplies `MongoDialect`, `MongoTypeMapper`,
  `MongoTemplate`, the builders, index specifications, the MongoDB migration
  platform and the testing client.
- `jetleaf_data` never imports `jetleaf_data_mongo`.

What re-exports what:

| Library | Re-exports |
| --- | --- |
| `package:jetleaf_data_mongo/jetleaf_data.dart` | The whole `package:jetleaf_data/jetleaf_data.dart` API. |
| `package:jetleaf_data_mongo/document.dart` | The core `document.dart` contracts plus `AbstractDocumentDialect`. |
| `package:jetleaf_data_mongo/mongo.dart` | `document.dart`, selected driver types (`DatabaseClient`, `QueryResult`, `RowCursor`, ...), the document annotations used in its signatures, and the MongoDB implementation. |
| `package:jetleaf_data_mongo/jetleaf_data_mongo.dart` | `document.dart` and `mongo.dart`. |
| `package:jetleaf_data_mongo/testing.dart` | `InMemoryDocumentClient`, `DocumentOperationRecorder`, `RecordedDocumentOperation`. |

## Installation

```yaml
dependencies:
  jetleaf_data: ^2.3.0
  jetleaf_data_mongo: ^1.0.0
```

```sh
dart pub get
```

## Quick start

```dart
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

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
print(rendered.getDocument()); // { status: 'active', age: { $gte: 18 } }
```

`EntityMetadataRegistry.instance.get<AppUser>()` needs the AOT registry from
`dart run jetleaf_tools build`. The builders below need no metadata and run
offline:

```dart
final filter = MongoCriteria()
    .eq('status', 'active')
    .gte('age', 18)
    .inList('role', ['admin', 'editor'])
    .build();
```

## Core concepts

### Document dialect

`DocumentDialect` extends `DatabaseDialect` and returns `false` from
`isRelational()`. A `RenderedQuery` carries both a diagnostic SQL string and a
structured `Map<String, Object?>` document; `getDocument()` returns the filter
or update for document engines and `null` for relational output.
`AbstractDocumentDialect` is the base class that `MongoDialect` extends, with
`formatDebugDocument` / `debugDocument` helpers.

`MongoDialect` has the name `mongodb`. `MongoTypeMapper` extends
`DocumentTypeMapper` and maps Dart values to BSON-friendly types.

### Collections and annotations

A document entity uses the same `@Entity` mapping as a relational entity, plus
document annotations:

| Annotation | Purpose |
| --- | --- |
| `@Document(collection)` | Names the collection. The metadata builder uses it when neither `@Table` nor `@Entity(tableName:)` supplies a name. |
| `@DBField(name)` | Names the stored document field. |
| `@Indexed` | Declares a single-field index with `name`, `unique`, `sparse`, `expireAfterSeconds`. |
| `@CompoundIndex` | Declares a multi-field index with a `def` such as `"{'lastName': 1, 'firstName': -1}"`. |
| `@TextIndexed(weight)` | Declares a text index field and its weight. |
| `@GeoSpatialIndexed` | Declares a geospatial index with `min`, `max`, `bits`, `sparse`, `name`. |
| `@DBRef` | Stores a reference to another document: `field`, `lazy` (default `true`), `collection`. |
| `@Tailable` | Marks a query method as a tailable cursor with `awaitData` and `maxAwaitTimeMS`. |

`@Document`, `@DBField`, `@Indexed`, `@CompoundIndex`, `@TextIndexed` and
`@GeoSpatialIndexed` are defined in `jetleaf_data`; `@DBRef` and `@Tailable` are
defined here.

`@DBRef` stores the target identifier in a reference column (`<snake_case
property>_id` by default) and rebuilds an identifier-only stub on read. An eager
reference is then completed by the repository through
`DocumentReferenceResolver`; a lazy one is resolved by `MongoReferenceResolver`
through the persistence layer when its accessor runs.

### Builders

- `MongoCriteria` builds filters: `eq`, `ne`, `gt`, `gte`, `lt`, `lte`,
  `between`, `inList`, `notIn`, `exists`, `regex`, `contains`, `startsWith`,
  `endsWith`, `isNull`, `isNotNull`, `and`, `or`, `raw`, then `build()`.
  Conditions on the same field merge into one operator document.
- `MongoUpdate` builds update documents: `set`, `setOnInsert`, `unset`, `inc`,
  `mul`, `min`, `max`, `rename`, `currentDate`, `push`, `pushEach`, `addToSet`,
  `addToSetEach`, `pull`, `pullAll`, `popFirst`, `popLast`, `raw`, then
  `build()`.
- `MongoAggregation` builds pipelines: `match`, `group`, `sort`, `limit`,
  `skip`, `project`, `unwind`, `lookup`, `addStage`, then `build()`, which
  returns the ordered list of stage documents.

All three are mutable builders that return `this` from each call. `build()`
returns an independent copy.

### Template and aggregation executor

`MongoTemplate(client, {executor})` exposes:

```text
insert(collection, document)
find(collection, {criteria, sort, limit, skip})
findOne(collection, criteria, {sort})
update(collection, criteria, update)
delete(collection, criteria)
count(collection, [criteria])
distinct(collection, field, [criteria])
aggregate(collection, pipeline)
tail(collection, {criteria, awaitData, maxAwaitTimeMS})
```

`MongoAggregationExecutor` runs a pipeline. `InMemoryMongoAggregationExecutor`
is the default and supports `$match`, `$sort`, `$skip`, `$limit`, `$project`,
`$unset`, `$addFields`/`$set`, `$group`, `$unwind`, `$count`, `$lookup` and a
documented expression subset. `UnsupportedMongoAggregationExecutor` rejects
aggregation explicitly when a driver must not run it.

### Index specifications

`MongoIndexSpecification` turns annotations into the key and option documents
that `createIndex` expects:

```dart
MongoIndexSpecification.indexed(collection, field, indexedAnnotation)
MongoIndexSpecification.compound(collection, compoundAnnotation)
MongoIndexSpecification.text(collection, {field: TextIndexed(...)})
MongoIndexSpecification.geoSpatial(collection, field, geoSpatialAnnotation)
```

`getKeys()`, `toOptions()`, `render()` and the static `parseCompoundDef(String)`
expose the result.

### Auto-configuration and migration

`MongoAutoConfiguration` is the MongoDB auto-configuration pod. It registers
`MongoDialectContributor`, creates a `MongoTemplate` when a `MongoDialect` and a
`DatabaseClient` exist, and exposes the migration platform. Pod names include
`jetleaf.data.mongo.configuration`, `jetleaf.data.mongoTemplate`,
`jetleaf.data.mongoMigrationPlatform` and `jetleaf.data.mongoDialectContributor`.

`MongoDialectContributor` registers `mongodb` / `mongo` and the URL pattern with
a `ConfigurableDialectRegistry`.

`MongoMigrationPlatform` implements `MigrationPlatform` for
`DocumentDialect`s and supplies the document history repository to the core
migration engine.

### Testing client

`InMemoryDocumentClient` implements `DatabaseClient` and
`TailableDocumentClient` over Dart collections. It supports document CRUD,
filters, sorts, limits, cursors, tailable streams, transactions and savepoints.
It exposes its `collections`, `documentsOf(collection)` and
`sizeOf(collection)`, plus a `DocumentOperationRecorder` that records every
operation for assertions.

## Examples

### 1. Build a filter and an update

```dart
import 'package:jetleaf_data_mongo/mongo.dart';

final filter = MongoCriteria()
    .eq('status', 'active')
    .gte('age', 18)
    .lt('age', 65)
    .inList('role', ['admin', 'editor'])
    .exists('token')
    .build();

final update = MongoUpdate()
    .set('lastSeen', DateTime.now())
    .inc('logins', 1)
    .push('tags', 'math')
    .addToSet('roles', 'admin')
    .unset('legacyFlag')
    .build();
```

### 2. Build an aggregation pipeline

```dart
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
    .unwind(r'$items', includeArrayIndex: 'index', preserveNullAndEmptyArrays: true)
    .lookup(
      from: 'customers',
      localField: 'customerId',
      foreignField: '_id',
      as: 'customer',
    )
    .build();
```

### 3. Run CRUD through the template over the in-memory client

```dart
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:jetleaf_data_mongo/testing.dart';

final client = InMemoryDocumentClient();
final template = MongoTemplate(client);

await template.insert('people', {'name': 'Ada', 'age': 36, 'role': 'admin'});
await template.insert('people', {'name': 'Bob', 'age': 20, 'role': 'editor'});

final admins = await template.find(
  'people',
  criteria: MongoCriteria().eq('role', 'admin'),
  sort: {'age': -1},
  limit: 10,
);

await template.update(
  'people',
  MongoCriteria().eq('role', 'admin'),
  MongoUpdate().inc('age', 1).push('tags', 'promoted'),
);

final total = await template.count('people');
await template.delete('people', MongoCriteria().gte('age', 40));

final rows = await template.aggregate(
  'people',
  MongoAggregation().group(null, {'count': {r'$sum': 1}}),
);
```

### 4. Describe indexes from annotations

```dart
final emailIndex = MongoIndexSpecification.indexed(
  'users',
  'email',
  const Indexed(name: 'idx_email', unique: true, sparse: true, expireAfterSeconds: 3600),
);
print(emailIndex.getKeys());
print(emailIndex.toOptions());
print(emailIndex.render());

final compound = MongoIndexSpecification.compound(
  'users',
  const CompoundIndex(name: 'idx_name', def: "{'lastName': 1, 'firstName': -1}"),
);

final text = MongoIndexSpecification.text('articles', {
  'title': const TextIndexed(5),
  'body': const TextIndexed(),
}, name: 'idx_text');
```

### 5. Map a document entity and repository

```dart
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

@Entity()
@Table(name: 'mongo_sessions')
@Document('mongo_sessions')
@CompoundIndex(name: 'idx_session_user_started', def: "{'user_id': 1, 'started_at': -1}", sparse: true)
class MongoSession {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @DBField('user_id')
  String? userId;

  @Indexed(name: 'idx_session_token', unique: true, sparse: true)
  @DBField('session_token')
  String? token;

  @Indexed(sparse: true, expireAfterSeconds: 3600)
  DateTime? expiresAt;

  @TextIndexed(5)
  String? title;

  @DBRef()
  AppUser? owner;

  @Lazy()
  @ManyToOne(targetEntity: ClassType<AppUser>())
  AppUser? lastEditor;

  DateTime? startedAt;

  MongoSession();
}

@Repository()
abstract class MongoSessionRepository extends JetleafRepository<MongoSession, String> {
  Future<List<MongoSession>> findByUserId(String userId);
}
```

## Caveats and limitations

- **No live MongoDB driver ships here.** `InMemoryDocumentClient` is a test
  double, not a server. A production application supplies a real
  `DatabaseClient` implementation.
- **`@Column` wins over `@DBField`.** When both are present, the mapping uses
  the `@Column` name. A field with only `@DBField` uses that name.
- **`@DBRef` is resolved after a read.** The stored field holds the target
  identifier (`<snake_case property>_id` by default). A read first rebuilds an
  identifier stub, then the repository resolves eager references through
  `DocumentReferenceResolver` (persistence context first, then the same client),
  caching per pass and terminating cycles. A `lazy = true` reference keeps the
  stub and is loaded through `MongoReferenceResolver` and `LazyReference` by the
  generated accessor. A missing target becomes `null` when the reference column
  is nullable and throws `EntityMappingException` when it is not. Without a
  resolver or repository the converter's identifier stub is the offline
  fallback; the target document is never embedded.
- **`@Lazy` does not make a read lazy by itself.** It drives generated
  asynchronous accessors. A plain document read stays eager, and `@Lazy` is not
  consulted by the document fetch path.
- **Declared queries on documents use document forms.** `@Query` runs on
  document dialects when it is JQL or a native JSON document. A native document
  query must decode to a JSON object: a filter, an envelope with
  `filter`/`sort`/`limit`/`skip`, or `filter` + `update` for `@Modifying`.
  Bound values are JSON-encoded, so values without a JSON representation throw
  `IllegalArgumentException`.
- **`@Tailable` needs a tailable-capable client.** `MongoTemplate.tail` and a
  repository `Stream` method annotated with `@Tailable` both route to a
  `TailableQueryClient` (the engine-neutral contract that
  `TailableDocumentClient` extends). When the active client cannot tail, the
  call throws `UnsupportedOperationException` naming the client; a relational
  dialect is rejected the same way. `InMemoryDocumentClient` is a working
  reference implementation.
- **Aggregation is in-memory by default.** `InMemoryMongoAggregationExecutor`
  implements a documented subset of stages and expressions. Inject a
  driver-backed executor for full server-side aggregation, or
  `UnsupportedMongoAggregationExecutor` to reject it.
- **`@Transactional` needs the interception proxy.** The interceptor matches
  when the pod is wrapped by the generated interception proxy. If that proxy is
  not registered in the runtime subclass registry, the annotation has no effect
  and the method runs without a transaction. Direct
  `DataSourceTransactionManager` use works.
- **Transactions are a client capability.** The in-memory client models
  begin/commit/rollback and savepoints; a real driver must implement them.
- **Lazy collection hydration is explicit.** A plain read fills eager
  collections and requested fetch paths, not lazy collections. Use
  `fetchCollections` or the generated accessors.

## Testing

```sh
dart test
```

The suite covers the dialect, criteria, update, aggregation, template, index
specification, reference mapping, auto-configuration and the in-memory client.
It needs no MongoDB server.

The example runs every demo offline:

```sh
dart run example/main.dart
```

## Resources

| Resource | Link |
| --- | --- |
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Data documentation | [jetleaf.hapnium.com/docs/data](https://jetleaf.hapnium.com/docs/data) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

Related packages: `jetleaf_data` (core), `jetleaf_core` (runtime),
`jetleaf` (bootstrap), `jetleaf_data_sql` (relational engine).

## License

BSD 2-Clause License. See the repository [LICENSE](https://github.com/jetleaf/jetleaf/blob/main/LICENSE).
