// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_mapped_superclass_annotation}
/// Marks a class whose persistent fields are **inherited by its entity
/// subclasses** without being an entity itself.
///
/// The metadata builder already walks the superclass chain of an entity, so the
/// fields of a mapped superclass become columns of every concrete subclass.
/// The annotation documents that intent and lets the builder record which
/// superclasses contributed mappings (`EntityMetadata.getMappedSuperclasses`).
///
/// ### Usage Example
/// ```dart
/// @MappedSuperclass()
/// abstract class Auditable {
///   @CreatedDate()
///   DateTime? createdAt;
/// }
///
/// @Entity()
/// class User extends Auditable {
///   @Id()
///   String? id;
///
///   User();
/// }
/// ```
///
/// ### Design Notes
/// - A mapped superclass is never queried directly and has no table.
/// - Its fields keep their own annotations (`@Column`, `@Id`, auditing, ...).
///
/// ### See Also
/// - [Inheritance]
/// - [Entity]
/// {@endtemplate}
@Target({TargetKind.classType})
final class MappedSuperclass extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_MappedSuperclass_class}
  /// Reflective [Class] handle for [MappedSuperclass].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<MappedSuperclass> CLASS = Class<MappedSuperclass>(null, PackageNames.DATA);

  /// {@macro jetleaf_mapped_superclass_annotation}
  const MappedSuperclass();

  @override
  Type get annotationType => MappedSuperclass;

  @override
  List<Object?> equalizedProperties() => [MappedSuperclass];
}

/// {@template jetleaf_inheritance_type}
/// How an entity inheritance hierarchy is stored.
///
/// | Value | Storage shape |
/// |-------|---------------|
/// | [singleTable] | One table holds every class in the hierarchy |
/// | [joined] | Each class has its own table joined by the identifier |
/// | [tablePerClass] | Each concrete class has a complete table |
///
/// The framework records the strategy on `EntityMetadata`. Single-table
/// hierarchies share the root table and use a discriminator column, so a base
/// repository can hydrate concrete subtypes. Joined and table-per-class
/// hierarchies keep one table per class and are read through a hierarchy
/// union, which preserves polymorphic query results without a join planner.
///
/// ### See Also
/// - [Inheritance]
/// {@endtemplate}
enum InheritanceType {
  /// {@template jetleaf_inheritance_type_single_table}
  /// One shared table for the whole hierarchy.
  ///
  /// Every class stores its columns in the root table and is told apart by
  /// the discriminator column.
  /// {@endtemplate}
  singleTable,

  /// {@template jetleaf_inheritance_type_joined}
  /// A table per class, joined by the identifier.
  ///
  /// Each class has its own table; reads join them on the shared identifier.
  /// {@endtemplate}
  joined,

  /// {@template jetleaf_inheritance_type_table_per_class}
  /// A complete table per concrete class.
  ///
  /// Each concrete class repeats the inherited columns in its own table.
  /// {@endtemplate}
  tablePerClass,
}

/// {@template jetleaf_inheritance_annotation}
/// Declares the **storage strategy** for an entity inheritance hierarchy.
///
/// The strategy is recorded in `EntityMetadata`. Single-table roots share one
/// table and a discriminator; joined and table-per-class roots read through a
/// union of their class tables. [DiscriminatorColumn] and [DiscriminatorValue]
/// customize the single-table marker.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// @Inheritance(strategy: InheritanceType.joined)
/// class Payment {
///   @Id()
///   String? id;
///
///   Payment();
/// }
/// ```
///
/// ### See Also
/// - [InheritanceType]
/// - [MappedSuperclass]
/// {@endtemplate}
@Target({TargetKind.classType})
final class Inheritance extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Inheritance_class}
  /// Reflective [Class] handle for [Inheritance].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Inheritance> CLASS = Class<Inheritance>(null, PackageNames.DATA);

  /// {@template jetleaf_inheritance_strategy}
  /// The storage strategy; [InheritanceType.singleTable] by default.
  ///
  /// It selects how the hierarchy's tables are shaped and read.
  /// {@endtemplate}
  final InheritanceType strategy;

  /// {@macro jetleaf_inheritance_annotation}
  const Inheritance({this.strategy = InheritanceType.singleTable});

  @override
  Type get annotationType => Inheritance;

  @override
  List<Object?> equalizedProperties() => [strategy];
}

/// {@template jetleaf_discriminator_column_annotation}
/// Names the column that stores the concrete entity type in a single-table
/// hierarchy.
///
/// It is read from the hierarchy root. When absent, the builder uses `dtype`.
///
/// ### See Also
/// - [Inheritance]
/// - [DiscriminatorValue]
/// {@endtemplate}
@Target({TargetKind.classType})
final class DiscriminatorColumn extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_DiscriminatorColumn_class}
  /// Reflective [Class] handle for [DiscriminatorColumn].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<DiscriminatorColumn> CLASS = Class<DiscriminatorColumn>(null, PackageNames.DATA);

  /// {@template jetleaf_discriminator_column_name}
  /// The physical column name; `dtype` by default.
  ///
  /// The hierarchy root reads it to tell one concrete subtype from another.
  /// {@endtemplate}
  final String name;

  /// {@macro jetleaf_discriminator_column_annotation}
  const DiscriminatorColumn({this.name = 'dtype'});

  @override
  Type get annotationType => DiscriminatorColumn;

  @override
  List<Object?> equalizedProperties() => [name];
}

/// {@template jetleaf_discriminator_value_annotation}
/// Sets the discriminator value stored for one entity class.
///
/// It defaults to the class's simple name when not declared. Root and
/// subclass entities may both declare it.
///
/// ### See Also
/// - [DiscriminatorColumn]
/// {@endtemplate}
@Target({TargetKind.classType})
final class DiscriminatorValue extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_DiscriminatorValue_class}
  /// Reflective [Class] handle for [DiscriminatorValue].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<DiscriminatorValue> CLASS = Class<DiscriminatorValue>(null, PackageNames.DATA);

  /// {@template jetleaf_discriminator_value_value}
  /// The stored value.
  ///
  /// It is written into the discriminator column for this class; when not
  /// declared, the class's simple name is used.
  /// {@endtemplate}
  final String value;

  /// {@macro jetleaf_discriminator_value_annotation}
  const DiscriminatorValue(this.value);

  @override
  Type get annotationType => DiscriminatorValue;

  @override
  List<Object?> equalizedProperties() => [value];
}