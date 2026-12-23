---
title: Entities and mapping
description: "Map Dart classes to tables or collections with annotations for columns, ids, embeddables, relationships and auditing."
---

# Entities and mapping

An entity is a plain Dart class annotated with `@Entity()`. Jetleaf reads its
annotations and fields into `EntityMetadata`, and every other part of the data
layer - repositories, query derivation, DDL generation, row mapping - consumes
that metadata. Entities need a zero-argument constructor and writable fields: the
runtime instantiates them and assigns columns through field setters.

## Kinds of data classes

The data layer uses several kinds of ordinary Dart classes. The annotations and
where they appear decide their role.

| Kind | Declared as | Used for | Documented in |
| --- | --- | --- | --- |
| Entity | `@Entity()` class with an `@Id` | Table or document mapping | This page |
| Embeddable | `@Embeddable()` class | Reusable group of columns | This page |
| Repository contract | `@Repository()` interface or abstract class extending `Repository<T, ID>` | Generated data access | [Repositories](./repositories.md) |
| DTO projection | Plain class with a constructor | Shaped query results | [Projections and fragments](./projections-and-fragments.md) |
| Interface projection | Interface with getters | Shaped query results | [Projections and fragments](./projections-and-fragments.md) |
| Fragment implementation | Class implementing a fragment interface | Extra repository behavior | [Projections and fragments](./projections-and-fragments.md) |
| Type converter | `BaseTypeConverter` subclass | Custom column conversion | This page |

## How entity metadata is built

`jl build` generates the reflection registries that the runtime reads. Entity
metadata itself is built at runtime, on first use, by `EntityMetadataBuilder`
and cached in the `EntityMetadataRegistry`. Hot reload evicts and rebuilds it.

Changing an annotation generally does not require a rebuild, but adding or
renaming a class or member does, because the reflection registry is generated.
The builder:

1. Requires a direct `@Entity` on the class.
2. Resolves the table name: `@Table.name`, then `@Entity.tableName`, then
   `@Document.collection`, then the naming strategy (snake_case by default).
3. Walks the class hierarchy, skipping `Object` and de-duplicating by field name.
4. Skips `static` and `const` fields and fields with a direct `@Transient`.
5. Records relationship fields as relationships, keeping a reflective handle so
   cascade and snapshot code can read and write them.
6. Expands `@Embedded` and `@EmbeddedId` fields into nested columns.
7. Maps a `DocumentReference` field (`@DBRef`) to a column holding the target
   identifier, remembering the target type.
8. Collects `@Index`, `@Indexes`, `@CompoundIndex` and the document index
   annotations into `EntityIndex` entries.
9. Requires at least one `@Id` column, or throws `EntityMappingException`.

The resulting `EntityMetadata<T>` exposes `getTableName()`, `getColumns()`,
`getRelationships()`, `getRelationshipColumns()`, `getIndexes()`,
`getIdColumn()`, `getVersionColumn()`, `getInheritanceStrategy()`,
`getDiscriminatorColumn()`, `getNamedQueries()`, `getDocumentReferences()` and
the auditing column accessors.

## The `@Entity` class

```dart title="lib/user.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  @Column(name: 'is_active')
  bool active = true;

  @CreatedDate()
  DateTime? createdAt;

  User();
}
```

`@Entity({String? tableName})` can name the table directly when you do not need
other table options. `@Table(name:, catalog:, schema:)` sets the table name and
optional catalog or schema qualification. A catalog without a schema is ignored
by SQL rendering, so set both when you need catalog qualification.

By default a class name maps to a snake_case table name and field names map to
snake_case columns. Override them explicitly on `@Table` and `@Column`.

## `@Column` and `@Transient`

| Option | Default | Purpose |
| --- | --- | --- |
| `name` | Derived from field name | Physical column name. |
| `nullable` | `true` | Whether the column accepts `NULL`. |
| `unique` | `false` | Adds a unique constraint. |
| `length` | Engine default | Maximum length for string columns. |
| `precision` | Engine default | Total digits for numeric columns. |
| `scale` | Engine default | Fractional digits for numeric columns. |
| `columnDefinition` | — | Raw engine-specific column type or definition. |
| `insertable` | `true` | Whether the column participates in inserts. |
| `updatable` | `true` | Whether the column participates in updates. |

Every non-relationship, non-transient field becomes a column even without an
explicit `@Column`; the annotation only customizes it. Mark a field that must
not be persisted with `@Transient()`:

```dart title="lib/user.dart"
@Transient()
String? cachedDisplayName;
```

A field that carries both `@Column` and `@DBField` uses the `@Column` name. A
field with only `@DBField` uses that name.

## Identifiers and generation

Every entity needs an identifier field annotated with `@Id()`. Pair it with
`@GeneratedValue(strategy: ...)` to let the database or the runtime assign IDs:

| `GenerationStrategy` | Behavior |
| --- | --- |
| `autoIncrement` | Engine-native auto-increment (`BIGSERIAL`, `AUTO_INCREMENT`, `AUTOINCREMENT`). |
| `identity` | Currently an alias for `autoIncrement`; no dialect emits `GENERATED ... AS IDENTITY`. |
| `uuid` | Application-generated UUID string. The id field must be a `String`. |
| `snowflake` | Application-generated snowflake ID. The id field must be an `int`. |

`autoIncrement` and `identity` are database-generated (hydrated from `RETURNING`
where supported, otherwise `lastInsertId()`); `uuid` and `snowflake` are assigned
before insert. A type mismatch with `uuid` or `snowflake` writes the wrong Dart
type into the field.

You can assign the id yourself instead of using `@GeneratedValue`, but `save()`
decides insert versus update solely on whether the id field is null: a manually
assigned id is treated as an existing row and updated (silently affecting zero
rows if it does not exist), never inserted.

A composite identifier uses `@EmbeddedId` on an embeddable field. The builder
records its nested columns and exposes them through `getEmbeddedIdColumns()`.
Several plain `@Id` fields are allowed, but only the first is used.

### Custom id generators

When the built-in strategies are not enough, declare your own annotation
meta-annotated with `@IdGeneratorType(...)` and put it on the id field.

```dart title="lib/order_id.dart"
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@IdGeneratorType(ClassType<OrderIdGenerator>())
@Target({TargetKind.field})
final class OrderId extends ReflectableAnnotation with EqualsAndHashCode {
  const OrderId();

  @override
  Type get annotationType => OrderId;

  @override
  List<Object?> equalizedProperties() => const [];
}

final class OrderIdGenerator implements IdentifierGenerator {
  @override
  String generate(IdentifierGenerationContext context) {
    return 'ORD-${DateTime.now().microsecondsSinceEpoch}';
  }
}
```

```dart title="lib/order.dart"
@Entity()
class Order {
  @Id()
  @OrderId()
  String? id;

  String? reference;

  Order();
}
```

The generator contract:

- The class named in `@IdGeneratorType` must implement `IdentifierGenerator`
  and have a public no-argument constructor. It is created reflectively and
  cached per repository.
- `generate` may return a value or a `Future` of one. A `null` result leaves the
  id unset.
- The generator runs only when the id is `null`, before the insert, and takes
  precedence over `@GeneratedValue`.
- `IdentifierGenerationContext` gives the generator the `EntityMetadata`, the
  id `ColumnMetadata`, the entity instance, the active `DatabaseClient` and the
  `DatabaseDialect`.

Because the annotation is reflected, rebuild AOT artifacts after adding or
changing it.

### Generated values beyond ids

`@ValueGenerationType` applies the same pattern to any column. The generator
runs before an insert, an update, or both:

```dart title="lib/tenant_stamp.dart"
@ValueGenerationType(ClassType<TenantStampGenerator>(), event: GenerationEvent.always)
@Target({TargetKind.field})
final class TenantStamp extends ReflectableAnnotation with EqualsAndHashCode {
  const TenantStamp();

  @override
  Type get annotationType => TenantStamp;

  @override
  List<Object?> equalizedProperties() => const [];
}

final class TenantStampGenerator implements ValueGenerator {
  @override
  String generate(ValueGenerationContext context) => TenantContext.requireCurrent();
}

@Entity()
class Invoice {
  @Id()
  @GeneratedValue()
  int? id;

  @TenantStamp()
  String? tenant;

  Invoice();
}
```

- `GenerationEvent.insert` (default) runs only before inserts, `update` only
  before updates, and `always` before both.
- The generator must implement `ValueGenerator` and have a public no-argument
  constructor. It is cached per repository, may return a `Future`, and a `null`
  result leaves the field unchanged.
- `ValueGenerationContext` exposes the entity metadata, the target column, the
  entity, the active client and dialect, and the triggering `GenerationEvent`.

Both contexts are abstract interfaces; the repository supplies the
implementation, so generators depend only on the contracts.

## Embeddables

`@Embeddable()` marks a value class whose fields are flattened into the owning
entity's table. `@Embedded()` on a field expands it:

```dart title="lib/address.dart"
@Embeddable()
class Address {
  @Column(name: 'city') String? city;
  @Column(name: 'zip_code') String? zip;

  Address();
}

@Entity()
@Table(name: 'app_users')
class AppUser {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Embedded()
  Address? address;

  AppUser();
}
```

`address.city` becomes the column `address_city` by default. `@AttributeOverride(name: 'city', column: Column(name: 'town'))` renames one nested column, and `@AttributeOverrides([...])` groups several. Embeddables may nest.

## Inheritance

`@MappedSuperclass` copies a superclass's fields into each subclass without giving it a table. `@Inheritance(strategy: ...)` selects how a hierarchy is stored:

| `InheritanceType` | Storage |
| --- | --- |
| `singleTable` | One table for the whole hierarchy, told apart by a discriminator. This is the default. |
| `joined` | One table per class, joined on the shared identifier. |
| `tablePerClass` | Each concrete class repeats the inherited columns in its own table. |

`@DiscriminatorColumn(name: 'dtype')` names the discriminator and `@DiscriminatorValue('...')` sets one class's value. See [Inheritance](./inheritance.md) for the read and write plans.

## Auditing fields

Annotate fields to have Jetleaf populate audit timestamps and actors when entities
are saved through a repository:

| Annotation | Populated on |
| --- | --- |
| `@CreatedDate()` | Insert. |
| `@LastModifiedDate()` | Insert and update. |
| `@CreatedBy()` | Insert, from the configured `AuditorAware`. |
| `@LastModifiedBy()` | Insert and update, from the configured `AuditorAware`. |
| `@DataVersion()` | Incremented on each update for optimistic locking. |

Provide the current actor by registering an `AuditorAware` implementation as a
pod. The method returns `FutureOr<T?>`, so it can be synchronous or async:

```dart title="lib/security_auditor.dart"
@Service()
class SecurityAuditorAware implements AuditorAware<String> {
  SecurityAuditorAware(this._security);

  final SecurityContext _security;

  @override
  FutureOr<String?> getCurrentAuditor() => _security.currentUserId();
}
```

`@DataVersion` must be an `int` and is initialized to `0` on insert. When a
versioned update or delete targets a stale version, the runtime throws
`OptimisticLockException` because zero rows are affected. Without a version
column, a SQL update that matches no row silently returns the entity; the
document path throws on zero affected rows even without a version.

Auditing applies per row, not in a batch.

## Indexes

Declare single or composite indexes on the entity with `@Index` and `@Indexes`:

```dart title="lib/article.dart"
@Entity()
@Table(name: 'articles')
@Indexes([
  Index(name: 'idx_articles_author', columnList: 'author_id, created_at'),
  Index(columnList: 'slug', unique: true),
])
class Article {
  @Id()
  @GeneratedValue()
  int? id;

  @Column(name: 'author_id')
  int authorId = 0;

  @Column(name: 'slug', nullable: false)
  String slug = '';

  @CreatedDate()
  DateTime? createdAt;

  Article();
}
```

`columnList` is a comma-separated list of columns; append `DESC` to a column to
request descending order. When `name` is omitted, the effective name is derived
from the table and columns as `idx_{table}_{columns}`.

Document entities can use the document index annotations instead:
`@Indexed(name:, unique:, sparse:, expireAfterSeconds:)`,
`@CompoundIndex(def:, unique:, sparse:, expireAfterSeconds:)`,
`@TextIndexed(weight)` and `@GeoSpatialIndexed(...)`. They become `EntityIndex`
entries with options, and `jetleaf_data_mongo` renders them into
`createIndex` documents. See [MongoDB](./mongodb.md).

## Relationships

Relationship annotations describe associations between entities. They accept
`targetEntity` as `ClassType<T>()`, `mappedBy`, `cascade`, `fetch` and
`joinColumn`, plus `optional`, `joinTable`, `inverseJoinColumn` and
`orphanRemoval` where applicable.

`targetEntity` is optional for `@OneToOne` and `@ManyToOne` (inferred from the
field type). For `@OneToMany` and `@ManyToMany` you must supply either a generic
collection type (`List<Comment>`) or an explicit `ClassType<T>()`, or metadata
building throws `EntityMappingException`.

| Annotation | Defaults | Use |
| --- | --- | --- |
| `@OneToOne(...)` | `fetch` eager, `optional: true` | One-to-one association; supports `mappedBy`. |
| `@OneToMany(...)` | `fetch` lazy, `orphanRemoval: false` | One-to-many collection; supports `mappedBy`. |
| `@ManyToOne(...)` | `fetch` eager, `optional: true` | Many-to-one reference; supports `joinColumn`. |
| `@ManyToMany(...)` | `fetch` lazy | Many-to-many association; supports `joinTable`, `inverseJoinColumn`. |

```dart title="lib/models.dart"
@Entity()
@Table(name: 'comments')
class Comment {
  @Id()
  @GeneratedValue()
  int? id;

  @ManyToOne(targetEntity: ClassType<Article>(), joinColumn: 'article_id')
  Article? article;

  @Column(name: 'body', nullable: false)
  String body = '';

  Comment();
}

@Entity()
@Table(name: 'articles')
class Article {
  @Id()
  @GeneratedValue()
  int? id;

  @OneToMany(mappedBy: 'article', targetEntity: ClassType<Comment>())
  List<Comment> comments = [];

  Article();
}
```

### What relationships do

- **To-one fetch joins.** A to-one relationship declared with `FetchType.eager`
  is `LEFT JOIN`ed by every select and projected as `<alias>_<column>`; the row
  mapper hydrates the related entity from those columns. `QueryCriteria.fetchPaths`
  adds explicit and nested paths such as `profile.address`.
- **To-many batching.** Collection fetch paths are never joined. The repository
  runs one follow-up query per collection with deduplicated owner ids.
- **Cascade.** `CascadeType.persist` and `CascadeType.remove` register child work
  in the persistence context when an entity is saved or deleted.
- **Managed collections.** Element collections and owning many-to-many join
  tables are synchronized on save; the unit of work applies per-change deltas
  and can remove orphans when `orphanRemoval: true`.
- **Query paths.** A to-one path such as `findByAddressCity` becomes an implicit
  join in SQL and a nested path in MongoDB.

A relationship is never hydrated on demand by a plain field read. Request it
with a fetch path, a repository query, or the generated lazy accessors (see
[Lazy relationships](#lazy-relationships)).

### Element collections

```dart title="lib/app_user.dart"
@Entity()
@Table(name: 'app_users')
class AppUser {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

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

A document store has no collection or join table, so element collections only take effect on relational dialects.

## Lazy relationships

`@Lazy({String? foreignKey, String? mappedBy})` marks a relationship field, and
the `jetleaf_data` build plugin generates `load<Property>()` and
`<property>Reference` extension methods under `_jetleaf/proxies/data/lazy/`,
recorded in `lazy_manifest.json`. `LazyReference<T>` holds the deferred value:

| Member | Purpose |
| --- | --- |
| `get()` | Loads once, caches and de-duplicates concurrent calls. |
| `peek()` | Returns the cached value without loading. |
| `isLoaded()` / `isLoading()` | State checks. |
| `cache(value)` / `clear()` | Replace or drop the cached value. |

This is explicit async loading, not a transparent proxy: a Dart getter cannot
await database I/O. `LazyLoader.loadOne` loads a to-one relationship through the
persistence context or repository, and `loadMany` loads a to-many relationship with one batched read.

## Soft delete

`@SoftDelete(column: 'deleted', activeValue: false, deletedValue: true)` turns deletes into flag updates and filters reads. Apply it to the entity or to a field. `EntityMetadata.getSoftDeleteColumn()`, `getSoftDeleteActiveValue()` and `getSoftDeleteDeletedValue()` expose the mapping. Custom sentinel values (a timestamp or enum) work because the check uses `==`.

## Lifecycle callbacks and domain events

`@PrePersist`, `@PostPersist`, `@PreUpdate`, `@PostUpdate`, `@PreRemove`,
`@PostRemove` and `@PostLoad` mark entity methods invoked around repository
writes and after row hydration. `@EntityListeners` names listener classes.

Beyond entity methods, the data layer dispatches `EntityCallback<T>`
implementations in stable order: `BeforeSaveCallback`, `AfterSaveCallback`,
`BeforeConvertCallback`, `AfterConvertCallback` and `AfterLoadCallback`.
Register them through `EntityCallbacks`.

`@DomainEvents()` marks a method that returns an aggregate's pending events, and
`@AfterDomainEventPublication()` marks the method that clears them after publication. `DomainEventsPublisher` publishes them through the application event bus.

## Mapping metadata and type converters

Values are converted between Dart and column types by `TypeConverter`s
registered in the `TypeConverterRegistry`. Each [dialect](./dialects.md) supplies
the type mapping for its engine.

```dart title="lib/money_converter.dart"
final class MoneyConverter extends BaseTypeConverter {
  const MoneyConverter();

  @override
  bool canConvertToColumn(Type attributeType) => attributeType == Money;

  @override
  Object? toColumn(Object? value) => value is Money ? value.cents : value;

  @override
  Object? fromColumn(Object? value, Type attributeType) =>
      value is int ? Money.fromCents(value) : value;
}
```

Built-in converters cover `bool` (writes `1`/`0`), `DateTime` (UTC ISO-8601),
`Enum`, numeric normalization (int/double/num, including numeric strings),
`Geometry`, and an identity converter. Enum conversion needs the enum to be
available through materialized reflection.

Register custom converters through `DataConfigurer.configureTypeConverters` or
directly on the registry. Register them at the front (the default,
`append: false`), because the identity converter matches every type and is last
in the chain.

Field-level `@Convert(converter: ...)`, `@Enumerated(EnumType.name)`,
`@Temporal(TemporalType...)` and `@Lob()` override the global chain for one
column.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Schema validation fails | Annotation and database disagree | Generate and apply a [migration](./migrations.md) |
| `id` is null after save | The dialect cannot read generated keys | Check the dialect and the client |
| `OptimisticLockException` | A stale `@DataVersion` | Reload the entity and retry |
| Column does not exist | The class or field was added after the last build | Run `jl build` |
| Custom type reads back wrong | The converter is asymmetric or registered after identity | Handle both directions and register it first |
| Unexpected table name | The snake_case default was assumed | Set `@Table(name: ...)` |
| Relationship is empty | It was not requested by a fetch path or query | Add a fetch path or query the related entity |
| `EntityMappingException` at startup | No `@Id`, or a collection relationship without a target type | Add the id or the generic/`targetEntity` |

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```dart title="lib/product.dart"
import 'package:jetleaf_data/jetleaf_data.dart';

@Embeddable()
class Dimensions {
  @Column(name: 'width_cm') double? width;
  @Column(name: 'height_cm') double? height;

  Dimensions();
}

@Entity()
@Table(name: 'products')
@Indexes([
  Index(name: 'idx_products_sku', columnList: 'sku', unique: true),
])
class Product {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'sku', nullable: false)
  String sku = '';

  @Column(name: 'price_cents')
  int priceCents = 0;

  @Embedded()
  Dimensions? dimensions;

  @DataVersion()
  int? version;

  @CreatedDate()
  DateTime? createdAt;

  Product();
}

@Repository()
abstract class ProductRepository extends JetleafRepository<Product, String> {
  Future<Product?> findBySku(String sku);
}
```

```dart title="lib/product_service.dart"
import 'package:jetleaf/jetleaf.dart';

import './product.dart';

@Service()
class ProductService {
  ProductService(this._products);

  final ProductRepository _products;

  Future<Product> create(String sku, int priceCents) {
    return _products.save(Product()
      ..sku = sku
      ..priceCents = priceCents);
  }

  Future<Product?> bySku(String sku) => _products.findBySku(sku);
}
```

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
  DatabaseClient databaseClient() => SqliteDatabaseClient.open(
        SqliteConnectionConfig.file('.jetleaf/app.sqlite'),
      );

  @Pod()
  AuditorAware<String> auditorAware() => const SystemAuditor();
}

final class SystemAuditor implements AuditorAware<String> {
  const SystemAuditor();

  @override
  String? getCurrentAuditor() => 'system';
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/product_service.dart';

@JetleafApplicationStarter()
class CatalogApplication implements CommandLineRunner {
  CatalogApplication(this._products);

  final ProductService _products;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final product = await _products.create('SKU-1', 1999);
    print('saved ${product.sku} v${product.version}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    CatalogApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

Run `dart run jetleaf_tools:jl build` before the first run so the reflection
registry knows the entity and repository.

## Limitations

- Several plain `@Id` fields are allowed, but only the first is used for CRUD.
- `identity` behaves like `autoIncrement`; no dialect emits a separate identity clause.
- Schema management only applies to SQL dialects; document stores skip it.
- Fetch joins are to-one only; to-many collections are hydrated by a follow-up batched query.
