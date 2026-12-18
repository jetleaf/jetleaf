---
title: Entities and mapping
description: Map Dart classes to database tables with @Entity, @Table, @Column, @Id, @GeneratedValue, auditing, indexes, and relationships.
---

# Entities and mapping

An entity is a plain Dart class annotated with `@Entity()`. Jetleaf derives its metadata from the class's annotations and fields, then uses that metadata for queries, DDL generation, and result mapping. Fields are mutable properties initialized with defaults or a constructor.

## The `@Entity` class

```dart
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

`@Entity({String? tableName})` can name the table directly when you do not need other table options. `@Table(name:, catalog:, schema:)` sets the table name and optional catalog or schema qualification.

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

```dart
@Transient()
String? cachedDisplayName;
```

## Identifiers and generation

Every entity needs an identifier field annotated with `@Id()`. Pair it with `@GeneratedValue(strategy: ...)` to let the database or the runtime assign IDs:

| `GenerationStrategy` | Behavior |
| --- | --- |
| `autoIncrement` | Engine-native auto-increment (`BIGSERIAL`, `AUTO_INCREMENT`, `AUTOINCREMENT`). |
| `identity` | SQL identity column. |
| `uuid` | Application-generated UUID string. |
| `snowflake` | Application-generated snowflake ID. |

`autoIncrement` and `identity` are database-generated; `uuid` and `snowflake` are assigned before insert. An entity may also manage its own ID without `@GeneratedValue`.

```dart
@Entity()
class Article {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;
  // ...
}
```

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

```dart
@Service()
class SecurityAuditorAware implements AuditorAware<String> {
  @override
  Future<String?> getCurrentAuditor() async => _securityContext.currentUserId();
}
```

When a versioned update targets a stale version, the runtime throws `OptimisticLockException` because zero rows are affected.

## Indexes

Declare single or composite indexes on the entity with `@Index` and `@Indexes`:

```dart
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

Relationship annotations describe associations between entities. They accept an optional `targetEntity` as `ClassType<T>()`, `mappedBy`, `cascade`, `fetch`, and `joinColumn` (plus `optional`, `joinTable`, and `inverseJoinColumn` where applicable).

| Annotation | Use |
| --- | --- |
| `@OneToOne(...)` | One-to-one association; supports `optional`, `mappedBy`. |
| `@OneToMany(...)` | One-to-many collection on the owning or inverse side; supports `mappedBy`. |
| `@ManyToOne(...)` | Many-to-one reference; supports `optional`, `joinColumn`. |
| `@ManyToMany(...)` | Many-to-many association; supports `joinTable`, `inverseJoinColumn`. |

`CascadeType` values control cascaded operations, and `FetchType` selects eager or lazy loading.

```dart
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

## Mapping metadata and type converters

Entity metadata is available through the shared `EntityMetadataRegistry` (`get<T>()` or `getForType(Type)`) and returns `EntityMetadata<T>` with table name, columns, relationships, indexes, and fields. `SchemaGenerator` and `SchemaSynchronizer` consume this metadata to produce DDL.

Values are converted between Dart and column types by `TypeConverter`s registered in the `TypeConverterRegistry`:

```dart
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

Built-in converters cover `bool`, `DateTime`, `Enum`, numeric widening, and identity conversion. Register custom converters through `DataConfigurer.configureTypeConverters` or directly on the registry.

## Next steps

- [Repositories](./repositories.md)
- [Migrations](./migrations.md)
- [Data overview](./overview.md)
