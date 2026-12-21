# jetleaf_data parity report — `data_app_custom_driver`

This app proves that a developer can bring **their own database driver and
dialect** to `jetleaf_data`. It does not reuse the reference app's
`SqliteDatabaseClient`; both the client and the dialect are defined inside this
application.

## What is app-defined

| Piece | File | Notes |
| --- | --- | --- |
| `WorkshopDatabaseClient extends DatabaseClient` | `lib/support/workshop_database_client.dart` | Hand-written driver: prepared-statement cache, transaction frame stack with implicit savepoints, read-only enforcement, streaming cursors, `StatementOptions`, parameter normalization, document capability over a JSON table, `REGEXP` function, metadata probes. |
| `WorkshopSqlDialect extends AbstractSqlDialect` | `lib/support/workshop_sql_dialect.dart` | App-defined dialect (`getName() == "workshop"`), backtick quoting, SQLite-compatible engine switches. |
| `WorkshopTypeMapper extends SqlTypeMapper` | `lib/support/workshop_sql_dialect.dart` | App-defined type mapper. |
| `_WorkshopDataConfigurer extends DataConfigurer` | `lib/data_config.dart` | Registers the dialect (`workshop`, `workshop-sql`, `ws`) and the `MoneyConverter`. |
| `MoneyConverter extends BaseTypeConverter` | `lib/domain/entities.dart` | Used by `@Convert`. |
| `ParityReport` | `lib/support/parity_report.dart` | Assertion/summary harness. |

## How to run

```bash
cd jetleaf/sample_projects/data_app_custom_driver
jl build --root .          # regenerate the AOT registry after adding files
dart run lib/main.dart     # boots, runs the parity suite, prints the summary
```

The app recreates `.jetleaf/workshop.sqlite` on every run. It exits `0` when
every assertion passes (`RESULT: OK`) and `1` otherwise. Documented framework
gaps are printed as `GAP` lines and do not fail the run; they are listed below.

Extra SQL assets: `db/migration/V1__workshop_init.sql` (migration engine),
`schema.sql` and `data.sql` (SQL init).

## Result

```
PARITY SUMMARY: 190 passed, 0 failed, 190 total
KNOWN GAPS: 10
RESULT: OK
```

Per area: driver/client 34, dialect 18, configuration 12, rendering 13, cache 9,
callbacks 1, tenancy 6, migrations 6, CRUD 21, derived queries 20, paging 6,
declared queries 4, relationships 2, embedded id 7, overrides/converter 6,
lifecycle 4, soft delete 4, inheritance 3, conversion 3, custom generation 3,
transactions 8.

---

## Coverage

Legend: ✅ exercised and passing · ⚠️ partially exercised or documented gap · ❌ not covered.

### Annotations (`lib/annotation.dart`)

| Family | Symbols | Status |
| --- | --- | --- |
| Auditing | `CreatedBy`, `CreatedDate`, `LastModifiedBy`, `LastModifiedDate`, `DataVersion` | ✅ |
| Collection | `ElementCollection`, `CollectionTable` | ⚠️ mapped, values not written by saves (gap 5) |
| Collection | `MappedCollection` | ❌ map-valued collections are not exercised |
| Conversion | `Convert`, `Enumerated`, `EnumType`, `Temporal`, `TemporalType`, `Lob` | ✅ |
| Domain events | `DomainEvents`, `AfterDomainEventPublication` | ❌ not wired into repository execution in this version |
| Embedded | `Embeddable`, `Embedded` | ✅ |
| Entity | `Entity`, `Table`, `Column`, `Transient`, `AttributeOverride`, `AttributeOverrides` | ✅ |
| Id | `Id`, `GeneratedValue` (uuid), `IdGeneratorType`, `EmbeddedId` | ✅ (`GenerationStrategy.identity/sequence` are not exercised: the app-defined dialect only implements the inline SQLite auto-increment form) |
| Index | `Index`, `Indexes` | ✅ |
| Inheritance | `MappedSuperclass`, `Inheritance`/`InheritanceType.singleTable` | ⚠️ subclass works, base-repository lookup does not (gap 9) |
| Lazy | `Lazy` | ❌ no lazy relationship accessor is generated for this app |
| Lifecycle | `PrePersist`, `PostPersist`, `PreUpdate`, `PostUpdate`, `PostLoad` | ✅ |
| Lifecycle | `PreRemove`, `PostRemove` | ⚠️ not asserted (delete path is covered, the stage values are not) |
| Lifecycle | `EntityListeners` | ❌ no listener class is wired |
| Mongo | `Document`, `DBField`, `DBRef`, `Indexed`, `CompoundIndex`, `TextIndexed`, `GeoSpatialIndexed`, `Tailable` | ❌ document-specific; see MongoDB dialect below |
| Named queries | `NamedQuery` | ⚠️ recorded in metadata, no executor consumes it (gap 11) |
| Named queries | `NamedQueries` | ❌ container not used |
| Query | `Query` (JQL + native), `Param`, `Modifying` | ⚠️ `@Modifying` renders invalid SQL (framework issue 3) |
| Query advanced | `Lock`, `EntityGraph`, `QueryHint`, `QueryHints`, `Procedure` | ❌ not implemented by the repository executor |
| Relationships | `OneToOne`, `OneToMany`, `ManyToOne`, `CascadeType`, `FetchType` | ⚠️ metadata/DDL work; cascade persist is not flushed (gap 4) |
| Relationships | `ManyToMany` | ❌ join-table write path not exercised |
| Repository markers | `NoRepositoryPod` | ✅ base repository is not instantiated on its own |
| Repository markers | `RepositoryDefinition` | ❌ not used |
| Schema | `SchemaMigration` | ❌ migration pods are not declared |
| Soft delete | `SoftDelete` | ⚠️ active value not stamped on insert (gap 7) |
| Transactions | `Transactional`, `Propagation`, `Isolation` | ⚠️ annotation is materialized, interceptor not applied (gap 10); propagation/isolation exercised programmatically |
| Value generation | `ValueGenerationType`, `GenerationEvent` | ✅ |

### Driver (`lib/driver.dart`)

| Symbol | Status |
| --- | --- |
| `DatabaseClient`, `SqlCapableClient`, `DocumentCapableClient`, `TransactionCapableClient`, `CloseableClient` | ✅ custom implementation |
| `QueryResult` | ✅ |
| `RowCursor`, `QueryCursor`, `AbstractRowCursor`, `MaterializedRowCursor` | ✅ streaming cursor + materialized fallback |
| `StatementOptions` (`fetchSize`, `queryTimeout`, `maxRows`) | ✅ `maxRows` honoured, timeout checked |
| `ConnectionFactory`, `ConnectionPool`, `ConfigurableConnectionPool`, `PoolConfiguration`, `DefaultConnectionPool`, `PooledConnection` | ✅ |
| `ConnectionPoolFactory`, `DefaultConnectionPoolFactory` | ✅ configured |
| `AbstractConnectionPool` | ✅ used through `DefaultConnectionPool` |
| `EntityRowMapper`, `RowMapper` | ✅ used by repositories |
| `BatchExecutor` | ❌ not exercised |
| `DriverExceptionTranslator`, `DatabaseExceptionTranslator`, `DatabaseTemplate` | ❌ not exercised |
| `StoredProcedureCall` | ❌ no stored procedures in SQLite |
| `ReadWriteRoutingDatabaseClient`, `StatementClassifier` | ❌ single writer; not configured |

### Dialect (`lib/src/dialect`)

| Symbol | Status |
| --- | --- |
| `DatabaseDialect`, `RenderedQuery` | ✅ custom dialect |
| `SqlDialect`, `AbstractSqlDialect`, `SqlParameterStyle` | ✅ |
| `SqlTypeMapper` | ✅ custom `WorkshopTypeMapper` |
| `SqlQueryRendering`, `SqlDmlSupport`, `SqlDdlSupport`, `SqlRenderContext`, joins | ✅ inherited from the base and exercised through derived queries/DDL |
| `DialectRegistry`, `DefaultDialectRegistry`, `ConfigurableDialectRegistry` | ✅ registered through `DataConfigurer` |
| `DocumentDialect`, `DocumentTypeMapper`, `AbstractDocumentDialect`, `MongoDialect` | ❌ the app is relational; document *client* capability is tested directly |
| MySQL/PostgreSQL dialects | ❌ not registered in this app |

### Repository (`lib/repository.dart`)

| Symbol | Status |
| --- | --- |
| `JetleafRepository`, `CrudRepository`, `ListCrudRepository`, `PagingAndSortRepository`, `ListPagingAndSortRepository` | ✅ |
| `SimpleJetleafRepository` | ✅ |
| `RepositoryFactorySupport` | ✅ used indirectly by the container |
| `ProxyableRepository` | ✅ derived queries and declared queries |
| `Persistable` | ✅ `Account` uses it so an assigned `@EmbeddedId` is inserted instead of updated |
| `Streamable` | ❌ no repository method returns it |
| `Window` | ❌ no window query is declared |
| `RepositoryQueryLookupStrategy` | ❌ default strategy only |
| `GeneratedRepositoryDescriptor` | ✅ used by generated proxies |

### Query (`lib/query.dart`)

| Symbol | Status |
| --- | --- |
| `Specification`, `AbstractSpecification`, `DefaultSpecification`, `SpecificationPredicate` | ✅ rendered through the custom dialect and executed |
| `Example`, `ExampleMatcher`, `ExamplePredicateBuilder`, `ExamplePredicate` | ✅ predicate built |
| `QueryCriteria`, `QueryMethod`, `Part`, `PartTree`, `ParameterBinder` | ✅ exercised through repositories |
| `LockMode` | ❌ no locking support in SQLite |
| `ProcedureMethodExecutor` | ❌ no stored procedures |

### Paging (`lib/paging.dart`)

`Page` ✅, `Pageable` ✅, `PageRequest` ✅, `AbstractPageRequest` ✅, `Sort` ✅,
`SortOrder` ✅, `SortDirection` ✅, `Slice` ⚠️ (return cast fails, gap 1),
`SimplePage` ✅, `SlicedChunk` ✅, `Unpaged` ⚠️ (rejected by paged derived
queries, gap 2), `Limit` ❌, `ScrollPosition` ❌.

### Mapping, persistence and configuration

`EntityMetadata`, `EntityMetadataRegistry`, `EntityMetadataBuilder`,
`ColumnMetadata`, `RelationshipMetadata`, `EntityIndex`, `NamingStrategy`,
`TypeConverter`, `TypeConverterRegistry`, `BaseTypeConverter`, built-in
converters, `AuditorAware`, `EntityTypeDiscoverer` ✅.
`PersistenceContext`/`UnitOfWork`/`EntityState`/`CollectionChange`/
`EntitySnapshot` ❌ directly (cascade behaviour is observed through the
repository, gap 4). `Lazy`, `LazyLoader`, `LazyReference` ❌.
`@Configuration`, `@Pod`, `DataConfigurer`, auto-configuration ✅.

### Cache, callbacks, events, tenancy

`RepositoryCache`/`DefaultRepositoryCache` ✅, `RepositoryCacheManager`/
`DefaultRepositoryCacheManager`/`CacheStatistics`/`CacheEvictionPolicy` ✅,
`CachingDatabaseClient` ✅.
`EntityCallback`, `BeforeSaveCallback`, `AbstractEntityCallback`,
`DefaultEntityCallbacks`, `EntityCallbacks` ✅. `DomainEventsPublisher` ❌.
`RepositoryEvent` ❌ (only migration events occur, in the startup log).
`TenantContext` ✅, `TenantResolver`/`FixedTenantResolver` ✅,
`TenantAwareDatabaseClient` ✅. `HeaderTenantResolver` ❌,
`SqlTenantPredicateRenderer` ❌.

### Transactions (`lib/transaction.dart`)

`PlatformTransactionManager`, `DataSourceTransactionManager`,
`AbstractPlatformTransactionManager`, `TransactionTemplate`,
`TransactionDefinition`, `DefaultTransactionDefinition`,
`TransactionStatus`, `DefaultTransactionStatus`, `TransactionContext`,
`ZoneTransactionHolder`, `TransactionResource`,
`PooledConnectionTransactionResource` ✅. `TransactionInterceptor`/
`TransactionalMethodInterceptor` ⚠️ (gap 10). XA (`XaTransactionManager`,
`XaResource`, `InMemoryXaResource`) ❌.

### Migration

`MigrationProperties`, `MigrationInitializer`, `MigrationStrategy`,
`MigrationEngine`, `MigrationHistoryRepository` (SQL),
`MigrationLockManager` (table), schema synchronization (`ddl-auto`),
`SqlInitProperties`/`SqlInitRunner` ✅. `MigrationCallback`,
`MigrationConfigurer`, custom `Migration` pods, generation mode ❌.

### Tenancy, exceptions, id generation

Tenancy as above. Exceptions (`DataAccessException`, `ConstraintException`,
`ConcurrencyException`, `MappingException`, `MigrationException`,
`TransactionException`, `ResourceException`, `ResultException`) ❌ not
deliberately triggered. `IdentifierGenerator` ✅, `ValueGenerator` ✅,
`IdentifierGenerationContext`/`ValueGenerationContext` ✅.

---

## Known gaps

Most of these are printed by the app as `GAP` lines (the `@EmbeddedId` lookup
gap is checked inline instead).

1. **`Slice<T>` return cast** — the executor returns `SimpleSlice<dynamic>`.
2. **`Pageable.unpaged()`** — rejected by a paged derived query.
3. **`@Modifying` JQL update** — rendered without `SET`.
4. **Cascade persist** (`@OneToOne`, `@OneToMany`) — children are registered in
   the persistence context but never flushed.
5. **`@ElementCollection`** — mapped but never written by repository saves.
6. **Cascaded target table** — follows from 4.
7. **`@SoftDelete` active value** — not written on insert.
8. **`@EmbeddedId` lookups** — `findById`/`findAll` (the insert works once the
   entity implements `Persistable`).
9. **Single-table inheritance** — the base repository cannot see subclass rows.
10. **`@Transactional` interception** on `@Service` methods.
11. **`@NamedQuery`** — metadata only.

---

## Framework issues

These were found while building the app. `jetleaf_data` was **not** modified.

### 1. JQL `@Modifying` update drops `SET`
- **File/line:** `packages/jetleaf_data/lib/src/repository/proxyable/_querying_repository.dart:82` (`translateJql`), regex at line 87.
- **Repro:** `@Modifying @Query('UPDATE AppUser SET age = :age WHERE email = :email')`.
- **Observed:** prepared SQL `UPDATE `app_users` `age` = ? WHERE `email_address` = ?` → `SqliteException(1): near "`age`": syntax error`.
- **Expected:** `UPDATE `app_users` SET `age` = ? WHERE `email_address` = ?`.
- **Cause:** the optional alias group in the entity regex consumes `SET`, and the whole match is replaced by `UPDATE <table>`; the alias is discarded because it is a keyword, but the consumed `SET` is not re-emitted.

### 2. `Slice<T>` repository methods fail at the return cast
- **File/line:** `packages/jetleaf_data/lib/src/repository/proxyable/proxyable_repository.dart:481`.
- **Repro:** `Future<Slice<AppUser>> findByAgeLessThan(int age, Pageable pageable);`
- **Observed:** `type 'SimpleSlice<dynamic>' is not a subtype of type 'Slice<AppUser>?' in type cast`.
- **Expected:** a `Slice<AppUser>`.
- **Cause:** `SimpleSlice<dynamic>` is constructed without the entity type argument.

### 3. Paged derived queries reject `Pageable.unpaged()`
- **File/line:** `proxyable_repository.dart:453` (`effectivePageable.getPageSize()`).
- **Repro:** `findByAgeGreaterThan(0, Pageable.unpaged())`.
- **Observed:** `IllegalStateException: Cannot get page size for an unpaged request.`
- **Expected:** all rows, as `Pageable.unpaged()` means "no limit".

### 4. Cascade persist is registered but never flushed
- **File/line:** `packages/jetleaf_data/lib/src/persistence/context/abstract_persistence_context.dart:490` (`_cascadeSave`), called from `registerSave` (line ~225). `PersistenceContext` exposes no flush operation.
- **Repro:** save an `AppUser` with a new `AppProfile` and new `OrderLine`s under `cascade: [CascadeType.all]`.
- **Observed:** child ids stay `null`, no child rows exist.
- **Expected:** children are inserted and linked.

### 5. `@ElementCollection` is mapped but never written
- **File/line:** `packages/jetleaf_data/lib/src/mapping/entity_metadata_builder.dart:918` builds the relationship; no repository code writes the collection table.
- **Repro:** `@ElementCollection @CollectionTable(name: 'user_tags', ...) List<String> tags`.
- **Observed:** reload returns `[]`.
- **Expected:** values persisted to `user_tags` and reloaded.

### 6. `@SoftDelete` does not stamp the active value on insert
- **File/line:** `packages/jetleaf_data/lib/src/repository/core/abstract_crud_repository.dart:1627` (`_applySoftDeleteFilter`) filters reads; the insert path never writes `getSoftDeleteActiveValue()`.
- **Repro:** save a new `SoftRecord` without setting `deleted`; then `findAll()`.
- **Observed:** the row has `deleted = NULL` and is invisible.
- **Expected:** the active value (`false`/0) is written on insert.

### 7. Assigned identifiers are always treated as existing rows
- **File/line:** `packages/jetleaf_data/lib/src/repository/core/abstract_crud_repository.dart:302` (`_isNew`).
- **Repro:** save a new `Account` with an `@EmbeddedId`.
- **Observed:** `UPDATE accounts SET balance = ? WHERE tenant = ? AND number = ?` → 0 rows.
- **Expected:** an `INSERT` unless the entity says it is not new.
- **Workaround in this app:** `Account implements Persistable<AccountId>`.

### 8. `DataConfigurer` hooks are skipped unless the configurer is instantiated elsewhere
- **File/line:** `packages/jetleaf_data/lib/src/core/context/default_repository_context.dart:356` calls `podsOf<DataConfigurer>(...)` with the default `allowEagerInit: false`; `libraries/jetleaf_core/lib/src/pod/core/default_listable_pod_factory.dart:555` then skips singleton pods that are not created yet.
- **Repro:** declare only `@Pod() DataConfigurer dataConfigurer()` and rely on `configureDialects`.
- **Observed:** the hook never runs (the dialect is not in the registry).
- **Expected:** all declared `DataConfigurer` pods are resolved and invoked.
- **Workaround in this app:** another infrastructure pod takes `DataConfigurer` as a constructor parameter, which forces its creation.

### 9. Single-table inheritance: base repository cannot see subclass rows
- **File/line:** entity metadata/inheritance handling in `packages/jetleaf_data/lib/src/mapping/entity_metadata_builder.dart` (inheritance section around `_walkFields`/`getInheritanceStrategy`).
- **Repro:** save a `Dog` (extends `Animal`, `@Inheritance(singleTable)`); then `AnimalRepository.findById(dog.id)`.
- **Observed:** `null`; `DogRepository.findById` finds it.
- **Expected:** the base repository resolves the row from the shared table/discriminator.

### 10. `@Transactional` on `@Service` methods is not intercepted
- **File/line:** `packages/jetleaf_data/lib/src/core/configuration/transaction_manager_binder.dart:191` only binds the manager to `TransactionInterceptor`; the interceptor is never part of the service proxy's invocation chain (`libraries/jetleaf_core/lib/src/core/intercept/abstract_method_dispatcher.dart:77`).
- **Repro:** `@Transactional() Future<void> commit(...)` on a `@Service`; inside, check `ZoneTransactionHolder.getCurrent()`.
- **Observed:** annotation is visible through `Class<WorkshopTxService>().getMethod('commit').getDirectAnnotation<Transactional>()`, but the zone is `null` and no rollback happens.
- **Expected:** the method runs inside a transaction zone and rolls back on error.
- **What works instead:** programmatic `TransactionTemplate` (commit, rollback, read-only, isolation, nested savepoints).

### 11. `@NamedQuery` has no executor
- **File/line:** `packages/jetleaf_data/lib/src/mapping/entity_metadata.dart:952` exposes `getNamedQuery`, but nothing in `lib/src` calls it.
- **Repro:** declare `@NamedQuery(name: 'NamedRecord.byLabel', query: ...)`.
- **Observed:** the query text is in metadata but cannot be executed.
- **Expected:** a repository method can run a named query (e.g. `@Query('NamedRecord.byLabel')` or by method name).
