# jetleaf_data parity on the MongoDB document dialect

This file maps the `jetleaf_data` public surface exercised by this app.
The driver is a deterministic recorder (`RecordingDocumentClient`), so
"covered" means the framework code path ran and the rendered documents were
validated - not that a live MongoDB server was contacted.

Legend:

- **covered** - exercised at runtime by `lib/parity/parity_suite.dart`.
- **metadata** - the annotation/symbol is parsed or stored, but no runtime
  behaviour consumes it (documented reason).
- **document n/a** - a relational-only feature that has no document-store
  meaning; the document behaviour is stated.
- **missing** - the framework leaves it unsupported or unimplemented.

Counts are printed by the app itself. Latest verified run:

```
checks: 141   passed: 133   failed: 0   skipped: 8
PARITY RESULT: PASS   (exit code 0)
```

The 8 skips are all documented below (declared queries, named-query execution,
Slice.hasNext, example execution, @Transactional interception, SQL migration
script generation). The table below lists symbols, not checks.

## Runtime / context

| Symbol | Status | Notes |
| --- | --- | --- |
| `DatabaseDialect` (pod) | covered | Container provides `const MongoDialect()`. |
| `ConnectionPool` (pod) | covered | `DefaultConnectionPool` over the shared recording client. |
| `AuditorAware<String>` (pod) | covered | Stamps `created_by` / `updated_by` with `container`. |
| `DocumentDialect.isRelational` | covered | Returns `false`. |
| `DocumentCapableClient.supportsDocuments` / `supportsSql` | covered | `true` / `false`; the app asserts no SQL is issued. |
| `DatabaseClient.isValid` | covered | Document client skips the SQL probe and reports healthy. |

## Entity & schema annotations (`entity.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `Entity` | covered | Every mapped class is `@Entity`. |
| `Table` | covered | Collection names (`app_users`, `mongo_sessions`, ...) come from `@Table`. |
| `Column` | covered | Renamed columns (`email_address`, `display_name`, `_id`, `city`, `zip_code`). |
| `Transient` | covered | `AppUser.scratch` and `SupportTicket._pending` are not persisted. |
| `AttributeOverride` | missing | Declared but not asserted by the app (no runtime use in the mapping path). |
| `AttributeOverrides` | missing | Same as `AttributeOverride`. |

## Id, generation and value generation (`id.dart`, `value_generation.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `Id` | covered | Single ids map to `_id`; `Account` uses an embedded id. |
| `GeneratedValue` / `GenerationStrategy.uuid` | covered | 36-char uuid hydrated after insert. |
| `IdGeneratorType` | covered | Custom `@TraceId` -> `trace-custom_generated`. |
| `EmbeddedId` | covered | `Account`/`AccountId` save and `findById(AccountId)`. |
| `GenerationEvent` / `ValueGenerationType` | covered | `@TraceToken` -> `token-insert`. |

## Relationships, embedded and collections

| Symbol | Status | Notes |
| --- | --- | --- |
| `OneToOne` | covered | `AppUser.profile`; metadata + target persistence. |
| `OneToMany` | covered | `AppUser.lines`; child saved through `OrderLineRepository`. |
| `ManyToOne` | covered | `OrderLine.user`, `MongoSession.lastEditor`. |
| `ManyToMany` | missing | Declared annotation only; no runtime use. |
| `CascadeType` / `FetchType` | metadata | Accepted by the relationship annotations. |
| `Embeddable` / `Embedded` | covered | `Address` flattens to `city`/`zip_code` and round-trips. |
| `ElementCollection` / `CollectionTable` | covered | `AppUser.tags`. |
| `MappedCollection` | metadata | Annotation object asserted; not mapped as a collection table. |
| `Lazy` | metadata | Applied to `MongoSession.lastEditor`; document fetch stays eager. |

## Auditing (`auditing.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `CreatedDate` | covered | Stamped on insert. |
| `LastModifiedDate` | covered | Stamped on insert and update. |
| `CreatedBy` | covered | From `AuditorAware`. |
| `LastModifiedBy` | covered | From `AuditorAware`. |
| `DataVersion` | covered | Starts at 0, increments, feeds the optimistic-lock filter. |

## Lifecycle (`lifecycle.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `PrePersist` / `PostPersist` | covered | Recorded in `LifecycleRecord.history`. |
| `PreUpdate` / `PostUpdate` | covered | |
| `PreRemove` / `PostRemove` | covered | |
| `PostLoad` | covered | Sets `stage = 'post-load'` on read. |
| `EntityListeners` | metadata | Annotation object asserted; no listener dispatch in this app. |

## Soft delete (`soft_delete.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `SoftDelete` | covered | `deleteById` writes `deleted: true`, `findAll` filters `deleted: false`. |

## Inheritance (`inheritance.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `MappedSuperclass` | covered | `LivingThing.species` appears on `Dog`. |
| `Inheritance` / `InheritanceType.singleTable` | covered | `Animal`/`Dog` persist and read back. |

## Conversion (`conversion.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `Enumerated` / `EnumType.name` | covered | `Priority.high` round-trips. |
| `Temporal` / `TemporalType.date` | covered | `DateTime` round-trips. |
| `Lob` | covered | Long string payload round-trips. |
| `Convert` | covered | `UpperCaseConverter` writes `QUIET`, reads `quiet`. |

## Named queries (`named_query.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `NamedQuery` | metadata | Stored on `EntityMetadata.getNamedQuery`. No repository execution path reads it (see framework issues). |
| `NamedQueries` | metadata | Annotation object asserted. |

## Query and advanced query

| Symbol | Status | Notes |
| --- | --- | --- |
| `Query` (JQL) | missing | Rendered as SQL and sent to `query`; a document-only client cannot run it. |
| `Query` (`nativeQuery: true`) | missing | Same SQL-only path. |
| `Modifying` | missing | Uses `execute` (SQL) only. |
| `Param` | covered | Bound by the declared-query path (which then fails on documents). |
| `Lock` / `LockModeType` | metadata | Asserted as annotation values; no locking in a document store. |
| `EntityGraph` | metadata | Asserted; document fetch is driven by `QueryCriteria.fetchPaths`. |
| `QueryHint` / `QueryHints` | metadata | Asserted. |
| `Procedure` | document n/a | Stored procedures are relational-only. |

## Transactional (`transactional.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `Transactional` | missing | Service methods run, but the interceptor never matches in the AOT build, so no transaction starts (issue 10). |
| `DataSourceTransactionManager` | covered | Direct begin/commit/rollback and read-only hint over the recording client. |
| `Propagation` / `Isolation` | metadata | Constants asserted; defaults are passed to `DefaultTransactionDefinition`. |

## Domain events (`domain_events.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `DomainEvents` | covered | `DefaultDomainEventsPublisher` discovers and publishes. |
| `AfterDomainEventPublication` | covered | Pending events cleared, including after a failed publication. |

## Repository markers (`repository_markers.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `Repository` (stereotype) | covered | All repository pods. |
| `NoRepositoryPod` | covered | `BaseAppRepository` is not instantiated. |
| `RepositoryDefinition` | missing | `AppUserReader` is skipped by proxy generation (no pod). |

## MongoDB-specific annotations (`mongo.dart`)

| Symbol | Status | Notes |
| --- | --- | --- |
| `Document` | metadata | `getCollection()` asserted; `EntityMetadataBuilder` does not read it (collection comes from `@Table`). |
| `DBField` | metadata | Annotation value asserted; mapping ignores it, so `MongoSession.token` is stored as `token`, not `session_token` (see issue 4). |
| `DBRef` | covered | Mapped as a reference column (`<property>_id` by default). The target id is stored and an identifier stub is rebuilt on read; `MongoReferenceResolver` provides lazy resolution through `LazyReference`/`LazyLoader`. |
| `Indexed` | covered | Name, `unique`, `sparse` and `expireAfterSeconds` reach `EntityIndex` and `MongoDialect.buildCreateIndexQuery`. |
| `CompoundIndex` | covered | Definition parsed into directions; `unique`, `sparse` and `expireAfterSeconds` carried into the index specification. |
| `TextIndexed` | covered | Per-field weights are merged into one collection text index and rendered as Mongo `weights`. |
| `GeoSpatialIndexed` | covered | `2dsphere` key plus `name`, `sparse`, `min`, `max` and `bits` options. |
| `Tailable` | partial | Carries `awaitData`/`maxAwaitTimeMS`; `MongoTemplate.tail` routes to a `TailableDocumentClient` or throws `UnsupportedOperationException`. The repository proxy does not yet consult the annotation. |

## Document dialect and driver

| Symbol | Status | Notes |
| --- | --- | --- |
| `MongoDialect` | covered | Name, relational flag, escaping, DDL and query renderings. |
| `MongoTypeMapper` | covered | Returned by `MongoDialect.getTypeMapper`. |
| `DocumentTypeMapper` | covered | via `MongoTypeMapper`. |
| `RenderedQuery` | covered | SQL/diagnostic text + document for select/count/delete/update. |
| `AbstractDocumentDialect.formatDebugDocument` | covered | Maps, lists, dates, strings, null. |
| `DatabaseClient` document methods | covered | insert/update/delete/find/count driven by repositories and template. |
| `DatabaseClient` transactions | covered | begin/commit/rollback/read-only/savepoints. |
| `QueryResult` / SQL methods | document n/a | `supportsSql` is `false`; the recorder rejects SQL to prove nothing leaks. |

## Mongo helper APIs

| Symbol | Status | Notes |
| --- | --- | --- |
| `MongoCriteria` | covered | eq/ne/gt/gte/lt/lte/between/inList/notIn/exists/regex/contains/startsWith/endsWith/isNull/isNotNull/and/or/raw/build/isEmpty. |
| `MongoUpdate` | covered | set/setOnInsert/unset/inc/mul/min/max/rename/currentDate/push/pushEach/addToSet/addToSetEach/pull/pullAll/popFirst/popLast/raw/build/isEmpty. |
| `MongoAggregation` | covered | match/group/sort/limit/skip/project/unwind/lookup/addStage/build/size/isEmpty + validation. |
| `MongoAggregationExecutor` | covered | Recording executor runs $match/$sort/$skip/$limit/$group/$project/$unwind/$lookup/$count/$addFields. |
| `UnsupportedMongoAggregationExecutor` | covered | Explicitly injected executor rejects `aggregate`; the default in-memory executor runs it. |
| `MongoTemplate` | covered | insert/find/findOne/update/delete/count/distinct/aggregate. |
| `MongoIndexSpecification` | covered | indexed/compound/text/geoSpatial factories, render, options, `parseCompoundDef` and error cases. |

## Paging

| Symbol | Status | Notes |
| --- | --- | --- |
| `Page`, `Pageable`, `PageRequest`, `Sort`, `SortOrder` | covered | Page total/page metadata, second-page skip, explicit sort. |
| `Slice` content / pageable | covered | A full chunk is returned. |
| `Slice.hasNext` | missing | Materialized as a `Page` with `total = chunk length`, so it is always `false` (issue 7). |

## Persistence / unit of work

| Symbol | Status | Notes |
| --- | --- | --- |
| `PersistenceContextHolder` | covered | `run` binds a context; `hasActiveContext` before/after. |
| `DefaultPersistenceContext` | covered | `save` registers the entity, `findById` returns the same managed instance. |
| Lazy loading (`@Lazy`) | metadata | Annotation applied to a relationship; no lazy loader is configured for the document client. |

## Cache

| Symbol | Status | Notes |
| --- | --- | --- |
| `CachingDatabaseClient` | covered | Caches `findDocuments`/`countDocuments`, evicts on write. |
| `DefaultRepositoryCache` | covered | Size asserted before/after eviction. |

## Callbacks

| Symbol | Status | Notes |
| --- | --- | --- |
| `DefaultEntityCallbacks` | covered | BeforeSave composition/order, AfterConvert, AfterSave, type filtering. |
| `BeforeSaveCallback` / `AfterSaveCallback` / `AfterConvertCallback` | covered | Implemented by local callbacks. |
| `BeforeConvertCallback` / `AfterLoadCallback` | missing | Not exercised (same dispatcher, but no callback implemented). |

## Tenancy

| Symbol | Status | Notes |
| --- | --- | --- |
| `TenantAwareDatabaseClient` | covered | Tenant field added to inserts and to every filter. |
| `TenantContext` | covered | Ambient `run` scopes operations. |
| `FixedTenantResolver` | covered | Explicit resolver wins. |

## Migration / schema

| Symbol | Status | Notes |
| --- | --- | --- |
| `DocumentMigrationHistoryRepository` | covered | ensureInitialized, exists, recordApplied, findAll. |
| Startup migration pass | covered | History read at boot without SQL. |
| `AutoSchemaSynchronizer` | document n/a | Returns an empty result for document dialects by design. |
| `DefaultMigrationScriptWriter` | document n/a | Requires a `SqlDialect`. |
| `SchemaMigration` | metadata | Annotation object asserted; no migration source in this app. |

## Configuration

| Symbol | Status | Notes |
| --- | --- | --- |
| `DataConfigurer` | covered | Dialect and converter hooks invoked. |
| `DefaultDialectRegistry` | covered | Registers and resolves `mongodb`. |
| `DefaultTypeConverterRegistry` | covered | Built-in converters present. |

## Not exercised, with reasons

| Symbol | Status | Reason |
| --- | --- | --- |
| `ReadWriteRoutingDatabaseClient` | missing | No read/write replica split in this app; one recording client is both. |
| `RowCursor` / `MaterializedRowCursor` | document n/a | `openCursor` is a SQL-result API; the document client issues no SQL. |
| `BatchExecutor`, `StoredProcedureCall`, `StatementOptions` | document n/a | SQL/procedure execution surface. |
| `PooledConnection` | covered indirectly | Every repository call leases through `DefaultConnectionPool`. |
| `ConnectionPoolFactory` | covered indirectly | The container builds the default pool from `DataConfig`. |
| `RepositoryCacheManager` | missing | `DefaultRepositoryCache` is used directly; no manager is configured. |
| `ExampleMatcher` custom matchers | missing | Only `Example.of` with the default matcher is asserted. |
| Lazy relationship loading | missing | `@Lazy` is parsed but no lazy loader is configured for the document client. |
| `MigrationRunner` / `MigrationEngine` | covered indirectly | The startup migration pass runs the document history repository. |
| `MongoAggregation` `$add`/`$concat` expressions | covered | Exercised by the recording executor's `$project`/`$group` helpers. |

## Framework issues

These are limitations or bugs observed while building this app. No
`jetleaf_data` source was edited for them.

### 1. `_id` shadows an `id` column when mapping documents

- **Where**: `packages/jetleaf_data/lib/src/driver/mapping/entity_row_mapper.dart:150`
  (`_normalize` removes underscores) and `:155-156` (`mapRow` builds one
  normalized map from every row entry).
- **Repro**: an entity with `@Id() String? id;` is inserted into a document
  store that adds the mandatory MongoDB `_id` field. The stored document is
  `{id: 'uuid', _id: ObjectId}`. `mapRow` normalizes both keys to `id`, and
  `_id` is written last, so the entity's `id` becomes the driver's `_id`.
- **Observed**: `findById(entity.id)` misses, because the entity now carries
  `_id` while the filter uses the `_id` column value it read back.
- **Expected**: an exact column-name match (`id`) should win over a normalized
  alias (`_id`), or `_id` should only hydrate a column named `_id`.
- **Workaround used here**: entities map their identifier to `_id` with
  `@Column(name: '_id')`, which is also the idiomatic MongoDB mapping.

### 2. Declared queries (`@Query`, `@Modifying`) are SQL-only

- **Where**: `packages/jetleaf_data/lib/src/repository/proxyable/proxyable_repository.dart:588-618`
  (`_executeDeclared` always calls `query`/`execute` on the ambient client).
- **Repro**: a repository on a `DocumentDialect` with a `@Query('SELECT u FROM AppUser u ...')`
  method. The proxy renders SQL and calls `DatabaseClient.query`.
- **Observed**: a document-only client throws (this app's recorder rejects the
  SQL); `@Modifying` is the same.
- **Expected**: document dialects should translate JQL to a `QueryCriteria`
  and use `findDocuments`/`updateDocuments`, or the build should reject
  declared queries on document repositories with a clear diagnostic.

### 3. `@NamedQuery` is stored but never executed

- **Where**: `packages/jetleaf_data/lib/src/mapping/entity_metadata.dart:916-921`
  stores named queries; no repository code calls `getNamedQuery`.
- **Observed**: only the metadata is available.
- **Expected**: a repository method or a lookup strategy should resolve named
  queries.

### 4. MongoDB annotations are not consumed by the mapping layer

- **Where**: `packages/jetleaf_data/lib/src/mapping/entity_metadata_builder.dart`
  reads `Entity`, `Table`, `Column`, relationships, indexes, auditing,
  lifecycle, conversion and soft-delete annotations, but never the
  annotations from `src/annotation/mongo.dart`. Only
  `src/dialect/mongo/mongo_index_specification.dart` reads `Indexed`,
  `CompoundIndex`, `TextIndexed` and `GeoSpatialIndexed` in its factories.
- **Observed**: `@Document('x')` does not name the collection (`@Table` does),
  `@DBRef` now stores a reference id and hydrates a stub, and `@Indexed` now
  feeds the index metadata. `@DBField` is read by `_buildColumn`, but `@Column`
  still wins when both are present.
- **Expected**: the Mongo annotations should feed the metadata the dialect uses.

### 5. `@RepositoryDefinition` contracts are not generated

- **Where**: the repository proxy writer only emits contracts that resolve to
  a repository root; `AppUserReader` (annotated `@Repository` +
  `@RepositoryDefinition(...)`) is silently skipped.
- **Observed**: no proxy, so the pod cannot be injected.
- **Expected**: the marker should make the interface a repository pod.

### 6. Derived `Containing` keeps PartTree's `%` wildcards as literal percent

- **Where**: `packages/jetleaf_data/lib/src/dialect/mongo/mongo_dialect.dart`
  `_renderPart` (`containing` case, around line 418) calls `_pattern(...,
  literal: true)`, while `packages/jetleaf_data/lib/src/query/part_tree.dart`
  passes the value already wrapped as `%value%` (the LIKE form).
- **Repro**: `findByDisplayNameContaining('Ada')` on a document dialect.
- **Observed**: `{display_name: {$regex: '%Ada%'}}` - a literal-percent regex
  that cannot match "Ada Lovelace".
- **Expected**: `{display_name: {$regex: 'Ada'}}` (or `.*Ada.*`), matching the
  fluent `MongoCriteria.contains`, which escapes the value without wildcards.
- **Note**: `StartingWith`/`EndingWith` do expand the wildcards and render
  `^Gra.*` / `.*per$`, which works; only `containing` is literal.

### 7. `Slice.hasNext` is lost when a Slice is materialized as a Page

- **Where**: `packages/jetleaf_data/lib/src/repository/proxyable/proxyable_repository.dart:445-469`.
  For `ReturnKind.slice` the total is set to `rows.length` and the page
  factory builds a `Page`; `SimplePage.hasNext` then compares page number
  with `getTotalPages()`.
- **Repro**: `findByAgeLessThan(100, PageRequest(0, 2))` returning two rows.
- **Observed**: `hasNext()` is `false` even though another chunk exists.
- **Expected**: a Slice should report `hasNext` from "the chunk was full"
  (content length == page size), as in the Slice contract.

### 8. Relationship property paths cannot be resolved by the Mongo dialect

- **Where**: `packages/jetleaf_data/lib/src/dialect/mongo/mongo_dialect.dart`
  `_columnKey` (around line 616) resolves a relationship segment's join column
  and then looks that join column up as a column of the owner
  (`getColumnByProperty`), but relationship join columns are not registered in
  `EntityMetadata.getColumns()`.
- **Repro**: `Part(property: 'profile.bio')` rendered with `MongoDialect`.
- **Observed**: `QueryDerivationException: No column "profile_id" on AppUser`.
- **Expected**: either navigate the embedded document (`profile.bio`) or
  resolve the synthesized join column without requiring a column entry.

### 9. `save` treats a caller-assigned `@EmbeddedId` as an existing entity

- **Where**: `packages/jetleaf_data/lib/src/repository/core/abstract_crud_repository.dart`
  `save` (around line 264) branches on `id == null`; with an `@EmbeddedId`
  supplied by the caller it goes to `_updateByEmbeddedId`, which throws
  `OptimisticLockException` when no document exists yet.
- **Repro**: `accountRepository.save(Account()..id = AccountId(tenant: 'acme', number: '42'))`.
- **Observed**: `OptimisticLockException: Account#AccountId(acme/42) could not be updated`.
- **Expected**: an existence check, or an explicit persist API for assigned
  identifiers. Workaround in this app: seed the document, then `findById`.

### 10. `@Transactional` service methods are not intercepted in the AOT app

- **Where**: `packages/jetleaf_data/lib/src/transaction/interceptor/transactional_method_interceptor.dart:155-163`
  resolves `@Transactional` from the reflected method/declaring class. The
  generated annotation registry (`lib/_jetleaf/.../registry_annotations.g.dart`)
  contains no `Transactional` instances for application methods.
- **Repro**: an `@Transactional` method on a `@Service` called from a runner.
- **Observed**: no `beginTransaction`/`commitTransaction`/`setReadOnly` reaches
  the recording client; the method body runs unprotected.
- **Expected**: the interceptor should match and open a transaction. Direct
  `DataSourceTransactionManager` usage works, so the gap is annotation
  discovery, not the manager.