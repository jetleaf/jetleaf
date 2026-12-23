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
import '../../paging/sort.dart';
import '../part.dart';
import '../part_tree.dart';
import '../query_criteria.dart';

/// {@template jetleaf_specification_predicate}
/// The materialized result of a [Specification]: a [Criterion] tree plus its
/// ordered bind values.
///
/// [QueryCriteria] keeps the predicate and the positional values in two
/// separate fields, so a dynamic predicate must carry both. This class pairs
/// them and guarantees the invariant the dialect relies on: the values are in
/// the same depth-first order as [Criterion.getParts].
///
/// It also models the two logical extremes:
/// - **match all** - no criterion and no values; every row matches.
/// - **match none** - a predicate that rejects every row. It is carried as a
///   flag because the criterion model has no always-false leaf;
///   [toQueryCriteria] renders it as an `IS NULL AND IS NOT NULL` predicate on
///   a mapped column, and refuses only when the entity maps no column.
///
/// Instances are immutable: the value list is copied into an unmodifiable
/// collection at construction.
///
/// ### See Also
/// - [Specification]
/// - [QueryCriteria]
/// - [Criterion]
/// {@endtemplate}
final class SpecificationPredicate with EqualsAndHashCode {
  /// {@template jetleaf_specification_predicate_class}
  /// Reflective [Class] handle for [SpecificationPredicate].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<SpecificationPredicate>()` comparisons and type lookups work
  /// without mirrors.
  ///
  /// ### See Also
  /// - [SpecificationPredicate]
  /// {@endtemplate}
  static final Class<SpecificationPredicate> CLASS =
      Class<SpecificationPredicate>(null, PackageNames.DATA);

  /// {@template jetleaf_query_specification_predicate_criterion_field}
  /// The root predicate, or `null` when the predicate is unrestricted.
  ///
  /// Every leaf part of this tree consumes one entry of [_values], in
  /// [Criterion.getParts] order.
  /// {@endtemplate}
  final Criterion? _criterion;

  /// {@template jetleaf_query_specification_predicate_values_field}
  /// Positional bind values matching the leaf parts of [_criterion].
  ///
  /// The list is unmodifiable and was copied at construction.
  /// {@endtemplate}
  final List<Object?> _values;

  /// {@template jetleaf_query_specification_predicate_matches_nothing_field}
  /// Whether this predicate rejects every row.
  ///
  /// It is `true` only for [SpecificationPredicate.matchNone] and for the
  /// negation of an unrestricted predicate. A match-none predicate has no
  /// criterion; the flag exists because the criterion model cannot express an
  /// always-false leaf portably.
  /// {@endtemplate}
  final bool _matchesNothing;

  /// {@template jetleaf_query_specification_predicate_constructor}
  /// Creates a predicate from a criterion and its ordered values.
  ///
  /// ### Parameters
  /// - [criterion]: the root predicate, or `null` for an unrestricted one.
  /// - [values]: positional bind values in [Criterion.getParts] order.
  /// - [matchesNothing]: whether the predicate rejects every row. It is
  ///   reserved for the logical extremes and must not be combined with a
  ///   [criterion].
  ///
  /// ### Notes
  /// [values] is copied into an unmodifiable list, so later changes to the
  /// input do not affect this predicate. An assertion rejects a
  /// [matchesNothing] predicate that also carries a criterion.
  ///
  /// {@macro jetleaf_specification_predicate}
  /// {@endtemplate}
  SpecificationPredicate({
    Criterion? criterion,
    List<Object?> values = const [],
    bool matchesNothing = false,
  }) : assert(
         !matchesNothing || criterion == null,
         'A match-none predicate cannot carry a criterion',
       ),
       _criterion = criterion,
       _values = List.unmodifiable(values),
       _matchesNothing = matchesNothing;

  /// {@template jetleaf_query_specification_predicate_match_all}
  /// Creates a predicate that matches every row.
  ///
  /// It has no criterion and no values, which is exactly what an unconditional
  /// [QueryCriteria] expects.
  ///
  /// ### Returns
  /// The unrestricted predicate.
  /// {@endtemplate}
  factory SpecificationPredicate.matchAll() => SpecificationPredicate();

  /// {@template jetleaf_query_specification_predicate_match_none}
  /// Creates a predicate that matches no row.
  ///
  /// The state is carried as a flag because no always-false leaf exists in the
  /// criterion model. [toQueryCriteria] renders it as an
  /// `IS NULL AND IS NOT NULL` predicate on a mapped column, and refuses only
  /// when the entity maps no column.
  ///
  /// ### Returns
  /// The empty predicate.
  /// {@endtemplate}
  factory SpecificationPredicate.matchNone() =>
      SpecificationPredicate(matchesNothing: true);

  /// {@template jetleaf_query_specification_predicate_get_criterion}
  /// Returns the root criterion, or `null` when unrestricted.
  ///
  /// ### Returns
  /// The predicate tree supplied at construction.
  /// {@endtemplate}
  Criterion? getCriterion() => _criterion;

  /// {@template jetleaf_query_specification_predicate_get_values}
  /// Returns the ordered positional bind values.
  ///
  /// ### Returns
  /// An unmodifiable list matching the leaf parts of [getCriterion].
  /// {@endtemplate}
  List<Object?> getValues() => _values;

  /// {@template jetleaf_query_specification_predicate_has_criterion}
  /// Returns `true` when a criterion is attached.
  ///
  /// ### Returns
  /// `true` for any predicate that is not one of the logical extremes.
  /// {@endtemplate}
  bool hasCriterion() => _criterion != null;

  /// {@template jetleaf_query_specification_predicate_is_match_all}
  /// Returns `true` when this predicate matches every row.
  ///
  /// ### Returns
  /// `true` when there is no criterion and [_matchesNothing] is `false`.
  /// {@endtemplate}
  bool isMatchAll() => _criterion == null && !_matchesNothing;

  /// {@template jetleaf_query_specification_predicate_is_match_none}
  /// Returns `true` when this predicate matches no row.
  ///
  /// ### Returns
  /// The flag supplied at construction, or set by [negate].
  /// {@endtemplate}
  bool isMatchNone() => _matchesNothing;

  /// {@template jetleaf_query_specification_predicate_and}
  /// Returns the conjunction of this predicate and [other].
  ///
  /// The criteria are joined with `AND` and the values concatenated, this
  /// side's first. The logical identities hold: match-all AND `x` is `x`,
  /// match-none AND anything is match-none.
  ///
  /// ### Parameters
  /// - [other]: the predicate that must also hold.
  ///
  /// ### Returns
  /// A new predicate; both operands are unchanged.
  /// {@endtemplate}
  SpecificationPredicate and(SpecificationPredicate other) {
    if (isMatchNone() || other.isMatchNone()) {
      return SpecificationPredicate.matchNone();
    }
    if (isMatchAll()) return other;
    if (other.isMatchAll()) return this;

    return SpecificationPredicate(
      criterion: CompositeCriterion.and([_criterion!, other._criterion!]),
      values: [..._values, ...other._values],
    );
  }

  /// {@template jetleaf_query_specification_predicate_or}
  /// Returns the disjunction of this predicate and [other].
  ///
  /// The criteria are joined with `OR` and the values concatenated, this
  /// side's first. An unrestricted side is neutral: it contributes no
  /// restriction, so the other side is
  /// returned. A match-none side is also neutral, while two match-none
  /// predicates stay match-none.
  ///
  /// ### Parameters
  /// - [other]: the predicate that may hold instead.
  ///
  /// ### Returns
  /// A new predicate; both operands are unchanged.
  /// {@endtemplate}
  SpecificationPredicate or(SpecificationPredicate other) {
    if (isMatchNone()) return other;
    if (other.isMatchNone()) return this;
    if (isMatchAll()) return other;
    if (other.isMatchAll()) return this;

    return SpecificationPredicate(
      criterion: CompositeCriterion.or([_criterion!, other._criterion!]),
      values: [..._values, ...other._values],
    );
  }

  /// {@template jetleaf_query_specification_predicate_negate}
  /// Returns the negation of this predicate.
  ///
  /// Leaf operators are inverted and composite connectives swapped, so the
  /// resulting tree is the exact logical complement while remaining inside the
  /// sealed [Criterion] hierarchy. Bind values keep their original order,
  /// except for the wildcard an inverted prefix/suffix match needs.
  ///
  /// ### Returns
  /// A new predicate.
  ///
  /// ### Throws
  /// [IllegalStateException] when the values do not line up with the
  /// criterion's parts, which means the predicate was built by hand with
  /// inconsistent inputs; [UnsupportedOperationException] when a leaf operator
  /// has no logical complement in the criterion model.
  /// {@endtemplate}
  SpecificationPredicate negate() {
    if (isMatchAll()) return SpecificationPredicate.matchNone();
    if (isMatchNone()) return SpecificationPredicate.matchAll();

    final criterion = _criterion!;
    if (criterion is CompositeCriterion && criterion.getChildren().isEmpty) {
      // An empty OR is false (so its negation is true) and an empty AND is
      // true (so its negation is false).
      return criterion.isOr()
          ? SpecificationPredicate.matchAll()
          : SpecificationPredicate.matchNone();
    }

    final cursor = _ValueCursor(_values);
    final negated = _negateNode(criterion, cursor);
    if (!cursor.isExhausted) {
      throw IllegalStateException(
        'Cannot negate predicate: ${cursor.remaining} bind value(s) were not '
        'consumed by the criterion',
      );
    }

    return SpecificationPredicate(criterion: negated, values: cursor.consumed);
  }

  /// {@template jetleaf_query_specification_predicate_to_query_criteria}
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
  /// Criteria carrying [getCriterion] and [getValues]. For [isMatchNone] it
  /// carries an `IS NULL AND IS NOT NULL` predicate on the entity's identifier,
  /// which every dialect renders as false.
  ///
  /// ### Throws
  /// [IllegalStateException] when [isMatchNone] is true and the entity maps no
  /// column.
  /// {@endtemplate}
  QueryCriteria toQueryCriteria(
    EntityMetadata<dynamic> metadata, {
    QueryType type = QueryType.select,
    Sort? sort,
    int? limit,
    int? offset,
    bool distinct = false,
    Map<String, Object?> namedValues = const {},
  }) {
    if (isMatchNone()) {
      final column = metadata.getIdColumn() ?? metadata.getColumns().firstOrNull;
      if (column == null) {
        throw IllegalStateException(
          'A SpecificationPredicate that matches nothing cannot be rendered for '
          '${metadata.getSimpleName()}: it maps no column to build a FALSE leaf',
        );
      }

      return QueryCriteria(
        metadata: metadata,
        type: type,
        predicate: CompositeCriterion.and([
          PartCriterion(Part(property: column.getProperty(), operator_: PartOperator.isNull)),
          PartCriterion(Part(property: column.getProperty(), operator_: PartOperator.isNotNull)),
        ]),
        values: const [],
        sort: sort,
        limit: limit,
        offset: offset,
        distinct: distinct,
        namedValues: namedValues,
      );
    }

    return QueryCriteria(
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
  }

  @override
  List<Object?> equalizedProperties() => [_criterion, _values, _matchesNothing];

  /// {@template jetleaf_query_specification_predicate_negate_node}
  /// Negates one criterion node, consuming its values from [cursor].
  ///
  /// A leaf is delegated to [_negatePart]; a composite is negated child by
  /// child and its connective is swapped (`AND` becomes `OR` and back), which
  /// applies De Morgan's laws. A single negated child is unwrapped.
  ///
  /// ### Parameters
  /// - [criterion]: the node to negate.
  /// - [cursor]: the value cursor the leaves consume from.
  ///
  /// ### Returns
  /// The negated criterion.
  ///
  /// ### Throws
  /// [IllegalStateException] for an empty nested composite, which has no
  /// portable negated criterion.
  /// {@endtemplate}
  static Criterion _negateNode(Criterion criterion, _ValueCursor cursor) {
    switch (criterion) {
      case PartCriterion():
        return _negatePart(criterion.getPart(), cursor);
      case CompositeCriterion():
        final children = criterion.getChildren();
        if (children.isEmpty) {
          throw IllegalStateException(
            'Cannot negate an empty nested CompositeCriterion: the always-false '
            'branch has no portable criterion representation',
          );
        }
        final negated = [
          for (final child in children) _negateNode(child, cursor),
        ];
        if (negated.length == 1) return negated.single;
        return criterion.isOr()
            ? CompositeCriterion.and(negated)
            : CompositeCriterion.or(negated);
    }
  }

  /// {@template jetleaf_query_specification_predicate_negate_part}
  /// Negates one leaf part, consuming its parameters from [cursor].
  ///
  /// Each operator is mapped to its logical complement (`Equals` to
  /// `NotEquals`, `GreaterThan` to `LessThanEqual`, `IsNull` to `IsNotNull`,
  /// and so on). `Between` expands to the equivalent `OR` of a less-than and a
  /// greater-than node, keeping the two bounds in order. Prefix and suffix
  /// matches rewrite their value with the wildcard the inverted `NotLike`
  /// needs.
  ///
  /// ### Parameters
  /// - [part]: the leaf to negate.
  /// - [cursor]: the value cursor the operator consumes from.
  ///
  /// ### Returns
  /// The negated criterion, possibly a composite for `Between`.
  ///
  /// ### Throws
  /// [UnsupportedOperationException] for operators with no inverse in the
  /// criterion model, such as `Matches`, `Near` and `Within`.
  /// {@endtemplate}
  static Criterion _negatePart(Part part, _ValueCursor cursor) {
    final property = part.getProperty();
    final ignoreCase = part.isIgnoreCase();

    Part negated(PartOperator operator) =>
        Part(property: property, operator: operator, ignoreCase: ignoreCase);

    switch (part.getOperator()) {
      case PartOperator.equals:
        cursor.take();
        return PartCriterion(negated(PartOperator.notEquals));
      case PartOperator.notEquals:
        cursor.take();
        return PartCriterion(negated(PartOperator.equals));
      case PartOperator.like:
        cursor.take();
        return PartCriterion(negated(PartOperator.notLike));
      case PartOperator.notLike:
        cursor.take();
        return PartCriterion(negated(PartOperator.like));
      case PartOperator.startingWith:
        final value = cursor.take();
        if (value is String) cursor.replaceLast('$value%');
        return PartCriterion(negated(PartOperator.notLike));
      case PartOperator.endingWith:
        final value = cursor.take();
        if (value is String) cursor.replaceLast('%$value');
        return PartCriterion(negated(PartOperator.notLike));
      case PartOperator.containing:
        cursor.take();
        return PartCriterion(negated(PartOperator.notContaining));
      case PartOperator.notContaining:
        cursor.take();
        return PartCriterion(negated(PartOperator.containing));
      case PartOperator.greaterThan:
        cursor.take();
        return PartCriterion(negated(PartOperator.lessThanEqual));
      case PartOperator.greaterThanEqual:
        cursor.take();
        return PartCriterion(negated(PartOperator.lessThan));
      case PartOperator.lessThan:
        cursor.take();
        return PartCriterion(negated(PartOperator.greaterThanEqual));
      case PartOperator.lessThanEqual:
        cursor.take();
        return PartCriterion(negated(PartOperator.greaterThan));
      case PartOperator.before:
        cursor.take();
        return PartCriterion(negated(PartOperator.greaterThanEqual));
      case PartOperator.after:
        cursor.take();
        return PartCriterion(negated(PartOperator.lessThanEqual));
      case PartOperator.between:
        // NOT BETWEEN lower AND upper == value < lower OR value > upper.
        // Consuming both bounds here keeps their binding order intact.
        cursor.take();
        cursor.take();
        return CompositeCriterion.or([
          PartCriterion(negated(PartOperator.lessThan)),
          PartCriterion(negated(PartOperator.greaterThan)),
        ]);
      case PartOperator.in_:
        cursor.take();
        return PartCriterion(negated(PartOperator.notIn));
      case PartOperator.notIn:
        cursor.take();
        return PartCriterion(negated(PartOperator.in_));
      case PartOperator.isTrue:
        return PartCriterion(negated(PartOperator.isFalse));
      case PartOperator.isFalse:
        return PartCriterion(negated(PartOperator.isTrue));
      case PartOperator.isNull:
        return PartCriterion(negated(PartOperator.isNotNull));
      case PartOperator.isNotNull:
        return PartCriterion(negated(PartOperator.isNull));
      case PartOperator.isEmpty:
        return PartCriterion(negated(PartOperator.isNotEmpty));
      case PartOperator.isNotEmpty:
        return PartCriterion(negated(PartOperator.isEmpty));
      case PartOperator.exists:
        return PartCriterion(negated(PartOperator.notExists));
      case PartOperator.notExists:
        return PartCriterion(negated(PartOperator.exists));
      default:
        // Operators such as Matches, Near and Within have no inverse in the
        // criterion model; silently substituting a different operator would
        // change the meaning of the query.
        throw UnsupportedOperationException(
          'Cannot negate operator '
          '${part.getOperator().getOperatorName()} on "$property"',
        );
    }
  }
}

/// {@template jetleaf_query_value_cursor}
/// A cursor over a flat value list that records what a recursive walk consumed.
///
/// Negation rebuilds the criterion tree while values must stay in binding
/// order, so each leaf takes as many entries as its operator consumes and the
/// walk verifies afterwards that nothing was left over. [replaceLast] lets a
/// negation rewrite a value in place, for example to add the `%` wildcard an
/// inverted prefix match needs.
///
/// It is a private helper of [SpecificationPredicate] and is never exposed to
/// callers.
/// {@endtemplate}
final class _ValueCursor {
  /// {@template jetleaf_query_value_cursor_source_field}
  /// The values being consumed.
  ///
  /// They are read in order and never mutated; rewritten values go to
  /// [_consumed] instead.
  /// {@endtemplate}
  final List<Object?> _source;

  /// {@template jetleaf_query_value_cursor_consumed_field}
  /// Values consumed so far, in order, possibly rewritten.
  ///
  /// It becomes the value list of the negated predicate.
  /// {@endtemplate}
  final List<Object?> _consumed = [];

  /// {@template jetleaf_query_value_cursor_index_field}
  /// Position of the next value to consume.
  ///
  /// It advances on every [take] and is compared with the source length by
  /// [isExhausted] and [remaining].
  /// {@endtemplate}
  int _index = 0;

  /// {@template jetleaf_query_value_cursor_constructor}
  /// Creates a cursor over [source].
  ///
  /// ### Parameters
  /// - [source]: the bind values of the predicate being negated, in binding
  ///   order.
  /// {@endtemplate}
  _ValueCursor(this._source);

  /// {@template jetleaf_query_value_cursor_take}
  /// Consumes and records the next value.
  ///
  /// The value is appended to [_consumed] so the negated predicate can reuse
  /// it, and the cursor advances.
  ///
  /// ### Returns
  /// The next value.
  ///
  /// ### Throws
  /// [IllegalStateException] when the source is exhausted, which means the
  /// criterion expects more values than were supplied.
  /// {@endtemplate}
  Object? take() {
    if (_index >= _source.length) {
      throw IllegalStateException(
        'Cannot negate predicate: the criterion expects more bind values than '
        'were supplied',
      );
    }
    final value = _source[_index++];
    _consumed.add(value);
    return value;
  }

  /// {@template jetleaf_query_value_cursor_replace_last}
  /// Replaces the most recently consumed value.
  ///
  /// Used when the negated operator needs a different value than the original,
  /// such as adding a `%` wildcard to an inverted prefix match.
  ///
  /// ### Parameters
  /// - [value]: the rewritten value.
  ///
  /// ### Throws
  /// [IllegalStateException] when nothing has been consumed yet.
  /// {@endtemplate}
  void replaceLast(Object? value) {
    if (_consumed.isEmpty) {
      throw IllegalStateException('No value has been consumed yet');
    }
    _consumed[_consumed.length - 1] = value;
  }

  /// {@template jetleaf_query_value_cursor_is_exhausted}
  /// Whether every source value has been consumed.
  ///
  /// After a negation walk it must be `true`, otherwise the predicate carried
  /// more values than its criterion consumes.
  /// {@endtemplate}
  bool get isExhausted => _index >= _source.length;

  /// {@template jetleaf_query_value_cursor_remaining}
  /// How many source values are still unconsumed.
  ///
  /// It is reported in the error raised when a negation leaves values behind.
  /// {@endtemplate}
  int get remaining => _source.length - _index;

  /// {@template jetleaf_query_value_cursor_consumed}
  /// The consumed values as an unmodifiable list.
  ///
  /// It is the value list of the negated predicate, preserving binding order.
  /// {@endtemplate}
  List<Object?> get consumed => List.unmodifiable(_consumed);
}