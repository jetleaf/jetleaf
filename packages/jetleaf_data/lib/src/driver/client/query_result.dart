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

/// {@template jetleaf_query_result}
/// Immutable container representing the materialized result of a database
/// query or mutation statement.
///
/// ### Features
/// - [getRows] — result rows represented as column-name to value maps.
/// - [getAffectedRows] — number of rows modified by an `INSERT`, `UPDATE`, or
///   `DELETE` statement.
/// - [getTotalRows] — optional total count reported by the driver.
/// - Convenience accessors: [isEmpty], [isNotEmpty], [getLength], [getFirst],
///   and [getSingle].
///
/// ### Contract and invariants
/// - Fields are final, but [getRows] returns the stored list, which is only
///   unmodifiable when the result was built through [QueryResult.fromRows].
/// - Equality and hash code are value-based over the rows, the affected count
///   and the total count, provided by [EqualsAndHashCode].
///
/// ### See Also
/// - `DatabaseClient`
/// - `RowMapper`
/// {@endtemplate}
final class QueryResult with EqualsAndHashCode {
  /// {@template jetleaf_query_result_class}
  /// Reflective [Class] handle for [QueryResult].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the type to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<QueryResult> CLASS = Class<QueryResult>(null, PackageNames.DATA);

  /// {@template jetleaf_query_result_empty}
  /// Shared empty result: no rows, zero affected rows and no total.
  ///
  /// Reused instead of allocating a new instance when a statement returns
  /// nothing; because instances are immutable it is safe to share. Prefer it
  /// to `QueryResult()` when signalling "nothing" explicitly.
  /// {@endtemplate}
  static const QueryResult empty = QueryResult();

  /// {@template jetleaf_query_result_rows}
  /// The materialized result rows.
  ///
  /// Each row maps a column name to its value; values keep the driver's Dart
  /// representation. Stored as given to the constructor, and wrapped in an
  /// unmodifiable list by [QueryResult.fromRows].
  /// {@endtemplate}
  final List<Map<String, Object?>> _rows;
  /// {@template jetleaf_query_result_affected_rows}
  /// Number of rows changed by a mutation.
  ///
  /// `0` for pure queries and for the default constructor;
  /// [QueryResult.affected] sets it explicitly and [QueryResult.fromRows]
  /// uses the row count.
  /// {@endtemplate}
  final int _affectedRows;
  /// {@template jetleaf_query_result_total_rows}
  /// Optional total row count reported by the driver.
  ///
  /// `null` when the driver does not report one. [QueryResult.affected]
  /// copies the affected count here so consumers can read a total without a
  /// second query.
  /// {@endtemplate}
  final int? _totalRows;

  /// {@template jetleaf_query_result_constructor}
  /// Creates a result with explicit values.
  ///
  /// All parameters are optional, so `const QueryResult()` is the empty
  /// result (see [empty]). The constructor stores the arguments as given: it
  /// does not copy or make [rows] unmodifiable, unlike
  /// [QueryResult.fromRows].
  ///
  /// ### Parameters
  /// - [rows]: result rows, each a column/value map. Defaults to an empty
  ///   list.
  /// - [affectedRows]: rows changed by a mutation. Defaults to `0`.
  /// - [totalRows]: optional total count reported by the driver. Defaults to
  ///   `null`.
  ///
  /// ### Example
  /// ```dart
  /// const result = QueryResult(
  ///   rows: [{'id': 1}],
  ///   affectedRows: 1,
  ///   totalRows: 42,
  /// );
  /// ```
  /// {@endtemplate}
  const QueryResult({
    List<Map<String, Object?>> rows = const [],
    int affectedRows = 0,
    int? totalRows,
  })  : _rows = rows,
        _affectedRows = affectedRows,
        _totalRows = totalRows;

  /// {@template jetleaf_query_result_from_rows}
  /// Creates a result wrapping query [rows].
  ///
  /// The list is copied into an unmodifiable view and the affected count is
  /// set to the number of rows, which suits `SELECT`-style results where every
  /// returned row is also a "touched" row. The total count is left `null`.
  ///
  /// ### Parameters
  /// - [rows]: the returned rows.
  ///
  /// ### Returns
  /// A [QueryResult] whose [getRows] cannot be modified by the caller.
  /// {@endtemplate}
  factory QueryResult.fromRows(List<Map<String, Object?>> rows) => QueryResult(
    rows: List.unmodifiable(rows),
    affectedRows: rows.length,
  );

  /// {@template jetleaf_query_result_affected}
  /// Creates a result that reports [affectedRows] changed rows.
  ///
  /// Used for mutations with no result set. The same value is stored as the
  /// total count, so [getTotalRows] is non-null and agrees with
  /// [getAffectedRows]. The row list is empty.
  ///
  /// ### Parameters
  /// - [affectedRows]: number of rows inserted, updated or deleted.
  /// {@endtemplate}
  factory QueryResult.affected(int affectedRows) => QueryResult(
    affectedRows: affectedRows,
    totalRows: affectedRows,
  );

  /// {@template jetleaf_query_result_get_rows}
  /// Returns the result rows.
  ///
  /// Each entry maps a column name to its value, in the driver's Dart
  /// representation. The list is empty for mutations. It is the stored list
  /// itself, so treat it as read-only unless the result was built through
  /// [QueryResult.fromRows].
  ///
  /// ### Returns
  /// The rows, never `null`.
  /// {@endtemplate}
  List<Map<String, Object?>> getRows() => _rows;

  /// {@template jetleaf_query_result_get_affected_rows}
  /// Returns the number of rows changed by the statement.
  ///
  /// `0` for pure queries and for results built with the default
  /// constructor.
  ///
  /// ### Returns
  /// The affected-row count.
  /// {@endtemplate}
  int getAffectedRows() => _affectedRows;

  /// {@template jetleaf_query_result_get_total_rows}
  /// Returns the total row count reported by the driver, if any.
  ///
  /// Useful to compute page counts without a second query. It is `null` when
  /// the driver does not report a total, and equals the affected count for
  /// [QueryResult.affected].
  ///
  /// ### Returns
  /// The total, or `null`.
  /// {@endtemplate}
  int? getTotalRows() => _totalRows;

  /// {@template jetleaf_query_result_is_empty}
  /// Returns `true` if no rows were returned.
  ///
  /// It looks only at the rows, not at the affected count: a successful
  /// mutation has no rows and is still "empty" by this definition.
  ///
  /// ### Returns
  /// `true` when [getRows] is empty.
  /// {@endtemplate}
  bool isEmpty() => _rows.isEmpty;

  /// {@template jetleaf_query_result_is_not_empty}
  /// Returns `true` if at least one row was returned.
  ///
  /// The exact negation of [isEmpty]; it says nothing about mutated rows.
  ///
  /// ### Returns
  /// `true` when [getRows] is not empty.
  /// {@endtemplate}
  bool isNotEmpty() => _rows.isNotEmpty;

  /// {@template jetleaf_query_result_get_length}
  /// Returns the number of returned rows.
  ///
  /// Equivalent to `getRows().length`; convenient for logging and for
  /// building page metadata.
  ///
  /// ### Returns
  /// The row count.
  /// {@endtemplate}
  int getLength() => _rows.length;

  /// {@template jetleaf_query_result_get_first}
  /// Returns the first row, or `null` when there are none.
  ///
  /// Use it for queries expected to return at most one row when you do not
  /// want the strictness of [getSingle].
  ///
  /// ### Returns
  /// The first row map, or `null` if [isEmpty].
  /// {@endtemplate}
  Map<String, Object?>? getFirst() => _rows.isEmpty ? null : _rows.first;

  /// {@template jetleaf_query_result_get_single}
  /// Returns the only row, or `null` when there are none.
  ///
  /// Unlike [getFirst], it refuses ambiguous results: having more than one row
  /// is treated as a programming error.
  ///
  /// ### Returns
  /// The single row map, or `null` if [isEmpty].
  ///
  /// ### Throws
  /// [IllegalStateException] when more than one row is present.
  /// {@endtemplate}
  Map<String, Object?>? getSingle() {
    if (_rows.length > 1) {
      throw IllegalStateException('Expected a single row, got ${_rows.length}');
    }
    return _rows.isEmpty ? null : _rows.single;
  }

  @override
  List<Object?> equalizedProperties() => [_rows, _affectedRows, _totalRows];
}