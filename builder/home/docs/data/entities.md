---
title: Entities and mapping
description: Map Dart classes to database tables with @Entity, @Table, @Column, @Id, @GeneratedValue, custom id generators, auditing, indexes, and relationships.
---

# Entities and mapping

An entity is a plain Dart class annotated with `@Entity()`. Jetleaf derives its metadata from the class's annotations and fields, then uses that metadata for queries, DDL generation, and result mapping. Entities need a zero-argument constructor and writable (non-`final`, non-const) fields, because the runtime instantiates them with `newInstance()` and sets columns through field setters.

## Kinds of data classes

The data layer uses several kinds of Dart classes. They are all ordinary classes; the annotations and where they appear decide their role.

| Kind | Declared as | Used for | Documented in |
| --- | --- | --- | --- |
| Entity | `@Entity()` class with an `@Id` | Table or document mapping | This page |
| Repository contract | `@Repository()` interface or abstract class extending `Repository<T, ID>` | Generated data access | [Repositories](./repositories.md) |
| DTO projection | Plain class with a constructor | Shaped query results | [Repositories](./repositories.md#projections) |
| Interface projection | Interface with getters | Shaped query results | [Repositories](./repositories.md#projections) |
| Fragment implementation | Class implementing a fragment interface | Extra repository behavior | [Repositories](./repositories.md#fragments) |
| Type converter | `BaseTypeConverter` subclass | Custom column conversion | This page |

Entities are the only classes the mapping layer builds metadata for. Projections and fragment implementations are ordinary classes that the repository generator wires at build time.

## How entity metadata is built

`jl build` generates the reflection registries (`registry_types`, `registry_fields`, ...) that the runtime reads. Entity metadata itself is built at runtime, on first use, by `EntityMetadataBuilder` and cached in the `EntityMetadataRegistry`. Hot reload evicts and rebuilds it.

So changing an annotation generally does not require a rebuild, but adding or renaming a *class or member* does, because the reflection registry is generated. The builder:

1. Requires a direct `@Entity` on the class.
2. Resolves the table name: `@Table.name`, then `@Entity.tableName`, then the naming strategy (snake_case by default).
3. Walks the class hierarchy, skipping `Object` and de-duplicating by field name.
4. Skips `static`/`const` fields and fields with a direct `@Transient`.
5. Moves relationship fields into the relationship metadata, excluding them from columns; every other field becomes a column.
6. Reads direct `@Index`/`@Indexes` only (not inherited).
7. Requires at least one `@Id` column, or throws `EntityMappingException`.

## The `@Entity` class

```dart title="lib/user.dart"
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
}
```

`@Entity({String? tableName})` can name the table directly when you do not need other table options. `@Table(name:, catalog:, schema:)` sets the table name and optional catalog or schema qualification. A catalog without a schema is ignored by SQL rendering, so set both when you need catalog qualification.

By default, a class name maps to a snake_case table name and field names map to snake_case columns. Override names explicitly on `@Table` and `@Column`.

## `@Column`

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

Mark a field that must not be persisted with `@Transient()`:

```dart title="lib/user.dart"
@Transient()
String? cachedDisplayName;
```

## Identifiers and generation

Every entity needs an identifier field annotated with `@Id()`. Pair it with `@GeneratedValue(strategy: ...)` to let the database or the runtime assign IDs:

| `GenerationStrategy` | Behavior |
| --- | --- |
| `autoIncrement` | Engine-native auto-increment (`BIGSERIAL`, `AUTO_INCREMENT`, `AUTOINCREMENT`). |
| `identity` | Currently an alias for `autoIncrement`; no dialect emits `GENERATED ... AS IDENTITY`. |
| `uuid` | Application-generated UUID string. The id field must be a `String`. |
| `snowflake` | Application-generated snowflake ID. The id field must be an `int`. |

`autoIncrement` and `identity` are database-generated (hydrated from `RETURNING` where supported, otherwise `lastInsertId()`); `uuid` and `snowflake` are assigned before insert. A type mismatch with `uuid`/`snowflake` writes the wrong Dart type into the field.

You can assign the id yourself instead of using `@GeneratedValue`, but `save()` decides insert versus update solely on whether the id field is null: a manually assigned id is treated as an existing row and updated (silently affecting zero rows if it does not exist), never inserted.

```dart title="lib/article.dart"
@Entity()
class Article {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;
  // ...
}
```

### Custom id generators

When the built-in strategies are not enough, declare your own annotation meta-annotated with `@IdGeneratorType(...)`, then put it on the id field. This is the Jetleaf equivalent of Hibernate's `@IdGeneratorType`.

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
}
```

The generator contract:

- The class named in `@IdGeneratorType` must implement `IdentifierGenerator` and have a public no-argument constructor. It is created reflectively and cached per repository.
- `generate` may return a value or a `Future` of one. A `null` result leaves the id unset.
- The generator runs only when the id is `null`, before the insert, and takes precedence over `@GeneratedValue`.
- `IdentifierGenerationContext` gives the generator the `EntityMetadata`, the id `ColumnMetadata`, the entity instance, the active `DatabaseClient`, and the `DatabaseDialect`.

Because the annotation is reflected, rebuild AOT artifacts (`jl build`) after adding or changing it.

### Generated values beyond ids

`@ValueGenerationType` applies the same pattern to any column. The generator runs before an insert, an update, or both:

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
  String generate(ValueGenerationContext context) => currentTenant();
}

@Entity()
class Invoice {
  @TenantStamp()
  String? tenant;
}
```

- `GenerationEvent.insert` (default) runs only before inserts, `update` only before updates, and `always` before both.
- The generator must implement `ValueGenerator` and have a public no-argument constructor. It is cached per repository, may return a `Future`, and a `null` result leaves the field unchanged.
- `ValueGenerationContext` exposes the entity metadata, the target column, the entity, the active client and dialect, and the triggering `GenerationEvent`.

Both the identifier and the value contexts are abstract interfaces; the repository supplies the implementation, so generators only depend on the contracts.

## Auditing fields

Annotate fields to have Jetleaf populate audit timestamps and actors automatically when entities are saved:

| Annotation | Populated on |
| --- | --- |
| `@CreatedDate()` | Insert. |
| `@LastModifiedDate()` | Insert and update. |
| `@CreatedBy()` | Insert, from the configured `AuditorAware`. |
| `@LastModifiedBy()` | Insert and update, from the configured `AuditorAware`. |
| `@DataVersion()` | Incremented on each update for optimistic locking. |

Provide the current actor by registering an `AuditorAware` implementation:

```dart title="lib/security_auditor.dart"
@Service()
class SecurityAuditorAware implements AuditorAware<String> {
  @override
  Future<String?> getCurrentAuditor() async => _securityContext.currentUserId();
}
```

`@DataVersion` must be an `int` and is initialized to `0` on insert. When a versioned update or delete targets a stale version, the runtime throws `OptimisticLockException` because zero rows are affected. Without a version column, a SQL update that matches no row silently returns the entity; the document path throws on zero affected rows even without a version.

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
}
```

`columnList` is a comma-separated list of columns; append `DESC` to a column to request descending order. When `name` is omitted, the effective name is derived from the table and columns as `idx_{table}_{columns}`.

## Relationships

Relationship annotations describe associations between entities. They accept `targetEntity` as `ClassType<T>()`, `mappedBy`, `cascade`, `fetch`, and `joinColumn` (plus `optional`, `joinTable`, and `inverseJoinColumn` where applicable).

`targetEntity` is optional for `@OneToOne`/`@ManyToOne` (inferred from the field type). For `@OneToMany`/`@ManyToMany` you must supply either a generic collection type (`List<Comment>`) or an explicit `ClassType<T>()`, or metadata building throws `EntityMappingException`.

| Annotation | Use |
| --- | --- |
| `@OneToOne(...)` | One-to-one association; supports `optional`, `mappedBy`. |
| `@OneToMany(...)` | One-to-many collection on the owning or inverse side; supports `mappedBy`. |
| `@ManyToOne(...)` | Many-to-one reference; supports `optional`, `joinColumn`. |
| `@ManyToMany(...)` | Many-to-many association; supports `joinTable`, `inverseJoinColumn`. |

`CascadeType` and `FetchType` are stored as metadata but are not acted on by this package: there is no cascading and no eager or lazy loading of associations.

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
}

@Entity()
@Table(name: 'articles')
class Article {
  @Id()
  @GeneratedValue()
  int? id;

  @OneToMany(mappedBy: 'article', targetEntity: ClassType<Comment>())
  List<Comment> comments = [];
}
```

## What relationships actually do

Relationships are query-path metadata only:

- Association fields are not columns and are never hydrated. A loaded `Article` has an empty `comments` list unless you query for the comments.
- Saving an entity does not write join columns or join tables, and DDL generation does not create them.
- `cascade`, `fetch`, `mappedBy`, `joinTable` and `inverseJoinColumn` have no runtime effect.
- The one working use is implicit joins in query paths: a to-one association such as `findByAddressCity` becomes a join in SQL, and a nested path in MongoDB.

```dart title="lib/user_repository.dart"
@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, int> {
  Future<List<User>> findByAddressCity(String city);
}
```

Load associations explicitly with a repository query for the related entity.

## Mapping metadata and type converters

Entity metadata is available through the shared `EntityMetadataRegistry` (`get<T>()` or `getForType(Type)`) and returns `EntityMetadata<T>` with table name, columns, relationships, indexes, and fields. `SchemaGenerator` and `SchemaSynchronizer` consume this metadata to produce DDL.

Values are converted between Dart and column types by `TypeConverter`s registered in the `TypeConverterRegistry`. Each [dialect](./dialects.md) supplies the type mapping for its engine:

```dart title="lib/money_converter.dart"
final class MoneyConverter extends BaseTypeConverter {
  const MoneyConverter();

  @override
  bool canConvertToColumn(Type attributeType) => attributeType == Money;

  @override
  Object? toColumn(Object? value) => value is Money ? value.cents : value;

  @override
  Object? fromColumn(Object? value, Type attributeType) => value is int ? Money.fromCents(value) : value;
}
```

Built-in converters cover `bool` (writes `1`/`0`), `DateTime` (UTC ISO-8601), `Enum`, numeric normalization (int/double/num, including numeric strings), and an identity converter. Enum conversion needs the enum to be available through materialized reflection.

Register custom converters through `DataConfigurer.configureTypeConverters` or directly on the registry. Register them at the front (the default, `append: false`), because the identity converter matches every type and is last in the chain.

`AuditorAware` only takes effect when it is registered as a pod.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Schema validation fails | Annotation and database disagree | Generate and apply a [migration](./migrations.md) |
| `id` is null after save | The dialect cannot read generated keys | Check the dialect and the client |
| `OptimisticLockException` | A stale `@DataVersion` | Reload the entity and retry |
| Column does not exist | The class or field was added after the last build | Run `jl build` |
| Custom type reads back wrong | The converter is asymmetric or registered after identity | Handle both directions and register it first |
| Unexpected table name | The snake_case default was assumed | Set `@Table(name: ...)` |
| Relationship is empty | Relationships are never hydrated automatically | Query the related entity explicitly |

## Limitations

- No composite ids: several `@Id` fields are allowed, but only the first is used.
- No embedded objects: a non-relationship field of a custom class becomes an ordinary column (`VARCHAR(255)` in SQL) passed through the identity converter. There is no `@Embedded`/`@Embeddable`/`@Convert`.
- No entity lifecycle callbacks (`@PrePersist`, `@PostLoad`, ...). Auditing and repository events are the lifecycle hooks.
- Relationships have no cascade, fetch, owning side, join columns or collection hydration.
- Schema management only applies to SQL dialects; document stores skip it.