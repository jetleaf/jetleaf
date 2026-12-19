---
title: MongoDB
description: Use the document dialect with a MongoDB client, map entities to collection documents, and know which relational features do not apply.
---

# MongoDB

MongoDB is supported through the document side of `jetleaf_data`. The programming model does not change: entities, repositories, derived queries and transactions are the same. What changes is the engine underneath. Tables become collections, rows become documents, and SQL DDL no longer applies.

This page explains the document path and its boundaries.

## Documents instead of tables

An `@Entity` maps a Dart class to a collection document. `MongoDialect` renders repository query models as document filters and uses collection names in place of table names. `MongoTypeMapper` maps Dart types to document values.

The relational features that depend on DDL do not apply:

- No `CREATE TABLE`, `ALTER TABLE` or schema synchronization.
- `ddl-auto` modes are skipped for document databases.
- Migrations are for statements, not for a schema that lives in the application.

Indexes are created in MongoDB itself, not through entity metadata.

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

Only the MongoDB library is imported. The PostgreSQL, MySQL and SQLite symbols never enter the namespace, which is the point of [dialect isolation](./dialects.md).

## Implement the document client

The dialect renders filters. The client executes them. Extend `DatabaseClient` and implement the document operations:

- `insertDocument`
- `findDocuments`
- `updateDocuments`
- `deleteDocuments`
- `countDocuments`

Their default implementations throw `UnsupportedOperationException`, so a relational client will fail clearly rather than silently. A driver package such as `mongo_dart` supplies the connection; the adapter belongs to your application, as it does for every database.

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
class ArticleRepository extends JetleafRepository<Article, String> {
  Future<Article?> findBySlug(String slug) async => query();

  Future<List<Article>> findByTitleContaining(String text) async => queryList();
}
```

The [query grammar](./queries.md) is the same. The dialect turns the resulting predicate into a document filter.

## What changes in practice

| Concern | Relational | MongoDB |
| --- | --- | --- |
| Schema | Tables, columns, DDL | Collections, documents, no DDL |
| Joins | Supported by JQL and native SQL | Not applicable; embed or duplicate data for the read |
| Migrations | Applied to the schema | Applied as data or index operations |
| Transactions | Managed by the transaction manager | Depends on the deployment and the client |
| Indexes | Entity metadata and migrations | Created in MongoDB |

Transactions are the important caveat. MongoDB transactions require a deployment that supports them (replica sets or sharded clusters) and a client that implements the transaction methods. Check both before relying on `@Transactional` for the document path. See [Transactions](./transactions.md) for the interceptor model.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Startup asks for a `DatabaseDialect` | No MongoDB dialect registered | Register `MongoDialect` |
| `UnsupportedOperationException` | The client does not implement document operations | Implement them in your adapter |
| Query returns nothing | Wrong collection name or filter field | Check the entity and property names |
| Nested data is missing | The document shape differs from the entity fields | Align the entity with the stored shape |
| Rollback does nothing | Deployment or driver lacks transaction support | Use a transaction-capable deployment and client |
| Slow queries | No indexes in MongoDB | Create indexes on the queried fields |

For entity mapping see [Entities](./entities.md), and for the execution contracts see [Dialects](./dialects.md).
