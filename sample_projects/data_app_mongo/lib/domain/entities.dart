// sample_projects/data_app_mongo/lib/domain/entities.dart
//
// Every entity is a plain Dart class mapped by jetleaf_data annotations.
// The MongoDB-specific annotations are declared on MongoSession so the app
// also proves they are parsed (their metadata is read by the mongo helpers).

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:meta/meta_meta.dart';

// =============================================================================
// Embeddables
// =============================================================================

@Embeddable()
class Address {
  @Column(name: 'city')
  String? city;

  @Column(name: 'zip_code')
  String? zip;

  Address();

  @override
  String toString() => 'Address(city: $city, zip: $zip)';
}

@Embeddable()
class AccountId {
  @Column(name: 'tenant')
  String? tenant;

  @Column(name: 'number')
  String? number;

  AccountId();

  @override
  bool operator ==(Object other) =>
      other is AccountId && other.tenant == tenant && other.number == number;

  @override
  int get hashCode => Object.hash(tenant, number);

  @override
  String toString() => 'AccountId($tenant/$number)';
}

// =============================================================================
// Core entities
// =============================================================================

@Entity()
@Table(name: 'app_profiles')
@Document('app_profiles')
class AppProfile {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'bio', length: 500)
  String? bio;

  AppProfile();
}

@Entity()
@Table(name: 'app_users')
@Document('app_users')
@Index(columnList: 'email_address', unique: true)
@Indexes([Index(name: 'idx_user_age', columnList: 'age')])
@CompoundIndex(name: 'idx_user_name_age', def: "{'display_name': 1, 'age': -1}")
class AppUser {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  @Column(name: 'display_name', length: 120)
  String? displayName;

  int? age;

  @Column(name: 'active')
  bool? active;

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

  @Transient()
  String? scratch;

  @Embedded()
  Address? address;

  @OneToOne(targetEntity: ClassType<AppProfile>(), cascade: [CascadeType.all], fetch: FetchType.eager)
  AppProfile? profile;

  @OneToMany(
    targetEntity: ClassType<OrderLine>(),
    mappedBy: 'user',
    cascade: [CascadeType.all],
    orphanRemoval: true,
  )
  List<OrderLine> lines = [];

  @ElementCollection()
  @CollectionTable(name: 'user_tags', joinColumn: 'user_id', valueColumn: 'tag')
  List<String> tags = [];

  AppUser();

  @override
  String toString() => 'AppUser($id, $email, age: $age)';
}

@Entity()
@Table(name: 'order_lines')
@Document('order_lines')
class OrderLine {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @ManyToOne(targetEntity: ClassType<AppUser>())
  AppUser? user;

  String? sku;

  OrderLine();
}

@Entity()
@Table(name: 'accounts')
@Document('accounts')
class Account {
  @EmbeddedId()
  AccountId? id;

  @Column(name: 'balance')
  int? balance;

  Account();
}

// =============================================================================
// Lifecycle, named queries and soft delete
// =============================================================================

@Entity()
@Table(name: 'lifecycle_records')
@Document('lifecycle_records')
class LifecycleRecord {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? stage;

  @Transient()
  final List<String> history = [];

  @PrePersist()
  void onPrePersist() {
    stage = 'pre-persist';
    history.add('pre-persist');
  }

  @PostPersist()
  void onPostPersist() {
    stage = 'post-persist';
    history.add('post-persist');
  }

  @PreUpdate()
  void onPreUpdate() {
    stage = 'pre-update';
    history.add('pre-update');
  }

  @PostUpdate()
  void onPostUpdate() {
    stage = 'post-update';
    history.add('post-update');
  }

  @PreRemove()
  void onPreRemove() {
    stage = 'pre-remove';
    history.add('pre-remove');
  }

  @PostRemove()
  void onPostRemove() {
    stage = 'post-remove';
    history.add('post-remove');
  }

  @PostLoad()
  void onPostLoad() {
    stage = 'post-load';
    history.add('post-load');
  }

  LifecycleRecord();
}

@Entity()
@Table(name: 'named_records')
@Document('named_records')
@NamedQuery(name: 'NamedRecord.byLabel', query: 'SELECT r FROM NamedRecord r WHERE r.label = :label')
class NamedRecord {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? label;

  NamedRecord();
}

@Entity()
@Table(name: 'soft_records')
@Document('soft_records')
@SoftDelete()
class SoftRecord {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @Column(name: 'deleted')
  bool? deleted = false;

  SoftRecord();
}

// =============================================================================
// Inheritance and conversion
// =============================================================================

@MappedSuperclass()
class LivingThing {
  @Column(name: 'species')
  String? species;
}

@Entity()
@Table(name: 'animals')
@Document('animals')
@Inheritance(strategy: InheritanceType.singleTable)
class Animal extends LivingThing {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  Animal();
}

@Entity()
@Table(name: 'dogs')
@Document('dogs')
class Dog extends Animal {
  String? breed;

  Dog();
}

enum Priority { low, normal, high }

/// A local converter used through `@Convert`.
final class UpperCaseConverter implements TypeConverter {
  const UpperCaseConverter();

  @override
  bool canConvertToColumn(Type attributeType) => attributeType == String;

  @override
  bool canConvertFromColumn(Type attributeType) => attributeType == String;

  @override
  Object? toColumn(Object? value) => value?.toString().toUpperCase();

  @override
  Object? fromColumn(Object? value, Type attributeType) => value?.toString().toLowerCase();
}

@Entity()
@Table(name: 'converted_records')
@Document('converted_records')
class ConvertedRecord {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Enumerated(EnumType.name)
  Priority? priority;

  @Temporal(TemporalType.date)
  DateTime? day;

  @Lob()
  String? payload;

  @Convert(converter: ClassType<UpperCaseConverter>())
  String? shout;

  ConvertedRecord();
}

// =============================================================================
// Custom identifiers and generated values
// =============================================================================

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
@Document('custom_generated')
class CustomGenerated {
  @Id()
  @Column(name: '_id')
  @TraceId()
  String? id;

  @TraceToken()
  String? token;

  CustomGenerated();
}

// =============================================================================
// MongoDB-specific annotations
// =============================================================================

@Entity()
@Table(name: 'mongo_sessions')
@Document('mongo_sessions')
@CompoundIndex(name: 'idx_session_user_started', def: "{'user_id': 1, 'started_at': -1}", sparse: true)
class MongoSession {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @DBField('user_id')
  String? userId;

  @Indexed(name: 'idx_session_token', unique: true, sparse: true)
  @DBField('session_token')
  String? token;

  @Indexed(sparse: true, expireAfterSeconds: 3600)
  DateTime? expiresAt;

  @TextIndexed(5)
  String? title;

  @TextIndexed()
  String? body;

  @GeoSpatialIndexed(name: 'idx_session_location', sparse: true, min: -180.0, max: 180.0, bits: 26)
  Map<String, Object?>? location;

  @DBRef()
  AppUser? owner;

  @DBRef(lazy: false)
  AppUser? eagerOwner;

  @Lazy()
  @ManyToOne(targetEntity: ClassType<AppUser>())
  AppUser? lastEditor;

  DateTime? startedAt;

  MongoSession();
}

// =============================================================================
// Domain events
// =============================================================================

/// Event raised when a support ticket is opened.
final class TicketOpenedEvent extends ApplicationEvent {
  final String subject;

  TicketOpenedEvent(super.source, this.subject);

  @override
  String getPackageName() => 'data_app_mongo';
}

/// Aggregate publishing domain events through the jetleaf_data annotations.
@Entity()
@Table(name: 'support_tickets')
@Document('support_tickets')
class SupportTicket {
  @Id()
  @Column(name: '_id')
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? subject;

  @Transient()
  final List<TicketOpenedEvent> _pending = [];

  SupportTicket();

  /// Records an event without persisting anything.
  void open(String subject) {
    this.subject = subject;
    _pending.add(TicketOpenedEvent(this, subject));
  }

  @DomainEvents()
  List<TicketOpenedEvent> pendingEvents() => List.of(_pending);

  @AfterDomainEventPublication()
  void clearEvents() => _pending.clear();
}