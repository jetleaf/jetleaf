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

/// {@template jetleaf_part_operator}
/// Comparison and matching operators recognized by the derived-query grammar.
///
/// Each operator has one or more method-name keyword suffixes, a parameter
/// count and a diagnostic name. Suffix matching runs longest-first, so
/// `NotContaining` wins over `Containing`, and `IsNotNull` over `IsNot` and
/// `Is`.
///
/// ### Operator families
/// | Family | Operators |
/// | --- | --- |
/// | Equality | [equals], [notEquals] |
/// | Pattern | [like], [notLike], [startingWith], [endingWith], [containing], [notContaining], [matches] |
/// | Comparison | [greaterThan], [greaterThanEqual], [lessThan], [lessThanEqual], [before], [after] |
/// | Range and sets | [between], [in_], [notIn] |
/// | Literals and null | [isTrue], [isFalse], [isNull], [isNotNull] |
/// | Emptiness | [isEmpty], [isNotEmpty] |
/// | Existence | [exists], [notExists] |
/// | Geo | [near], [within] |
///
/// ### Renderability
/// Not every operator can be rendered by every dialect. Emptiness, existence
/// and geo operators need constructs (subqueries, stored-procedure-like
/// predicates, spatial functions) that this framework does not generate yet,
/// so the SQL renderer rejects them with a `QueryDerivationException` rather
/// than emitting a wrong or silently ignored condition. See each value's
/// documentation for the exact behavior.
///
/// ### See Also
/// - [Part]
/// - [byDescendingKeywordLength]
/// {@endtemplate}
enum PartOperator {
  /// {@template jetleaf_query_part_operator_equals}
  /// Equality comparison (`=` / `{ field: value }`).
  ///
  /// Keywords: `Equals` and `Is`. It is also the default when a segment names
  /// no operator. Takes one argument.
  ///
  /// Renders as `=` in SQL and `{ field: value }` in document filters.
  /// {@endtemplate}
  equals(['Equals', 'Is'], 1, 'equals'),

  /// {@template jetleaf_query_part_operator_not_equals}
  /// Negated equality (`<>` / `$ne`).
  ///
  /// Keywords: `IsNot` and `Not`. Takes one argument.
  ///
  /// Renders as `<>` in SQL and `$ne` in document filters.
  /// {@endtemplate}
  notEquals(['IsNot', 'Not'], 1, 'notEquals'),

  /// {@template jetleaf_query_part_operator_like}
  /// Pattern match (`LIKE` / `$regex`).
  ///
  /// Unlike the prefix/suffix/substring operators, it does not add `%`
  /// wildcards: write them in the value yourself. Takes one argument.
  ///
  /// Renders as `LIKE` in SQL and a regex in document filters.
  /// {@endtemplate}
  like(['Like'], 1, 'like'),

  /// {@template jetleaf_query_part_operator_not_like}
  /// Negated pattern match (`NOT LIKE` / `$not: $regex`).
  ///
  /// Takes one argument and adds no wildcards.
  ///
  /// Renders as `NOT LIKE`.
  /// {@endtemplate}
  notLike(['NotLike'], 1, 'notLike'),

  /// {@template jetleaf_query_part_operator_starting_with}
  /// Prefix match (`LIKE 'value%'`).
  ///
  /// The binder appends `%` to string values. Takes one argument.
  ///
  /// Renders as `LIKE 'value%'`.
  /// {@endtemplate}
  startingWith(['StartingWith'], 1, 'startingWith'),

  /// {@template jetleaf_query_part_operator_ending_with}
  /// Suffix match (`LIKE '%value'`).
  ///
  /// The binder prepends `%` to string values. Takes one argument.
  ///
  /// Renders as `LIKE '%value'`.
  /// {@endtemplate}
  endingWith(['EndingWith'], 1, 'endingWith'),

  /// {@template jetleaf_query_part_operator_containing}
  /// Substring match (`LIKE '%value%'`).
  ///
  /// The binder wraps string values with `%`. Takes one argument.
  ///
  /// Renders as `LIKE '%value%'`.
  /// {@endtemplate}
  containing(['Containing'], 1, 'containing'),

  /// {@template jetleaf_query_part_operator_not_containing}
  /// Negated substring match (`NOT LIKE '%value%'`).
  ///
  /// The binder wraps string values with `%`. Takes one argument.
  ///
  /// Renders as `NOT LIKE '%value%'`.
  /// {@endtemplate}
  notContaining(['NotContaining'], 1, 'notContaining'),

  /// {@template jetleaf_query_part_operator_greater_than}
  /// Strict greater-than comparison (`>` / `$gt`).
  ///
  /// Takes one argument.
  ///
  /// Renders as `>` in SQL and `$gt` in document filters.
  /// {@endtemplate}
  greaterThan(['GreaterThan'], 1, 'greaterThan'),

  /// {@template jetleaf_query_part_operator_greater_than_equal}
  /// Greater-than-or-equal comparison (`>=` / `$gte`).
  ///
  /// Takes one argument.
  ///
  /// Renders as `>=` in SQL and `$gte` in document filters.
  /// {@endtemplate}
  greaterThanEqual(['GreaterThanEqual'], 1, 'greaterThanEqual'),

  /// {@template jetleaf_query_part_operator_less_than}
  /// Strict less-than comparison (`<` / `$lt`).
  ///
  /// Takes one argument.
  ///
  /// Renders as `<` in SQL and `$lt` in document filters.
  /// {@endtemplate}
  lessThan(['LessThan'], 1, 'lessThan'),

  /// {@template jetleaf_query_part_operator_less_than_equal}
  /// Less-than-or-equal comparison (`<=` / `$lte`).
  ///
  /// Takes one argument.
  ///
  /// Renders as `<=` in SQL and `$lte` in document filters.
  /// {@endtemplate}
  lessThanEqual(['LessThanEqual'], 1, 'lessThanEqual'),

  /// {@template jetleaf_query_part_operator_before}
  /// Temporal before comparison (`<` / `$lt`).
  ///
  /// Renders like [lessThan] but reads better for dates. Takes one argument.
  ///
  /// Renders as `<` in SQL and `$lt` in document filters.
  /// {@endtemplate}
  before(['Before'], 1, 'before'),

  /// {@template jetleaf_query_part_operator_after}
  /// Temporal after comparison (`>` / `$gt`).
  ///
  /// Renders like [greaterThan] but reads better for dates. Takes one
  /// argument.
  ///
  /// Renders as `>` in SQL and `$gt` in document filters.
  /// {@endtemplate}
  after(['After'], 1, 'after'),

  /// {@template jetleaf_query_part_operator_between}
  /// Inclusive range comparison (`BETWEEN ? AND ?` / `$gte` + `$lte`).
  ///
  /// Takes **two** arguments: the lower and upper bounds.
  ///
  /// Renders as `BETWEEN ? AND ?` in SQL and `$gte` + `$lte` in document
  /// filters.
  /// {@endtemplate}
  between(['Between'], 2, 'between'),

  /// {@template jetleaf_query_part_operator_in}
  /// Set membership (`IN (...)` / `$in`).
  ///
  /// The single argument must be iterable. Takes one argument.
  ///
  /// Renders as `IN (...)` in SQL and `$in` in document filters.
  /// {@endtemplate}
  in_(['In'], 1, 'in'),

  /// {@template jetleaf_query_part_operator_not_in}
  /// Negated set membership (`NOT IN (...)` / `$nin`).
  ///
  /// The single argument must be iterable. Takes one argument.
  ///
  /// Renders as `NOT IN (...)` in SQL and `$nin` in document filters.
  /// {@endtemplate}
  notIn(['NotIn'], 1, 'notIn'),

  /// {@template jetleaf_query_part_operator_is_true}
  /// Boolean true literal (`= TRUE` / `true`).
  ///
  /// Takes no arguments: the property itself is tested.
  ///
  /// Renders as `= TRUE` in SQL and `true` in document filters.
  /// {@endtemplate}
  isTrue(['True'], 0, 'isTrue'),

  /// {@template jetleaf_query_part_operator_is_false}
  /// Boolean false literal (`= FALSE` / `false`).
  ///
  /// Takes no arguments.
  ///
  /// Renders as `= FALSE` in SQL and `false` in document filters.
  /// {@endtemplate}
  isFalse(['False'], 0, 'isFalse'),

  /// {@template jetleaf_query_part_operator_is_null}
  /// Null check (`IS NULL` / `null`).
  ///
  /// Takes no arguments.
  ///
  /// Renders as `IS NULL` in SQL and `null` in document filters.
  /// {@endtemplate}
  isNull(['IsNull'], 0, 'isNull'),

  /// {@template jetleaf_query_part_operator_is_not_null}
  /// Non-null check (`IS NOT NULL` / `$ne: null`).
  ///
  /// Takes no arguments.
  ///
  /// Renders as `IS NOT NULL` in SQL and `$ne: null` in document filters.
  /// {@endtemplate}
  isNotNull(['IsNotNull'], 0, 'isNotNull'),

  /// {@template jetleaf_query_part_operator_is_empty}
  /// Collection emptiness test (`IsEmpty`).
  ///
  /// Takes no arguments: the property itself is tested. It is meaningful for
  /// collection-valued relationship paths such as `Orders`.
  ///
  /// ### SQL behavior
  /// The SQL renderer **rejects** it. Expressing "the collection is empty"
  /// correctly needs an `EXISTS`/`NOT EXISTS` subquery (or an outer join with
  /// an `IS NULL` guard); rendering `IS NULL` on the owning column would be
  /// wrong, and the framework does not generate predicate subqueries yet. A
  /// `QueryDerivationException` with an explanation is thrown instead of a
  /// wrong condition.
  ///
  /// Document stores that can express it natively may render it.
  /// {@endtemplate}
  isEmpty(['IsEmpty'], 0, 'isEmpty'),

  /// {@template jetleaf_query_part_operator_is_not_empty}
  /// Collection non-emptiness test (`IsNotEmpty`).
  ///
  /// The negation of [isEmpty], with the same argument count and the same
  /// SQL limitation: it is **rejected** by the SQL renderer because it needs
  /// an `EXISTS` subquery, not an `IS NOT NULL` check on a column.
  /// {@endtemplate}
  isNotEmpty(['IsNotEmpty'], 0, 'isNotEmpty'),

  /// {@template jetleaf_query_part_operator_matches}
  /// Regular-expression match (`Matches`).
  ///
  /// Takes one argument: the regular-expression source text.
  ///
  /// ### SQL behavior
  /// Rendered as `REGEXP` for engines that provide it (PostgreSQL and MySQL in
  /// this framework). SQLite has no built-in `REGEXP` operator - it only
  /// exists when an application registers a `regexp` function - so the SQLite
  /// dialect throws an [UnsupportedOperationException] instead of falling back
  /// to a `LIKE` pattern, which has different semantics.
  /// {@endtemplate}
  matches(['Matches'], 1, 'matches'),

  /// {@template jetleaf_query_part_operator_exists}
  /// Property existence test (`Exists`).
  ///
  /// Takes no arguments. It asks whether a relationship or embedded value is
  /// present, which requires a predicate subquery in SQL.
  ///
  /// ### SQL behavior
  /// **Rejected** by the SQL renderer with a `QueryDerivationException`:
  /// predicate subqueries are out of scope. Use an explicit query when you
  /// need it.
  /// {@endtemplate}
  exists(['Exists'], 0, 'exists'),

  /// {@template jetleaf_query_part_operator_not_exists}
  /// Negated property existence test (`NotExists`).
  ///
  /// The negation of [exists]; it also takes no arguments and is **rejected**
  /// by the SQL renderer for the same reason.
  /// {@endtemplate}
  notExists(['NotExists'], 0, 'notExists'),

  /// {@template jetleaf_query_part_operator_near}
  /// Geo proximity search (`Near`).
  ///
  /// Takes one argument, a point or geographic value.
  ///
  /// ### SQL behavior
  /// **Rejected** by the SQL renderer with a `QueryDerivationException`:
  /// spatial functions and distance predicates are out of scope. Use a native
  /// query with the engine's spatial extension when you need it.
  /// {@endtemplate}
  near(['Near'], 1, 'near'),

  /// {@template jetleaf_query_part_operator_within}
  /// Geo radius search (`Within`).
  ///
  /// Takes one argument, a circle or bounding shape.
  ///
  /// ### SQL behavior
  /// **Rejected** by the SQL renderer with a `QueryDerivationException`:
  /// spatial predicates are out of scope, like [near].
  /// {@endtemplate}
  within(['Within'], 1, 'within');

  /// {@template jetleaf_query_part_operator_keywords_field}
  /// Keyword suffixes accepted for this operator, canonical first.
  ///
  /// The list is shared by the enum value and must not be mutated.
  /// [getKeyword] returns its first entry; [getKeywords] returns the list.
  /// {@endtemplate}
  final List<String> _keywords;

  /// {@template jetleaf_query_part_operator_parameter_count_field}
  /// Number of method arguments the operator consumes.
  ///
  /// It is `2` for [between], `0` for literal and null tests, and `1`
  /// otherwise.
  /// {@endtemplate}
  final int _parameterCount;

  /// {@template jetleaf_query_part_operator_operator_name_field}
  /// Stable name used in diagnostics and logging.
  ///
  /// It is lowerCamelCase and independent of the method-name keywords, so it
  /// can be printed in diagnostics without worrying about synonyms.
  /// {@endtemplate}
  final String _operatorName;

  /// {@template jetleaf_query_part_operator_constructor}
  /// Creates an operator entry.
  ///
  /// ### Parameters
  /// - [keywords]: accepted suffixes, canonical first.
  /// - [parameterCount]: method arguments consumed.
  /// - [operatorName]: diagnostic name.
  /// {@endtemplate}
  const PartOperator(this._keywords, this._parameterCount, this._operatorName);

  /// {@template jetleaf_query_part_operator_get_keywords}
  /// Returns all accepted method-name keyword suffixes for this operator.
  ///
  /// A keyword suffix is the text a repository method name may end a predicate
  /// segment with - `GreaterThan`, `In`, `IsNotNull` - to select this operator.
  /// Several operators have synonyms: equality accepts both `Equals` and `Is`,
  /// negation accepts `IsNot` and `Not`. The list keeps the canonical keyword
  /// first and the synonyms after it.
  ///
  /// [PartTree] flattens all of these into [byDescendingKeywordLength] and
  /// matches the longest one first, so a method ending in `NotContaining` is
  /// read as [notContaining], not as [containing] preceded by `Not`.
  ///
  /// ### Returns
  /// The suffix list, canonical keyword first. The list is shared and must
  /// not be mutated.
  ///
  /// ### Example
  /// ```dart
  /// PartOperator.equals.getKeywords(); // ['Equals', 'Is']
  /// PartOperator.between.getKeywords(); // ['Between']
  /// ```
  /// {@endtemplate}
  List<String> getKeywords() => _keywords;

  /// {@template jetleaf_query_part_operator_get_keyword}
  /// Returns the canonical (first) method-name keyword suffix.
  ///
  /// This is the primary spelling of the operator, used when a keyword must be
  /// rendered or compared - for example in error messages or when describing a
  /// parsed part. It is always one of [getKeywords].
  ///
  /// ### Returns
  /// The suffix used when rendering or comparing the operator.
  ///
  /// ### Example
  /// ```dart
  /// PartOperator.notEquals.getKeyword(); // 'IsNot'
  /// ```
  /// {@endtemplate}
  String getKeyword() => _keywords.first;

  /// {@template jetleaf_query_part_operator_get_parameter_count}
  /// Returns the number of method arguments consumed by this operator.
  ///
  /// The binder uses this to know how many values a predicate part takes from
  /// the ordered argument list: one for most operators, two for [between]
  /// (lower and upper bound), and none for [isTrue], [isFalse], [isNull] and
  /// [isNotNull], which test the property itself.
  ///
  /// ### Returns
  /// `2` for [between], `0` for the literal and null tests, `1` otherwise.
  /// {@endtemplate}
  int getParameterCount() => _parameterCount;

  /// {@template jetleaf_query_part_operator_get_operator_name}
  /// Returns the symbolic name of this operator for diagnostics and logging.
  ///
  /// Unlike [getKeyword], this is not part of the method-name grammar: it is a
  /// stable lowerCamelCase identifier that error messages and logs can print
  /// without worrying about synonyms or SQL rendering.
  ///
  /// ### Returns
  /// A stable lowerCamelCase name such as `greaterThanEqual`.
  /// {@endtemplate}
  String getOperatorName() => _operatorName;

  /// {@template jetleaf_query_part_operator_is_like_family}
  /// Returns `true` if this operator belongs to the string pattern-matching
  /// family (`Like`, `NotLike`, `StartingWith`, `EndingWith`, `Containing`,
  /// `NotContaining`).
  ///
  /// The family matters in two places. The parser allows an `IgnoreCase`
  /// suffix only on these (plus equality and inequality), and the parameter
  /// binder adds `%` wildcards only for the prefix/suffix/substring members -
  /// [like] and [notLike] expect the caller to write wildcards themselves.
  ///
  /// ### Returns
  /// `true` for the six pattern operators. Only these (plus equality and
  /// inequality) accept an `IgnoreCase` suffix.
  /// {@endtemplate}
  bool isLikeFamily() =>
      this == like ||
      this == notLike ||
      this == startingWith ||
      this == endingWith ||
      this == containing ||
      this == notContaining;

  /// {@template jetleaf_query_part_operator_is_boolean_literal}
  /// Returns `true` if this operator tests a boolean literal (`True` or `False`).
  ///
  /// These operators carry the value in the operator itself - `findByActiveTrue`
  /// needs no argument - so the dialect renders them as `= TRUE` / `= FALSE`
  /// (or `true` / `false` documents) instead of a bound parameter.
  ///
  /// ### Returns
  /// `true` for [isTrue] and [isFalse]. Both consume no arguments.
  /// {@endtemplate}
  bool isBooleanLiteral() => this == isTrue || this == isFalse;

  /// {@template jetleaf_query_part_operator_is_null_test}
  /// Returns `true` if this operator tests for `NULL` (`IsNull` or `IsNotNull`).
  ///
  /// These are also argument-free: the dialect renders `IS NULL` /
  /// `IS NOT NULL` (or `null` / `$ne: null`). Unlike [isBooleanLiteral], they do
  /// not compare a value; they test presence.
  ///
  /// ### Returns
  /// `true` for [isNull] and [isNotNull]. Both consume no arguments.
  /// {@endtemplate}
  bool isNullTest() => this == isNull || this == isNotNull;

  /// {@template jetleaf_query_part_operator_is_emptiness_test}
  /// Returns `true` if this operator tests collection emptiness
  /// ([isEmpty] or [isNotEmpty]).
  ///
  /// Both consume no arguments. They are distinct from [isNullTest]: an empty
  /// collection is not a `NULL` column, so dialects must not lower them to
  /// `IS NULL` / `IS NOT NULL`.
  ///
  /// ### Returns
  /// `true` for [isEmpty] and [isNotEmpty].
  /// {@endtemplate}
  bool isEmptinessTest() => this == isEmpty || this == isNotEmpty;

  /// {@template jetleaf_query_part_operator_is_regex}
  /// Returns `true` if this operator is a regular-expression match
  /// ([matches]).
  ///
  /// ### Returns
  /// `true` for [matches] only.
  /// {@endtemplate}
  bool isRegex() => this == matches;

  /// {@template jetleaf_query_part_operator_is_existence_test}
  /// Returns `true` if this operator tests property existence ([exists] or
  /// [notExists]).
  ///
  /// ### Returns
  /// `true` for [exists] and [notExists]. Both consume no arguments.
  /// {@endtemplate}
  bool isExistenceTest() => this == exists || this == notExists;

  /// {@template jetleaf_query_part_operator_is_geo}
  /// Returns `true` if this operator is a geo predicate ([near] or [within]).
  ///
  /// ### Returns
  /// `true` for [near] and [within].
  /// {@endtemplate}
  bool isGeo() => this == near || this == within;

  /// {@template jetleaf_query_part_operator_by_descending_keyword_length}
  /// All `(keyword, operator)` pairs sorted by descending keyword length so
  /// the longest suffix matches first during method-name parsing.
  ///
  /// Sorting by length is what makes suffix matching unambiguous. `IsNotNull`
  /// must be tried before `IsNot` and `Is`, and `NotContaining` before
  /// `Containing`; otherwise `findByAgeIsNotNull` would parse as an inequality
  /// on a property named `AgeIsNull`.
  ///
  /// Built once by flattening every operator's keywords into records, sorting
  /// them, and making the list unmodifiable. [PartTree] scans it in order and
  /// stops at the first suffix match. Equal-length keywords keep no guaranteed
  /// order.
  ///
  /// Each entry is a record with:
  /// - `keyword`: the suffix text;
  /// - `operator`: the [PartOperator] it selects.
  /// {@endtemplate}
  static final List<({String keyword, PartOperator operator})>
      byDescendingKeywordLength =
      List<({String keyword, PartOperator operator})>.unmodifiable(
    [
      for (final operator in PartOperator.values)
        for (final keyword in operator.getKeywords())
          (keyword: keyword, operator: operator),
    ]..sort((a, b) => b.keyword.length.compareTo(a.keyword.length)),
  );
}

/// {@template jetleaf_part}
/// One atomic predicate clause of a derived repository query method name.
///
/// For example, `AgeGreaterThanEqual` becomes a part with property `age`,
/// operator [PartOperator.greaterThanEqual] and one parameter, while
/// `EmailIgnoreCase` becomes property `email`, operator
/// [PartOperator.equals] and `ignoreCase: true`.
///
/// A part couples:
/// - the resolved entity property path ([getProperty]), including nested
///   relationship paths such as `profile.bio`;
/// - the [PartOperator] ([getOperator]);
/// - whether comparisons ignore case ([isIgnoreCase]).
///
/// The parameter count ([getParameterCount]) tells the binder how many method
/// arguments the clause consumes.
///
/// ### See Also
/// - [PartOperator]
/// - [PartTree]
/// {@endtemplate}
final class Part with EqualsAndHashCode {
  /// {@template jetleaf_query_part_class}
  /// Reflective [Class] handle for [Part].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<Part>()` comparisons and type lookups work without mirrors.
  /// {@endtemplate}
  static final Class<Part> CLASS = Class<Part>(null, PackageNames.DATA);

  /// {@template jetleaf_query_part_property_field}
  /// The resolved dotted property path.
  ///
  /// It is built from entity metadata during parsing: a single property name,
  /// or relationship segments joined with dots.
  /// {@endtemplate}
  final String _property;

  /// {@template jetleaf_query_part_operator_field}
  /// The operator applied to the property.
  ///
  /// It defaults to [PartOperator.equals] and is never null. It defines the
  /// comparison semantics, the parameter count and how the dialect renders the
  /// clause.
  /// {@endtemplate}
  final PartOperator _operator;

  /// {@template jetleaf_query_part_ignore_case_field}
  /// Whether text comparison ignores case.
  ///
  /// The parser decides whether the flag is legal for the operator; this
  /// field only carries the decision.
  /// {@endtemplate}
  final bool _ignoreCase;

  /// {@template jetleaf_query_part_constructor}
  /// Creates a part.
  ///
  /// A part is normally produced by [PartTree] parsing a method name, but it is
  /// a plain value type and can be built directly when composing a predicate.
  ///
  /// ### Parameters
  /// - [property]: the resolved dotted property path.
  /// - [operator]: the comparison operator.
  /// - [operator_]: an alternative spelling of [operator]. Two names are
  ///   accepted for compatibility; [operator] wins when both are given.
  /// - [ignoreCase]: whether text comparison ignores case. Defaults to
  ///   `false`.
  ///
  /// When neither operator form is supplied, [PartOperator.equals] is used.
  ///
  /// ### Example
  /// ```dart
  /// const part = Part(property: 'email', operator: PartOperator.containing);
  /// ```
  ///
  /// {@macro jetleaf_part}
  /// {@endtemplate}
  const Part({
    required String property,
    PartOperator? operator,
    PartOperator? operator_,
    bool ignoreCase = false,
  })  : _property = property,
        _operator = operator ?? operator_ ?? PartOperator.equals,
        _ignoreCase = ignoreCase;

  /// {@template jetleaf_query_part_get_property}
  /// Returns the resolved dotted property path.
  ///
  /// [PartTree] resolves the raw text of a predicate segment against the
  /// entity metadata, following relationships when needed, so the result is
  /// already a valid navigation path. The dialect turns each segment into a
  /// column or document field, and the parameter binder uses it for implicit
  /// joins.
  ///
  /// ### Returns
  /// A single property (`email`) or a relationship path (`profile.bio`),
  /// already validated against the entity metadata.
  ///
  /// ### Example
  /// ```dart
  /// const part = Part(property: 'profile.bio');
  /// print(part.getProperty()); // profile.bio
  /// ```
  /// {@endtemplate}
  String getProperty() => _property;

  /// {@template jetleaf_query_part_get_operator}
  /// Returns the [PartOperator] applied to [getProperty].
  ///
  /// The operator is the comparison or matching semantics of the clause:
  /// equality, a range test, an `IN` set, a `LIKE` pattern, a null test, and so
  /// on. The dialect maps it to SQL or document syntax, and the binder uses its
  /// parameter count.
  ///
  /// ### Returns
  /// The operator, never `null` (it defaults to [PartOperator.equals]).
  /// {@endtemplate}
  PartOperator getOperator() => _operator;

  /// {@template jetleaf_query_part_is_ignore_case}
  /// Returns `true` if string comparisons for this part should ignore case.
  ///
  /// When set, the dialect renders a case-insensitive comparison (lowercasing
  /// both sides, or the engine's equivalent). The parser only allows the flag
  /// for the like-family operators and equality/inequality, so it is never set
  /// on a numeric or set operation.
  ///
  /// ### Returns
  /// The flag set at construction.
  /// {@endtemplate}
  bool isIgnoreCase() => _ignoreCase;

  /// {@template jetleaf_query_part_get_parameter_count}
  /// Returns the number of method arguments consumed by this part.
  ///
  /// It is the operator's count, used by [PartTree.getParameterCount] to sum
  /// the arity of a whole predicate and by [ParameterBinder] to consume the
  /// right number of ordered arguments.
  ///
  /// ### Returns
  /// The operator's parameter count: `2` for [PartOperator.between], `0` for
  /// literal and null tests, `1` otherwise.
  /// {@endtemplate}
  int getParameterCount() => _operator.getParameterCount();

  @override
  List<Object?> equalizedProperties() => [_property, _operator, _ignoreCase];

  @override
  String toString() => _ignoreCase
      ? '$_property ${_operator.getOperatorName()} (ignoreCase)'
      : '$_property ${_operator.getOperatorName()}';
}