---
title: Data overview
description: "Persist entities and run queries with jetleaf_data: dialect isolation, declarative repositories, transactions, and schema management."
---

# Data overview

`jetleaf_data` is the persistence layer. It maps annotated Dart classes to tables or documents, derives queries from repository method names, runs them through a `DatabaseClient`, and coordinates transactions. Like the rest of the framework, it works in AOT builds without runtime reflection.

## Add the package

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_data: ^2.1.2
```

Most applications import the core library plus the library for the single dialect they use:

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/postgres.dart'; // or mysql.dart, sqlite.dart, mongo.dart
```

## Why separate dialect imports?

Database engines are isolated. The default library exports only engine-agnostic contracts: repositories, entity metadata, query derivation, transactions, migrations, and the `DatabaseDialect` abstraction. Concrete dialects live in their own libraries:

| Import | Contains |
| --- | --- |
| `package:jetleaf_data/jetleaf_data.dart` | Annotations, repository contracts, paging, query model, transactions, migrations, `DatabaseDialect`. |
| `package:jetleaf_data/postgres.dart` | `PostgreSqlDialect`, `PostgresTypeMapper`. |
| `package:jetleaf_data/mysql.dart` | `MySqlDialect`, `MySqlTypeMapper`. |
| `package:jetleaf_data/sqlite.dart` | `SqliteDialect`, `SqliteTypeMapper`. |
| `package:jetleaf_data/mongo.dart` | `MongoDialect`, `MongoTypeMapper`. |
| `package:jetleaf_data/sql.dart` | SQL dialect contracts only. |
| `package:jetleaf_data/document.dart` | Document dialect contracts only. |

An application backed by MongoDB never imports PostgreSQL symbols, and an application using MySQL never imports document-store symbols. See [Dialects](./dialects.md) for details.

## How persistence is wired

`DataAutoConfiguration` registers the data infrastructure automatically:

- A `RepositoryContext` for repository definitions and method interception.
- A shared `DialectRegistry`, `EntityMetadataRegistry`, and `TypeConverterRegistry`.
- A `TransactionalMethodInterceptor` for [`@Transactional`](./transactions.md).
- A `TransactionManagerBinder` that connects the interceptor to a `PlatformTransactionManager`.

You supply the database client. When a `ConnectionFactory` pod exists, the transaction manager is a `DataSourceTransactionManager` automatically. Otherwise register an explicit `PlatformTransactionManager` pod. See [Transactions](./transactions.md).

## Your first entity and repository

```dart
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/postgres.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  @Column(name: 'name')
  String name = '';

  @CreatedDate()
  DateTime? createdAt;
}

@Repository()
class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email) async => query();

  Future<List<User>> findByNameContaining(String name) async => queryList();
}
```

Save and query it from a service:

```dart
@Service()
@RequiredAll()
class UserService {
  final UserRepository _users;

  UserService(this._users);

  Future<User> register(String email, String name) async {
    final user = User()
      ..email = email
      ..name = name;
    return _users.save(user);
  }

  Future<List<User>> search(String name) => _users.findByNameContaining(name);
}
```

Custom repository methods such as `findByEmail` and `findByNameContaining` are derived from their names at build time and dispatched through the repository proxy. See [Repositories](./repositories.md) and [Queries](./queries.md).

## Schema management

Entity metadata can generate DDL directly, and the schema can be synchronized with the database according to `jetleaf.data.ddl-auto`:

```yaml title="resources/application.yaml"
jetleaf:
  data:
    ddl-auto: update
```

| Mode | Behavior |
| --- | --- |
| `none` | No automatic DDL synchronization. |
| `validate` | Verifies all `@Entity` tables and columns exist; throws `MigrationException` on mismatch. |
| `update` | Creates missing tables and indexes and adds new entity columns. |
| `create` | Drops and recreates entity tables on startup. |
| `create-drop` | Creates tables on startup and drops them on shutdown. |

For production, use versioned [`Migration`](./migrations.md) classes with `MigrationRunner` and set `ddl-auto: validate` or `none`.

## What the data module provides

| Capability | Where to read |
| --- | --- |
| Entity, column, relationship, index, and auditing annotations | [Entities and mapping](./entities.md) |
| Repository hierarchy, custom repositories, paging and sorting | [Repositories](./repositories.md) |
| Derived queries, JQL, native `@Query`, `@Modifying`, `@Param` | [Queries](./queries.md) |
| `@Transactional`, transaction managers, propagation and isolation | [Transactions](./transactions.md) |
| `Migration`, `MigrationRunner`, `SchemaGenerator`, `SchemaSynchronizer` | [Migrations](./migrations.md) |
| SQL and document dialects, clients, connection pools | [Dialects](./dialects.md) |

## Next steps

- [Entities and mapping](./entities.md)
- [Build a blog API](../guides/build-a-blog-api.md)
- [Configuration reference](../reference/configuration-properties.md)
