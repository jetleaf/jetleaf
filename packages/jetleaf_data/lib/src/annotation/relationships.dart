// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_cascade_type}
/// Defines the **cascade operations** propagated from an owning entity to its
/// associated target entities.
///
/// | Value | Behavior |
/// |-------|----------|
/// | [all] | Propagates all persistence operations (`persist` and `remove`) |
/// | [persist] | Saving the owning entity also saves associated child entities |
/// | [remove] | Deleting the owning entity also deletes associated child entities |
/// {@endtemplate}
enum CascadeType {
  /// {@template jetleaf_cascade_type_all}
  /// Propagates all persistence operations.
  ///
  /// It acts as a wildcard: [RelationshipAnnotation.hasCascade] answers `true`
  /// for any operation when it is present.
  /// {@endtemplate}
  all,

  /// {@template jetleaf_cascade_type_persist}
  /// Propagates `save`/`insert` operations.
  ///
  /// Persisting the owning entity also persists its associated targets.
  /// {@endtemplate}
  persist,

  /// {@template jetleaf_cascade_type_remove}
  /// Propagates `delete` operations.
  ///
  /// Removing the owning entity also removes its associated targets.
  /// {@endtemplate}
  remove,
}

/// {@template jetleaf_fetch_type}
/// Defines the **fetching strategy** for an entity association.
///
/// | Value | Behavior |
/// |-------|----------|
/// | [lazy] | Defers loading the association until explicitly requested |
/// | [eager] | Loads the association immediately alongside the owning entity |
/// {@endtemplate}
enum FetchType {
  /// {@template jetleaf_fetch_type_lazy}
  /// Resolves the association lazily on demand.
  ///
  /// The associated data is loaded only when it is explicitly requested.
  /// {@endtemplate}
  lazy,

  /// {@template jetleaf_fetch_type_eager}
  /// Resolves the association eagerly with the owning entity.
  ///
  /// The associated data is loaded in the same round trip as the owner.
  /// {@endtemplate}
  eager,
}

/// {@template jetleaf_relationship_annotation}
/// Abstract base class for all **entity relationship annotations**
/// (`@OneToOne`, `@OneToMany`, `@ManyToOne`, and `@ManyToMany`).
///
/// Encapsulates shared association metadata including [targetEntity],
/// inverse-side [mappedBy] property, [cascade] rules, [fetch] strategy, and
/// [joinColumn] name.
///
/// ### See Also
/// - [OneToOne]
/// - [OneToMany]
/// - [ManyToOne]
/// - [ManyToMany]
/// {@endtemplate}
abstract class RelationshipAnnotation extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_relationship_target_entity}
  /// The target entity [ClassType]. When omitted, the field's declared type
  /// (or generic element type for collections) is used.
  ///
  /// Declaring it explicitly is useful when the field is typed loosely, such as
  /// a base interface or a `Object?`.
  /// {@endtemplate}
  final ClassType<dynamic>? targetEntity;

  /// {@template jetleaf_relationship_mapped_by}
  /// The property name on the inverse side of the relationship that owns the
  /// foreign key mapping.
  ///
  /// It is set on the inverse side of a bidirectional association and left
  /// `null` on the owning side.
  /// {@endtemplate}
  final String? mappedBy;

  /// {@template jetleaf_relationship_cascade}
  /// Cascade operations propagated to the target entity.
  ///
  /// Empty by default; see [CascadeType] for the available operations.
  /// {@endtemplate}
  final List<CascadeType> cascade;

  /// {@template jetleaf_relationship_fetch}
  /// Fetch strategy for loading the association.
  ///
  /// Subclasses pick a default: [OneToMany] and [ManyToMany] default to
  /// [FetchType.lazy], [ManyToOne] to [FetchType.eager].
  /// {@endtemplate}
  final FetchType fetch;

  /// {@template jetleaf_relationship_join_column}
  /// Physical join column name on the owning table.
  ///
  /// `null` lets the mapping layer derive the column from the owning entity and
  /// the target's identifier.
  /// {@endtemplate}
  final String? joinColumn;

  /// {@macro jetleaf_relationship_annotation}
  const RelationshipAnnotation({
    this.targetEntity,
    this.mappedBy,
    this.cascade = const [],
    this.fetch = FetchType.lazy,
    this.joinColumn,
  });

  /// {@template jetleaf_relationship_has_cascade}
  /// Returns `true` when [CascadeType.all] or [type] is present in [cascade].
  ///
  /// [CascadeType.all] is a wildcard: an association declared with it answers
  /// `true` for every [type], so callers do not have to special-case it.
  ///
  /// ### Parameters
  /// - [type]: the cascade operation to test.
  ///
  /// ### Returns
  /// `true` if the operation propagates to the target entity.
  /// {@endtemplate}
  bool hasCascade(CascadeType type) => cascade.contains(CascadeType.all) || cascade.contains(type);
}

/// {@template jetleaf_one_to_one_annotation}
/// Declares a **one-to-one** association between two persistent entities.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @OneToOne(targetEntity: ClassType<Profile>(), joinColumn: 'profile_id')
///   Profile? profile;
/// }
/// ```
///
/// ### See Also
/// - [RelationshipAnnotation]
/// - [ManyToOne]
/// {@endtemplate}
@Target({TargetKind.field})
final class OneToOne extends RelationshipAnnotation {
  /// {@template jetleaf_OneToOne_class}
  /// Reflective [Class] handle for [OneToOne].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<OneToOne> CLASS = Class<OneToOne>(null, PackageNames.DATA);

  /// {@template jetleaf_one_to_one_optional}
  /// Whether the association may be `null`; defaults to `true`.
  ///
  /// Set it to `false` when the owning entity always references a target.
  /// {@endtemplate}
  final bool optional;

  /// {@macro jetleaf_one_to_one_annotation}
  const OneToOne({
    super.targetEntity,
    super.mappedBy,
    super.cascade,
    super.fetch,
    super.joinColumn,
    this.optional = true,
  });

  @override
  Type get annotationType => OneToOne;

  @override
  List<Object?> equalizedProperties() => [
    targetEntity,
    mappedBy,
    cascade,
    fetch,
    joinColumn,
    optional,
  ];
}

/// {@template jetleaf_one_to_many_annotation}
/// Declares a **one-to-many** collection association from an owning entity to
/// multiple child entities.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class Customer {
///   @Id()
///   String? id;
///
///   @OneToMany(targetEntity: ClassType<Order>(), mappedBy: 'customer')
///   List<Order> orders = [];
/// }
/// ```
///
/// ### See Also
/// - [ManyToOne]
/// - [RelationshipAnnotation]
/// {@endtemplate}
@Target({TargetKind.field})
final class OneToMany extends RelationshipAnnotation {
  /// {@template jetleaf_OneToMany_class}
  /// Reflective [Class] handle for [OneToMany].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<OneToMany> CLASS = Class<OneToMany>(null, PackageNames.DATA);

  /// {@template jetleaf_one_to_many_orphan_removal}
  /// Whether elements removed from the collection are deleted.
  ///
  /// When `true`, an element that disappears from the owning collection is
  /// scheduled for removal instead of only having its foreign key cleared.
  /// Defaults to `false`.
  /// {@endtemplate}
  final bool orphanRemoval;

  /// {@macro jetleaf_one_to_many_annotation}
  const OneToMany({
    super.targetEntity,
    super.mappedBy,
    super.cascade,
    super.fetch = FetchType.lazy,
    super.joinColumn,
    this.orphanRemoval = false,
  });

  @override
  Type get annotationType => OneToMany;

  @override
  List<Object?> equalizedProperties() => [
    targetEntity,
    mappedBy,
    cascade,
    fetch,
    joinColumn,
    orphanRemoval,
  ];
}

/// {@template jetleaf_many_to_one_annotation}
/// Declares a **many-to-one** association from child entities to a single
/// parent entity.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class Order {
///   @Id()
///   String? id;
///
///   @ManyToOne(targetEntity: ClassType<Customer>(), joinColumn: 'customer_id')
///   Customer? customer;
/// }
/// ```
///
/// ### See Also
/// - [OneToMany]
/// - [RelationshipAnnotation]
/// {@endtemplate}
@Target({TargetKind.field})
final class ManyToOne extends RelationshipAnnotation {
  /// {@template jetleaf_ManyToOne_class}
  /// Reflective [Class] handle for [ManyToOne].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<ManyToOne> CLASS = Class<ManyToOne>(null, PackageNames.DATA);

  /// {@template jetleaf_many_to_one_optional}
  /// Whether the association may be `null`; defaults to `true`.
  ///
  /// Set it to `false` when the child always belongs to a parent.
  /// {@endtemplate}
  final bool optional;

  /// {@macro jetleaf_many_to_one_annotation}
  const ManyToOne({
    super.targetEntity,
    super.mappedBy,
    super.cascade = const [],
    super.fetch = FetchType.eager,
    super.joinColumn,
    this.optional = true,
  });

  @override
  Type get annotationType => ManyToOne;

  @override
  List<Object?> equalizedProperties() => [
    targetEntity,
    mappedBy,
    cascade,
    fetch,
    joinColumn,
    optional,
  ];
}

/// {@template jetleaf_many_to_many_annotation}
/// Declares a **many-to-many** association backed by a join table.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @ManyToMany(
///     targetEntity: ClassType<Role>(),
///     joinTable: 'user_roles',
///     joinColumn: 'user_id',
///     inverseJoinColumn: 'role_id',
///   )
///   List<Role> roles = [];
/// }
/// ```
///
/// ### See Also
/// - [RelationshipAnnotation]
/// {@endtemplate}
@Target({TargetKind.field})
final class ManyToMany extends RelationshipAnnotation {
  /// {@template jetleaf_ManyToMany_class}
  /// Reflective [Class] handle for [ManyToMany].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<ManyToMany> CLASS = Class<ManyToMany>(null, PackageNames.DATA);

  /// {@template jetleaf_many_to_many_join_table}
  /// Name of the intermediate join table.
  ///
  /// `null` lets the mapping layer derive it from the two participating
  /// entities.
  /// {@endtemplate}
  final String? joinTable;

  /// {@template jetleaf_many_to_many_inverse_join_column}
  /// Foreign key column in the join table referencing the target entity.
  ///
  /// It complements [joinColumn], which references the owning entity.
  /// {@endtemplate}
  final String? inverseJoinColumn;

  /// {@template jetleaf_many_to_many_orphan_removal}
  /// Whether elements removed from the collection are deleted.
  ///
  /// When `true`, an element that disappears from the owning collection is
  /// scheduled for removal instead of only having its join row cleared.
  /// Defaults to `false`.
  /// {@endtemplate}
  final bool orphanRemoval;

  /// {@macro jetleaf_many_to_many_annotation}
  const ManyToMany({
    super.targetEntity,
    super.mappedBy,
    super.cascade = const [],
    super.fetch = FetchType.lazy,
    super.joinColumn,
    this.joinTable,
    this.inverseJoinColumn,
    this.orphanRemoval = false,
  });

  @override
  Type get annotationType => ManyToMany;

  @override
  List<Object?> equalizedProperties() => [
    targetEntity,
    mappedBy,
    cascade,
    fetch,
    joinColumn,
    joinTable,
    inverseJoinColumn,
    orphanRemoval,
  ];
}