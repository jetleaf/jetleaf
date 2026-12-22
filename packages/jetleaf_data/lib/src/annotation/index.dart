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

/// {@template jetleaf_index_annotation}
/// Declares a **database index** on one or more columns of an `@Entity` table
/// or collection.
///
/// Multiple indexes can be declared on a single entity using [Indexes].
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// @Index(columnList: 'email', unique: true)
/// class User {
///   @Id()
///   String? id;
///
///   String? email;
/// }
/// ```
///
/// ### See Also
/// - [Indexes]
/// - [Table]
/// {@endtemplate}
@Target({TargetKind.classType})
final class Index extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Index_class}
  /// Reflective [Class] handle for [Index].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Index> CLASS = Class<Index>(null, PackageNames.DATA);

  /// {@template jetleaf_index_name}
  /// Optional explicit index name.
  ///
  /// When `null` or empty, [getEffectiveName] derives one from [columnList] and
  /// the table name.
  /// {@endtemplate}
  final String? name;

  /// {@template jetleaf_index_column_list}
  /// Comma-separated list of indexed columns (e.g. `'last_name, first_name DESC'`).
  ///
  /// Each entry may carry an `ASC` or `DESC` suffix. The list must not be empty;
  /// the constructor asserts it.
  /// {@endtemplate}
  final String columnList;

  /// {@template jetleaf_index_unique}
  /// Whether the index enforces uniqueness; defaults to `false`.
  /// {@endtemplate}
  final bool unique;

  /// {@macro jetleaf_index_annotation}
  const Index({this.name, required this.columnList, this.unique = false})
    : assert(columnList.length > 0, 'columnList must not be empty');

  /// {@template jetleaf_index_get_effective_name}
  /// Computes the effective index name for [tableName].
  ///
  /// An explicit, non-empty [name] wins unchanged. Otherwise the name is
  /// derived from [columnList]: each comma-separated entry is trimmed, cut at
  /// its first space (so an `ASC` or `DESC` suffix is dropped), joined with
  /// `_`, stripped of characters outside `[A-Za-z0-9_]`, lowercased and
  /// prefixed with `idx_` and the table name.
  ///
  /// ### Parameters
  /// - [tableName]: the physical table the index belongs to; it is embedded in
  ///   the derived name.
  ///
  /// ### Returns
  /// [name] when it is set and non-empty, otherwise
  /// `idx_{tableName}_{columns}`.
  ///
  /// ### Example
  /// ```dart
  /// const index = Index(columnList: 'last_name, first_name DESC');
  /// print(index.getEffectiveName('users')); // idx_users_last_name_first_name
  /// ```
  ///
  /// ### See Also
  /// - [effectiveName]
  /// {@endtemplate}
  String getEffectiveName(String tableName) {
    final explicit = name;
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }

    final normalized = columnList
      .split(',')
      .map((column) => column.trim().split(' ').first.trim())
      .where((column) => column.isNotEmpty)
      .join('_')
      .replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_')
      .toLowerCase();

    return 'idx_${tableName}_$normalized';
  }

  /// Alias for [getEffectiveName].
  ///
  /// {@macro jetleaf_index_get_effective_name}
  String effectiveName(String tableName) => getEffectiveName(tableName);

  @override
  Type get annotationType => Index;

  @override
  List<Object?> equalizedProperties() => [name, columnList, unique];
}

/// {@template jetleaf_indexes_annotation}
/// Container annotation that declares multiple [Index] definitions on an
/// `@Entity` class.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// @Indexes([
///   Index(columnList: 'email', unique: true),
///   Index(name: 'idx_users_name', columnList: 'last_name, first_name'),
/// ])
/// class User {
///   @Id()
///   String? id;
/// }
/// ```
///
/// ### See Also
/// - [Index]
/// - [Entity]
/// {@endtemplate}
@Target({TargetKind.classType})
final class Indexes extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Indexes_class}
  /// Reflective [Class] handle for [Indexes].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Indexes> CLASS = Class<Indexes>(null, PackageNames.DATA);

  /// {@template jetleaf_indexes_indexes}
  /// The list of [Index] definitions declared on the entity.
  ///
  /// Each definition is created independently when the schema is generated.
  /// {@endtemplate}
  final List<Index> indexes;

  /// {@macro jetleaf_indexes_annotation}
  const Indexes(this.indexes);

  @override
  Type get annotationType => Indexes;

  @override
  List<Object?> equalizedProperties() => [indexes];
}