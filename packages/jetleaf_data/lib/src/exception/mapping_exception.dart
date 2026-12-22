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

import './data_access_exception.dart';

/// {@template jetleaf_entity_mapping_exception}
/// An entity class or attribute could not be mapped to or from its persistent
/// representation.
///
/// Raised for a missing `@Id` column, a delete of an entity without an
/// identifier, an unresolvable relationship target, or a contract type with no
/// inferable entity. The entity type is carried when known.
///
/// ### Handling
/// This is a programming or metadata error, not a transient one: fix the
/// entity annotations, the id field or the repository contract.
/// {@endtemplate}
class EntityMappingException extends DataAccessException {
  /// {@template jetleaf_entity_mapping_exception_entity_type}
  /// The entity type that failed to map.
  ///
  /// Null when the failure is not tied to one entity, such as an
  /// un-inferable repository contract.
  /// {@endtemplate}
  final Type? entityType;

  /// {@template jetleaf_entity_mapping_exception_constructor}
  /// Creates an entity-mapping exception.
  ///
  /// ### Parameters
  /// - [message]: what could not be mapped.
  /// - [entityType]: the offending entity type, if known.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  EntityMappingException(
    String message, {
    this.entityType,
    Object? cause,
  }) : super(message, cause);

  /// {@template jetleaf_entity_mapping_exception_get_entity_type}
  /// Returns the entity [Type] that failed to map, if known.
  ///
  /// This is the accessor form of [entityType], for callers that read the
  /// offending type through a method. It returns `null` when the failure is
  /// not tied to one entity, such as an un-inferable repository contract.
  ///
  /// ### Returns
  /// The offending entity type, or `null` when unknown.
  /// {@endtemplate}
  Type? getEntityType() => entityType;
}

/// {@template jetleaf_query_derivation_exception}
/// A repository query method name could not be parsed, or referenced an
/// unmapped property path.
///
/// It is thrown at invocation time by the method-name parser, the parameter
/// binder and the repository proxy. The offending method name is carried when
/// known, so the message can point at the method.
///
/// ### Handling
/// It is a developer error: rename the method, fix the operator or property, or
/// replace it with an explicit `@Query`.
/// {@endtemplate}
class QueryDerivationException extends DataAccessException {
  /// {@template jetleaf_query_derivation_exception_method_name}
  /// The repository method name that failed derivation.
  ///
  /// Null when the failure came from a helper that did not know the name.
  /// {@endtemplate}
  final String? methodName;

  /// {@template jetleaf_query_derivation_exception_constructor}
  /// Creates a query-derivation exception.
  ///
  /// ### Parameters
  /// - [message]: why derivation failed.
  /// - [methodName]: the repository method, if known.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  QueryDerivationException(
    String message, {
    this.methodName,
    Object? cause,
  }) : super(message, cause);

  /// {@template jetleaf_query_derivation_exception_get_method_name}
  /// Returns the repository method name that failed derivation, if known.
  ///
  /// This is the accessor form of [methodName]. It returns `null` when the
  /// failure came from a helper that did not know the method name.
  ///
  /// ### Returns
  /// The offending method name, or `null` when unknown.
  /// {@endtemplate}
  String? getMethodName() => methodName;
}