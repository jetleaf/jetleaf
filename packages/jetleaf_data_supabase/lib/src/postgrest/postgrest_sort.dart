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

/// {@template jetleaf_postgrest_sort}
/// One PostgREST `order` clause.
///
/// PostgREST accepts an ordered, comma-separated list of
/// `column.direction.nullplacement` values. This value object models one entry
/// so callers can inspect or assert an ordering without splitting strings.
///
/// ### Contract and invariants
/// - [ascending] maps to `asc` or `desc`.
/// - [nullsFirst] maps to `nullsfirst` or `nullslast`.
/// - Instances compare by value.
///
/// ### Example
/// ```dart
/// const sort = PostgrestSort('created_at', ascending: false, nullsFirst: true);
/// print(sort.toQueryValue()); // created_at.desc.nullsfirst
/// ```
///
/// ### See Also
/// - [PostgrestFilterEncoder]
/// {@endtemplate}
final class PostgrestSort with EqualsAndHashCode {
  /// {@template jetleaf_postgrest_sort_column}
  /// Column to order by.
  /// {@endtemplate}
  final String column;

  /// {@template jetleaf_postgrest_sort_ascending}
  /// Whether the order is ascending (`asc`) rather than descending (`desc`).
  /// {@endtemplate}
  final bool ascending;

  /// {@template jetleaf_postgrest_sort_nulls_first}
  /// Whether SQL `NULL`s sort first rather than last.
  /// {@endtemplate}
  final bool nullsFirst;

  /// {@template jetleaf_postgrest_sort_constructor}
  /// Creates an order clause.
  ///
  /// ### Parameters
  /// - [column]: the column to order by; must not be blank.
  /// - [ascending]: `true` for `asc`, `false` for `desc`. Defaults to `true`.
  /// - [nullsFirst]: `true` for `nullsfirst`. Defaults to `false`.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when [column] is blank.
  /// {@endtemplate}
  PostgrestSort(this.column, {this.ascending = true, this.nullsFirst = false}) {
    if (column.trim().isEmpty) {
      throw IllegalArgumentException('A PostgREST sort needs a column name');
    }
  }

  /// {@template jetleaf_postgrest_sort_to_query_value}
  /// Renders the `column.direction.nullplacement` value.
  ///
  /// ### Returns
  /// A value ready to append to the `order` query parameter.
  /// {@endtemplate}
  String toQueryValue() =>
      '$column.${ascending ? 'asc' : 'desc'}.${nullsFirst ? 'nullsfirst' : 'nullslast'}';

  @override
  List<Object?> equalizedProperties() => [column, ascending, nullsFirst];
}
