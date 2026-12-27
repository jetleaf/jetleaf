---
title: Data overview
description: "How jetleaf_data, jetleaf_data_sql and jetleaf_data_mongo fit together: mapping, repositories, queries and transactions."
---

# Data overview

The Jetleaf data layer is split into three packages. `jetleaf_data` holds the
engine-neutral programming model. `jetleaf_data_sql` implements the relational
engine. `jetleaf_data_mongo` implements the document engine. A driver package or
your application supplies the connection to the database.

```text
jetleaf_data_sql   ─┐
                    ├─→ jetleaf_data ─→ jetleaf_core
jetleaf_data_mongo ─┘
```

Neither engine package is imported by the core, so a MongoDB application never
sees PostgreSQL symbols and the reverse holds.

## The three packages

| Package | Role | Ships |
| --- | --- | --- |
| `jetleaf_data` | The programming model and engine-neutral contracts | Entity mapping, repositories, query derivation, JQL, paging, transactions, persistence context, migration engine, caching, tenancy, dialect contracts |
| `jetleaf_data_sql` | The relational engine | `SqlDialect`, SQL rendering, DDL/DML support, PostgreSQL, MySQL/MariaDB and SQLite dialects, SQL migration platform, schema synchronization, SQL initialization |
| `jetleaf_data_mongo` | The document engine | `MongoDialect`, BSON type mapping, criteria/update/aggregation builders, `MongoTemplate`, index specifications, MongoDB migration platform, in-memory testing client |

A driver package contains `DatabaseClient` implementations and connection
lifecycle. A dialect package does not depend on a driver, and the core does not
depend on an engine.

## What the subsystem is responsible for

| Responsibility | Component |
| --- | --- |
| Describing entities, columns, relationships, inheritance and auditing | `EntityMetadata`, `EntityMetadataBuilder` |
| Turning repository declarations into callable methods | `DefaultRepositoryContext`, `ProxyableRepository` |
| Parsing method names and annotations into a query model | `PartTree`, `JqlParser` |
| Turning the query model into engine-specific statements | `DatabaseDialect` |
| Executing statements and reading results | `DatabaseClient`, `ConnectionPool` |
| Tracking entities across one unit of work | `PersistenceContext`, `UnitOfWork` |
| Delimiting work that must commit or roll back together | `TransactionalMethodInterceptor`, `PlatformTransactionManager` |
| Creating or validating tables from entity metadata | `SchemaSynchronizer` |
| Applying versioned schema changes | `MigrationEngine` |
| Caching repeated reads | `RepositoryCacheManager`, `CachingDatabaseClient` |
| Scoping data to a tenant | `TenantContext`, `TenantAwareDatabaseClient` |
| Converting property and column values | `TypeConverterRegistry` |

## How a repository call flows

1. A service calls a method on a `@Repository` pod.
2. The pod is a runtime proxy. On each call it parses the method name, reads an
   explicit `@Query`, or resolves a `@NamedQuery`, into a query model cached
   after the first invocation.
3. The query model is a `QueryCriteria`: operation (`select`, `count`, `exists`,
   `delete`, `update`), predicate tree, bind values, ordering, limit and offset.
4. The call's arguments are bound to the query parameters.
5. The active `DatabaseDialect` renders the criteria as a `RenderedQuery` with
   SQL text and parameters, or a document filter.
6. The `DatabaseClient` executes the statement with bound parameters.
7. Result rows are mapped back to entity instances through entity metadata and
   the type converters.
8. If the method is `@Transactional`, the interceptor opened the boundary before
   step 1 and commits or rolls back after step 7.

![Repository call flow: service, generated repository proxy, query model, dialect, client, entity mapping](/img/diagrams/repository-flow.svg)

*The proxy captures the call, the dialect renders it, the client executes it, and entity metadata maps the rows back.*

Query derivation happens at runtime on first invocation and is cached. For
generated declarative repositories, `jl build` validates derived names and
parameter counts ahead of time (`JDR101` / `JDR102`). Hand-written repositories
and dynamic proxies throw `QueryDerivationException` when the method is called.

## A complete application

The shortest data application has four files: a configuration that provides the
infrastructure pods, a repository, a service, and an entry point.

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

  @Pod()
  AuditorAware<String> auditorAware() => const AppAuditor();
}

final class AppAuditor implements AuditorAware<String> {
  const AppAuditor();

  @override
  String? getCurrentAuditor() => 'system';
}
```

```dart title="lib/user.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  @Column(name: 'display_name')
  String? displayName;

  @CreatedDate()
  DateTime? createdAt;

  User();
}

@Repository()
abstract class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);

  Future<List<User>> findByDisplayNameContaining(String value);
}
```

```dart title="lib/user_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import './user.dart';

@Service()
class UserService {
  UserService(this._users);

  final UserRepository _users;

  @Transactional()
  Future<User> register(String email, String? name) {
    return _users.save(User()
      ..email = email
      ..displayName = name);
  }

  Future<User?> findByEmail(String email) => _users.findByEmail(email);
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/user_service.dart';

@JetleafApplicationStarter()
class DataApplication implements CommandLineRunner {
  DataApplication(this._users);

  final UserService _users;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final user = await _users.register('ada@example.com', 'Ada');
    print('created ${user.id}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    DataApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

`DataApplication` is a starter, so the container scans for the `@Configuration`,
`@Service` and `@Repository` declarations and injects them. `dart run
jetleaf_tools:jl build` generates the reflection registry that lets the runtime
construct them without mirrors.

For a web application the same service is injected into a controller:

```dart title="lib/user_controller.dart"
@RestController('/api/users')
class UserController {
  const UserController(this._users);

  final UserService _users;

  @GetMapping(path: '/{email}')
  Future<User?> byEmail(@PathVariable(value: 'email') String email) =>
      _users.findByEmail(email);
}
```

## Libraries you import

The core library exports only engine-agnostic contracts. Concrete dialects live
in their own packages:

| Import | Contains |
| --- | --- |
| `package:jetleaf_data/jetleaf_data.dart` | Everything in the core plus the data auto-configuration. |
| `package:jetleaf_data/annotation.dart` | Entity, column, id, relationship, query and transaction annotations. |
| `package:jetleaf_data/mapping.dart` | Entity metadata, naming strategies and type converters. |
| `package:jetleaf_data/repository.dart` | Repository contracts and the simple implementation. |
| `package:jetleaf_data/query.dart` | Query model, JQL, criteria, examples, specifications and paging support. |
| `package:jetleaf_data/paging.dart` | `Pageable`, `Page`, `Slice`, `Sort` and related types. |
| `package:jetleaf_data/persistence.dart` | Persistence context, unit of work, lazy references and collection changes. |
| `package:jetleaf_data/transaction.dart` | Transaction annotations, definitions, manager hierarchy, interceptor, synchronization and template. |
| `package:jetleaf_data/migration.dart` | Migration model, engine hierarchy, runner, schema generator and synchronizer. |
| `package:jetleaf_data/driver.dart` | `DatabaseClient` capabilities, `QueryResult`, pool contracts and `DatabaseTemplate`. |
| `package:jetleaf_data/document.dart` | Document dialect contracts. |
| `package:jetleaf_data/reactive.dart` | Reactive repository contracts and implementations. |
| `package:jetleaf_data/tenancy.dart` | Tenant context, resolvers and the tenant-aware client. |
| `package:jetleaf_data_sql/sql.dart` | SQL dialect contracts and `AbstractSqlDialect`. |
| `package:jetleaf_data_sql/postgres.dart` | `PostgreSqlDialect`, `PostgresTypeMapper`, contributor. |
| `package:jetleaf_data_sql/mysql.dart` | `MySqlDialect`, `MySqlTypeMapper`, contributor. |
| `package:jetleaf_data_sql/sqlite.dart` | `SqliteDialect`, `SqliteTypeMapper`, contributor. |
| `package:jetleaf_data_sql/migration.dart` | SQL migration, schema snapshot/diff/generation and SQL initialization. |
| `package:jetleaf_data_mongo/mongo.dart` | `MongoDialect`, builders, `MongoTemplate`, index specifications and Mongo annotations. |
| `package:jetleaf_data_mongo/document.dart` | Document contracts plus `AbstractDocumentDialect`. |
| `package:jetleaf_data_mongo/testing.dart` | `InMemoryDocumentClient` and operation recording. |

An engine package also exposes `jetleaf_data.dart`, which re-exports the core
API, so one import can cover a whole application. Driver-specific setup for each
backend is documented under [Drivers](./drivers/index.md).

## Bringing a client

Jetleaf does not ship a driver for every database. Register a `DatabaseClient`
or a `ConnectionPool` from the driver you use. When a `ConnectionFactory` is
present, auto-configuration registers a `PlatformTransactionManager`; an
explicit manager pod wins, and without either `@Transactional` fails at
invocation time with `TransactionSystemException`. `DatabaseTemplate` adds
parameter binding, row mapping and exception translation on top of a client.

Dialects are registered as pods too. When no `DatabaseDialect` pod is present,
the repository factory asks the shared registry for `sqlite`; with
`jetleaf_data_sql` active that resolves to `SqliteDialect`, and without any
registered dialect the lookup throws. Schema synchronization is skipped for
document dialects. Always register the dialect that matches your driver.

## Extension points

Most behavior is replaceable by registering a pod. The public seams are:

| Contract | Default | Purpose |
| --- | --- | --- |
| `DataConfigurer` | engine configurers | Customize dialects, converters, metadata and repository context at startup |
| `DialectContributor` | SQL and Mongo contributors | Register a dialect name, aliases and URL pattern |
| `RepositoryContextParticipant` | migration and schema participants | Hook startup, hot reload and shutdown |
| `RepositoryExecutor` | `DefaultRepositoryExecutor` | Change how a bound invocation becomes a result |
| `RepositoryQueryLookupStrategy` | `DefaultRepositoryQueryLookupStrategy` | Override the declared-vs-derived decision |
| `TypeConverter` | built-in chain | Convert custom property types |
| `EntityCallback<T>` | none | React to save, convert and load events |
| `MigrationPlatform` | SQL or Mongo platform | Supply engine-specific migration collaborators |
| `MigrationConfigurer` | none | Replace migration collaborators |
| `TenantResolver` | none | Decide a tenant per operation |
| `SqlTenantPredicateRenderer` | none | Rewrite SQL for a tenant |
| `StatementClassifier` | `DefaultStatementClassifier` | Route reads and writes |
| `AuditorAware<T>` | none | Supply `@CreatedBy` / `@LastModifiedBy` values |
| `ConnectionPoolFactory` | `DefaultConnectionPoolFactory` | Replace the pool implementation |
| `SchemaSynchronizerFactory` | `DefaultSchemaSynchronizerFactory` | Replace the schema synchronizer |

## Transactions

`@Transactional` marks a method whose work must commit or roll back as one unit.
Interception is applied by the AOP container, so a self-invocation inside the
same object bypasses it. The manager hierarchy applies propagation (including
`nested` savepoints), isolation, timeouts, rollback rules and completion
callbacks; `TransactionTemplate` exposes the same engine programmatically. See
[Transactions](./transactions.md).

## Persistence context

`PersistenceContext` is a zone-scoped first-level cache with an identity map.
Inside a `UnitOfWork`, repository writes register work instead of executing
immediately, and `flush` writes the queued inserts, updates, removals and
collection changes. See [Persistence and unit of work](./persistence.md).

## Schema management

Entity metadata can generate DDL, and the schema can be synchronized according to
`jetleaf.data.ddl-auto`:

```yaml title="resources/application.yaml"
jetleaf:
  data:
    ddl-auto: validate
    migration:
      enabled: true
      locations: [db/migration]
```

| Mode | Behavior |
| --- | --- |
| `none` | No automatic DDL synchronization. |
| `validate` | Verifies all entity tables and columns exist; throws on mismatch. |
| `update` | Creates missing tables and indexes, adds columns, and alters type or nullability where the dialect supports it. This is the default when the property is absent. |
| `update-drop` | Like `update`, and drops objects no longer mapped. Destructive. |
| `create` | Drops and recreates entity tables on startup. |
| `create-drop` | Like `create`, then drops the tables on shutdown. |
| `generate` | Writes a versioned migration from the entity diff and applies it through the migration engine. |

`create`, `create-drop` and `update-drop` are downgraded to `update` during hot
reload. Use `validate` or `none` in production and apply
[migrations](./migrations.md) as a release step. [Schema management](./schema-management.md)
covers the modes in detail.

## AOT and generated infrastructure

`jl build` generates the reflection registries the runtime reads (see
[AOT compilation](../core-concepts/aot.md)); the entry point imports the
generated registrar. The build also emits repository proxies under
`lib/_jetleaf/proxies/data/`, a repository manifest at
`.jetleaf/proxy/repository_manifest.json`, and lazy relationship accessors with
`lazy_manifest.json`.

Repository dispatch, entity metadata and derived query models are built at
runtime and cached. Adding a class or member requires a rebuild; adding a
repository method does not, because its name is parsed when it is first called.

## Testing

The data packages test without a database server:

- `jetleaf_data` uses a fake `DatabaseClient` and asserts SQL statement by
  statement.
- `jetleaf_data_mongo` ships `InMemoryDocumentClient`, a collection-backed
  client with filters, cursors, tailable streams, transactions and operation
  recording.
- `jetleaf_data_sql` tests dialect rendering and DDL/DML generation directly.

Generate the test reflection registry with `dart run jetleaf_tools build
--test`, then run `dart test`.

## Where to go next

| Topic | Page |
| --- | --- |
| Mapping and annotations | [Entities](./entities.md) |
| Repository contracts | [Repositories](./repositories.md) |
| Derived, JQL and native queries | [Queries](./queries.md) |
| Identity map and flush | [Persistence and unit of work](./persistence.md) |
| Caching | [Caching](./caching.md) |
| Specifications, examples, Querydsl | [Query by example, specifications and Querydsl](./specifications-and-examples.md) |
| Inheritance | [Inheritance](./inheritance.md) |
| Reactive contracts | [Reactive repositories](./reactive-repositories.md) |
| Projections and fragments | [Projections and fragments](./projections-and-fragments.md) |
| Geospatial values | [Geospatial support](./geospatial.md) |
| `ddl-auto` | [Schema management](./schema-management.md) |
| Multi-tenancy | [Multi-tenancy](./tenancy.md) |
| Transactions | [Transactions](./transactions.md) |
| Migrations | [Migrations](./migrations.md) |
| Dialects and pooling | [Dialects, clients, and pooling](./dialects.md) |
| MongoDB | [MongoDB](./mongodb.md) |
| Configuration keys | [Data configuration](./configuration.md) |
| Exceptions | [Data exceptions](./errors.md) |

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Repositories silently behave like SQLite | No `DatabaseDialect` pod (the factory defaults to the registry's SQLite entry) | Register one from the matching dialect library |
| Repository method is missing | It is not declared on a scanned `@Repository` type | Check the declaration, annotation and scan |
| Production tables changed unexpectedly | `ddl-auto: update` or `update-drop` | Use `validate` or `none` and migrate |
| Partial write after an exception | No transaction boundary | Add `@Transactional` around the use case |
| Driver error at runtime | Client and dialect mismatch | Check the driver import and the dialect |
| Values of the wrong type | No converter for a custom type | Register a `TypeConverter` |
| Pods are not found | The AOT registry was not rebuilt | Run `dart run jetleaf_tools:jl build` |
