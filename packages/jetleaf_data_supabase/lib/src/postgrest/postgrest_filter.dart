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

/// {@template jetleaf_postgrest_filter}
/// One PostgREST filter on a column, in structured form.
///
/// It pairs a column with a PostgREST operator (`eq`, `gt`, `in`, `is`,
/// `not.in`, …) and the operand, so the same value can be turned into a query
/// parameter for inspection or applied to a `postgrest` builder without
/// parsing the encoded string back.
///
/// ### Contract and invariants
/// - [operator] is the canonical PostgREST operator, optionally prefixed with
///   `not.`.
/// - [toQueryValue] renders the `operator.value` half of `column=operator.value`;
///   list operands are wrapped in parentheses for `in` and braces otherwise.
/// - Instances compare by value.
///
/// ### Example
/// ```dart
/// const filter = PostgrestFilter('age', 'gte', 18);
/// print(filter.toQueryValue()); // gte.18
/// ```
///
/// ### See Also
/// - [PostgrestFilterEncoder]
/// {@endtemplate}
final class PostgrestFilter with EqualsAndHashCode {
  /// {@template jetleaf_postgrest_filter_column}
  /// Column (JSON key, in PostgREST terms) the filter applies to.
  /// {@endtemplate}
  final String column;

  /// {@template jetleaf_postgrest_filter_operator}
  /// Canonical PostgREST operator, such as `eq`, `gte`, `in` or `not.in`.
  /// {@endtemplate}
  final String operator;

  /// {@template jetleaf_postgrest_filter_value}
  /// Operand compared against [column].
  ///
  /// It is a scalar for comparison operators, a list for `in`/`not.in`, and
  /// `null` for `is.null`.
  /// {@endtemplate}
  final Object? value;

  /// {@template jetleaf_postgrest_filter_constructor}
  /// Creates a filter.
  ///
  /// ### Parameters
  /// - [column]: the target column; must not be blank.
  /// - [operator]: the PostgREST operator.
  /// - [value]: the operand.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [column] is blank or [operator] is empty.
  /// {@endtemplate}
  PostgrestFilter(this.column, this.operator, this.value) {
    if (column.trim().isEmpty) {
      throw IllegalArgumentException('A PostgREST filter needs a column name');
    }
    if (operator.trim().isEmpty) {
      throw IllegalArgumentException('A PostgREST filter on "$column" needs an operator');
    }
  }

  /// {@template jetleaf_postgrest_filter_is_negated}
  /// Reports whether the operator is a `not.` variant.
  ///
  /// ### Returns
  /// `true` when [operator] starts with `not.`.
  /// {@endtemplate}
  bool isNegated() => operator.startsWith('not.');

  /// {@template jetleaf_postgrest_filter_get_base_operator}
  /// Returns the operator without its `not.` prefix.
  ///
  /// `not.in` becomes `in`; every other operator is returned unchanged.
  ///
  /// ### Returns
  /// The operator the underlying PostgREST filter applies.
  /// {@endtemplate}
  String getBaseOperator() => isNegated() ? operator.substring(4) : operator;

  /// {@template jetleaf_postgrest_filter_to_query_value}
  /// Renders the value half of the query parameter.
  ///
  /// ### Behavior
  /// - `eq` with `null` renders as `is.null` and `neq` with `null` as
  ///   `not.is.null`, because PostgREST spells null comparison that way.
  /// - `in` and `not.in` render lists as `(a,b)`; other operators render
  ///   lists as `{a,b}`.
  /// - Items containing reserved characters (comma, parenthesis, quote or
  ///   whitespace) are double-quoted and escaped.
  ///
  /// ### Returns
  /// A string such as `eq.42`, `in.(a,b)` or `is.null`.
  /// {@endtemplate}
  String toQueryValue() {
    if (value == null && operator == 'eq') return 'is.null';
    if (value == null && operator == 'neq') return 'not.is.null';

    final operand = value;
    if (operand is Iterable && operand is! String) {
      final items = operand.map((item) => _encodeListItem(item)).join(',');
      return getBaseOperator() == 'in'
          ? '$operator.($items)'
          : '$operator.{$items}';
    }

    return '$operator.${_encodeScalar(value)}';
  }

  /// {@template jetleaf_postgrest_filter_to_query_parameter}
  /// Returns the `column=operator.value` pair as a map entry.
  ///
  /// ### Returns
  /// An entry whose key is [column] and whose value is [toQueryValue].
  /// {@endtemplate}
  MapEntry<String, String> toQueryParameter() => MapEntry(column, toQueryValue());

  @override
  List<Object?> equalizedProperties() => [column, operator, value];

  /// Renders a scalar, quoting it when it contains a PostgREST separator.
  String _encodeScalar(Object? value) {
    if (value == null) return 'null';
    final text = value.toString();
    if (text.isEmpty || _needsQuoting(text)) return '"${_escape(text)}"';
    return text;
  }

  /// Renders one list item, always quoting when it could split the list.
  String _encodeListItem(Object? value) {
    if (value == null) return 'null';
    final text = value.toString();
    if (text.isEmpty || _needsQuoting(text)) return '"${_escape(text)}"';
    return text;
  }

  /// Whether [text] contains a character PostgREST treats as a separator.
  bool _needsQuoting(String text) => RegExp(r'[,"()\s]').hasMatch(text);

  /// Escapes backslashes and double quotes for a quoted PostgREST value.
  String _escape(String text) =>
      text.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
}
