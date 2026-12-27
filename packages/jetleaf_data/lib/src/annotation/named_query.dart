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

/// {@template jetleaf_named_query_annotation}
/// Declares a **reusable named query** on an entity.
///
/// The query text is stored on `EntityMetadata` and can be retrieved with
/// `EntityMetadata.getNamedQuery(name)`. Named queries keep query text next to
/// the entity it describes and let repositories reference it by [name] instead
/// of repeating the statement.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// @NamedQuery(name: 'User.findByEmail', query: 'SELECT u FROM User u WHERE u.email = ?1')
/// class User {
///   @Id()
///   String? id;
///
///   User();
/// }
/// ```
///
/// ### See Also
/// - [NamedQueries]
/// {@endtemplate}
@Target({TargetKind.classType})
final class NamedQuery extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_NamedQuery_class}
  /// Reflective [Class] handle for [NamedQuery].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<NamedQuery> CLASS = Class<NamedQuery>(null, PackageNames.DATA);

  /// {@template jetleaf_named_query_name}
  /// The unique query name, conventionally `Entity.methodName`.
  ///
  /// It is the key repositories use to look the query up through
  /// `EntityMetadata.getNamedQuery(name)`, so it must be distinct within an
  /// entity.
  /// {@endtemplate}
  final String name;

  /// {@template jetleaf_named_query_query}
  /// The query text.
  ///
  /// It is stored verbatim on the metadata; the repository decides how to
  /// interpret it (JQL or native SQL) when the named query is resolved.
  /// {@endtemplate}
  final String query;

  /// {@macro jetleaf_named_query_annotation}
  const NamedQuery({required this.name, required this.query});

  @override
  Type get annotationType => NamedQuery;

  @override
  List<Object?> equalizedProperties() => [name, query];
}

/// {@template jetleaf_named_queries_annotation}
/// Container for several [NamedQuery] declarations on one entity.
///
/// ### Usage Example
/// ```dart
/// @Entity()
/// @NamedQueries([
///   NamedQuery(name: 'User.findByEmail', query: 'SELECT u FROM User u WHERE u.email = ?1'),
///   NamedQuery(name: 'User.findActive', query: 'SELECT u FROM User u WHERE u.active = true'),
/// ])
/// class User {
///   @Id()
///   String? id;
///
///   User();
/// }
/// ```
///
/// ### See Also
/// - [NamedQuery]
/// {@endtemplate}
@Target({TargetKind.classType})
final class NamedQueries extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_NamedQueries_class}
  /// Reflective [Class] handle for [NamedQueries].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<NamedQueries> CLASS = Class<NamedQueries>(null, PackageNames.DATA);

  /// {@template jetleaf_named_queries_queries}
  /// The grouped named queries.
  ///
  /// Each entry keeps its own [NamedQuery.name], so the list is a convenient
  /// way to declare several queries on one entity.
  /// {@endtemplate}
  final List<NamedQuery> queries;

  /// {@macro jetleaf_named_queries_annotation}
  const NamedQueries(this.queries);

  @override
  Type get annotationType => NamedQueries;

  @override
  List<Object?> equalizedProperties() => [queries];
}