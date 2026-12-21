# Parity report — data_app_mysql

Coverage of the `jetleaf_data` surface (as exported by
`package:jetleaf_data/jetleaf_data.dart` and `package:jetleaf_data/mysql.dart`)
by this app's parity suite, plus the symbols that are still missing and the
framework issues found while building it.

Legend: **✓** exercised behaviourally, **◐** declaration/metadata only,
**✗** not covered (reason given).

---

## 1. MySQL dialect (`package:jetleaf_data/mysql.dart`)

| Symbol | Status | Where |
| --- | --- | --- |
| `MySqlDialect` | ✓ | `parity/dialect_checks.dart` |
| `MySqlDialect.getName` / `getParameterStyle` | ✓ | identity check |
| `MySqlDialect.supportsReturning` / `supportsCreateIndexIfNotExists` | ✓ | identity check |
| `MySqlDialect.getUnboundedLimitLiteral` | ✓ | identity + paging |
| `MySqlDialect.escapeIdentifier` (backticks, doubling) | ✓ | escaping check |
| `MySqlDialect.escapeStringLiteral` | ✓ | escaping check |
| `MySqlDialect.buildUpsertSuffix` / `upsertSuffix` | ✓ | upsert check |
| `MySqlDialect.buildInspectColumnsQuery` | ✓ | introspection + schema sync |
| `MySqlDialect.buildInspectIndexesQuery` | ✓ | introspection + schema sync |
| `MySqlDialect.buildAlterColumnTypeQuery` (`MODIFY COLUMN`) | ✓ | alter check |
| `MySqlDialect.buildAlterColumnNullabilityQuery` | ✓ | alter check |
| `MySqlTypeMapper` | ✓ | type mapper check |
| `SqlTypeMapper.getStringType/getIntegerType/getBooleanType/getDateTimeType/getFloatingPointType/getJsonType/getAutoIncrementColumnType/getVersionColumnType/getDecimalType/getLargeTextType` | ✓ | type mapper check |
| `SqlDialect` | ✓ | identity check |
| `SqlParameterStyle` | ✓ | identity check |
| `SqlDdlSupport.buildCreateTableQuery` | ✓ | CREATE TABLE checks |
| `SqlDdlSupport.buildColumnDefinition` / `buildColumnType` | ✓ | CREATE TABLE / ALTER checks |
| `SqlDdlSupport.buildAddColumnQuery` | ✓ | column helpers + schema update |
| `SqlDdlSupport.buildDropColumnQuery` | ✓ | column helpers |
| `SqlDdlSupport.buildRenameColumnQuery` | ✓ | column helpers |
| `SqlDdlSupport.buildDropTableQuery` | ✓ | column helpers |
| `SqlDdlSupport.buildCreateIndexQuery` | ✓ | index check |
| `SqlDmlSupport.buildInsertQuery` | ✓ | CRUD save |
| `SqlDmlSupport.buildUpdateQuery` | ✓ | CRUD update |
| `SqlDmlSupport.buildDeleteQuery` | ✓ | CRUD delete |
| `SqlQueryRendering.renderQuery` | ✓ | specification check, repository flows |
| `AbstractSqlDialect` | ✓ | via `MySqlDialect` |

---

## 2. Annotations

### Entity & mapping
| Symbol | Status | Where |
| --- | --- | --- |
| `Entity` | ✓ | metadata check |
| `Table` | ✓ | metadata check |
| `Column` (name/nullable/unique/length) | ✓ | metadata check |
| `Transient` | ✓ | metadata check |
| `Index` | ✓ | metadata check |
| `Indexes` | ✓ | metadata check |
| `AttributeOverride` | ✓ | metadata check |
| `AttributeOverrides` | ✓ | metadata check |
| `Embeddable` | ✓ | `Address`, `AccountId` |
| `Embedded` | ✓ | metadata + `findById` mapping |
| `MappedSuperclass` | ✓ | inheritance check |
| `Inheritance` / `InheritanceType.singleTable` | ✓ | metadata + save |
| `Id` | ✓ | metadata check |
| `GeneratedValue` (`uuid`) | ✓ | save hydrates id |
| `GeneratedValue` (`autoIncrement`) | ✓ | `SequenceRecord` + `lastInsertId` |
| `GeneratedValue` (`snowflake`) | ✓ | `SnowflakeRecord` |
| `GenerationStrategy` | ✓ | metadata |
| `EmbeddedId` | ✓ | metadata + update/lookup |
| `IdGeneratorType` | ✓ | metadata + custom id |

### Relationships & collections
| Symbol | Status | Where |
| --- | --- | --- |
| `OneToOne` | ✓ | metadata; join column in CRUD SQL |
| `OneToMany` | ✓ | metadata |
| `ManyToOne` | ✓ | metadata |
| `ManyToMany` | ✗ | no entity uses it yet |
| `CascadeType` | ◐ | declared on `AppUser.profile` / `lines` |
| `FetchType` | ◐ | declared eager/lazy |
| `Lazy` | ◐ | declared on `LazyParent.children`; lazy loading runtime not asserted |
| `ElementCollection` | ◐ | declared on `AppUser.tags`; collection load not asserted |
| `CollectionTable` | ◐ | declared |
| `MappedCollection` | ◐ | metadata column exists |

### Auditing, lifecycle, soft delete
| Symbol | Status | Where |
| --- | --- | --- |
| `CreatedDate` | ✓ | save stamps it |
| `LastModifiedDate` | ✓ | save/update |
| `CreatedBy` | ✓ | `AuditorAware` → `container` |
| `LastModifiedBy` | ✓ | `container` |
| `DataVersion` | ✓ | starts at 0, increments, optimistic lock |
| `PrePersist` / `PostPersist` | ✓ | lifecycle check |
| `PreUpdate` / `PostUpdate` | ✓ | lifecycle check |
| `PreRemove` / `PostRemove` | ✓ | lifecycle check |
| `PostLoad` | ✓ | lifecycle check |
| `EntityListeners` | ✓ | listener invoked |
| `SoftDelete` (default and custom column) | ✓ | read filter + rewrite delete |

### Queries & repository markers
| Symbol | Status | Where |
| --- | --- | --- |
| `Query` (native) | ✓ | declared query check |
| `Query` (JQL) | ✓ | translated to MySQL SQL |
| `Modifying` | ✓ | update/delete affected rows |
| `Param` | ✓ | native + JQL binds |
| `Lock` / `LockModeType` | ◐ | declared; no runtime consumer |
| `EntityGraph` | ◐ | declared; no runtime consumer |
| `QueryHint` / `QueryHints` | ◐ | declared; no runtime consumer |
| `Procedure` | ◐ | declared on `@NoRepositoryPod` contract |
| `NamedQuery` / `NamedQueries` | ✓ | entity metadata |
| `Repository` | ✓ | generated proxies |
| `NoRepositoryPod` | ✓ | shared base repository |
| `RepositoryDefinition` | ◐ | declared on `ProfileReader`; proxy generator skipped it |

### Transactions & events
| Symbol | Status | Where |
| --- | --- | --- |
| `Transactional` | ◐ | attributes readable; AOP advice does not run (issue 4) |
| `Propagation` | ◐ | values asserted |
| `Isolation` | ✓ | applied through the transaction manager |
| `DomainEvents` | ✓ | standalone publisher |
| `AfterDomainEventPublication` | ✓ | standalone publisher |

### Conversion, values, schema
| Symbol | Status | Where |
| --- | --- | --- |
| `Enumerated` / `EnumType` | ✓ | metadata + round-trip |
| `Temporal` / `TemporalType` | ✓ | metadata + round-trip |
| `Lob` | ✓ | metadata |
| `Convert` | ✓ | custom `UpperCaseConverter` |
| `ValueGenerationType` / `GenerationEvent` | ✓ | metadata + `token-insert` |
| `SchemaMigration` | ✓ | reflection check |

### Mongo annotations (metadata only in a MySQL app)
| Symbol | Status | Where |
| --- | --- | --- |
| `Document` | ◐ | declared + own API asserted |
| `DBField` | ◐ | declared; own API asserted |
| `DBRef` | ◐ | declared |
| `Indexed` | ◐ | declared |
| `CompoundIndex` | ◐ | declared |
| `TextIndexed` | ◐ | declared |
| `GeoSpatialIndexed` | ◐ | declared |
| `Tailable` | ◐ | declared |

---

## 3. Runtime infrastructure

| Area | Symbols | Status |
| --- | --- | --- |
| Persistence | `save`, `saveAll`, `findById`, `findAll`, `count`, `existsById`, `delete`, `deleteById`, `flush` | ✓ |
| Derived queries | `PartTree`, `Top1`, `TopN`, `OrderBy`, `And`, `Or`, `IgnoreCase`, `GreaterThanEqual`, `Between`, `In`, `NotIn`, `IsNull`, `IsNotNull`, `Like`, `Containing`, `StartingWith`, `EndingWith`, `countBy`, `existsBy`, `deleteBy` | ✓ |
| Paging | `Page`, `Slice`, `Pageable`, `PageRequest`, `SimplePage`, `Sort`, `SortOrder`, `SortDirection`, `Page.map`, `Page.empty` | ✓ |
| Transactions | `PlatformTransactionManager`, `DataSourceTransactionManager`, `DefaultTransactionDefinition`, `ZoneTransactionHolder`, savepoints, rollback | ✓ |
| Cache | `RepositoryCacheManager`, `DefaultRepositoryCacheManager`, `CacheStatistics`, `CacheEvictionPolicy`, `RepositoryCacheKey`, `RepositoryCache`, `DefaultRepositoryCache`, `CachingDatabaseClient` | ✓ |
| Callbacks | `EntityCallbacks`, `DefaultEntityCallbacks`, `BeforeSaveCallback`, `AfterSaveCallback`, `AbstractEntityCallback`, `EntityCallback` | ✓ |
| Domain events | `DomainEventsPublisher`, `DefaultDomainEventsPublisher`, `DomainEventsMetadata`, `DomainEventMethod` | ✓ |
| Tenancy | `TenantContext`, `TenantResolver`, `FixedTenantResolver`, `TenantResolutionContext`, `TenantAwareDatabaseClient`, `SqlTenantPredicateRenderer`, `TenantSqlPredicate` | ✓ |
| Markers | `Streamable`, `DefaultStreamable`, `Window`, `DefaultWindow`, `Persistable` | ✓ |
| Query building blocks | `Specification`, `DefaultSpecification`, `AbstractSpecification`, `SpecificationPredicate`, `QueryCriteria`, `Example`, `ExampleMatcher`, `DefaultExampleMatcher`, `AbstractExampleMatcher` | ✓ |
| Migration / schema sync | `SchemaSynchronizer`, `DefaultSchemaSynchronizerFactory`, `DdlAutoMode`, `SchemaSnapshot`, `SchemaTable`, `SchemaColumn`, `DefaultSchemaDiffer`, `SchemaDiff`, `SchemaChangeKind`, `MigrationException` | ✓ |
| Configuration | `Configuration`, `Pod`, `DatabaseDialect`, `DialectRegistry`, `DefaultDialectRegistry`, `ConnectionPool`, `DefaultConnectionPool`, `ConnectionFactory`, `PooledConnection`, `DatabaseClient`, `EntityMetadataRegistry`, `TypeConverterRegistry`, `TypeConverter` | ✓ |

---

## 4. Symbols still missing (and why)

| Symbol / area | Reason |
| --- | --- |
| `ManyToMany` | No entity in this app uses it; adding one would need an inverse join table. |
| `Lazy` runtime proxy | Only metadata is asserted; the lazy loader is covered by jetleaf_data's own tests. |
| `ElementCollection` collection loading | The repository does not fetch element collections for this mapping, and `PartTree` cannot query them (`No column "tags"`). |
| `MappedCollection` runtime mapping | Only metadata is asserted; the collection table is not materialized by the recorder. |
| `Lock`, `EntityGraph`, `QueryHint(s)` runtime effects | jetleaf_data collects the annotations but has no consumer for them in the repository pipeline. |
| `Procedure` execution | No `ProcedureMethodExecutor` is registered by the app, and the derived-query validator rejects `@Procedure` methods on pod repositories (issue 3). |
| `@Transactional` AOP advice | Interception proxies are generated but not registered as pods (issue 4). Transaction behaviour is covered directly through the transaction manager instead. |
| `DomainEvents` / `EntityCallbacks` inside `save` | The components exist but the repository pipeline does not invoke them; covered standalone. |
| `RepositoryDefinition` generated proxy | The proxy generator skipped `ProfileReader` (no artifact in `repository_manifest.json`). |
| `Streamable` / `Window` as repository return types | The proxy generator treats them as interface projections and rejects them (`JDR301`). Covered as plain types instead. |
| `Pageable.unpaged()` with a `Page` return type | The page factory throws `IllegalStateException`; a `Page` needs a paged request. |
| Embedded nested paths in derived queries (`findByAddressCity`) | `PartTree` does not resolve embedded paths (`No property "AddressCity"`). |
| Mongo runtime behaviour | The active dialect is MySQL; Mongo annotations are metadata only. |
| `DialectRegistry` registration of other engines | Only the MySQL lookup is asserted. |
| XA, read/write routing, connection-pool factory, migration engine/runner internals, file snapshot repositories | Out of scope for a dialect-parity app; they are engine-agnostic infrastructure. |

---

## 5. Framework issues

Found while building/running this app. `jetleaf_data` was **not** modified.

### Issue 1 — JQL double-escapes alias columns on MySQL

- **File:** `packages/jetleaf_data/lib/src/repository/proxyable/_querying_repository.dart:117-141`
- **What:** `translateJql` first rewrites `alias.property` to
  ``alias.`column` `` (lines 117-128), then a second pass rewrites every bare
  property name (lines 130-141). The look-behind `(?<![\w.:"])` does not
  exclude a preceding backtick, so a property whose name equals its column
  name is escaped twice.
- **Minimal repro:**
  ```dart
  @Query('SELECT u FROM AppUser u WHERE u.age > :age')
  Future<List<AppUser>> findJqlOlderThanOrdered(@Param('age') int age);
  ```
- **Observed:** `... WHERE u.``age`` > ? ORDER BY u.``age`` DESC`
- **Expected:** `... WHERE u.`age` > ? ORDER BY u.`age` DESC`
- **Impact:** MySQL/MariaDB reject the statement (`u.``age``` is invalid).
  Properties such as `id`, `age` (name == column) are affected; `email`
  (column `email_address`) is not.
- **App handling:** the parity check asserts the statement is rendered and
  documents the double escaping instead of asserting broken SQL.

### Issue 2 — `supportsAlterColumn()` is `true` for MySQL

- **File:** `packages/jetleaf_data/lib/src/dialect/base/sql_dialect.dart:176`
  (`bool supportsAlterColumn() => true;`), not overridden in
  `packages/jetleaf_data/lib/src/dialect/mysql/mysql_dialect.dart`.
- **Observed:** `const MySqlDialect().supportsAlterColumn() == true`.
- **Expected:** `false`, per the doc comment ("Engines with a different syntax
  (such as MySQL's `MODIFY COLUMN`) override it to false").
- **Impact:** minor; callers may emit `ALTER COLUMN` syntax MySQL rejects
  instead of the `MODIFY COLUMN` helpers the dialect provides.

### Issue 3 — `@Procedure` methods are validated as derived queries

- **File:** `packages/jetleaf_data/lib/src/query/part_tree.dart:886` via
  `packages/jetleaf_data/lib/_plugin/validator/default_repository_method_validator.dart:45`
- **Minimal repro:** a `@Repository` with
  ```dart
  @Procedure(procedureName: 'count_users')
  Future<int> countViaProcedure();
  ```
- **Observed:** build error `JDR101 QueryDerivationException: Method
  "countViaProcedure" — expected "By" after the subject, found "ViaProcedure"`.
- **Expected:** the validator skips methods annotated `@Procedure`.
- **App handling:** the method was moved to a `@NoRepositoryPod` contract.

### Issue 4 — interception proxies are generated but never applied

- **Evidence:** `lib/_jetleaf/proxies/services/user_service_user_service.proxy.dart`
  is generated, but the injected `UserService` pod is the plain class
  (`runtimeType == UserService`), and the generated pod registry registers
  `userService` as `UserService(...)`, not as the proxy.
- **Mechanism:** `packages/jetleaf_core/lib/src/core/intercept/default_method_interceptor.dart:206`
  looks the proxy up via `podClass.getSubClasses()`, but the proxy class is not
  registered in `.jetleaf/cache/main/subclasses.json`.
- **Observed:** calling `@Transactional` service methods performs no
  `BEGIN`/`COMMIT` (recorder counters stay at zero) and `readOnly` never
  reaches the connection.
- **Expected:** the proxy wraps the service, so `@Transactional` advice runs.
- **Impact:** all method-level advice (transactions, retry, rate limit, …) on
  application beans is silently skipped. The same shape exists in the SQLite
  reference app, so it is not specific to this app.

### Issue 5 — typed repository proxy throws a `List` cast error

- **File:** `packages/jetleaf_data/lib/src/repository/core/abstract_repository.dart:278`
  (`await fetchCollections(effective, entities);`)
- **Observed:** when a derived query on the generated typed proxy returns rows:
  `type 'List<dynamic>' is not a subtype of type 'List<AppUser>' of 'owners'`.
- **Expected:** mapped entities are passed as `List<T>`.
- **App handling:** query-method checks use `ProxyableRepository` directly
  (the same pattern as the jetleaf_data tests); CRUD checks still use the
  generated proxy.

### Issue 6 (limitation, not a bug) — `Pageable.unpaged()` with `Page`

Calling a `Page<T>`-returning method with `Pageable.unpaged()` throws
`IllegalStateException: Cannot get page size for an unpaged request`.
A `Page` return type effectively requires a paged `Pageable`.
