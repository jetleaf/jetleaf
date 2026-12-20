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
/// | Pattern | [like], [notLike], [startingWith], [endingWith], [containing], [notContaining] |
/// | Comparison | [greaterThan], [greaterThanEqual], [lessThan], [lessThanEqual], [before], [after] |
/// | Range and sets | [between], [in_], [notIn] |
/// | Literals and null | [isTrue], [isFalse], [isNull], [isNotNull] |
///
/// ### See Also
/// - [Part]
/// - [byDescendingKeywordLength]
/// {@endtemplate}
enum PartOperator {
  /// Equality comparison (`=` / `{ field: value }`).
  ///
  /// Keywords: `Equals` and `Is`. It is also the default when a segment names
  /// no operator. Takes one argument.
  ///
  /// Renders as `=` in SQL and `{ field: value }` in document filters.
  equals(['Equals', 'Is'], 1, 'equals'),

  /// Negated equality (`<>` / `$ne`).
  ///
  /// Keywords: `IsNot` and `Not`. Takes one argument.
  ///
  /// Renders as `<>` in SQL and `$ne` in document filters.
  notEquals(['IsNot', 'Not'], 1, 'notEquals'),

  /// Pattern match (`LIKE` / `$regex`).
  ///
  /// Unlike the prefix/suffix/substring operators, it does not add `%`
  /// wildcards: write them in the value yourself. Takes one argument.
  ///
  /// Renders as `LIKE` in SQL and a regex in document filters.
  like(['Like'], 1, 'like'),

  /// Negated pattern match (`NOT LIKE` / `$not: $regex`).
  ///
  /// Takes one argument and adds no wildcards.
  ///
  /// Renders as `NOT LIKE`.
  notLike(['NotLike'], 1, 'notLike'),

  /// Prefix match (`LIKE 'value%'`).
  ///
  /// The binder appends `%` to string values. Takes one argument.
  ///
  /// Renders as `LIKE 'value%'`.
  startingWith(['StartingWith'], 1, 'startingWith'),

  /// Suffix match (`LIKE '%value'`).
  ///
  /// The binder prepends `%` to string values. Takes one argument.
  ///
  /// Renders as `LIKE '%value'`.
  endingWith(['EndingWith'], 1, 'endingWith'),

  /// Substring match (`LIKE '%value%'`).
  ///
  /// The binder wraps string values with `%`. Takes one argument.
  ///
  /// Renders as `LIKE '%value%'`.
  containing(['Containing'], 1, 'containing'),

  /// Negated substring match (`NOT LIKE '%value%'`).
  ///
  /// The binder wraps string values with `%`. Takes one argument.
  ///
  /// Renders as `NOT LIKE '%value%'`.
  notContaining(['NotContaining'], 1, 'notContaining'),

  /// Strict greater-than comparison (`>` / `$gt`).
  ///
  /// Takes one argument.
  ///
  /// Renders as `>` in SQL and `$gt` in document filters.
  greaterThan(['GreaterThan'], 1, 'greaterThan'),

  /// Greater-than-or-equal comparison (`>=` / `$gte`).
  ///
  /// Takes one argument.
  ///
  /// Renders as `>=` in SQL and `$gte` in document filters.
  greaterThanEqual(['GreaterThanEqual'], 1, 'greaterThanEqual'),

  /// Strict less-than comparison (`<` / `$lt`).
  ///
  /// Takes one argument.
  ///
  /// Renders as `<` in SQL and `$lt` in document filters.
  lessThan(['LessThan'], 1, 'lessThan'),

  /// Less-than-or-equal comparison (`<=` / `$lte`).
  ///
  /// Takes one argument.
  ///
  /// Renders as `<=` in SQL and `$lte` in document filters.
  lessThanEqual(['LessThanEqual'], 1, 'lessThanEqual'),

  /// Temporal before comparison (`<` / `$lt`).
  ///
  /// Renders like [lessThan] but reads better for dates. Takes one argument.
  ///
  /// Renders as `<` in SQL and `$lt` in document filters.
  before(['Before'], 1, 'before'),

  /// Temporal after comparison (`>` / `$gt`).
  ///
  /// Renders like [greaterThan] but reads better for dates. Takes one
  /// argument.
  ///
  /// Renders as `>` in SQL and `$gt` in document filters.
  after(['After'], 1, 'after'),

  /// Inclusive range comparison (`BETWEEN ? AND ?` / `$gte` + `$lte`).
  ///
  /// Takes **two** arguments: the lower and upper bounds.
  ///
  /// Renders as `BETWEEN ? AND ?` in SQL and `$gte` + `$lte` in document
  /// filters.
  between(['Between'], 2, 'between'),

  /// Set membership (`IN (...)` / `$in`).
  ///
  /// The single argument must be iterable. Takes one argument.
  ///
  /// Renders as `IN (...)` in SQL and `$in` in document filters.
  in_(['In'], 1, 'in'),

  /// Negated set membership (`NOT IN (...)` / `$nin`).
  ///
  /// The single argument must be iterable. Takes one argument.
  ///
  /// Renders as `NOT IN (...)` in SQL and `$nin` in document filters.
  notIn(['NotIn'], 1, 'notIn'),

  /// Boolean true literal (`= TRUE` / `true`).
  ///
  /// Takes no arguments: the property itself is tested.
  ///
  /// Renders as `= TRUE` in SQL and `true` in document filters.
  isTrue(['True'], 0, 'isTrue'),

  /// Boolean false literal (`= FALSE` / `false`).
  ///
  /// Takes no arguments.
  ///
  /// Renders as `= FALSE` in SQL and `false` in document filters.
  isFalse(['False'], 0, 'isFalse'),

  /// Null check (`IS NULL` / `null`).
  ///
  /// Takes no arguments.
  ///
  /// Renders as `IS NULL` in SQL and `null` in document filters.
  isNull(['IsNull'], 0, 'isNull'),

  /// Non-null check (`IS NOT NULL` / `$ne: null`).
  ///
  /// Takes no arguments.
  ///
  /// Renders as `IS NOT NULL` in SQL and `$ne: null` in document filters.
  isNotNull(['IsNotNull'], 0, 'isNotNull');

  /// Keyword suffixes accepted for this operator, canonical first.
  ///
  /// The list is shared by the enum value and must not be mutated.
  /// [getKeyword] returns its first entry; [getKeywords] returns the list.
  final List<String> _keywords;

  /// Number of method arguments the operator consumes.
  ///
  /// It is `2` for [between], `0` for literal and null tests, and `1`
  /// otherwise.
  final int _parameterCount;

  /// Stable name used in diagnostics and logging.
  ///
  /// It is lowerCamelCase and independent of the method-name keywords, so it
  /// can be printed in diagnostics without worrying about synonyms.
  final String _operatorName;

  /// Creates an operator entry.
  ///
  /// ### Parameters
  /// - [keywords]: accepted suffixes, canonical first.
  /// - [parameterCount]: method arguments consumed.
  /// - [operatorName]: diagnostic name.
  const PartOperator(this._keywords, this._parameterCount, this._operatorName);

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
  List<String> getKeywords() => _keywords;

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
  String getKeyword() => _keywords.first;

  /// Returns the number of method arguments consumed by this operator.
  ///
  /// The binder uses this to know how many values a predicate part takes from
  /// the ordered argument list: one for most operators, two for [between]
  /// (lower and upper bound), and none for [isTrue], [isFalse], [isNull] and
  /// [isNotNull], which test the property itself.
  ///
  /// ### Returns
  /// `2` for [between], `0` for the literal and null tests, `1` otherwise.
  int getParameterCount() => _parameterCount;

  /// Returns the symbolic name of this operator for diagnostics and logging.
  ///
  /// Unlike [getKeyword], this is not part of the method-name grammar: it is a
  /// stable lowerCamelCase identifier that error messages and logs can print
  /// without worrying about synonyms or SQL rendering.
  ///
  /// ### Returns
  /// A stable lowerCamelCase name such as `greaterThanEqual`.
  String getOperatorName() => _operatorName;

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
  bool isLikeFamily() =>
      this == like ||
      this == notLike ||
      this == startingWith ||
      this == endingWith ||
      this == containing ||
      this == notContaining;

  /// Returns `true` if this operator tests a boolean literal (`True` or `False`).
  ///
  /// These operators carry the value in the operator itself - `findByActiveTrue`
  /// needs no argument - so the dialect renders them as `= TRUE` / `= FALSE`
  /// (or `true` / `false` documents) instead of a bound parameter.
  ///
  /// ### Returns
  /// `true` for [isTrue] and [isFalse]. Both consume no arguments.
  bool isBooleanLiteral() => this == isTrue || this == isFalse;

  /// Returns `true` if this operator tests for `NULL` (`IsNull` or `IsNotNull`).
  ///
  /// These are also argument-free: the dialect renders `IS NULL` /
  /// `IS NOT NULL` (or `null` / `$ne: null`). Unlike [isBooleanLiteral], they do
  /// not compare a value; they test presence.
  ///
  /// ### Returns
  /// `true` for [isNull] and [isNotNull]. Both consume no arguments.
  bool isNullTest() => this == isNull || this == isNotNull;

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
  /// Reflective [Class] handle for [Part].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<Part>()` comparisons and type lookups work without mirrors.
  static final Class<Part> CLASS = Class<Part>(null, PackageNames.DATA);

  /// The resolved dotted property path.
  ///
  /// It is built from entity metadata during parsing: a single property name,
  /// or relationship segments joined with dots.
  final String _property;

  /// The operator applied to the property.
  ///
  /// It defaults to [PartOperator.equals] and is never null. It defines the
  /// comparison semantics, the parameter count and how the dialect renders the
  /// clause.
  final PartOperator _operator;

  /// Whether text comparison ignores case.
  ///
  /// The parser decides whether the flag is legal for the operator; this
  /// field only carries the decision.
  final bool _ignoreCase;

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
  const Part({
    required String property,
    PartOperator? operator,
    PartOperator? operator_,
    bool ignoreCase = false,
  })  : _property = property,
        _operator = operator ?? operator_ ?? PartOperator.equals,
        _ignoreCase = ignoreCase;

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
  String getProperty() => _property;

  /// Returns the [PartOperator] applied to [getProperty].
  ///
  /// The operator is the comparison or matching semantics of the clause:
  /// equality, a range test, an `IN` set, a `LIKE` pattern, a null test, and so
  /// on. The dialect maps it to SQL or document syntax, and the binder uses its
  /// parameter count.
  ///
  /// ### Returns
  /// The operator, never `null` (it defaults to [PartOperator.equals]).
  PartOperator getOperator() => _operator;

  /// Returns `true` if string comparisons for this part should ignore case.
  ///
  /// When set, the dialect renders a case-insensitive comparison (lowercasing
  /// both sides, or the engine's equivalent). The parser only allows the flag
  /// for the like-family operators and equality/inequality, so it is never set
  /// on a numeric or set operation.
  ///
  /// ### Returns
  /// The flag set at construction.
  bool isIgnoreCase() => _ignoreCase;

  /// Returns the number of method arguments consumed by this part.
  ///
  /// It is the operator's count, used by [PartTree.getParameterCount] to sum
  /// the arity of a whole predicate and by [ParameterBinder] to consume the
  /// right number of ordered arguments.
  ///
  /// ### Returns
  /// The operator's parameter count: `2` for [PartOperator.between], `0` for
  /// literal and null tests, `1` otherwise.
  int getParameterCount() => _operator.getParameterCount();

  @override
  List<Object?> equalizedProperties() => [_property, _operator, _ignoreCase];

  @override
  String toString() => _ignoreCase
      ? '$_property ${_operator.getOperatorName()} (ignoreCase)'
      : '$_property ${_operator.getOperatorName()}';
}