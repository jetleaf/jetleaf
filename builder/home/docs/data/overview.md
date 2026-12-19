---
title: Data overview
description: "The architecture of jetleaf_data: entity metadata, repository proxies, query derivation, dialect rendering, client execution, transactions and schema management."
---

# Data overview

`jetleaf_data` is Jetleaf's persistence subsystem. It maps annotated Dart objects to rows or documents, derives queries from repository method names, renders statements through a database dialect, executes them through a client, and coordinates transactions and schema changes.

It is a package, not a database driver. Jetleaf owns the programming model and the engine-independent behavior. You supply the connection to the database.

## What the subsystem is responsible for

| Responsibility | Component |
| --- | --- |
| Describing entities, columns, relationships and auditing | Entity metadata |
| Turning repository declarations into callable methods | Repository context and generated proxies |
| Parsing method names and annotations into a query model | Query derivation |
| Turning the query model into engine-specific statements | Database dialect |
| Executing statements and reading results | `DatabaseClient` or `ConnectionPool` |
| Delimiting work that must commit or roll back together | Transaction interceptor and manager |
| Creating or validating tables from entity metadata | Schema synchronization |
| Applying versioned schema changes | Migration runner |
| Converting property and column values | Type converter registry |

## How a repository call flows

1. A service calls a method on a `@Repository` pod.
2. The pod is a generated proxy. The repository context knows every declared method and its derived query.
3. The method name, or an explicit `@Query`, becomes a query model: operation, predicate, ordering and paging.
4. The call's arguments are bound to the query parameters.
5. The active `DatabaseDialect` renders the model as a statement for its engine.
6. The `DatabaseClient` executes the statement with bound parameters.
7. Result rows are mapped back to entity instances through entity metadata and the type converters.
8. If the method is `@Transactional`, the transaction interceptor opened the boundary before step 1 and commits or rolls back after step 7.

Query derivation happens at build time, not per request. That is why a repository method that cannot be derived is a build problem, and why renaming a method can change behavior.

## Dialect isolation

The default library exports only engine-agnostic contracts. Concrete dialects live in their own libraries:

| Import | Contains |
| --- | --- |
| `package:jetleaf_data/jetleaf_data.dart` | Annotations, repository contracts, paging, query model, transactions, migrations, `DatabaseDialect`. |
| `package:jetleaf_data/postgres.dart` | `PostgreSqlDialect`, `PostgresTypeMapper`. |
| `package:jetleaf_data/mysql.dart` | `MySqlDialect`, `MySqlTypeMapper`. |
| `package:jetleaf_data/sqlite.dart` | `SqliteDialect`, `SqliteTypeMapper`. |
| `package:jetleaf_data/mongo.dart` | `MongoDialect`, `MongoTypeMapper`. |
| `package:jetleaf_data/sql.dart` | SQL dialect contracts only. |
| `package:jetleaf_data/document.dart` | Document dialect contracts only. |

An application backed by MongoDB never imports PostgreSQL symbols. See [Dialects](./dialects.md) for the rendering model and how to implement a dialect.

## Bring a client

Jetleaf does not ship a driver for every database. Register a `DatabaseClient` or a `ConnectionPool` from the driver you use. When a `ConnectionFactory` pod exists, Jetleaf creates a `DataSourceTransactionManager` automatically. Otherwise register a `PlatformTransactionManager` yourself.

Dialects are registered as pods too. A missing dialect is a startup failure, not a silent fallback.

## Entities and repositories

```dart title="lib/user_repository.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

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

```dart title="lib/user_service.dart"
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

Entity mapping is covered in [Entities](./entities.md), the repository model in [Repositories](./repositories.md), and derived versus explicit queries in [Queries](./queries.md).

## Transactions

`@Transactional` marks a method whose work must commit or roll back as one unit. The interceptor is generated, so a self-invocation inside the same object bypasses it. See [Transactions](./transactions.md) for propagation, isolation and rollback rules.

## Schema management

Entity metadata can generate DDL, and the schema can be synchronized according to `jetleaf.data.ddl-auto`:

```yaml title="resources/application.yaml"
jetleaf:
  data:
    ddl-auto: update
```

| Mode | Behavior |
| --- | --- |
| `none` | No automatic DDL synchronization. |
| `validate` | Verifies all entity tables and columns exist; throws on mismatch. |
| `update` | Creates missing tables and indexes and adds new entity columns. |
| `create` | Drops and recreates entity tables on startup. |
| `create-drop` | Creates tables on startup and drops them on shutdown. |

The effective default is `update` when a client and dialect are available. Set it explicitly. Use `validate` or `none` in production and apply [migrations](./migrations.md) as a release step.

## AOT and generated infrastructure

The repository proxies, entity metadata and query models are generated during `jl build`. The entry point imports the generated registrar, and the runtime reads those tables instead of reflecting. Adding an entity or a repository method requires a rebuild, and a stale build is the usual reason a new repository method is missing.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Startup fails asking for a `DatabaseDialect` | No dialect pod | Register one from the matching dialect library |
| Repository method is missing | Stale generated metadata | Run `jl build` |
| Production tables changed unexpectedly | `ddl-auto: update` | Use `validate` or `none` and migrate |
| Partial write after an exception | No transaction boundary | Add `@Transactional` around the use case |
| Driver error at runtime | Client and dialect mismatch | Check the driver import and the dialect |
| Values of the wrong type | No converter for a custom type | Register a `TypeConverter` |

Inline references: [Entities](./entities.md), [Repositories](./repositories.md), [Queries](./queries.md), [Transactions](./transactions.md), [Migrations](./migrations.md), [Dialects](./dialects.md), and [AOT compilation](../core-concepts/aot.md).
