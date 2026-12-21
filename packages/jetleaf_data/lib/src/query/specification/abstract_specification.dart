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

import '../../mapping/entity_metadata.dart';
import '../../paging/sort.dart';
import '../query_criteria.dart';
import './default_specification.dart';
import './specification.dart';
import './specification_predicate.dart';

/// {@template jetleaf_abstract_specification}
/// Shared base for [Specification] implementations.
///
/// It implements the combinators and the query-criteria bridge once, in terms
/// of the single primitive [toPredicate]. A subclass only has to decide how a
/// specification materializes against metadata; [and], [or], [not] and
/// [toQueryCriteria] then follow.
///
/// The combinators return [DefaultSpecification] wrappers rather than a
/// subclass-specific type, so composition works uniformly across different
/// implementations.
///
/// ### See Also
/// - [Specification]
/// - [DefaultSpecification]
/// {@endtemplate}
abstract class AbstractSpecification<T> implements Specification<T> {
  /// {@template jetleaf_query_abstract_specification_constructor}
  /// Creates a base specification.
  ///
  /// Subclasses provide [toPredicate]; everything else is derived.
  ///
  /// {@macro jetleaf_abstract_specification}
  /// {@endtemplate}
  const AbstractSpecification();

  @override
  Specification<T> and(Specification<T> other) => DefaultSpecification<T>(
    (metadata) => toPredicate(metadata).and(other.toPredicate(metadata)),
  );

  @override
  Specification<T> or(Specification<T> other) => DefaultSpecification<T>(
    (metadata) => toPredicate(metadata).or(other.toPredicate(metadata)),
  );

  @override
  Specification<T> not() =>
      DefaultSpecification<T>((metadata) => toPredicate(metadata).negate());

  @override
  QueryCriteria toQueryCriteria(
    EntityMetadata<T> metadata, {
    QueryType type = QueryType.select,
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
    Map<String, Object?> namedValues = const {},
  }) => toPredicate(metadata).toQueryCriteria(
    metadata,
    type: type,
    sort: sort,
    limit: limit,
    offset: offset,
    distinct: distinct,
    namedValues: namedValues,
  );

  @override
  SpecificationPredicate toPredicate(EntityMetadata<T> metadata);
}
