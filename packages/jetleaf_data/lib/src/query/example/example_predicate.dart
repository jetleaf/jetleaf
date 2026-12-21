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
import '../part_tree.dart';
import '../query_criteria.dart';

/// {@template jetleaf_example_predicate}
/// The materialized result of query by example: a [Criterion] tree plus its
/// ordered bind values.
///
/// It mirrors [QueryCriteria]'s split between a predicate and a positional
/// value list, and guarantees that the values line up with
/// [Criterion.getParts] in depth-first order. An example whose probe has no
/// matching property yields no criterion and no values, which is the
/// unrestricted predicate.
///
/// Unlike a specification predicate, an example predicate is never a
/// logical constant: it is either unrestricted or a real tree, and it can
/// always be rendered.
///
/// ### See Also
/// - `ExamplePredicateBuilder`
/// - [QueryCriteria]
/// {@endtemplate}
final class ExamplePredicate with EqualsAndHashCode {
  /// {@template jetleaf_example_predicate_class}
  /// Reflective [Class] handle for [ExamplePredicate].
  ///
  /// It identifies the type in JetLeaf's materialized runtime registry, so
  /// `Class<ExamplePredicate>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### See Also
  /// - [ExamplePredicate]
  /// {@endtemplate}
  static final Class<ExamplePredicate> CLASS = Class<ExamplePredicate>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_query_example_predicate_criterion_field}
  /// The root predicate, or `null` when the example selected nothing.
  /// {@endtemplate}
  final Criterion? _criterion;

  /// {@template jetleaf_query_example_predicate_values_field}
  /// Positional bind values matching the leaf parts of [_criterion].
  /// {@endtemplate}
  final List<Object?> _values;

  /// {@template jetleaf_query_example_predicate_constructor}
  /// Creates an example predicate.
  ///
  /// ### Parameters
  /// - [criterion]: the root predicate, or `null` for an unrestricted one.
  /// - [values]: positional bind values in [Criterion.getParts] order.
  ///
  /// ### Notes
  /// The list is stored as given. `ExamplePredicateBuilder` passes an
  /// unmodifiable list; a caller constructing this type directly is
  /// responsible for not mutating it afterwards.
  ///
  /// {@macro jetleaf_example_predicate}
  /// {@endtemplate}
  const ExamplePredicate({
    Criterion? criterion,
    List<Object?> values = const [],
  }) : _criterion = criterion,
       _values = values;

  /// {@template jetleaf_query_example_predicate_get_criterion}
  /// Returns the root criterion, or `null` when unrestricted.
  ///
  /// ### Returns
  /// The predicate tree supplied at construction.
  /// {@endtemplate}
  Criterion? getCriterion() => _criterion;

  /// {@template jetleaf_query_example_predicate_get_values}
  /// Returns the ordered positional bind values.
  ///
  /// ### Returns
  /// The value list supplied at construction.
  /// {@endtemplate}
  List<Object?> getValues() => _values;

  /// {@template jetleaf_query_example_predicate_has_criterion}
  /// Returns `true` when a criterion is attached.
  ///
  /// ### Returns
  /// `false` only for an unrestricted predicate.
  /// {@endtemplate}
  bool hasCriterion() => _criterion != null;

  /// {@template jetleaf_query_example_predicate_to_query_criteria}
  /// Builds an executable [QueryCriteria] from this predicate.
  ///
  /// ### Parameters
  /// - [metadata]: the entity the query targets.
  /// - [type]: the statement kind; defaults to [QueryType.select].
  /// - [sort]: the ordering, or `null` for [Sort.UNSORTED].
  /// - [limit], [offset]: optional row bounds.
  /// - [distinct]: whether the projection should be distinct.
  /// - [namedValues]: named bindings for declared queries.
  ///
  /// ### Returns
  /// Criteria carrying [getCriterion] and [getValues].
  /// {@endtemplate}
  QueryCriteria toQueryCriteria(
    EntityMetadata<dynamic> metadata, {
    QueryType type = QueryType.select,
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
    Map<String, Object?> namedValues = const {},
  }) => QueryCriteria(
    metadata: metadata,
    type: type,
    predicate: _criterion,
    values: _values,
    sort: sort,
    limit: limit,
    offset: offset,
    distinct: distinct,
    namedValues: namedValues,
  );

  @override
  List<Object?> equalizedProperties() => [_criterion, _values];
}
