# jetleaf_data × PostgreSQL parity

Symbol-by-symbol record of what `data_app_postgres` covers with
`PostgreSqlDialect`, what is still missing, and why.

Last verified run (`dart run lib/main.dart`):

```
dialect            8/8     callbacks          5/5
annotation        16/16    conversion         4/4
query             22/23    inheritance        2/2
paging             7/7     soft-delete        2/2
id-generation      4/4     transaction        9/10
domain-events      2/2     platform          14/14
repository-crud   15/15
TOTAL 110/112 (2 skipped)  RESULT: all parity checks passed
```

Legend

| Mark | Meaning |
| --- | --- |
| ✅ | Covered: the app exercises it and asserts the result. |
| ◐ | Partial: declared/accepted but a behavior could not be asserted, or only one direction is covered. |
| ⛔ | Not covered: reason given. |
| N/A | Not applicable to the PostgreSQL/SQL dialect (document-store only). |

- **2 skipped checks** are checks the app deliberately does not assert as
  passing: `@Lock` clause rendering and `@Transactional` container proxy
  wiring. Both are recorded under [Framework issues](#framework-issues).

---

## 1. Annotation parity

Every annotation exported by `package:jetleaf_data/annotation.dart`
(77 symbols across 20 files).

### Entity and schema mapping

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@Entity` | ✅ | `EntityMetadataRegistry` resolves all 17 entities; rows map back to instances. |
| `@Table` | ✅ | `getTableName()` is `app_users`, `soft_records`, ... |
| `@Column` | ✅ | name/`nullable`/`unique`/`length` assertions on `email_address`. |
| `@Transient` | ✅ | `scratch` is absent from mapped columns. |
| `@AttributeOverride` | ✅ | `ShippingRecord.address.city` maps to `ship_city`. |
| `@AttributeOverrides` | ✅ | `city`/`zip` both renamed and the originals absent. |
| `@Embeddable` | ✅ | `Address`, `AccountId`. |
| `@Embedded` | ✅ | `AppUser.address` expands to columns, is not a flat column. |
| `@Index` | ✅ | `@Index(columnList: 'email_address', unique: true)`. |
| `@Indexes` | ✅ | `idx_user_age` is in `getIndexes()` and in the DDL. |
| `@MappedSuperclass` | ✅ | `LivingThing.species` appears on `Animal`, listed in `getMappedSuperclasses()`. |
| `@Inheritance` / `InheritanceType` | ✅ | `Animal` reports a single-table strategy; `Dog` saves as a subclass. |

### Identifiers and generation

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@Id` | ✅ | `getIdColumn().isId()`. |
| `@GeneratedValue` | ✅ | `isGenerated()`. |
| `GenerationStrategy` | ✅ | `uuid` (AppUser) and `autoIncrement` (Counter); BIGSERIAL DDL for the latter. |
| `@IdGeneratorType` | ✅ | `@TraceId` produces `trace-custom_generated` on insert. |
| `@EmbeddedId` | ✅ | `AccountId` round-trips `tenant`/`number`; `hasEmbeddedId()`. |
| `GenerationEvent` | ✅ | `token` generation is bound to `GenerationEvent.insert`. |
| `@ValueGenerationType` | ✅ | `@TraceToken` produces `token-insert`. |

### Auditing and versioning

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@CreatedDate` | ✅ | `createdAt` set on insert. |
| `@LastModifiedDate` | ✅ | `updatedAt` set on insert and update. |
| `@CreatedBy` | ✅ | `createdBy == 'container'` from the `AuditorAware` pod. |
| `@LastModifiedBy` | ✅ | `updatedBy == 'container'`. |
| `@DataVersion` | ✅ | `version` column, starts at 0, and the UPDATE carries the version predicate. |

### Relationships and collections

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@OneToOne` | ✅ | `AppUser.profile` → `AppProfile`; eager fetch plan. |
| `@OneToMany` | ✅ | `AppUser.lines` → `OrderLine` (`mappedBy`). |
| `@ManyToOne` | ✅ | `OrderLine.user` → `AppUser`. |
| `@ManyToMany` | ✅ | `BookAuthor.books` → `Book`. |
| `RelationshipAnnotation` | ✅ | Common base of the four annotations above. |
| `CascadeType` | ✅ | `CascadeType.all` declared and accepted by the mapper. |
| `FetchType` | ✅ | `FetchType.eager` on `profile`. |
| `@ElementCollection` | ✅ | `AppUser.tags`. |
| `@CollectionTable` | ✅ | `user_tags`/`user_id`/`tag`. |
| `@MappedCollection` | ⛔ | No `Map`-valued collection is modeled; the element-collection path is covered by `@ElementCollection` instead. |

### Queries

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@Query` | ✅ | Native and JQL forms; JQL renders `FROM "app_users" AS ... WHERE ... $1`. |
| `@Modifying` | ✅ | UPDATE runs and the dialect numbers its parameters. |
| `@Param` | ✅ | Named parameters bound in order for native and JQL. |
| `@NamedQuery` | ✅ | `NamedRecord.byLabel` is in `getNamedQuery()`. |
| `@NamedQueries` | ✅ | `NamedRecord.all` is registered from the plural annotation. |
| `@Lock` | ⛔ | Declared but never consumed; see [Framework issues](#framework-issues). |
| `@EntityGraph` | ◐ | Accepted on the method; no observable SQL effect in this build. |
| `@QueryHint` | ◐ | Accepted on the method; the generated proxy drops it and no hint reaches the driver. |
| `@QueryHints` | ⛔ | Plural form not used; same unobservable behavior as `@QueryHint`. |
| `@Procedure` | ⛔ | Needs stored-procedure metadata and a callable procedure; the recorder has no procedure catalog. |

### Lifecycle, events and soft delete

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@PrePersist` | ✅ | `stage == 'post-persist'` after save. |
| `@PostPersist` | ✅ | Same save check. |
| `@PreUpdate` | ✅ | Update of a loaded record ends at `post-update`. |
| `@PostUpdate` | ✅ | Same check. |
| `@PreRemove` | ✅ | Delete of a loaded record ends at `post-remove`. |
| `@PostRemove` | ✅ | Same check. |
| `@PostLoad` | ✅ | Reading `lc-1` sets `post-load`. |
| `@EntityListeners` | ✅ | `StampListener` sets `listener-pre-persist` on save; registered in metadata. |
| `@DomainEvents` | ✅ | `DefaultDomainEventsPublisher` invokes `domainEvents()` and the event reaches a listener. |
| `@AfterDomainEventPublication` | ✅ | The pending-event list is cleared after publication. |
| `@SoftDelete` | ✅ | `deleteById` records an UPDATE of the flag; reads add the `deleted` predicate. |

### Conversion

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@Convert` | ✅ | `UpperCaseConverter`: `'lower'` binds as `'LOWER'`, `'MIXED'` loads as `'mixed'`. |
| `@Enumerated` | ✅ | Enum stored by name. |
| `EnumType` | ✅ | `EnumType.name`. |
| `@Temporal` | ✅ | Date-only temporal column. |
| `TemporalType` | ✅ | `TemporalType.date`. |
| `@Lob` | ✅ | Large text column. |

### Transactions and repository markers

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@Transactional` | ◐ | The interceptor itself is verified (commit, rollback, read-only); the container does not wrap the service pod (see Framework issues). |
| `Propagation` | ✅ | `required`, `requiresNew`, `mandatory` and `nested` (savepoint) asserted through `TransactionTemplate`. |
| `Isolation` | ⛔ | The recorder reports `supportsIsolationLevels() == false`, so no isolation level can be applied. |
| `@NoRepositoryPod` | ✅ | `BaseAppRepository` is a contract only and has no pod of its own. |
| `@RepositoryDefinition` | ◐ | Declared on `NamedRecordReader`; `jl build` registers its type and method but no pod or proxy is generated, so it cannot be called. |

### Lazy loading and migrations

| Symbol | Status | Evidence |
| --- | --- | --- |
| `@Lazy` | ⛔ | No lazy relationship is declared. Lazy accessors are generated async extensions; covering them needs a dedicated entity pair and a call into the generated `load<Property>()` extension. |
| `@SchemaMigration` | ⛔ | A registered `@SchemaMigration` migration pod was not applied at startup (`0 applied`), and the documented `extends SqlMigration` example does not compile. Removed from the app; see Framework issues. |

### Document-store annotations

| Symbol | Status | Reason |
| --- | --- | --- |
| `@Document`, `@DBField`, `@DBRef`, `@Indexed`, `@CompoundIndex`, `@TextIndexed`, `@GeoSpatialIndexed`, `@Tailable` | N/A | These belong to the Mongo/document dialect. This app runs the SQL/PostgreSQL path, and the recorder is not a document store. |

**Annotation totals:** 58 fully covered, 4 partial, 7 not covered,
8 not applicable. All 20 annotation families are represented: 19 are
exercised on the SQL path and the Mongo family is not applicable to this
dialect.

---

## 2. Runtime and API parity

### Dialect (`package:jetleaf_data/postgres.dart`)

| Symbol | Status | Evidence |
| --- | --- | --- |
| `PostgreSqlDialect` | ✅ | Registered as the `DatabaseDialect` pod and asserted to be the active type. |
| `PostgresTypeMapper` | ✅ | `JSONB`, `BIGSERIAL`, `DOUBLE PRECISION`, `TIMESTAMP WITH TIME ZONE`, `TEXT`. |
| `DatabaseDialect` / `SqlDialect` | ✅ | `getName() == 'postgresql'`, dollar-numbered style, `RETURNING`, idempotent indexes, unbounded limit literal, identifier escaping. |
| Query rendering | ✅ | `$1` placeholders, `AND`/`OR`, `BETWEEN`, `IN`, `LIKE`, `LOWER(...)`, `IS NULL`, ordering, `LIMIT/OFFSET`. |
| DDL rendering | ✅ | `CREATE TABLE IF NOT EXISTS`, `PRIMARY KEY`, `CREATE [UNIQUE] INDEX IF NOT EXISTS`, `DROP TABLE IF EXISTS`. |
| DML rendering | ✅ | INSERT (id excluded when auto-increment, `RETURNING`), UPDATE (version predicate), DELETE. |
| Introspection | ✅ | `information_schema.columns` and `pg_indexes` queries. |
| `DialectRegistry` | ✅ | Shared registry resolves `postgresql` and the `postgres://` URL. |

### Repository and query engine

| Symbol | Status | Evidence |
| --- | --- | --- |
| `JetleafRepository` | ✅ | Generated proxy over `SimpleJetleafRepository`/`DefaultRepositoryExecutor`. |
| `CrudRepository` / `ListCrudRepository` | ✅ | save, saveAll, saveAndFlush, findById, findAll, findAllById, existsById, count, deleteById, delete, deleteAllInBatch. |
| `PagingAndSortRepository` | ✅ | `findPage`, `findAllSorted`. |
| `findByProperty` | ✅ | Derived single-result lookup by property name. |
| `flush` | ✅ | Exercised through `saveAndFlush`. |
| `ProxyableRepository` | ✅ | Used implicitly by every generated repository proxy. |
| `RepositoryExecutor` | ✅ | `DefaultRepositoryExecutor` dispatches CRUD, derived and declared queries. |
| Derived queries | ✅ | `findByEmail`, `IgnoreCase`, `Between`, `In`, `NotIn`, `IsNull`, `IsNotNull`, `Containing`, `StartingWith`, `EndingWith`, `GreaterThan`, `GreaterThanEqual`, `LessThan`, `LessThanEqual`, `OrderBy...Desc`, `Top`/`Top10`, `countBy`, `existsBy`, `deleteBy`. |
| `@Query` execution | ✅ | Native, JQL, `@Modifying`, named parameters. |
| Projections | ✅ | DTO (`UserSummary`) and interface (`UserView`). |
| `Stream` results | ✅ | `Stream<AppUser>` consumed with `toList()`. |
| `RepositoryQueryLookupStrategy` | ⛔ | No custom strategy pod; the default lookup is used. |
| `Persistable`, `Streamable`, `Window` markers | ⛔ | Not implemented by any entity. |

### Paging

| Symbol | Status | Evidence |
| --- | --- | --- |
| `Page` / `SimplePage` | ✅ | Content, total elements, total pages, number, size, `hasNext`. |
| `Slice` | ✅ | Element count, `hasNext`, `hasContent`. |
| `PageRequest` / `Pageable` | ✅ | Offset/limit SQL plus `getNext`, `getPrevious`, `getFirst`. |
| `Unpaged` | ✅ | `isUnpaged()`, `getFirst()`, empty sort. |
| `Sort` / `SortOrder` | ✅ | Rendered `ORDER BY ... DESC` from a `Sort` argument and a `Pageable`. |
| `Limit` | ⛔ | Not used; `PageRequest` covers limiting. |
| `ScrollPosition` (`Keyset`/`Offset`) | ⛔ | No scrolling repository method is declared. |

### Driver, pool and execution

| Symbol | Status | Evidence |
| --- | --- | --- |
| `DatabaseClient` | ✅ | The recorder implements the full contract. |
| `QueryResult` | ✅ | Rows and affected-row counts used by every check. |
| `DefaultConnectionPool` / `ConnectionFactory` | ✅ | One physical connection reused from idle; active/idle counts. |
| `PoolConfiguration` | ✅ | `maxConnections` honored. |
| `PooledConnection` | ✅ | Checkout/close through the pool. |
| `DatabaseTemplate` | ✅ | `queryForList` over the recorder. |
| `BatchExecutor` (`DefaultBatchExecutor`) | ✅ | One batched insert, parameters kept out of the SQL text. |
| `RowCursor` (`MaterializedRowCursor`) | ✅ | Length, position, row walk, exhaustion. |
| `StatementOptions` | ⛔ | Not exercised. |
| `StoredProcedureCall` | ⛔ | No procedure catalog in the recorder. |
| `ReadWriteRoutingDatabaseClient` | ⛔ | Needs a read/write routing configuration; not part of this app. |
| `DriverExceptionTranslator` | ⛔ | The recorder never throws driver errors. |

### Transactions

| Symbol | Status | Evidence |
| --- | --- | --- |
| `PlatformTransactionManager` | ✅ | Auto-configured `DataSourceTransactionManager` from the pool. |
| `TransactionTemplate` | ✅ | Commit, read-only, rollback, requiresNew, mandatory, nested savepoint. |
| `TransactionalMethodInterceptor` | ✅ | Direct `aroundInvocation` proves commit, read-only and rollback from `@Transactional` metadata. |
| `TransactionStatus` | ✅ | `isNewTransaction`, `isReadOnly`, `hasSavepoint`, `getContext`, `isCompleted`. |
| `DefaultTransactionDefinition` | ✅ | Propagation/read-only definitions. |
| `TransactionManagerBinder` | ✅ | Startup log: interceptor bound to `DataSourceTransactionManager`. |
| XA (`XaTransactionManager`, `InMemoryXaResource`) | ⛔ | Requires an XA-capable driver and two-phase configuration. |

### Cache, tenancy, persistence

| Symbol | Status | Evidence |
| --- | --- | --- |
| `RepositoryCache` / `DefaultRepositoryCache` | ✅ | Put/get/contains/evict/LRU bound. |
| `RepositoryCacheManager` | ✅ | Region put/get/evict, entity eviction, statistics. |
| `CachingDatabaseClient` | ✅ | Second identical query served from cache; a write evicts. |
| `CacheEvictionPolicy` | ✅ | Insert/update/delete policy predicates. |
| `TenantContext` | ✅ | Zone-scoped current tenant, restored afterwards. |
| `TenantResolver` / `FixedTenantResolver` / `HeaderTenantResolver` | ✅ | Fixed and case-insensitive header resolution. |
| `TenantAwareDatabaseClient` | ✅ | Appends a SQL tenant predicate and parameter. |
| `SqlTenantPredicateRenderer` / `TenantSqlPredicate` | ✅ | Custom renderer used in the check. |
| `PersistenceContext` / `DefaultPersistenceContext` | ✅ | Identity map: two `findById` calls return the same instance and issue one SELECT. |
| `PersistenceContextHolder` | ✅ | Zone binding around repository calls. |
| `UnitOfWork` | ⛔ | Not used; the identity-map path covers the context itself. |
| `LazyReference` / `LazyLoader` | ⛔ | Tied to `@Lazy`, which is not covered. |

### Migration, configuration, callbacks

| Symbol | Status | Evidence |
| --- | --- | --- |
| `AutoSchemaSynchronizer` | ✅ | `update` creates the table and indexes, `validate` executes no DDL, `dropAll` drops it. |
| `DdlAutoMode` | ✅ | `update`/`validate` exercised; startup uses the default `update`. |
| `SchemaSynchronizationResult` | ✅ | Created tables, statements executed. |
| Migration engine at startup | ◐ | Runs on every boot (`migrationInitializer`), but no versioned migration is applied. |
| `DataConfigurer` | ⛔ | No custom configurer is registered. |
| `AuditorAware` | ✅ | Custom auditor pod supplies `container`. |
| `DefaultDomainEventsPublisher` | ✅ | Invokes event/after-publication methods and dispatches to the bus. |
| `DefaultEntityCallbacks` | ⛔ | Lifecycle callbacks are covered through entities; the callback registry itself is not directly exercised. |

### Identifier generation

| Symbol | Status | Evidence |
| --- | --- | --- |
| `IdentifierGenerator` | ✅ | Custom `TraceIdGenerator`. |
| `ValueGenerator` | ✅ | Custom `TokenGenerator`. |
| Built-in `uuid` | ✅ | 36-char identifier assigned on insert. |
| Built-in `autoIncrement` | ✅ | Id omitted from INSERT, returned through `RETURNING`. |
| Built-in `snowflake` / `sequence` | ⛔ | No entity uses them in this app. |

---

## 3. Framework issues

### F1. `@Lock` is declared but never consumed

- **Where:** `packages/jetleaf_data/lib/src/annotation/query_advanced.dart:39`
  (`final class Lock`), `packages/jetleaf_data/lib/src/query/lock_mode.dart:36`
  (`enum LockModeType`).
- **Minimal repro:**
  ```dart
  @Lock(LockModeType.pessimisticWrite)
  @Query('SELECT u FROM AppUser u WHERE u.id = :id')
  Future<AppUser?> findWithHints(@Param('id') String id);
  ```
- **Observed:** `SELECT "id", ... FROM "app_users" AS u WHERE u."id" = $1` — no
  locking clause. A search of `jetleaf_data/lib` finds `LockModeType`
  referenced only in the annotation declaration.
- **Expected:** PostgreSQL renders `FOR UPDATE` (or the annotation is rejected
  with a clear "unsupported" error). The app records this as a skipped check.

### F2. `@Transactional` service proxies are generated but never registered

- **Where:** generated file
  `lib/_jetleaf/proxies/services/tx_probe_service_tx_probe_service.proxy.dart`;
  pod registry `lib/_jetleaf/main/data_app_postgres/registry_pods.g.dart`
  (registers `p7.TxProbeService(await factory.get(...))` directly);
  type registry `lib/_jetleaf/main/data_app_postgres/registry_types.g.dart`
  (no `$$JLInterfaced$$TxProbeService` entry);
  consumer `jetleaf_core/lib/src/core/intercept/default_method_interceptor.dart`
  `processAfterInitialization` at line 205 (looks up a `$$JLInterfaced$$`
  subclass via `podClass.getSubClasses()`).
- **Minimal repro:** any `@Service` with a `@Transactional` method, e.g.
  `TxProbeService.write`, called through the container.
- **Observed:** no `begin`/`commit` reaches the driver when the service method
  is called normally. The generated proxy exists on disk but is not a pod and
  not a registered subclass, so `DefaultMethodInterceptor` returns the plain
  pod.
- **Expected:** the container wraps the pod in the generated proxy so
  `@Transactional` opens a transaction. The app works around it by calling
  `TransactionalMethodInterceptor.aroundInvocation` directly and by using
  `TransactionTemplate`.

### F3. Domain events are not published by the repository save path

- **Where:** `packages/jetleaf_data/lib/src/callback/domain/domain_events_publisher.dart:193`
  defines `DefaultDomainEventsPublisher`; no repository or persistence source
  calls it.
- **Minimal repro:** an `@Entity` with
  `@DomainEvents() List<X> domainEvents()` and
  `@AfterDomainEventPublication() void clear()`, then `repository.save(entity)`.
- **Observed:** the event list is untouched and the after-publication hook does
  not run. (A private, unannotated field is also treated as a column: before
  `@Transient()` was added, the INSERT threw
  `PrivateFieldAccessException: Cannot access private field or getter "_events"`.)
- **Expected:** save/flush publishes pending events through the event bus and
  then clears them. The app verifies the publisher itself instead.

### F4. The `@SchemaMigration` example cannot compile

- **Where:** `packages/jetleaf_data/lib/src/annotation/schema_migration.dart:28`
  (usage example `final class CreateUsers extends SqlMigration`) versus
  `packages/jetleaf_data/lib/src/migration/core/migration.dart:241`
  (`final class SqlMigration`).
- **Observed:** `The class 'SqlMigration' can't be extended outside of its
  library because it's a final class.`
- **Expected:** the example extends `Migration`, or `SqlMigration` is not
  `final`.

### F5. A registered `@SchemaMigration` pod is not applied at startup (unresolved)

- **Where:** `packages/jetleaf_data/lib/src/migration/configuration/migration_initializer.dart`
  and the migration engine.
- **Repro:** a `@SchemaMigration()` `Migration` pod (registered as
  `createAuditLog` in the AOT registry, empty history table) then boot.
- **Observed:** `Migration migrate completed ... (0 applied, 0 reverted)` and no
  SQL for the migration is recorded.
- **Expected:** one applied migration on an empty history.
- **Status:** no root cause found; the migration was removed and versioned
  migration execution is recorded as not covered. Listed here so the
  observation is not lost.

---

## 4. What is still missing, and why

- **`@Lazy` / `LazyReference` / `LazyLoader`** — the lazy accessors are
  generated async extensions; covering them needs a dedicated lazy entity pair
  and a call into `load<Property>()`. Not attempted here.
- **`@MappedCollection`** — no `Map`-valued collection is modeled.
- **`@QueryHints`, `@Procedure`, `StatementOptions`, `StoredProcedureCall`** —
  the recorder has no procedure catalog and the generated proxy drops hints.
- **`Isolation`** — the recorder cannot apply isolation levels.
- **XA transactions** — need an XA-capable driver.
- **`ReadWriteRoutingDatabaseClient`** — needs a routing configuration.
- **`UnitOfWork`, `Persistable`, `Streamable`, `Window`** — no app code uses
  them; the persistence context identity map and `JetleafRepository` cover the
  core behavior.
- **Versioned migrations** — see F5.
- **Mongo/document annotations** — not applicable to the PostgreSQL dialect.
