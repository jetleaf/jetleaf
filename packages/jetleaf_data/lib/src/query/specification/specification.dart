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

import '../../mapping/entity_metadata.dart';
import '../../paging/sort.dart';
import '../query_criteria.dart';
import './default_specification.dart';
import './specification_predicate.dart';

/// {@template jetleaf_specification}
/// A composable, dynamic predicate over an entity type [T].
///
/// A specification is the runtime counterpart of a derived method name: where
/// [PartTree] parses `findByAgeGreaterThanAndActiveTrue` into a fixed
/// [Criterion], a specification lets callers assemble the same predicate in
/// code, combine several of them with [and], [or] and [not], and materialize
/// the result against an [EntityMetadata].
///
/// Materializing a specification produces a [SpecificationPredicate]: the
/// [Criterion] tree plus the ordered bind values that line up with its leaf
/// parts. [toQueryCriteria] wraps that into a ready-to-execute [QueryCriteria].
///
/// ### Composition
/// - [and] requires both sides to match.
/// - [or] requires at least one side to match.
/// - [not] negates the predicate, applying De Morgan's laws and inverting leaf
///   operators.
/// - [where], [allOf] and [anyOf] are static helpers: they
///   fold a whole collection into one specification, starting from an
///   unrestricted one.
///
/// ### Contract and invariants
/// - Composition is immutable: every combinator returns a new specification
///   and leaves the operands unchanged.
/// - An unrestricted specification has no criterion and binds no values. It
///   matches every row.
/// - Values are always ordered like [Criterion.getParts]: depth-first, children
///   in insertion order.
///
/// ### Usage Example
/// ```dart
/// final specification = Specification<User>.allOf([
///   DefaultSpecification<User>.equal('active', true),
///   DefaultSpecification<User>.greaterThan('age', 18),
/// ]).or(DefaultSpecification<User>.containing('name', 'ada'));
///
/// final criteria = specification.toQueryCriteria(metadata, limit: 20);
/// ```
///
/// ### See Also
/// - [SpecificationPredicate]
/// - [DefaultSpecification]
/// - [Criterion]
/// - [QueryCriteria]
/// {@endtemplate}
abstract interface class Specification<T> {
  /// {@template jetleaf_specification_class}
  /// Reflective [Class] handle for [Specification].
  ///
  /// It identifies the contract in JetLeaf's materialized runtime registry, so
  /// `Class<Specification>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### See Also
  /// - [Specification]
  /// {@endtemplate}
  static final Class<Specification> CLASS = Class<Specification>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_specification_where}
  /// Returns [specification], or an unrestricted specification when it is
  /// `null`.
  ///
  /// This is the entry point for conditional composition: it lets
  /// a caller start a chain from an optional specification without a null
  /// check. The unrestricted result matches every row and binds no values, so
  /// using it as the identity of [and] and [or] folds collections cleanly.
  ///
  /// ### Parameters
  /// - [specification]: the specification to keep, or `null`.
  ///
  /// ### Returns
  /// [specification] when non-null; otherwise a specification that matches
  /// everything.
  ///
  /// ### See Also
  /// - [allOf]
  /// - [anyOf]
  /// {@endtemplate}
  static Specification<S> where<S>(Specification<S>? specification) =>
      specification ?? DefaultSpecification<S>.alwaysTrue();

  /// {@template jetleaf_specification_all_of}
  /// Folds [specifications] into one conjunction.
  ///
  /// Starting from [where]`(null)`, each element is combined with [and], so the
  /// result matches only rows that satisfy every element. An empty iterable
  /// yields the unrestricted specification.
  ///
  /// ### Parameters
  /// - [specifications]: the specifications that must all match.
  ///
  /// ### Returns
  /// The conjunction of [specifications].
  ///
  /// ### See Also
  /// - [anyOf]
  /// - [and]
  /// {@endtemplate}
  static Specification<S> allOf<S>(Iterable<Specification<S>> specifications) {
    var result = where<S>(null);
    for (final specification in specifications) {
      result = result.and(specification);
    }
    return result;
  }

  /// {@template jetleaf_specification_any_of}
  /// Folds [specifications] into one disjunction.
  ///
  /// Starting from [where]`(null)`, each element is combined with [or], so the
  /// result matches rows that satisfy at least one element. An empty iterable
  /// yields the unrestricted specification.
  ///
  /// ### Parameters
  /// - [specifications]: the specifications of which at least one must match.
  ///
  /// ### Returns
  /// The disjunction of [specifications].
  ///
  /// ### See Also
  /// - [allOf]
  /// - [or]
  /// {@endtemplate}
  static Specification<S> anyOf<S>(Iterable<Specification<S>> specifications) {
    var result = where<S>(null);
    for (final specification in specifications) {
      result = result.or(specification);
    }
    return result;
  }

  /// {@template jetleaf_specification_and}
  /// Returns the conjunction of this specification and [other].
  ///
  /// Both sides are materialized against the same metadata and their criteria
  /// are joined with `AND`, with this side's bind values first. If either side
  /// is unrestricted the other side is returned unchanged.
  ///
  /// ### Parameters
  /// - [other]: the specification that must also match.
  ///
  /// ### Returns
  /// A new specification; this instance is unchanged.
  ///
  /// ### See Also
  /// - [or]
  /// - [not]
  /// - [allOf]
  /// {@endtemplate}
  Specification<T> and(Specification<T> other);

  /// {@template jetleaf_specification_or}
  /// Returns the disjunction of this specification and [other].
  ///
  /// Both sides are materialized against the same metadata and their criteria
  /// are joined with `OR`, with this side's bind values first. An unrestricted
  /// side is neutral: it imposes no
  /// restriction, so the other side is returned unchanged.
  ///
  /// ### Parameters
  /// - [other]: the specification that may match instead.
  ///
  /// ### Returns
  /// A new specification; this instance is unchanged.
  ///
  /// ### See Also
  /// - [and]
  /// - [not]
  /// - [anyOf]
  /// {@endtemplate}
  Specification<T> or(Specification<T> other);

  /// {@template jetleaf_specification_not}
  /// Returns the negation of this specification.
  ///
  /// Negation is pushed down into the predicate tree: leaf operators are
  /// inverted (`Equals` becomes `NotEquals`, `GreaterThan` becomes
  /// `LessThanEqual`, `IsNull` becomes `IsNotNull`, …) and composite nodes
  /// swap `AND` for `OR` according to De Morgan's laws. The bind values stay in
  /// their original order.
  ///
  /// Negating an unrestricted specification yields one that matches nothing;
  /// [SpecificationPredicate.toQueryCriteria] renders that as a `FALSE`
  /// predicate on a mapped column, and rejects it only when the entity maps no
  /// column.
  ///
  /// ### Returns
  /// A new specification that matches exactly the rows this one rejects.
  ///
  /// ### See Also
  /// - [and]
  /// - [or]
  /// {@endtemplate}
  Specification<T> not();

  /// {@template jetleaf_specification_to_predicate}
  /// Materializes this specification against [metadata].
  ///
  /// The metadata is needed to resolve property paths, to know the mapped
  /// columns, and to build always-false predicates. The result carries both the
  /// criterion tree and its ordered bind values.
  ///
  /// ### Parameters
  /// - [metadata]: the entity the specification applies to.
  ///
  /// ### Returns
  /// The criterion and values for this specification. An unrestricted
  /// specification yields a predicate with no criterion and no values.
  ///
  /// ### See Also
  /// - [toQueryCriteria]
  /// {@endtemplate}
  SpecificationPredicate toPredicate(EntityMetadata<T> metadata);

  /// {@template jetleaf_specification_to_query_criteria}
  /// Materializes this specification into a [QueryCriteria].
  ///
  /// The statement shape is taken from [type] (select by default) and the
  /// optional [sort], [limit], [offset] and [distinct] flag are passed through
  /// unchanged. The predicate and its values come from [toPredicate].
  ///
  /// ### Parameters
  /// - [metadata]: the entity the query targets.
  /// - [type]: the statement kind; defaults to [QueryType.select].
  /// - [sort]: the ordering, or `null` for [Sort.UNSORTED].
  /// - [limit], [offset]: optional row bounds.
  /// - [distinct]: whether the projection should be distinct.
  /// - [namedValues]: named bindings for declared queries; empty for
  ///   predicate-based criteria.
  ///
  /// ### Returns
  /// A [QueryCriteria] carrying this specification's predicate and values.
  ///
  /// ### Throws
  /// [IllegalStateException] when the specification matches nothing and the
  /// entity maps no column to build a `FALSE` predicate from.
  ///
  /// ### See Also
  /// - [toPredicate]
  /// {@endtemplate}
  QueryCriteria toQueryCriteria(
    EntityMetadata<T> metadata, {
    QueryType type = QueryType.select,
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
    Map<String, Object?> namedValues = const {},
  });
}