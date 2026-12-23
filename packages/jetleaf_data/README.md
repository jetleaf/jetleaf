# Jetleaf Data

[![pub package](https://img.shields.io/pub/v/jetleaf_data.svg?logo=dart&logoColor=white)](https://pub.dev/packages/jetleaf_data)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue)](https://dart.dev)
[![license](https://img.shields.io/badge/license-BSD%202--Clause-blue)](https://github.com/jetleaf/jetleaf/blob/main/LICENSE)

The persistence core of Jetleaf: entity mapping, repository contracts, query
derivation, paging, transactions, the persistence context, migrations,
connection pooling and dialect contracts.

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

`jetleaf_data` supplies the engine-neutral data layer for a Jetleaf
application. It defines how a Dart class becomes a mapped entity, how a
repository method becomes a query, how a result becomes a page, and how work is
grouped into a persistence context and a transaction. It also owns the
abstract contracts that a concrete database engine implements: `DatabaseClient`,
`DatabaseDialect`, `DocumentDialect`, connection pools and the migration
engine.

The package ships no concrete database driver and no concrete SQL or document
dialect. An application supplies a `DatabaseClient` and imports one of the
engine packages for its dialect.

## Package relationship

| Package | Role |
| --- | --- |
| `jetleaf_core` | Runtime foundation: IoC container, annotations, `Class`/type registry, logging. |
| **`jetleaf_data`** | Engine-neutral data contracts, mapping, repositories, paging, transactions, persistence context, migration engine and pooling. |
| `jetleaf_data_sql` | Relational SQL engine: `SqlDialect`, DDL/DML rendering, PostgreSQL, MySQL/MariaDB and SQLite dialects, SQL migration platform. Depends on `jetleaf_data`. |
| `jetleaf_data_mongo` | Document engine: `MongoDialect`, BSON type mapper, `MongoCriteria`/`MongoUpdate`/`MongoAggregation`, `MongoTemplate`, MongoDB migration platform. Depends on `jetleaf_data`. |

The dependency direction is `jetleaf_data_sql → jetleaf_data → jetleaf_core`
and `jetleaf_data_mongo → jetleaf_data → jetleaf_core`. Neither engine package
is imported by `jetleaf_data`. Each engine package provides a
`jetleaf_data.dart` library that re-exports the core API, and its engine barrel
re-exports the specific core types its public signatures use.

## Installation

```yaml
dependencies:
  jetleaf: ^2.1.2
  jetleaf_core: ^2.1.0
  jetleaf_data: ^2.3.0
  # add the engine you target:
  jetleaf_data_sql: ^1.0.0
  # or
  jetleaf_data_mongo: ^1.0.0
```

```sh
dart pub get
```

For an application that uses annotations through the AOT registry, generate the
registry after changing entities or repositories:

```sh
dart run jetleaf_tools build
```

## Quick start

### 1. Declare an entity

```dart
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  int? age;

  @CreatedDate()
  DateTime? createdAt;

  @DataVersion()
  int? version;

  User();
}
```

An entity is a plain Dart class with a no-argument constructor and exactly one
`@Id` field (or one `@EmbeddedId`).

### 2. Declare a repository

```dart
@Repository()
abstract class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email);
  Future<List<User>> findByAgeGreaterThanEqual(int age);
}
```

The method names are parsed at call time. `findByEmail` becomes a select with an
equality predicate, and `findByAgeGreaterThanEqual` becomes a select with a
greater-than-or-equal predicate.

### 3. Parse and inspect a derived query

```dart
final metadata = EntityMetadataRegistry.instance.get<User>();
final tree = PartTree.parse(
  'findTop5ByAgeGreaterThanEqualOrderByCreatedAtDesc',
  metadata: metadata,
);

print(tree.getSubject().name); // find
print(tree.getLimit());       // 5
print(tree.getParts().length);
```

`EntityMetadataRegistry.instance.get<User>()` reads the generated AOT registry,
so run `dart run jetleaf_tools build` first. Without the registry, build the
metadata with the `EntityMetadata` constructor as
`example/lib/main.dart` does.

### 4. Wire a repository to a client and dialect

```dart
Future<void> listUsers(DatabaseClient databaseClient) async {
  final factory = RepositoryFactorySupport(
    client: databaseClient, // a DatabaseClient supplied by your driver or a pool
    dialect: RepositoryFactorySupport.getDefaultDialect(), // SQLite fallback
  );

  final users = factory.createSimple<User, String>();

  final page = await users.findPage(
    PageRequest(0, 20, Sort.by([SortOrder.desc('createdAt')])),
  );
  print(page.getContent());
}
```

`RepositoryFactorySupport.getDefaultDialect()` returns the SQLite dialect from
the shared registry. Pass the dialect of your actual engine when it is not
SQLite.

## Core concepts

### Entities and mapping

Annotations describe the mapping and carry no behavior. `EntityMetadataBuilder`
reads them into `EntityMetadata`, which holds the table name, the identifier
column, every `ColumnMetadata`, `RelationshipMetadata`, indexes, named queries
and inheritance information. `EntityMetadataRegistry` caches the result per
type.

| Family | Annotations |
| --- | --- |
| Entity and table | `@Entity`, `@Table`, `@Column`, `@Transient` |
| Identifier | `@Id`, `@GeneratedValue`, `@EmbeddedId`, `@IdGeneratorType` |
| Embedded values | `@Embeddable`, `@Embedded`, `@AttributeOverride`, `@AttributeOverrides` |
| Inheritance | `@MappedSuperclass`, `@Inheritance`, `@DiscriminatorColumn`, `@DiscriminatorValue` |
| Relationships | `@OneToOne`, `@OneToMany`, `@ManyToOne`, `@ManyToMany`, `CascadeType`, `FetchType`, `@Lazy` |
| Collections | `@ElementCollection`, `@CollectionTable`, `@MappedCollection` |
| Lifecycle | `@PrePersist`, `@PostPersist`, `@PreUpdate`, `@PostUpdate`, `@PreRemove`, `@PostRemove`, `@PostLoad`, `@EntityListeners` |
| Auditing | `@CreatedDate`, `@LastModifiedDate`, `@CreatedBy`, `@LastModifiedBy`, `@DataVersion` |
| Conversion | `@Convert`, `@Enumerated`, `@Temporal`, `@Lob` |
| Query | `@Query`, `@Modifying`, `@Param`, `@NamedQuery`, `@NamedQueries`, `@Lock`, `@EntityGraph`, `@QueryHint`, `@Procedure` |
| Other | `@Index`, `@Indexes`, `@SoftDelete`, `@Spatial`, `@DomainEvents`, `@AfterDomainEventPublication`, `@Document`, `@DBField`, `@Indexed`, `@CompoundIndex`, `@TextIndexed`, `@GeoSpatialIndexed` |

`GenerationStrategy` has four values: `autoIncrement` and `identity` (the
database generates the key) and `uuid` and `snowflake` (the framework generates
it before insert).

### Repositories

`Repository<T, ID>` is the root. It holds an optional `RepositoryExecutor` and
the query entry points `query()`, `queryIterable()`, `queryStream()`,
`queryList()` and `querySet()`. The hierarchy composes CRUD and paging:

```text
Repository<T, ID>
  CrudRepository<T, ID>
    ListCrudRepository<T, ID>
  PagingAndSortRepository<T, ID>
    ListPagingAndSortRepository<T, ID>
      JetleafRepository<T, ID>
```

`JetleafRepository` combines list-returning CRUD with sorted and paged reads and
adds `findAllByExample`, `fetchCollections`, `flush`, `saveAndFlush`,
`deleteAllInBatch` and related helpers. `SimpleJetleafRepository` is the default
implementation. `ProxyableRepository` dispatches derived and declared queries
for interface-based repositories. `RepositoryFactorySupport` creates and caches
them, optionally over a `ConnectionPool`.

A repository method without an attached executor returns a neutral value
(`null`, an empty iterable, an empty page) instead of throwing.

### Query derivation, declared queries, examples and specifications

`PartTree` parses method names into a subject, predicates and an optional order:

| Feature | Example |
| --- | --- |
| Subjects | `find`, `read`, `get`, `query`, `count`, `exists`, `delete`, `remove` |
| Distinct and limits | `findDistinctByLastName`, `findTop3ByAge`, `findFirstByOrderByAgeDesc` |
| Combinators | `findByLastNameAndFirstName`, `findByLastNameOrActiveTrue` |
| Comparison | `Equals`, `Is`, `Not`, `LessThan`, `GreaterThanEqual`, `Between`, `In`, `NotIn`, `Like`, `StartingWith`, `EndingWith`, `Containing`, `Before`, `After` |
| Boolean and null | `True`, `False`, `IsNull`, `IsNotNull` |
| Case-insensitive text | `findByEmailIgnoreCase` |
| Nested to-one paths | `findByAddressCity` |
| Ordering | `findByAgeOrderByCreatedAtDesc` |

Declared queries use `@Query` with native SQL, JQL or a JSON document on a
document store:

```dart
@Query('SELECT * FROM users WHERE email_address = :email', nativeQuery: true)
Future<User?> findNativeByEmail(@Param('email') String email);

@Query('SELECT u FROM User u WHERE u.email = :email')
Future<List<User>> findJqlByEmail(@Param('email') String email);

// Document store: a native JSON envelope.
@Query('{ "filter": { "email_address": :email } }', nativeQuery: true)
Future<User?> findDocumentByEmail(@Param('email') String email);

@Modifying(clearAutomatically: true)
@Query('UPDATE User u SET u.age = :age WHERE u.email = :email')
Future<int> updateAge(@Param('age') int age, @Param('email') String email);
```

A `@NamedQuery` declared on the entity also executes: a repository method
resolves `<EntityName>.<methodName>` first, then the bare method name, and runs
the named query as a declared query (its text is parsed as JQL). `@Lock` adds a row lock (`FOR UPDATE` /
`FOR SHARE` on relational engines), `@EntityGraph` contributes fetch paths, and
`@Procedure` dispatches a stored-procedure call on relational dialects.

Element collections and owning many-to-many join tables are synchronized when an
entity is saved on a relational dialect, and the unit of work applies per-change
deltas for managed collections. A document store has no collection or join
table.

`Example.of(probe, matcher: ExampleMatcher.matching()...)` matches by the
non-null properties of a probe instance. `Specification<T>` builds a predicate
compositionally with `and`, `or` and `not`, and `Specification.where` /
`allOf` / `anyOf` combine specifications.

### Paging and sorting

`PageRequest(pageNumber, pageSize, [Sort])` is zero-based. `Sort.by` takes
`SortOrder.asc` / `SortOrder.desc` entries. `Page<T>` carries content and totals,
`Slice<T>` carries content and a has-next flag, `Unpaged` requests everything,
`Limit` caps a result independently, and `ScrollPosition` describes keyset or
offset scrolling.

### Dialects and the registry

`DatabaseDialect` is the root contract. `DocumentDialect` extends it for
document stores, and `SqlDialect` (in `jetleaf_data_sql`) extends it for
relational engines. `DialectRegistry` resolves a dialect by name or by URL:

```dart
final dialect = DialectRegistry.instance.forUrl('postgresql://localhost/app');
```

The URL resolves only after an engine contributor registers the matching
pattern; the SQL and Mongo packages do that from their configuration.

`ConfigurableDialectRegistry` adds `register(name, factory)`,
`registerDialect(dialect, aliases: ...)`, `registerUrlPattern(pattern, name)`
and `setDefaultDialect(name)`.

### Drivers and connection pooling

`DatabaseClient` composes capability interfaces: `SqlCapableClient`,
`DocumentCapableClient`, `TransactionCapableClient` and `CloseableClient`. A
driver implements the capabilities its engine supports.

`DefaultConnectionPool` holds physical connections behind a `PoolConfiguration`
(`maxConnections`, `minIdle`, `connectionTimeout`, `idleTimeout`, `maxLifetime`,
`validateOnCheckout`, `leakDetectionThreshold`). A checkout waits up to the
timeout when the pool is exhausted. `PooledConnection` validates an idle
connection with `SELECT 1` when configured, and rolls back an unfinished
transaction before it returns the lease to the pool.

`ReadWriteRoutingDatabaseClient` and `StatementClassifier` split reads and
writes when an application routes them to different clients.

### Transactions

`@Transactional` marks a method for interception. `TransactionalMethodInterceptor`
reads it and delegates to a `PlatformTransactionManager`.

```dart
@Transactional(
  propagation: Propagation.required,
  isolation: Isolation.readCommitted,
  timeoutSeconds: 30,
  readOnly: false,
)
Future<void> placeOrder() async { /* repository calls join one transaction */ }
```

`Propagation` values: `required`, `requiresNew`, `mandatory`, `supports`,
`notSupported`, `never`, `nested`. `Isolation` values: `defaultIsolation`,
`readUncommitted`, `readCommitted`, `repeatableRead`, `serializable`. The
transaction is stored in a forked `Zone` by `ZoneTransactionHolder`.

`DataSourceTransactionManager` works over a `ConnectionFactory`.
`TransactionTemplate` runs a callback inside a transaction, and the XA
interfaces (`XaTransactionManager`, `XaResource`) coordinate more than one
resource; `InMemoryXaResource` is an in-memory implementation.

### Persistence context and unit of work

`PersistenceContext` is a zone-scoped first-level cache with an identity map.
Each tracked entity has an `EntityState` (`pending`, `managed`, `detached`,
`removed`) and an `EntitySnapshot` used for dirty checking. Inside a context,
repository `save`, `delete` and `deleteById` register work instead of writing
immediately; `findById` returns the identity-mapped instance; `flush` writes the
pending inserts, dirty updates, removals and collection changes.

`UnitOfWork` binds a context to a block of work:

```dart
final unitOfWork = UnitOfWork();

await unitOfWork.run((context) async {
  final user = await users.findById('1');
  user?.age = 37;
  await users.flush();
});
```

`runInTransaction(transactionManager, body, flush)` commits only when both the
body and the flush callback succeed, and clears the context after a rollback.

### Lazy relationships

`@Lazy` marks a relationship field so the build plugin generates an
asynchronous accessor, and `LazyReference<T>` holds a deferred value with
`get()`, `peek()`, `isLoaded()` and `clear()`. `LazyLoader` loads to-one
relationships through the persistence context and to-many relationships with
one batched read.

This is explicit async loading, not a transparent proxy: a Dart getter cannot
await database I/O. The `jetleaf_data` build plugin emits `load<Property>()`
and `<property>Reference` extension methods for lazy fields.

### Migrations and schema synchronization

The migration engine is versioned and checksum-verified:

- `Migration` is the root, and `SqlMigration(version, statements)` is the SQL
  implementation with optional `undoStatements`.
- `MigrationVersion.parse('V1__create_users')` reads the version prefix.
- `MigrationRunner` is the facade, and `DefaultMigrationRunner` is the default
  implementation.
- `MigrationEngine` runs resolve → validate → execute, with `MigrationHistoryRepository`,
  `MigrationLockManager`, `MigrationResolver` and `MigrationChecksum` as
  collaborators.
- History rows are stored under `jetleaf_schema_migrations` by default
  (`jetleaf.data.migration.table` overrides it) with version, description,
  checksum and `applied_at`.
- Duplicate migration identities are rejected before anything runs. With
  `validateOnMigrate` enabled (the default), a checksum mismatch fails
  validation with a `MigrationException`.

`MigrationProperties` binds the `jetleaf.data.migration.*` configuration keys,
including mode, locations, baseline and out-of-order behavior.

Schema synchronization is separate. `SchemaSynchronizer` compares entity
metadata with the live schema, driven by `DdlAutoMode` from
`jetleaf.data.ddl-auto`:

| Mode | Behavior |
| --- | --- |
| `none` | Does nothing; migrations or an external tool own the schema. |
| `validate` | Checks that tables and columns exist and that reported types and nullability match, changes nothing, throws on a mismatch. |
| `update` | Creates missing tables, adds columns and alters changed columns or indexes; never drops. This is the default. |
| `update-drop` | Like `update`, then drops removed indexes, columns and tables. Destructive. |
| `create` | Drops and recreates the entity tables on startup. |
| `createDrop` | Like `create`, then drops the tables on shutdown. |
| `generate` | Emits versioned migrations from the difference to the last snapshot and applies them through the migration engine. |

The concrete SQL and MongoDB synchronizers and history repositories live in
`jetleaf_data_sql` and `jetleaf_data_mongo`.

### Caching

`RepositoryCache` stores query results per entity region.
`DefaultRepositoryCacheManager` applies a `CacheEvictionPolicy`
(`onInsert`, `onUpdate`, ...) and exposes `CacheStatistics` (hits, misses, puts,
evictions). `CachingDatabaseClient(delegate: client)` decorates a client and
serves repeated reads from the cache while forwarding writes and transaction
control to the delegate.

### Tenancy

`TenantContext` stores the current tenant in a forked `Zone`:

```dart
await TenantContext.run('acme', () async {
  final invoices = await invoiceRepository.findAll();
});
```

`TenantResolver` resolves a tenant from a `TenantResolutionContext`;
`FixedTenantResolver` and `HeaderTenantResolver` are the supplied
implementations. `TenantAwareDatabaseClient` scopes document operations and
delegates SQL predicate rendering to a `SqlTenantPredicateRenderer`.

### Inheritance

`@MappedSuperclass` copies fields into subclasses. `@Inheritance` selects the
storage strategy: `singleTable`, `joined` or `tablePerClass`.
`@DiscriminatorColumn` / `@DiscriminatorValue` name the discriminator for
single-table hierarchies.

A single-table root read projects the discriminator and the row mapper
hydrates the concrete subtype, so a base repository sees subclass rows. Joined
and table-per-class hierarchies use hierarchy read plans and hierarchy write
plans on relational dialects: writes go to every owning table, reads join or
union them, and deletes walk the tables deepest first. `jetleaf_data_sql`
contains the SQL planning.

## Examples

### 1. Entity, embedded value and element collections

```dart
import 'package:jetleaf_data/jetleaf_data.dart';

@Embeddable()
class Address {
  @Column(name: 'city') String? city;
  @Column(name: 'zip_code') String? zip;
  Address();
}

@Entity()
@Table(name: 'app_users')
@Index(columnList: 'email_address', unique: true)
class AppUser {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  @Embedded()
  Address? address;

  @ElementCollection()
  @CollectionTable(name: 'user_tags', joinColumn: 'user_id', valueColumn: 'tag')
  List<String> tags = [];

  @ElementCollection()
  @CollectionTable(name: 'user_attributes', joinColumn: 'user_id', valueColumn: 'attr_value')
  @MappedCollection(name: 'attr_key')
  Map<String, String> attributes = {};

  AppUser();
}
```

### 2. Derived, declared and paged repository methods

```dart
import 'package:jetleaf_data/jetleaf_data.dart';

@Repository()
abstract class AppUserRepository extends JetleafRepository<AppUser, String> {
  Future<AppUser?> findByEmailIgnoreCase(String email);
  Future<List<AppUser>> findByAgeBetween(int minimum, int maximum);
  Future<Page<AppUser>> findByAgeGreaterThan(int age, Pageable pageable);

  @Query('SELECT * FROM app_users WHERE email_address = :email', nativeQuery: true)
  Future<AppUser?> findNativeByEmail(@Param('email') String email);

  @Modifying(clearAutomatically: true)
  @Query('UPDATE AppUser u SET u.age = :age WHERE u.email = :email')
  Future<int> updateAge(@Param('age') int age, @Param('email') String email);
}
```

### 3. Migrations

```dart
import 'package:jetleaf_data/migration.dart';

final runner = DefaultMigrationRunner(
  databaseClient,
  dialect,
  platform: migrationPlatform, // SqlMigrationPlatform or MongoMigrationPlatform
);

final result = await runner.migrate([
  SqlMigration(
    MigrationVersion.parse('V1__create_users'),
    ['CREATE TABLE users (id TEXT PRIMARY KEY, email_address TEXT NOT NULL)'],
    undoStatements: ['DROP TABLE users'],
  ),
]);

print(result.getApplied());
print(result.getSkipped());
```

### 4. Unit of work inside a transaction

```dart
import 'package:jetleaf_data/persistence.dart';

final unitOfWork = UnitOfWork();

await unitOfWork.runInTransaction(
  transactionManager,
  (context) async {
    final user = await users.findById('1');
    user?.age = 37;
  },
  () => users.flush(),
);
```

### 5. Matching by example

```dart
import 'package:jetleaf_data/jetleaf_data.dart';

final matches = await users.findAllByExample(
  Example.of(
    AppUser()..email = 'ada@example.com',
    matcher: ExampleMatcher.matching().withIgnorePaths(['id']),
  ),
);
```

`Specification<T>` composes the same predicate idea with `and`, `or` and `not`
over `DefaultSpecification` leaf factories such as `equal`, `greaterThan`,
`between`, `isNull` and `containing`. It produces a `SpecificationPredicate`
through `toPredicate(metadata)`; no repository method in this package consumes
it directly, so an application renders or executes it through its own query
path.

## Caveats and limitations

- **No driver ships here.** `jetleaf_data` defines `DatabaseClient` but does not
  implement one. Applications provide a driver, or reuse the in-memory clients
  in the sample apps and in `jetleaf_data_mongo/testing.dart`.
- **No concrete dialect ships here.** Use `jetleaf_data_sql` for PostgreSQL,
  MySQL/MariaDB and SQLite, and `jetleaf_data_mongo` for MongoDB.
- **AOT registry required for annotation-driven metadata.** `EntityMetadataRegistry`
  reads the generated registry. Run `dart run jetleaf_tools build` (or
  `dart run jetleaf_tools build --test`) after changing entities. Without it,
  construct `EntityMetadata` manually.
- **Declared queries have dialect-specific forms.** `@Query` and `@Modifying`
  run on SQL and document dialects. On a document store, JQL is translated to a
  filter and a native `@Query` is a JSON document: a filter, an envelope with
  `filter`/`sort`/`limit`/`skip`, or `filter` + `update` for a modifying query.
  The JSON must be valid, and bound values must be JSON-encodable.
- **`@Column` wins over `@DBField`.** When a field carries both, the mapping
  uses the `@Column` name. A field with only `@DBField` uses that name.
- **Lazy loading is explicit.** A plain `findById` hydrates eager collections
  and any requested fetch paths, but not lazy collections. Call
  `fetchCollections(entities, paths: [...])` or the generated
  `load<Property>()` accessors. `@Lazy` on a field is metadata; it does not make
  the read lazy by itself.
- **Cursor streaming is a driver hook with a working fallback.** `queryStream`
  opens a cursor through `DatabaseClient.openCursor` / `openDocumentCursor`.
  A driver with a native cursor overrides `supportsStreaming` /
  `supportsDocumentStreaming` together with those methods; a driver without one
  still works because the default materializes the result set and wraps it in a
  cursor. The cursor closes on exhaustion, error and subscription cancellation.
  `InMemoryDocumentClient` and the sample clients are reference streaming
  implementations. To-many collection hydration is skipped while streaming,
  because it needs every owner first.
- **`@Procedure` is relational-only.** It dispatches `CALL <name>(...)` on SQL
  dialects and throws `UnsupportedOperationException` for document dialects. It
  cannot return `Page` or `Slice`.
- **`@QueryHint` / `@QueryHints` are applied per dialect.** The hints are carried
  on `QueryCriteria`. SQL accepts `comment`, `timeout`, `fetchSize` and
  `maxRows`: `comment` prefixes the statement and the others become
  `StatementOptions`. MongoDB accepts `hint`, `comment` and `maxTimeMS` as find
  options. Any other hint name throws `UnsupportedOperationException` instead
  of being dropped, and a modifying or count document operation rejects hints
  it cannot apply.
- **`@Transactional` needs the interception proxy.** The interceptor matches
  when the pod is wrapped by the generated interception proxy. If that proxy is
  not registered in the runtime subclass registry, the annotation has no effect
  and the method runs without a transaction. Direct
  `PlatformTransactionManager` use still works.
- **Auditing applies per row.** `@CreatedDate`, `@LastModifiedDate`,
  `@CreatedBy`, `@LastModifiedBy` and `@DataVersion` are written per entity, not
  batched.
- **`@Version` is not an annotation of this package.** The optimistic-lock
  field is `@DataVersion`.
- **XA is in-memory only here.** `InMemoryXaResource` coordinates resources in
  process; it is not a durable distributed transaction log.
- **Persistence context is first-level only.** It lives for one unit of work.
  Cross-request caching is `RepositoryCache` / `CachingDatabaseClient`, which
  must be invalidated on writes.

## Testing

The package uses `dart_test.yaml` with the `vm:source` compiler because the
default incremental kernel cache can hand a later suite a library missing a
class when the generated test registry is large.

```sh
# generate the reflection registry used by entity tests
dart run jetleaf_tools build --test

# run the suite
dart test

# run a single suite
dart test test/smoke_test.dart
```

The tests use `test/support/fake_database_client.dart`, so no database server is
required. SQL is asserted statement by statement.

## Resources

| Resource | Link |
| --- | --- |
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Data documentation | [jetleaf.hapnium.com/docs/data](https://jetleaf.hapnium.com/docs/data) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

Related packages: `jetleaf` (bootstrap), `jetleaf_core` (IoC),
`jetleaf_data_sql` (relational engines), `jetleaf_data_mongo` (document engine),
`jetson` (JSON), `jetleaf_validation`.

## License

BSD 2-Clause License. See the repository [LICENSE](https://github.com/jetleaf/jetleaf/blob/main/LICENSE).
