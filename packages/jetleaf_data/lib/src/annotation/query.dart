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

/// {@template jetleaf_query_annotation}
/// Attaches an explicit **native SQL or Jetleaf Query Language (JQL) statement**
/// to a repository method.
///
/// ### Features
/// - When [nativeQuery] is `true`, [value] is sent directly to the underlying
///   driver with `:name` parameter expansion.
/// - When [nativeQuery] is `false` (default), [value] is translated from
///   entity-centric JQL into the target dialect's SQL using `EntityMetadata`.
///
/// ### Usage Example
/// ```dart
/// @Query('SELECT u FROM User u WHERE u.email = :email')
/// Future<User?> findByEmail(@Param('email') String email);
/// ```
///
/// ### See Also
/// - [Param]
/// - [Modifying]
/// {@endtemplate}
@Target({TargetKind.method})
final class Query extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Query_class}
  /// Reflective [Class] handle for [Query].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Query> CLASS = Class<Query>(null, PackageNames.DATA);

  /// {@template jetleaf_query_value}
  /// The JQL or native SQL query string.
  ///
  /// Its meaning depends on [nativeQuery]: JQL is translated against entity
  /// metadata, native SQL is sent to the driver unchanged apart from `:name`
  /// parameter expansion.
  /// {@endtemplate}
  final String value;

  /// {@template jetleaf_query_native_query}
  /// Whether [value] is a native SQL query (`true`) or JQL query (`false`).
  ///
  /// Defaults to `false`. Set it to `true` when the statement already targets
  /// the physical schema and should not be translated.
  /// {@endtemplate}
  final bool nativeQuery;

  /// {@template jetleaf_query_count_query}
  /// An optional dedicated `COUNT` statement for paged results.
  ///
  /// When a method returns `Page` or `Slice`, the proxy has to know how many
  /// rows match before it can slice the content. Deriving that count from
  /// [value] is not always possible (for example with `GROUP BY`, `DISTINCT`
  /// or `UNION`), so a `@Query` may declare the count statement explicitly.
  ///
  /// It is `null` when no count query was supplied; the proxy then derives
  /// one from [value].
  /// {@endtemplate}
  final String? countQuery;

  /// {@macro jetleaf_query_annotation}
  const Query(this.value, {this.nativeQuery = false, this.countQuery});

  @override
  Type get annotationType => Query;

  @override
  List<Object?> equalizedProperties() => [value, nativeQuery, countQuery];
}

/// {@template jetleaf_modifying_annotation}
/// Marks a `@Query` repository method as a **data-modifying statement**
/// (`UPDATE`, `DELETE`, or `INSERT`).
///
/// Modifying queries execute via `DatabaseClient.execute` and return either
/// the affected row count (`Future<int>`) or `Future<void>`.
///
/// ### Usage Example
/// ```dart
/// @Modifying()
/// @Query('UPDATE User u SET u.active = false WHERE u.age < :minAge')
/// Future<int> deactivateUnderage(@Param('minAge') int minAge);
/// ```
///
/// ### See Also
/// - [Query]
/// - [Param]
/// {@endtemplate}
@Target({TargetKind.method})
final class Modifying extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Modifying_class}
  /// Reflective [Class] handle for [Modifying].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Modifying> CLASS = Class<Modifying>(null, PackageNames.DATA);

  /// {@template jetleaf_modifying_clear_automatically}
  /// Whether the persistence context should be cleared automatically after
  /// executing the modifying statement.
  ///
  /// Clearing drops every managed entity, so later reads reload from the
  /// database. It is the heavier option and is `false` by default.
  /// {@endtemplate}
  final bool clearAutomatically;

  /// {@template jetleaf_modifying_flush_automatically}
  /// Whether pending changes in the persistence context are flushed before
  /// the modifying statement runs.
  ///
  /// A flush writes queued inserts/updates/deletes first, so the statement
  /// sees (and does not race with) them. It is `false` by default: a
  /// statement only flushes when asked.
  /// {@endtemplate}
  final bool flushAutomatically;

  /// {@macro jetleaf_modifying_annotation}
  const Modifying({
    this.clearAutomatically = false,
    this.flushAutomatically = false,
  });

  @override
  Type get annotationType => Modifying;

  @override
  List<Object?> equalizedProperties() => [clearAutomatically, flushAutomatically];
}

/// {@template jetleaf_param_annotation}
/// Binds a repository method parameter to a **named query parameter** (`:name`)
/// inside a `@Query` statement.
///
/// ### Usage Example
/// ```dart
/// @Query('SELECT u FROM User u WHERE u.role = :role')
/// Future<List<User>> findByRole(@Param('role') String role);
/// ```
///
/// ### See Also
/// - [Query]
/// - [Modifying]
/// {@endtemplate}
@Target({TargetKind.parameter})
final class Param extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Param_class}
  /// Reflective [Class] handle for [Param].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Param> CLASS = Class<Param>(null, PackageNames.DATA);

  /// {@template jetleaf_param_name}
  /// The placeholder parameter name referenced in the query (`:name`).
  ///
  /// It must match the name used in the query text, without the leading colon.
  /// {@endtemplate}
  final String name;

  /// {@macro jetleaf_param_annotation}
  const Param(this.name);

  @override
  Type get annotationType => Param;

  @override
  List<Object?> equalizedProperties() => [name];
}