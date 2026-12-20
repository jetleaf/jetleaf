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
| Turning repository declarations into callable methods | Repository context and runtime proxies |
| Parsing method names and annotations into a query model | Query derivation |
| Turning the query model into engine-specific statements | Database dialect |
| Executing statements and reading results | `DatabaseClient` or `ConnectionPool` |
| Delimiting work that must commit or roll back together | Transaction interceptor and manager |
| Creating or validating tables from entity metadata | Schema synchronization |
| Applying versioned schema changes | Migration engine |
| Converting property and column values | Type converter registry |

## How a repository call flows

1. A service calls a method on a `@Repository` pod.
2. The pod is a runtime proxy. On each call it parses the method name (or reads an explicit `@Query`) into a query model, cached after the first invocation.
3. The query model is: operation, predicate, ordering and paging.
4. The call's arguments are bound to the query parameters.
5. The active `DatabaseDialect` renders the model as a statement for its engine.
6. The `DatabaseClient` executes the statement with bound parameters.
7. Result rows are mapped back to entity instances through entity metadata and the type converters.
8. If the method is `@Transactional`, the transaction interceptor opened the boundary before step 1 and commits or rolls back after step 7.

Query derivation happens at runtime on first invocation and is cached. For **generated declarative repositories**, `jl build` validates derived names and parameter counts ahead of time (`JDR101` / `JDR102`). Hand-written repositories and dynamic proxies still throw `QueryDerivationException` when the method is called, and renaming a method changes behavior immediately.

![Repository call flow: service, generated repository proxy, query model, dialect, client, entity mapping](/img/diagrams/repository-flow.svg)

*The proxy captures the call, the dialect renders it, the client executes it, and entity metadata maps the rows back.*

## Dialect isolation

The default library exports only engine-agnostic contracts. Concrete dialects live in their own libraries:

| Import | Contains |
| --- | --- |
| `package:jetleaf_data/jetleaf_data.dart` | Everything below plus the data auto-configuration. |
| `package:jetleaf_data/annotation.dart` | Entity, column, id, relationship, query and transaction annotations. |
| `package:jetleaf_data/mapping.dart` | Entity metadata, naming strategy and type converters. |
| `package:jetleaf_data/repository.dart` | Repository contracts and the simple implementation. |
| `package:jetleaf_data/query.dart` | Query model, criteria, parameter binding and paging support. |
| `package:jetleaf_data/paging.dart` | `Pageable`, `Page`, `Slice`, `Sort` and related types. |
| `package:jetleaf_data/transaction.dart` | Transaction annotations, definitions, the manager hierarchy, interceptor, synchronization and template. |
| `package:jetleaf_data/migration.dart` | The migration model, engine hierarchy, runner, schema generator and synchronizer, and SQL initialization. |
| `package:jetleaf_data/driver.dart` | `DatabaseClient` capabilities, `QueryResult`, pool contracts and `DatabaseTemplate`. |
| `package:jetleaf_data/sql.dart` | SQL dialect contracts and the `AbstractSqlDialect` implementation. |
| `package:jetleaf_data/document.dart` | Document dialect contracts and the abstract document dialect. |
| `package:jetleaf_data/postgres.dart` | `PostgreSqlDialect`, `PostgresTypeMapper`. |
| `package:jetleaf_data/mysql.dart` | `MySqlDialect`, `MySqlTypeMapper`. |
| `package:jetleaf_data/sqlite.dart` | `SqliteDialect`, `SqliteTypeMapper`. |
| `package:jetleaf_data/mongo.dart` | `MongoDialect`, `MongoTypeMapper`. |

An application backed by MongoDB never imports PostgreSQL symbols. See [Dialects](./dialects.md) for the rendering model and how to implement a dialect.

## Bring a client

Jetleaf does not ship a driver for every database. Register a `DatabaseClient` or a `ConnectionPool` from the driver you use. When a `ConnectionFactory` is present, auto-configuration registers a `PlatformTransactionManager`; an explicit manager pod wins, and without either `@Transactional` fails at invocation time with `TransactionSystemException`. `DatabaseTemplate` adds parameter binding, row mapping and exception translation on top of a client.

Dialects are registered as pods too. Beware the default: if no `DatabaseDialect` pod is present, the repository factory silently falls back to `SqliteDialect`, and schema synchronization is silently skipped. Always register the dialect that matches your driver.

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
abstract class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);

  Future<List<User>> findByNameContaining(String name);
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

`@Transactional` marks a method whose work must commit or roll back as one unit. Interception is applied by the AOP container, so a self-invocation inside the same object bypasses it. The manager hierarchy applies propagation (including `nested` savepoints), isolation, timeouts, rollback rules and completion callbacks; `TransactionTemplate` exposes the same engine programmatically. See [Transactions](./transactions.md).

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
| `create-drop` | Drops and recreates entity tables on startup, then drops them on shutdown. |
| `generate` | Writes a versioned migration from the entity diff and applies it through the migration engine. |

The effective default is `update` when a client and dialect are available. Set it explicitly. `validate` checks tables, columns and indexes, not types or nullability; `update` only adds tables, indexes and columns. `create`/`create-drop` are downgraded to `update` during hot reload to avoid data loss. Use `validate` or `none` in production and apply [migrations](./migrations.md) as a release step.

## AOT and generated infrastructure

`jl build` generates the reflection registries the runtime reads (see [AOT compilation](../core-concepts/aot.md)); the entry point imports the generated registrar. Repository dispatch, entity metadata and derived query models are built at runtime and cached. Adding a class or member requires a rebuild, while adding a repository method does not, because its name is parsed when it is first called.

Configuration keys are collected in [Data configuration](./configuration.md), and the exception model is documented in [Data exceptions](./errors.md).

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Repositories silently behave like SQLite | No `DatabaseDialect` pod (the factory defaults to SQLite) | Register one from the matching dialect library |
| Repository method is missing | It is not declared on a scanned `@Repository` type | Check the declaration, annotation and scan |
| Production tables changed unexpectedly | `ddl-auto: update` | Use `validate` or `none` and migrate |
| Partial write after an exception | No transaction boundary | Add `@Transactional` around the use case |
| Driver error at runtime | Client and dialect mismatch | Check the driver import and the dialect |
| Values of the wrong type | No converter for a custom type | Register a `TypeConverter` |
