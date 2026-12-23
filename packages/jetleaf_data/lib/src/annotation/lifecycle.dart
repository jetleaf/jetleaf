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

/// {@template jetleaf_pre_persist_annotation}
/// Lifecycle callback invoked **before** an entity is inserted.
///
/// The method may be declared on the entity or on an [EntityListeners]
/// listener class. It runs after auditing values are stamped and before the
/// insert statement is built, so it can still change mapped fields.
///
/// ### Usage Example
/// ```dart
/// @PrePersist()
/// void beforeInsert() {
///   id ??= Uuid.randomUuid().toString();
/// }
/// ```
///
/// ### See Also
/// - [PostPersist]
/// - [PreUpdate]
/// {@endtemplate}
@Target({TargetKind.method})
final class PrePersist extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_PrePersist_class}
  /// Reflective [Class] handle for [PrePersist].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<PrePersist> CLASS = Class<PrePersist>(null, PackageNames.DATA);

  /// {@macro jetleaf_pre_persist_annotation}
  const PrePersist();

  @override
  Type get annotationType => PrePersist;

  @override
  List<Object?> equalizedProperties() => [PrePersist];
}

/// {@template jetleaf_post_persist_annotation}
/// Lifecycle callback invoked **after** an entity was inserted.
///
/// Runs once the insert statement completed, so the entity already carries a
/// generated identifier. It is a notification hook: changing mapped fields
/// here does not write them back.
///
/// ### See Also
/// - [PrePersist]
/// - [PostUpdate]
/// {@endtemplate}
@Target({TargetKind.method})
final class PostPersist extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_PostPersist_class}
  /// Reflective [Class] handle for [PostPersist].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<PostPersist> CLASS = Class<PostPersist>(null, PackageNames.DATA);

  /// {@macro jetleaf_post_persist_annotation}
  const PostPersist();

  @override
  Type get annotationType => PostPersist;

  @override
  List<Object?> equalizedProperties() => [PostPersist];
}

/// {@template jetleaf_pre_update_annotation}
/// Lifecycle callback invoked **before** an entity is updated.
///
/// Runs before the update statement is built, after the version and
/// last-modified values were prepared, so it can adjust mapped fields that the
/// statement will write.
///
/// ### See Also
/// - [PostUpdate]
/// - [PrePersist]
/// {@endtemplate}
@Target({TargetKind.method})
final class PreUpdate extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_PreUpdate_class}
  /// Reflective [Class] handle for [PreUpdate].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<PreUpdate> CLASS = Class<PreUpdate>(null, PackageNames.DATA);

  /// {@macro jetleaf_pre_update_annotation}
  const PreUpdate();

  @override
  Type get annotationType => PreUpdate;

  @override
  List<Object?> equalizedProperties() => [PreUpdate];
}

/// {@template jetleaf_post_update_annotation}
/// Lifecycle callback invoked **after** an entity was updated.
///
/// ### See Also
/// - [PreUpdate]
/// - [PostPersist]
/// {@endtemplate}
@Target({TargetKind.method})
final class PostUpdate extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_PostUpdate_class}
  /// Reflective [Class] handle for [PostUpdate].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<PostUpdate> CLASS = Class<PostUpdate>(null, PackageNames.DATA);

  /// {@macro jetleaf_post_update_annotation}
  const PostUpdate();

  @override
  Type get annotationType => PostUpdate;

  @override
  List<Object?> equalizedProperties() => [PostUpdate];
}

/// {@template jetleaf_pre_remove_annotation}
/// Lifecycle callback invoked **before** an entity is deleted (or soft
/// deleted).
///
/// ### See Also
/// - [PostRemove]
/// {@endtemplate}
@Target({TargetKind.method})
final class PreRemove extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_PreRemove_class}
  /// Reflective [Class] handle for [PreRemove].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<PreRemove> CLASS = Class<PreRemove>(null, PackageNames.DATA);

  /// {@macro jetleaf_pre_remove_annotation}
  const PreRemove();

  @override
  Type get annotationType => PreRemove;

  @override
  List<Object?> equalizedProperties() => [PreRemove];
}

/// {@template jetleaf_post_remove_annotation}
/// Lifecycle callback invoked **after** an entity was deleted (or soft
/// deleted).
///
/// ### See Also
/// - [PreRemove]
/// {@endtemplate}
@Target({TargetKind.method})
final class PostRemove extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_PostRemove_class}
  /// Reflective [Class] handle for [PostRemove].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<PostRemove> CLASS = Class<PostRemove>(null, PackageNames.DATA);

  /// {@macro jetleaf_post_remove_annotation}
  const PostRemove();

  @override
  Type get annotationType => PostRemove;

  @override
  List<Object?> equalizedProperties() => [PostRemove];
}

/// {@template jetleaf_post_load_annotation}
/// Lifecycle callback invoked **after** an entity was hydrated from a row or
/// document.
///
/// The row mapper calls it once every mapped column has been written, so it can
/// derive transient state or normalize loaded values.
///
/// ### See Also
/// - [PostPersist]
/// {@endtemplate}
@Target({TargetKind.method})
final class PostLoad extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_PostLoad_class}
  /// Reflective [Class] handle for [PostLoad].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<PostLoad> CLASS = Class<PostLoad>(null, PackageNames.DATA);

  /// {@macro jetleaf_post_load_annotation}
  const PostLoad();

  @override
  Type get annotationType => PostLoad;

  @override
  List<Object?> equalizedProperties() => [PostLoad];
}

/// {@template jetleaf_entity_listeners_annotation}
/// Registers **entity listener classes** whose lifecycle callback methods run
/// alongside the entity's own.
///
/// Each listener is instantiated reflectively (it needs a public no-argument
/// constructor) and its methods annotated with [PrePersist], [PostPersist],
/// [PreUpdate], [PostUpdate], [PreRemove], [PostRemove] or [PostLoad] are
/// invoked for the matching event. A listener method may take no parameter or
/// a single parameter receiving the entity.
///
/// ### Usage Example
/// ```dart
/// class AuditListener {
///   @PrePersist()
///   void onPersist(Object entity) {}
/// }
///
/// @Entity()
/// @EntityListeners([ClassType<AuditListener>()])
/// class User {
///   @Id()
///   String? id;
///
///   User();
/// }
/// ```
///
/// ### See Also
/// - [PrePersist]
/// - [PostLoad]
/// {@endtemplate}
@Target({TargetKind.classType})
final class EntityListeners extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_EntityListeners_class}
  /// Reflective [Class] handle for [EntityListeners].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<EntityListeners> CLASS = Class<EntityListeners>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_listeners_listeners}
  /// The listener classes, in invocation order.
  ///
  /// Each class is instantiated reflectively, so it needs a public no-argument
  /// constructor, and its lifecycle methods run for the matching entity event.
  /// {@endtemplate}
  final List<ClassType<Object>> listeners;

  /// {@macro jetleaf_entity_listeners_annotation}
  const EntityListeners(this.listeners);

  @override
  Type get annotationType => EntityListeners;

  @override
  List<Object?> equalizedProperties() => [listeners];
}