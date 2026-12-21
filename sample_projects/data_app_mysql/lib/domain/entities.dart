// sample_projects/data_app_mysql/lib/domain/entities.dart
//
// Every entity in this file exists to exercise one or more jetleaf_data
// annotation families against the MySQL dialect. They are registered in the
// AOT registry by `jl build --root .`.

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:meta/meta_meta.dart';

// =============================================================================
// Embeddables
// =============================================================================

/// Covers: [Embeddable], [Column].
@Embeddable()
class Address {
  @Column(name: 'city')
  String? city;

  @Column(name: 'zip_code')
  String? zip;

  Address();

  Address.withValues({this.city, this.zip});
}

/// Composite identifier for [Account]; covers: [Embeddable].
@Embeddable()
class AccountId {
  @Column(name: 'tenant')
  String? tenant;

  @Column(name: 'number')
  String? number;

  AccountId();

  AccountId.withValues({this.tenant, this.number});

  @override
  bool operator ==(Object other) =>
      other is AccountId && other.tenant == tenant && other.number == number;

  @override
  int get hashCode => Object.hash(tenant, number);
}

// =============================================================================
// User aggregate: entity, table, indexes, id, columns, auditing, version,
// transient, embedded, relationships, element collection.
// =============================================================================

/// Covers: [Entity], [Table], [Index], [Indexes].
@Entity()
@Table(name: 'app_users')
@Index(columnList: 'email_address', unique: true)
@Indexes([Index(name: 'idx_user_age', columnList: 'age')])
class AppUser {
  /// Covers: [Id], [GeneratedValue] with the `uuid` strategy.
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  /// Covers: [Column] with name/nullable/unique/length.
  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  @Column(name: 'display_name', length: 120)
  String? displayName;

  /// A plain field: the naming strategy derives `age`.
  int? age;

  /// Covers: [CreatedDate], [LastModifiedDate], [CreatedBy],
  /// [LastModifiedBy], [DataVersion].
  @CreatedDate()
  DateTime? createdAt;

  @LastModifiedDate()
  DateTime? updatedAt;

  @CreatedBy()
  String? createdBy;

  @LastModifiedBy()
  String? updatedBy;

  @DataVersion()
  int? version;

  /// Covers: [Transient] - never becomes a column.
  @Transient()
  String? scratch;

  /// Covers: [Embedded].
  @Embedded()
  Address? address;

  /// Covers: [OneToOne], [CascadeType], [FetchType].
  @OneToOne(targetEntity: ClassType<AppProfile>(), cascade: [CascadeType.all], fetch: FetchType.eager)
  AppProfile? profile;

  /// Covers: [OneToMany] with mappedBy/orphanRemoval.
  @OneToMany(
    targetEntity: ClassType<OrderLine>(),
    mappedBy: 'user',
    cascade: [CascadeType.all],
    orphanRemoval: true,
  )
  List<OrderLine> lines = [];

  /// Covers: [ElementCollection], [CollectionTable].
  @ElementCollection()
  @CollectionTable(name: 'user_tags', joinColumn: 'user_id', valueColumn: 'tag')
  List<String> tags = [];

  AppUser();

  AppUser.withValues({this.id, this.email = '', this.displayName, this.age});
}

/// Covers: [Entity], [Table], [OneToOne] target.
@Entity()
@Table(name: 'app_profiles')
class AppProfile {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'bio', length: 500)
  String? bio;

  AppProfile();
}

/// Covers: [ManyToOne].
@Entity()
@Table(name: 'order_lines')
class OrderLine {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @ManyToOne(targetEntity: ClassType<AppUser>())
  AppUser? user;

  String? sku;

  OrderLine();
}

/// Covers: [EmbeddedId].
@Entity()
@Table(name: 'accounts')
class Account {
  @EmbeddedId()
  AccountId? id;

  @Column(name: 'balance')
  int? balance;

  Account();
}

// =============================================================================
// Lifecycle callbacks
// =============================================================================

/// A listener invoked for lifecycle events of [LifecycleRecord].
class RecordLifecycleListener {
  static final List<String> events = [];

  @PrePersist()
  void beforePersist(Object entity) => events.add('listener:pre-persist');

  @PostLoad()
  void afterLoad(Object entity) => events.add('listener:post-load');

  static void reset() => events.clear();
}

/// Covers: every lifecycle annotation and [EntityListeners].
@Entity()
@Table(name: 'lifecycle_records')
@EntityListeners([ClassType<RecordLifecycleListener>()])
class LifecycleRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? stage;

  @Transient()
  final List<String> traced = [];

  @PrePersist()
  void onPrePersist() {
    stage = 'pre-persist';
    traced.add('pre-persist');
  }

  @PostPersist()
  void onPostPersist() {
    stage = 'post-persist';
    traced.add('post-persist');
  }

  @PreUpdate()
  void onPreUpdate() {
    stage = 'pre-update';
    traced.add('pre-update');
  }

  @PostUpdate()
  void onPostUpdate() {
    stage = 'post-update';
    traced.add('post-update');
  }

  @PreRemove()
  void onPreRemove() {
    stage = 'pre-remove';
    traced.add('pre-remove');
  }

  @PostRemove()
  void onPostRemove() {
    stage = 'post-remove';
    traced.add('post-remove');
  }

  @PostLoad()
  void onPostLoad() {
    stage = 'post-load';
    traced.add('post-load');
  }

  LifecycleRecord();
}

// =============================================================================
// Named queries, soft delete
// =============================================================================

/// Covers: [NamedQuery], [NamedQueries].
@Entity()
@Table(name: 'named_records')
@NamedQuery(name: 'NamedRecord.byLabel', query: 'SELECT r FROM NamedRecord r WHERE r.label = :label')
@NamedQueries([
  NamedQuery(name: 'NamedRecord.all', query: 'SELECT r FROM NamedRecord r'),
])
class NamedRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? label;

  NamedRecord();
}

/// Covers: [SoftDelete] (default column and an explicit custom column).
@Entity()
@Table(name: 'soft_records')
@SoftDelete()
class SoftRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @Column(name: 'deleted')
  bool? deleted;

  SoftRecord();
}

@Entity()
@Table(name: 'custom_soft_records')
@SoftDelete(column: 'removed', activeValue: false, deletedValue: true)
class CustomSoftRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  bool removed = false;

  CustomSoftRecord();
}

// =============================================================================
// Inheritance
// =============================================================================

/// Covers: [MappedSuperclass].
@MappedSuperclass()
class LivingThing {
  @Column(name: 'species')
  String? species;
}

/// Covers: [Inheritance] with [InheritanceType.singleTable].
@Entity()
@Table(name: 'animals')
@Inheritance(strategy: InheritanceType.singleTable)
class Animal extends LivingThing {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  Animal();
}

@Entity()
@Table(name: 'dogs')
class Dog extends Animal {
  String? breed;

  Dog();
}

// =============================================================================
// Conversion
// =============================================================================

enum Priority { low, normal, high }

/// Converts a code to upper case in the column and back to a plain string.
class UpperCaseConverter extends BaseTypeConverter {
  const UpperCaseConverter();

  @override
  bool canConvertToColumn(Type attributeType) => attributeType == String;

  @override
  Object? toColumn(Object? value) => value?.toString().toUpperCase();

  @override
  Object? fromColumn(Object? value, Type attributeType) => value?.toString();
}

/// Covers: [Enumerated], [Temporal], [Lob], [Convert].
@Entity()
@Table(name: 'converted_records')
class ConvertedRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Enumerated(EnumType.name)
  Priority? priority;

  @Enumerated()
  Priority? ordinalPriority;

  @Temporal(TemporalType.date)
  DateTime? day;

  @Temporal(TemporalType.timestamp)
  DateTime? moment;

  @Lob()
  String? payload;

  @Convert(converter: ClassType<UpperCaseConverter>())
  String? code;

  ConvertedRecord();
}

// =============================================================================
// Custom identifier + value generation
// =============================================================================

/// Covers: [IdGeneratorType].
@IdGeneratorType(ClassType<TraceIdGenerator>())
@Target({TargetKind.field})
class TraceId extends ReflectableAnnotation with EqualsAndHashCode {
  const TraceId();

  @override
  Type get annotationType => TraceId;

  @override
  List<Object?> equalizedProperties() => const [];
}

class TraceIdGenerator implements IdentifierGenerator {
  @override
  String generate(IdentifierGenerationContext context) =>
      'trace-${context.getMetadata().getTableName()}';
}

/// Covers: [ValueGenerationType].
@ValueGenerationType(ClassType<TokenGenerator>(), event: GenerationEvent.insert)
@Target({TargetKind.field})
class TraceToken extends ReflectableAnnotation with EqualsAndHashCode {
  const TraceToken();

  @override
  Type get annotationType => TraceToken;

  @override
  List<Object?> equalizedProperties() => const [];
}

class TokenGenerator implements ValueGenerator {
  @override
  String generate(ValueGenerationContext context) => 'token-${context.getEvent().name}';
}

@Entity()
@Table(name: 'custom_generated')
class CustomGenerated {
  @Id()
  @TraceId()
  String? id;

  @TraceToken()
  String? token;

  CustomGenerated();
}

// =============================================================================
// Attribute overrides, lazy associations, mapped collections
// =============================================================================

/// Covers: [AttributeOverride], [AttributeOverrides].
@Entity()
@Table(name: 'audited_records')
class AuditedRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Embedded()
  @AttributeOverrides([
    AttributeOverride(name: 'city', column: Column(name: 'home_city')),
    AttributeOverride(name: 'zip', column: Column(name: 'home_zip')),
  ])
  Address? home;

  AuditedRecord();
}

/// Covers: [Lazy].
@Entity()
@Table(name: 'lazy_parents')
class LazyParent {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Lazy(foreignKey: 'parent_id', mappedBy: 'parent')
  @OneToMany(targetEntity: ClassType<LazyChild>(), mappedBy: 'parent')
  List<LazyChild> children = [];

  LazyParent();
}

@Entity()
@Table(name: 'lazy_children')
class LazyChild {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @ManyToOne(targetEntity: ClassType<LazyParent>(), joinColumn: 'parent_id')
  LazyParent? parent;

  LazyChild();
}

/// Covers: [MappedCollection].
@Entity()
@Table(name: 'tagged_records')
class TaggedRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @MappedCollection(name: 'labels')
  Map<String, String> labels = {};

  TaggedRecord();
}

// =============================================================================
// Auto-increment identifiers (MySQL BIGINT AUTO_INCREMENT)
// =============================================================================

/// Covers: [GeneratedValue] with [GenerationStrategy.autoIncrement] so the
/// MySQL `BIGINT AUTO_INCREMENT` type and `lastInsertId` hydration are used.
@Entity()
@Table(name: 'sequence_records')
class SequenceRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? name;

  SequenceRecord();
}

/// Covers: [GeneratedValue] with [GenerationStrategy.snowflake].
@Entity()
@Table(name: 'snowflake_records')
class SnowflakeRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.snowflake)
  int? id;

  String? name;

  SnowflakeRecord();
}

// =============================================================================
// Domain events
// =============================================================================

/// Covers: [DomainEvents], [AfterDomainEventPublication].
@Entity()
@Table(name: 'event_records')
class EventRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @Transient()
  final List<Object> published = [];

  @Transient()
  int afterPublication = 0;

  @DomainEvents()
  List<Object> domainEvents() => [EventRecordCreated(this, name ?? '')];

  @AfterDomainEventPublication()
  void afterEvents() => afterPublication++;

  EventRecord();
}

class EventRecordCreated extends ApplicationEvent {
  final String name;
  EventRecordCreated(EventRecord source, this.name) : super(source);

  @override
  String getPackageName() => 'data_app_mysql';
}

// =============================================================================
// Mongo annotation family (metadata only in this MySQL app)
// =============================================================================

/// Covers: [Document], [DBField], [DBRef], [Indexed], [CompoundIndex],
/// [TextIndexed], [GeoSpatialIndexed] and [Tailable]. The MySQL dialect is
/// relational, so these are mapped as ordinary relational metadata; the
/// Mongo-only runtime behaviour is out of scope here.
@Entity()
@Table(name: 'mongo_notes')
@Document('notes')
@CompoundIndex(def: '{ title: 1, author: -1 }', name: 'title_author')
class MongoNote {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @DBField('note_title')
  @Indexed()
  String? title;

  @TextIndexed()
  String? body;

  @GeoSpatialIndexed()
  String? location;

  @DBRef()
  String? authorId;

  @Tailable()
  Stream<MongoNote> tail() => const Stream.empty();

  MongoNote();
}

// =============================================================================
// Schema migration marker
// =============================================================================

/// Covers: [SchemaMigration]. The migration subsystem discovers components
/// carrying this annotation; this one only exposes a name.
@SchemaMigration('V1__mysql_parity')
class MysqlParityMigration {
  const MysqlParityMigration();
}
