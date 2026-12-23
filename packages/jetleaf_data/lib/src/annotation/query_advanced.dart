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

import '../query/lock_mode.dart';

/// {@template jetleaf_lock_annotation}
/// Requests a **lock mode** for the rows a repository query reads.
///
/// The mode is a [LockModeType]; the executor or dialect translates it into the
/// engine's locking clause. Engines that cannot express a mode must reject the
/// query instead of running it unlocked.
///
/// ### Usage Example
/// ```dart
/// @Lock(LockModeType.pessimisticWrite)
/// @Query('SELECT u FROM User u WHERE u.id = :id')
/// Future<User?> findForUpdate(@Param('id') int id);
/// ```
///
/// ### See Also
/// - [LockModeType]
/// - [EntityGraph]
/// {@endtemplate}
@Target({TargetKind.method})
final class Lock extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Lock_class}
  /// Reflective [Class] handle for [Lock].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Lock> CLASS = Class<Lock>(null, PackageNames.DATA);

  /// {@template jetleaf_lock_value}
  /// The requested [LockModeType].
  ///
  /// The executor or dialect translates it into the engine's locking clause
  /// when the annotated query runs. It is fixed at construction and exposed
  /// again by [getValue].
  /// {@endtemplate}
  final LockModeType value;

  /// {@macro jetleaf_lock_annotation}
  const Lock(this.value);

  /// Returns the requested [LockModeType].
  ///
  /// {@macro jetleaf_lock_value}
  LockModeType getValue() => value;

  @override
  Type get annotationType => Lock;

  @override
  List<Object?> equalizedProperties() => [value];
}

/// {@template jetleaf_entity_graph_annotation}
/// Declares an **entity graph** to use when loading the result of a query.
///
/// An entity graph names the association attributes that should be fetched
/// eagerly for one query, overriding the entity's default fetch plan without
/// changing it globally.
///
/// ### Usage Example
/// ```dart
/// @EntityGraph(attributePaths: ['orders', 'profile'])
/// Future<List<User>> findAllWithDetails();
/// ```
///
/// ### See Also
/// - [QueryHint]
/// {@endtemplate}
@Target({TargetKind.method})
final class EntityGraph extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_EntityGraph_class}
  /// Reflective [Class] handle for [EntityGraph].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<EntityGraph> CLASS = Class<EntityGraph>(null, PackageNames.DATA);

  /// {@template jetleaf_entity_graph_attribute_paths}
  /// The association attributes to fetch eagerly, as property paths.
  ///
  /// Each entry names a relationship property, optionally a dotted path, that
  /// is loaded together with the query result instead of lazily. An empty list
  /// means "use the annotation's default graph", which for this framework is
  /// the entity's declared fetch plan. The list is exposed unchanged by
  /// [getAttributePaths].
  /// {@endtemplate}
  final List<String> attributePaths;

  /// {@macro jetleaf_entity_graph_annotation}
  const EntityGraph({this.attributePaths = const []});

  /// Returns the declared [attributePaths].
  ///
  /// {@macro jetleaf_entity_graph_attribute_paths}
  List<String> getAttributePaths() => attributePaths;

  @override
  Type get annotationType => EntityGraph;

  @override
  List<Object?> equalizedProperties() => [attributePaths];
}

/// {@template jetleaf_query_hint_annotation}
/// One vendor-specific hint passed to the query engine.
///
/// A hint is a name/value pair. The names are engine-defined (for example
/// `query.timeout` or a database optimizer hint) and are forwarded verbatim.
///
/// ### Usage Example
/// ```dart
/// @QueryHint(name: 'query.timeout', value: '5000')
/// ```
///
/// ### See Also
/// - [QueryHints]
/// {@endtemplate}
@Target({TargetKind.method})
final class QueryHint extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_QueryHint_class}
  /// Reflective [Class] handle for [QueryHint].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<QueryHint> CLASS = Class<QueryHint>(null, PackageNames.DATA);

  /// {@template jetleaf_query_hint_name}
  /// The hint name, as understood by the target engine.
  ///
  /// Names are engine-defined and forwarded verbatim.
  /// {@endtemplate}
  final String name;

  /// {@template jetleaf_query_hint_value}
  /// The hint value, already formatted for the engine.
  ///
  /// The framework does not parse it; each engine interprets its own hints.
  /// {@endtemplate}
  final String value;

  /// {@macro jetleaf_query_hint_annotation}
  const QueryHint({required this.name, required this.value});

  @override
  Type get annotationType => QueryHint;

  @override
  List<Object?> equalizedProperties() => [name, value];
}

/// {@template jetleaf_query_hints_annotation}
/// Groups several [QueryHint]s on one repository method.
///
/// ### Usage Example
/// ```dart
/// @QueryHints([
///   QueryHint(name: 'query.timeout', value: '5000'),
///   QueryHint(name: 'readOnly', value: 'true'),
/// ])
/// Future<List<User>> findAll();
/// ```
///
/// ### See Also
/// - [QueryHint]
/// {@endtemplate}
@Target({TargetKind.method})
final class QueryHints extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_QueryHints_class}
  /// Reflective [Class] handle for [QueryHints].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<QueryHints> CLASS = Class<QueryHints>(null, PackageNames.DATA);

  /// {@template jetleaf_query_hints_value}
  /// The hints, forwarded to the engine in declaration order.
  ///
  /// Order is preserved from the annotation literal, so a later hint with the
  /// same name can override an earlier one in engines that apply hints
  /// sequentially. [getValue] returns the same list.
  /// {@endtemplate}
  final List<QueryHint> value;

  /// {@macro jetleaf_query_hints_annotation}
  const QueryHints(this.value);

  /// Returns the grouped [QueryHint]s.
  ///
  /// {@macro jetleaf_query_hints_value}
  List<QueryHint> getValue() => value;

  @override
  Type get annotationType => QueryHints;

  @override
  List<Object?> equalizedProperties() => [value];
}

/// {@template jetleaf_procedure_annotation}
/// Maps a repository method to a **stored procedure**.
///
/// The named procedure is executed through a `ProcedureExecutor`. When
/// [procedureName] is `null` the method name is used as the procedure name.
///
/// ### Usage Example
/// ```dart
/// @Procedure(procedureName: 'user_stats')
/// Future<UserStats> loadStats(@Param('userId') int userId);
/// ```
///
/// ### See Also
/// - `ProcedureExecutor`
/// {@endtemplate}
@Target({TargetKind.method})
final class Procedure extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_Procedure_class}
  /// Reflective [Class] handle for [Procedure].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<Procedure> CLASS = Class<Procedure>(null, PackageNames.DATA);

  /// {@template jetleaf_procedure_procedure_name}
  /// The stored procedure name, or `null` to use the annotated method's name.
  ///
  /// The `ProcedureExecutor` resolves the final name when the method is
  /// invoked; [getProcedureName] exposes the declared value.
  /// {@endtemplate}
  final String? procedureName;

  /// {@macro jetleaf_procedure_annotation}
  const Procedure({this.procedureName});

  /// Returns the declared [procedureName], if any.
  ///
  /// {@macro jetleaf_procedure_procedure_name}
  String? getProcedureName() => procedureName;

  @override
  Type get annotationType => Procedure;

  @override
  List<Object?> equalizedProperties() => [procedureName];
}