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
/// superclasses contributed mappings ([EntityMetadata.getMappedSuperclasses]).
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
  /// Reflective [Class] handle for [MappedSuperclass].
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
/// The framework records the strategy on [EntityMetadata] for dialects and
/// tooling; it does not yet build a discriminator-based query engine.
///
/// ### See Also
/// - [Inheritance]
/// {@endtemplate}
enum InheritanceType {
  /// One shared table for the whole hierarchy.
  singleTable,

  /// A table per class, joined by the identifier.
  joined,

  /// A complete table per concrete class.
  tablePerClass,
}

/// {@template jetleaf_inheritance_annotation}
/// Declares the **storage strategy** for an entity inheritance hierarchy.
///
/// The strategy is recorded in [EntityMetadata] so schema generation and
/// dialect code can inspect it. Query planning across a hierarchy is not
/// implemented: the annotation is metadata, not a discriminator engine.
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
  /// Reflective [Class] handle for [Inheritance].
  static final Class<Inheritance> CLASS = Class<Inheritance>(null, PackageNames.DATA);

  /// The storage strategy; [InheritanceType.singleTable] by default.
  final InheritanceType strategy;

  /// {@macro jetleaf_inheritance_annotation}
  const Inheritance({this.strategy = InheritanceType.singleTable});

  @override
  Type get annotationType => Inheritance;

  @override
  List<Object?> equalizedProperties() => [strategy];
}
