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

/// {@template jetleaf_lazy_relationship_annotation}
/// Opts a relationship field into **explicit asynchronous loading**.
///
/// Dart property access is synchronous while database I/O is asynchronous, so
/// a transparent lazy getter is impossible without blocking the
/// isolate. `@Lazy()` therefore does not change how the field is read: it is a
/// build-time marker. The data build extension finds every `@Lazy()` field on an
/// `@Entity` and generates an extension that exposes a cached
/// `LazyReference<T>` plus an explicit `Future`-returning accessor for it.
///
/// Generation is strictly opt-in: a relationship without `@Lazy()` produces no
/// generated accessor, so nothing about the entity changes unless it is asked
/// for.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// class User {
///   @Id()
///   String? id;
///
///   @Lazy(foreignKey: 'profileId')
///   @OneToOne(joinColumn: 'profile_id')
///   Profile? profile;
///
///   String? profileId;
/// }
/// ```
///
/// ### Generated shape
/// ```dart
/// extension $UserLazy on User {
///   LazyReference<Profile> get profileReference => ...;
///
///   Future<Profile?> loadProfile(LazyLoader loader) => ...;
/// }
/// ```
///
/// ### Notes
/// - This is the data relationship marker. It is distinct from
///   `jetleaf_core`'s `Lazy` pod-scope annotation, which controls when a
///   dependency-injected pod is instantiated.
/// - [foreignKey] and [mappedBy] are hints for the generator. When omitted it
///   derives them from sibling fields, identifier fields and relationship
///   annotations where it can, and reports a diagnostic otherwise.
///
/// ### See Also
/// - `LazyReference`
/// - `LazyLoader`
/// {@endtemplate}
@Target({TargetKind.field})
final class Lazy extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Lazy_class}
  /// Reflective [Class] handle for [Lazy].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Lazy> CLASS = Class<Lazy>(null, PackageNames.DATA);

  /// {@template jetleaf_lazy_relationship_annotation_foreign_key}
  /// Dart property on the owning entity that holds the foreign-key value for
  /// a to-one relationship.
  ///
  /// When omitted, the generator looks for a sibling field named
  /// `<property>Id`, then for the target entity's `@Id` property. `null` means
  /// "derive it".
  /// {@endtemplate}
  final String? foreignKey;

  /// {@template jetleaf_lazy_relationship_annotation_mapped_by}
  /// Inverse-side property that points back at the owning entity for a
  /// to-many relationship.
  ///
  /// When omitted, the generator reads `mappedBy` from the relationship
  /// annotation (`@OneToMany`, `@ManyToMany`). `null` means "derive it".
  /// {@endtemplate}
  final String? mappedBy;

  /// {@macro jetleaf_lazy_relationship_annotation}
  const Lazy({this.foreignKey, this.mappedBy});

  @override
  Type get annotationType => Lazy;

  @override
  List<Object?> equalizedProperties() => [foreignKey, mappedBy];
}