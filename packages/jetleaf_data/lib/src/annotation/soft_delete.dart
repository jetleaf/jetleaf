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

/// {@template jetleaf_soft_delete_annotation}
/// Enables **opt-in soft deletion** for an entity.
///
/// Instead of issuing `DELETE`, the repository writes [deletedValue] into the
/// soft-delete [column] and every read adds a filter keeping only rows whose
/// column still holds [activeValue]. This preserves history and lets a row be
/// restored by writing [activeValue] back.
///
/// [column] may be either the Dart property name (`deleted`) or the physical
/// column name (`is_deleted`) of a mapped field; the builder resolves it to the
/// matching `ColumnMetadata`.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// @SoftDelete(column: 'deleted')
/// class User {
///   @Id()
///   String? id;
///
///   bool deleted = false;
///
///   User();
/// }
/// ```
///
/// ### Design Notes
/// - Soft delete is disabled unless this annotation is present.
/// - [activeValue] defaults to `false` and [deletedValue] to `true`, matching a
///   boolean flag column. Set them for timestamp or enum based flags.
/// - When [activeValue] is `null`, reads filter with `IS NULL`.
///
/// ### See Also
/// - [Column]
/// - [Entity]
/// {@endtemplate}
@Target({TargetKind.classType, TargetKind.field})
final class SoftDelete extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_SoftDelete_class}
  /// Reflective [Class] handle for [SoftDelete].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<SoftDelete> CLASS = Class<SoftDelete>(null, PackageNames.DATA);

  /// {@template jetleaf_soft_delete_column}
  /// The property or column name holding the deletion flag.
  ///
  /// It may be the Dart property name (`deleted`) or the physical column name
  /// (`is_deleted`); the builder resolves it to the matching column metadata.
  /// {@endtemplate}
  final String column;

  /// {@template jetleaf_soft_delete_active_value}
  /// The value that means "not deleted"; `false` by default.
  ///
  /// Reads keep only rows whose flag equals it, and restoring a row writes it
  /// back. Set it for timestamp or enum based flags.
  /// {@endtemplate}
  final Object? activeValue;

  /// {@template jetleaf_soft_delete_deleted_value}
  /// The value written on deletion; `true` by default.
  ///
  /// A delete updates the flag column to it instead of removing the row. Set
  /// it for timestamp or enum based flags.
  /// {@endtemplate}
  final Object? deletedValue;

  /// {@macro jetleaf_soft_delete_annotation}
  const SoftDelete({
    this.column = 'deleted',
    this.activeValue = false,
    this.deletedValue = true,
  });

  /// {@template jetleaf_soft_delete_is_deleted}
  /// Whether a row is considered deleted for the given stored [value].
  ///
  /// A row is deleted when its stored flag equals [deletedValue]. The check
  /// uses `==`, so it works for the default booleans and for custom sentinel
  /// values such as a timestamp.
  ///
  /// ### Parameters
  /// - [value]: the value read from [column].
  ///
  /// ### Returns
  /// `true` when [value] equals [deletedValue].
  ///
  /// ### See Also
  /// - [isActive]
  /// {@endtemplate}
  bool isDeleted(Object? value) => value == deletedValue;

  /// {@template jetleaf_soft_delete_is_active}
  /// Whether a row is considered active for the given stored [value].
  ///
  /// A row is active when its stored flag equals [activeValue], which is the
  /// inverse of [isDeleted] for the default configuration.
  ///
  /// ### Parameters
  /// - [value]: the value read from [column].
  ///
  /// ### Returns
  /// `true` when [value] equals [activeValue].
  ///
  /// ### See Also
  /// - [isDeleted]
  /// {@endtemplate}
  bool isActive(Object? value) => value == activeValue;

  @override
  Type get annotationType => SoftDelete;

  @override
  List<Object?> equalizedProperties() => [column, activeValue, deletedValue];
}