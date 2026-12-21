// sample_projects/data_app_postgres/lib/domain/entities.dart

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:meta/meta_meta.dart';
// =============================================================================
// Embeddables
// =============================================================================

/// Embeddable value object mapped into the owning table.
@Embeddable()
class Address {
  @Column(name: 'city')
  String? city;

  @Column(name: 'zip_code')
  String? zip;

  Address();
}

/// Embeddable composite identifier.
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
}

// =============================================================================
// Core entities
// =============================================================================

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

@Entity()
@Table(name: 'app_users')
@Index(columnList: 'email_address', unique: true)
@Indexes([Index(name: 'idx_user_age', columnList: 'age')])
class AppUser {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', nullable: false, unique: true, length: 320)
  String email = '';

  @Column(name: 'display_name', length: 120)
  String? displayName;

  int? age;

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
}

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
// Lifecycle, named queries and soft delete
// =============================================================================

@Entity()
@Table(name: 'lifecycle_records')
class LifecycleRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? stage;

  @PrePersist()
  void onPrePersist() => stage = 'pre-persist';

  @PostPersist()
  void onPostPersist() => stage = 'post-persist';

  @PreUpdate()
  void onPreUpdate() => stage = 'pre-update';

  @PostUpdate()
  void onPostUpdate() => stage = 'post-update';

  @PreRemove()
  void onPreRemove() => stage = 'pre-remove';

  @PostRemove()
  void onPostRemove() => stage = 'post-remove';

  @PostLoad()
  void onPostLoad() => stage = 'post-load';

  LifecycleRecord();
}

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

enum Priority { low, normal, high }

/// Upper-cases a string on the way to the column and lower-cases it back.
class UpperCaseConverter implements TypeConverter {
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
class ConvertedRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Enumerated(EnumType.name)
  Priority? priority;

  @Temporal(TemporalType.date)
  DateTime? day;

  @Lob()
  String? payload;

  @Convert(converter: ClassType<UpperCaseConverter>())
  String? handle;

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
class CustomGenerated {
  @Id()
  @TraceId()
  String? id;

  @TraceToken()
  String? token;

  CustomGenerated();
}

// =============================================================================
// Attribute overrides, entity listeners and many-to-many
// =============================================================================

@Entity()
@Table(name: 'shipping_records')
class ShippingRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Embedded()
  @AttributeOverrides([
    AttributeOverride(name: 'city', column: Column(name: 'ship_city')),
    AttributeOverride(name: 'zip', column: Column(name: 'ship_zip')),
  ])
  Address? address;

  ShippingRecord();
}

/// Entity listener invoked by [EntityListeners] on [StampedRecord].
class StampListener {
  @PrePersist()
  void onPrePersist(StampedRecord record) => record.stamp = 'listener-pre-persist';
}

@Entity()
@Table(name: 'stamped_records')
@EntityListeners([ClassType<StampListener>()])
class StampedRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? stamp;

  StampedRecord();
}

@Entity()
@Table(name: 'authors')
class BookAuthor {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @ManyToMany(targetEntity: ClassType<Book>(), cascade: [CascadeType.all])
  List<Book> books = [];

  BookAuthor();
}

@Entity()
@Table(name: 'books')
class Book {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? title;

  Book();
}

@Entity()
@Table(name: 'counters')
class Counter {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  int? value;

  Counter();
}


// A domain event published when an [EventfulRecord] is saved.
class RecordSavedEvent extends ApplicationEvent {
  final String label;

  RecordSavedEvent(this.label) : super(label);

  @override
  String getPackageName() => 'data_app_postgres';

  @override
  String toString() => 'RecordSavedEvent($label)';
}

/// Captures [RecordSavedEvent]s that a [DefaultDomainEventsPublisher] publishes.
class RecordEventListener extends ApplicationEventListener<RecordSavedEvent> {
  final List<RecordSavedEvent> received = [];

  RecordEventListener();

  @override
  Future<void> onApplicationEvent(RecordSavedEvent event) async => received.add(event);
}

/// A minimal [ApplicationEventBus] that records published events and forwards
/// them to registered listeners.
class CapturingEventBus extends ApplicationEventBus {
  final List<ApplicationEvent> events = [];
  final List<ApplicationEventListener<RecordSavedEvent>> listeners = [];

  CapturingEventBus();

  @override
  Future<void> addApplicationListener({
    ApplicationEventListener<ApplicationEvent>? listener,
    String? podName,
  }) async {
    if (listener is ApplicationEventListener<RecordSavedEvent>) listeners.add(listener);
  }

  @override
  Future<void> removeApplicationListener({
    ApplicationEventListener<ApplicationEvent>? listener,
    String? podName,
  }) async {
    if (listener is ApplicationEventListener<RecordSavedEvent>) listeners.remove(listener);
  }

  @override
  Future<void> onEvent(ApplicationEvent event) async {
    events.add(event);
    if (event is RecordSavedEvent) {
      for (final listener in List.of(listeners)) {
        await listener.onApplicationEvent(event);
      }
    }
  }
}

@Entity()
@Table(name: 'eventful_records')
class EventfulRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? label;

  @Transient()
  final List<RecordSavedEvent> _events = [];

  EventfulRecord();

  /// Queues an event for the next save.
  void markSaved() => _events.add(RecordSavedEvent(label ?? 'unknown'));

  @DomainEvents()
  List<RecordSavedEvent> domainEvents() => List.of(_events);

  @AfterDomainEventPublication()
  void clearDomainEvents() => _events.clear();
}
