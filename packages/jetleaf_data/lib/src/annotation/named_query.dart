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

/// {@template jetleaf_named_query_annotation}
/// Declares a **reusable named query** on an entity.
///
/// The query text is stored on [EntityMetadata] and can be retrieved with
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
  /// Reflective [Class] handle for [NamedQuery].
  static final Class<NamedQuery> CLASS = Class<NamedQuery>(null, PackageNames.DATA);

  /// The unique query name, conventionally `Entity.methodName`.
  final String name;

  /// The query text.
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
  /// Reflective [Class] handle for [NamedQueries].
  static final Class<NamedQueries> CLASS = Class<NamedQueries>(null, PackageNames.DATA);

  /// The grouped named queries.
  final List<NamedQuery> queries;

  /// {@macro jetleaf_named_queries_annotation}
  const NamedQueries(this.queries);

  @override
  Type get annotationType => NamedQueries;

  @override
  List<Object?> equalizedProperties() => [queries];
}
