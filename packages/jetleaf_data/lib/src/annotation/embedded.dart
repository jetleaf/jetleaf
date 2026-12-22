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

/// {@template jetleaf_embeddable_annotation}
/// Declares a class whose fields are **mapped into the owning entity's table**
/// instead of having a table of its own.
///
/// An embeddable is a reusable value object: it groups related columns
/// (`city`, `street`, `zip`) under one Dart type. It has no identity of its own
/// and is only persisted as part of the entity that embeds it with
/// [Embedded] or as part of an embedded identifier.
///
/// ### Features
/// - The metadata builder walks the embeddable's fields and expands them into
///   real [Column]s of the owning entity.
/// - Nested column names are deterministic: an `address` field containing a
///   `city` field maps to `address_city` by default.
/// - [AttributeOverride] renames individual nested columns.
/// - Embeddables may themselves contain embedded fields.
///
/// ### Usage Example
/// ```dart
/// @Embeddable()
/// class Address {
///   String? city;
///   String? street;
///
///   Address();
/// }
///
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @Embedded()
///   Address? address;
///
///   User();
/// }
/// ```
///
/// ### Design Notes
/// - The class should expose a zero-argument constructor so the row mapper can
///   instantiate it while hydrating nested columns.
/// - [Embeddable] is metadata only: it does not create a table, an id or a
///   repository.
///
/// ### See Also
/// - [Embedded]
/// - [AttributeOverride]
/// - [AttributeOverrides]
/// - [Column]
/// {@endtemplate}
@Target({TargetKind.classType})
final class Embeddable extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Embeddable_class}
  /// Reflective [Class] handle for [Embeddable].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Embeddable> CLASS = Class<Embeddable>(null, PackageNames.DATA);

  /// {@macro jetleaf_embeddable_annotation}
  const Embeddable();

  @override
  Type get annotationType => Embeddable;

  @override
  List<Object?> equalizedProperties() => [Embeddable];
}

/// {@template jetleaf_embedded_annotation}
/// Marks a field as an **embedded value object** whose fields are flattened
/// into the owning entity's columns.
///
/// The field type is normally annotated with [Embeddable]. Every persistent
/// field of that type becomes a column of the owning table, addressed by a
/// dotted property path such as `address.city`, and named `address_city` by
/// default. The embedded field itself is not a column.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @Embedded()
///   Address? address;
///
///   User();
/// }
/// ```
///
/// ### See Also
/// - [Embeddable]
/// - [AttributeOverride]
/// - [EmbeddedId] from `id.dart`
/// {@endtemplate}
@Target({TargetKind.field})
final class Embedded extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Embedded_class}
  /// Reflective [Class] handle for [Embedded].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Embedded> CLASS = Class<Embedded>(null, PackageNames.DATA);

  /// {@macro jetleaf_embedded_annotation}
  const Embedded();

  @override
  Type get annotationType => Embedded;

  @override
  List<Object?> equalizedProperties() => [Embedded];
}