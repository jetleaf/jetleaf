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

import '../../mapping/entity_metadata.dart';
import '../part.dart';
import '../part_tree.dart';
import './abstract_specification.dart';
import './specification.dart';
import './specification_predicate.dart';

/// {@template jetleaf_default_specification}
/// The standard [Specification] implementation.
///
/// It wraps a materializer - a function from [EntityMetadata] to
/// [SpecificationPredicate] - and inherits composition and the query-criteria
/// bridge from [AbstractSpecification].
///
/// Use the plain constructor for a custom rule, or the named factories for the
/// common shapes:
/// - logical constants: [alwaysTrue], [alwaysFalse];
/// - adapters: [fromPredicate], [fromCriterion];
/// - leaf comparisons: [equal], [notEqual], [like], [startingWith],
///   [endingWith], [containing], [greaterThan], [greaterThanOrEqual],
///   [lessThan], [lessThanOrEqual], [between], [inSet], [notInSet], [isNull],
///   [isNotNull], [isTrue], [isFalse].
///
/// Leaf factories build a single [PartCriterion] with the values the operator
/// consumes, so the resulting predicate is immediately consistent.
///
/// ### Usage Example
/// ```dart
/// final specification = DefaultSpecification<User>.equal('lastName', 'Ada')
///     .and(DefaultSpecification<User>.greaterThan('age', 18));
/// ```
///
/// ### See Also
/// - [Specification]
/// - [AbstractSpecification]
/// - [SpecificationPredicate]
/// {@endtemplate}
final class DefaultSpecification<T> extends AbstractSpecification<T>
    with EqualsAndHashCode {
  /// {@template jetleaf_default_specification_class}
  /// Reflective [Class] handle for [DefaultSpecification].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<DefaultSpecification>()` comparisons and type lookups work without
  /// mirrors.
  ///
  /// ### See Also
  /// - [DefaultSpecification]
  /// {@endtemplate}
  static final Class<DefaultSpecification> CLASS = Class<DefaultSpecification>(
    null,
    PackageNames.DATA,
  );

  /// {@template jetleaf_query_default_specification_predicate_builder_field}
  /// Materializes this specification against metadata.
  ///
  /// It is the single primitive the inherited combinators and
  /// [toQueryCriteria] are built on.
  /// {@endtemplate}
  final SpecificationPredicate Function(EntityMetadata<T> metadata)
  _predicateBuilder;

  /// {@template jetleaf_query_default_specification_constructor}
  /// Creates a specification from a materializer.
  ///
  /// ### Parameters
  /// - [_predicateBuilder]: maps entity metadata to a criterion and its values.
  ///
  /// {@macro jetleaf_default_specification}
  /// {@endtemplate}
  DefaultSpecification(this._predicateBuilder);

  /// {@template jetleaf_query_default_specification_always_true}
  /// Creates a specification that matches every row.
  ///
  /// ### Returns
  /// A specification whose predicate is
  /// [SpecificationPredicate.matchAll].
  /// {@endtemplate}
  factory DefaultSpecification.alwaysTrue() =>
      DefaultSpecification<T>((_) => SpecificationPredicate.matchAll());

  /// {@template jetleaf_query_default_specification_always_false}
  /// Creates a specification that matches no row.
  ///
  /// Negating [alwaysTrue] produces it. Its predicate carries no criterion and
  /// [SpecificationPredicate.toQueryCriteria] renders it as a `FALSE` predicate
  /// on a mapped column, rejecting it only when the entity maps no column.
  ///
  /// ### Returns
  /// A specification whose predicate is
  /// [SpecificationPredicate.matchNone].
  /// {@endtemplate}
  factory DefaultSpecification.alwaysFalse() =>
      DefaultSpecification<T>((_) => SpecificationPredicate.matchNone());

  /// {@template jetleaf_query_default_specification_from_predicate}
  /// Adapts an already materialized [predicate].
  ///
  /// ### Parameters
  /// - [predicate]: the criterion and values to return for any metadata.
  ///
  /// ### Returns
  /// A specification that ignores metadata.
  /// {@endtemplate}
  factory DefaultSpecification.fromPredicate(
    SpecificationPredicate predicate,
  ) => DefaultSpecification<T>((_) => predicate);

  /// {@template jetleaf_query_default_specification_from_criterion}
  /// Adapts a [Criterion] and its ordered bind values.
  ///
  /// ### Parameters
  /// - [criterion]: the predicate tree.
  /// - [values]: positional values matching its leaf parts, in order.
  ///
  /// ### Returns
  /// A specification that ignores metadata.
  /// {@endtemplate}
  factory DefaultSpecification.fromCriterion(
    Criterion criterion, {
    List<Object?> values = const [],
  }) => DefaultSpecification<T>(
    (_) => SpecificationPredicate(criterion: criterion, values: values),
  );

  /// {@template jetleaf_query_default_specification_equal}
  /// Creates an equality specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the value to compare with.
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.equals] part.
  /// {@endtemplate}
  factory DefaultSpecification.equal(
    String property,
    Object? value, {
    bool ignoreCase = false,
  }) => DefaultSpecification<T>._leaf(property, PartOperator.equals, [
    value,
  ], ignoreCase: ignoreCase);

  /// {@template jetleaf_query_default_specification_not_equal}
  /// Creates an inequality specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the value to compare with.
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.notEquals] part.
  /// {@endtemplate}
  factory DefaultSpecification.notEqual(
    String property,
    Object? value, {
    bool ignoreCase = false,
  }) => DefaultSpecification<T>._leaf(property, PartOperator.notEquals, [
    value,
  ], ignoreCase: ignoreCase);

  /// {@template jetleaf_query_default_specification_like}
  /// Creates a `LIKE` specification.
  ///
  /// The value is bound as given; wildcards are the caller's responsibility.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the pattern.
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.like] part.
  /// {@endtemplate}
  factory DefaultSpecification.like(
    String property,
    Object? value, {
    bool ignoreCase = false,
  }) => DefaultSpecification<T>._leaf(property, PartOperator.like, [
    value,
  ], ignoreCase: ignoreCase);

  /// {@template jetleaf_query_default_specification_starting_with}
  /// Creates a prefix specification.
  ///
  /// The binder appends `%` to string values when the query executes.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the prefix.
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.startingWith] part.
  /// {@endtemplate}
  factory DefaultSpecification.startingWith(
    String property,
    Object? value, {
    bool ignoreCase = false,
  }) => DefaultSpecification<T>._leaf(property, PartOperator.startingWith, [
    value,
  ], ignoreCase: ignoreCase);

  /// {@template jetleaf_query_default_specification_ending_with}
  /// Creates a suffix specification.
  ///
  /// The binder prepends `%` to string values when the query executes.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the suffix.
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.endingWith] part.
  /// {@endtemplate}
  factory DefaultSpecification.endingWith(
    String property,
    Object? value, {
    bool ignoreCase = false,
  }) => DefaultSpecification<T>._leaf(property, PartOperator.endingWith, [
    value,
  ], ignoreCase: ignoreCase);

  /// {@template jetleaf_query_default_specification_containing}
  /// Creates a substring specification.
  ///
  /// The binder wraps string values with `%` when the query executes.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the substring.
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.containing] part.
  /// {@endtemplate}
  factory DefaultSpecification.containing(
    String property,
    Object? value, {
    bool ignoreCase = false,
  }) => DefaultSpecification<T>._leaf(property, PartOperator.containing, [
    value,
  ], ignoreCase: ignoreCase);

  /// {@template jetleaf_query_default_specification_greater_than}
  /// Creates a strict greater-than specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the exclusive lower bound.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.greaterThan] part.
  /// {@endtemplate}
  factory DefaultSpecification.greaterThan(String property, Object? value) =>
    DefaultSpecification<T>._leaf(property, PartOperator.greaterThan, [
      value,
    ]);

  /// {@template jetleaf_query_default_specification_greater_than_or_equal}
  /// Creates a greater-than-or-equal specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the inclusive lower bound.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.greaterThanEqual] part.
  /// {@endtemplate}
  factory DefaultSpecification.greaterThanOrEqual(
    String property,
    Object? value,
  ) => DefaultSpecification<T>._leaf(property, PartOperator.greaterThanEqual, [
    value,
  ]);

  /// {@template jetleaf_query_default_specification_less_than}
  /// Creates a strict less-than specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the exclusive upper bound.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.lessThan] part.
  /// {@endtemplate}
  factory DefaultSpecification.lessThan(String property, Object? value) =>
      DefaultSpecification<T>._leaf(property, PartOperator.lessThan, [value]);

  /// {@template jetleaf_query_default_specification_less_than_or_equal}
  /// Creates a less-than-or-equal specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [value]: the inclusive upper bound.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.lessThanEqual] part.
  /// {@endtemplate}
  factory DefaultSpecification.lessThanOrEqual(
    String property,
    Object? value,
  ) => DefaultSpecification<T>._leaf(property, PartOperator.lessThanEqual, [
    value,
  ]);

  /// {@template jetleaf_query_default_specification_between}
  /// Creates an inclusive range specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [lower]: the inclusive lower bound.
  /// - [upper]: the inclusive upper bound.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.between] part and two values.
  /// {@endtemplate}
  factory DefaultSpecification.between(
    String property,
    Object? lower,
    Object? upper,
  ) => DefaultSpecification<T>._leaf(property, PartOperator.between, [
    lower,
    upper,
  ]);

  /// {@template jetleaf_query_default_specification_in_set}
  /// Creates a set-membership specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [values]: the candidate set; it is snapshotted into a list.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.in_] part.
  /// {@endtemplate}
  factory DefaultSpecification.inSet(
    String property,
    Iterable<Object?> values,
  ) => DefaultSpecification<T>._leaf(property, PartOperator.in_, [
    values.toList(growable: false),
  ]);

  /// {@template jetleaf_query_default_specification_not_in_set}
  /// Creates a negated set-membership specification.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [values]: the excluded set; it is snapshotted into a list.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.notIn] part.
  /// {@endtemplate}
  factory DefaultSpecification.notInSet(
    String property,
    Iterable<Object?> values,
  ) => DefaultSpecification<T>._leaf(property, PartOperator.notIn, [
    values.toList(growable: false),
  ]);

  /// {@template jetleaf_query_default_specification_is_null}
  /// Creates a `NULL` test.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.isNull] part and no values.
  /// {@endtemplate}
  factory DefaultSpecification.isNull(String property) =>
      DefaultSpecification<T>._leaf(property, PartOperator.isNull, const []);

  /// {@template jetleaf_query_default_specification_is_not_null}
  /// Creates a `NOT NULL` test.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.isNotNull] part and no values.
  /// {@endtemplate}
  factory DefaultSpecification.isNotNull(String property) =>
      DefaultSpecification<T>._leaf(property, PartOperator.isNotNull, const []);

  /// {@template jetleaf_query_default_specification_is_true}
  /// Creates a boolean-true test.
  ///
  /// ### Parameters
  /// - [property]: the mapped boolean property path.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.isTrue] part and no values.
  /// {@endtemplate}
  factory DefaultSpecification.isTrue(String property) =>
      DefaultSpecification<T>._leaf(property, PartOperator.isTrue, const []);

  /// {@template jetleaf_query_default_specification_is_false}
  /// Creates a boolean-false test.
  ///
  /// ### Parameters
  /// - [property]: the mapped boolean property path.
  ///
  /// ### Returns
  /// A specification with one [PartOperator.isFalse] part and no values.
  /// {@endtemplate}
  factory DefaultSpecification.isFalse(String property) =>
      DefaultSpecification<T>._leaf(property, PartOperator.isFalse, const []);

  /// {@template jetleaf_query_default_specification_leaf}
  /// Builds a one-part specification.
  ///
  /// It is the shared implementation behind every leaf factory: a single
  /// [PartCriterion] carrying [operator] and [ignoreCase], paired with the
  /// values the operator consumes.
  ///
  /// ### Parameters
  /// - [property]: the mapped property path.
  /// - [operator]: the comparison operator.
  /// - [values]: the values the operator consumes.
  /// - [ignoreCase]: whether text comparison ignores case.
  ///
  /// ### Returns
  /// A specification whose predicate is a single [PartCriterion].
  /// {@endtemplate}
  factory DefaultSpecification._leaf(
    String property,
    PartOperator operator,
    List<Object?> values, {
    bool ignoreCase = false,
  }) => DefaultSpecification<T>(
    (_) => SpecificationPredicate(
      criterion: PartCriterion(
        Part(property: property, operator: operator, ignoreCase: ignoreCase),
      ),
      values: values,
    ),
  );

  @override
  SpecificationPredicate toPredicate(EntityMetadata<T> metadata) =>
      _predicateBuilder(metadata);

  @override
  List<Object?> equalizedProperties() => [_predicateBuilder];
}