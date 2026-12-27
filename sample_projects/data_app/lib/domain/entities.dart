// sample_projects/data_app/lib/domain/entities.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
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

  @Spatial(indexed: true)
  @Column(name: 'location')
  GeoPoint? location;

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

  @ElementCollection()
  @CollectionTable(name: 'user_attributes', joinColumn: 'user_id', valueColumn: 'attr_value')
  @MappedCollection(name: 'attr_key')
  Map<String, String> attributes = {};

  @ManyToMany(
    targetEntity: ClassType<UserRole>(),
    joinTable: 'user_roles',
    joinColumn: 'user_id',
    inverseJoinColumn: 'role_id',
  )
  List<UserRole> roles = [];

  AppUser();
}

@Entity()
@Table(name: 'roles')
class UserRole {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'role_name')
  String? name;

  UserRole();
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
class Account {  @EmbeddedId()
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

@Entity()
@Table(name: 'vehicles')
@Inheritance(strategy: InheritanceType.tablePerClass)
class Vehicle {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'vehicle_label')
  String? label;

  Vehicle();
}

@Entity()
@Table(name: 'cars')
class Car extends Vehicle {
  @Column(name: 'car_model')
  String? model;

  Car();
}

@Entity()
@Table(name: 'payments')
@Inheritance(strategy: InheritanceType.joined)
class Payment {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'payment_reference')
  String? reference;

  Payment();
}

@Entity()
@Table(name: 'card_payments')
class CardPayment extends Payment {
  @Column(name: 'card_number')
  String? cardNumber;

  CardPayment();
}

enum Priority { low, normal, high }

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