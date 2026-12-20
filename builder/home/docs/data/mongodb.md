---
title: MongoDB
description: Use the document dialect with a MongoDB client, map entities to collection documents, and know which relational features do not apply.
---

# MongoDB

MongoDB is supported through the document side of `jetleaf_data`. The programming model does not change: entities, repositories, derived queries and transactions are the same. What changes is the engine underneath. Tables become collections, rows become documents, and SQL DDL no longer applies.

This page explains the document path and its boundaries.

## Documents instead of tables

An `@Entity` maps a Dart class to a collection document. `MongoDialect` renders repository query models as document filters and uses collection names in place of table names. `MongoTypeMapper` maps Dart types to document values.

The relational features that depend on DDL mostly do not apply:

- Automatic schema synchronization is skipped for document dialects, so `ddl-auto` has no effect.
- `MongoDialect` can still *render* commands: `buildCreateTableQuery` returns `db.createCollection(...)`, `buildDropTableQuery` returns a drop, and `buildCreateIndexQuery` returns a real `createIndex(...)`. A `SchemaGenerator` or a migration can apply them; `AutoSchemaSynchronizer` does not.
- Entity indexes are not applied automatically. Render them from `EntityIndex` metadata or create them in MongoDB yourself.
- Migrations use the same engine: `MigrationOperations` also exposes the document operations (`insertDocument`, `findDocuments`, `updateDocuments`, `deleteDocuments`), and the history is stored as documents. The migration path has no transaction on document clients (see below).

## Register the dialect

```dart title="lib/mongo_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/mongo.dart';

@Configuration()
class MongoConfig {
  @Pod()
  DatabaseDialect dialect() => const MongoDialect();
}
```

The snippet imports the Jetleaf core/data libraries and the Mongo dialect library. The PostgreSQL, MySQL and SQLite dialect symbols never enter the namespace, which is the point of [dialect isolation](./dialects.md).

Registering a `DatabaseDialect` pod is the selection mechanism. Without one, repositories silently fall back to SQLite.

## Implement the document client

The dialect renders filters. The client executes them. Extend `DatabaseClient` and implement the document operations:

- `insertDocument`
- `findDocuments`
- `updateDocuments`
- `deleteDocuments`
- `countDocuments`

Their default implementations throw `UnsupportedOperationException`, so an incomplete client fails clearly rather than silently. `findDocuments` accepts `sort`, `limit` and `skip`. A driver package such as `mongo_dart` supplies the connection (a URL like `mongodb://host:27017/db`); the adapter belongs to your application, as it does for every database. The dialect's `getSql()` output is a shell-style diagnostic string; `getDocument()` is the filter that actually executes.

## Entities and repositories

```dart title="lib/article_repository.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
class Article {
  @Id()
  String? id;

  @Column()
  String title = '';

  @Column()
  String slug = '';

  @CreatedDate()
  DateTime? createdAt;
}

@Repository()
abstract class ArticleRepository extends JetleafRepository<Article, String> {
  Future<Article?> findBySlug(String slug);

  Future<List<Article>> findByTitleContaining(String text);
}
```

The [query grammar](./queries.md) is the same. The dialect turns the resulting predicate into a document filter.

## What changes in practice

| Concern | Relational | MongoDB |
| --- | --- | --- |
| Schema | Tables, columns, DDL | Collections, documents, no DDL |
| Joins | Supported by JQL and native SQL | Not applicable; embed or duplicate data for the read |
| Migrations | Applied to the schema inside a transaction | `up()` can run SQL or document operations; bookkeeping is stored as documents, without a transaction |
| Transactions | Managed by the transaction manager | Depends on the deployment and the client |
| Indexes | Entity metadata and migrations | Rendered by `MongoDialect`, not applied automatically |

Transactions are the important caveat. MongoDB transactions require a deployment that supports them (replica sets or sharded clusters) and a client that implements the transaction methods. Check both before relying on `@Transactional` for the document path. See [Transactions](./transactions.md) for the interceptor model.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Repositories silently use SQLite | No `MongoDialect` pod registered | Register `MongoDialect` |
| `UnsupportedOperationException` | The client does not implement document operations | Implement them in your adapter |
| Query returns nothing | Wrong collection name or filter field | Check the entity and property names |
| Nested data is missing | The document shape differs from the entity fields | Align the entity with the stored shape |
| Rollback does nothing | Deployment or driver lacks transaction support | Use a transaction-capable deployment and client |
| Slow queries | No indexes in MongoDB | Create indexes on the queried fields |

For entity mapping see [Entities](./entities.md), and for the execution contracts see [Dialects](./dialects.md).
