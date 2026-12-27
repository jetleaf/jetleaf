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

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../client/query_result.dart';
import 'package:meta/meta.dart';

/// {@template jetleaf_row_cursor}
/// Pull-based cursor over the rows of a database result.
///
/// A cursor lets a caller consume a result one row at a time instead of
/// forcing the whole result set into memory. Drivers with native streaming
/// return a live cursor backed by an open result set; drivers without it can
/// return a [MaterializedRowCursor] over an already fetched [QueryResult].
///
/// ### Contract and invariants
/// - [nextRow] returns the next row, or `null` once the cursor is exhausted.
/// - [rows] exposes the remaining rows as a single-subscription stream and
///   stops at the first `null` row.
/// - [close] releases the underlying resources and is idempotent; after it,
///   [nextRow] returns `null` and [rows] is empty.
/// - A cursor is consumed once: rows already returned by [nextRow] are not
///   yielded again by [rows] and vice versa.
///
/// ### Usage Example
/// ```dart
/// final cursor = await client.openCursor('SELECT id, email FROM users');
/// try {
///   for (final row in await cursor.rows().toList()) {
///     print(row['email']);
///   }
/// } finally {
///   await cursor.close();
/// }
/// ```
///
/// ### See Also
/// - [QueryCursor]
/// - [MaterializedRowCursor]
/// - [QueryResult]
/// {@endtemplate}
abstract interface class RowCursor {
  /// {@template jetleaf_row_cursor_class}
  /// Reflective [Class] handle for [RowCursor].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the cursor contract to the container
  /// and reflection utilities.
  ///
  /// ### See Also
  /// - [RowCursor]
  /// - [QueryCursor]
  /// {@endtemplate}
  static final Class<RowCursor> CLASS = Class<RowCursor>(null, PackageNames.DATA);

  /// {@template jetleaf_row_cursor_next_row}
  /// Advances the cursor and returns the next row.
  ///
  /// Each call moves the cursor forward by one row, so the method is not
  /// idempotent. The returned map is keyed by column name and keeps the
  /// driver's Dart representation of each value.
  ///
  /// ### Returns
  /// The next row, or `null` when the result is exhausted or the cursor has
  /// been closed.
  ///
  /// ### Throws
  /// The driver's exception when fetching the next row fails, for example on
  /// a lost connection.
  /// {@endtemplate}
  Future<Map<String, Object?>?> nextRow();

  /// {@template jetleaf_row_cursor_rows}
  /// Exposes the remaining rows as a stream.
  ///
  /// The stream is single-subscription and pulls rows through [nextRow], so
  /// rows already consumed by [nextRow] are skipped. It completes normally
  /// when the cursor is exhausted or closed, and forwards any error raised by
  /// [nextRow].
  ///
  /// ### Behavior
  /// The stream owns the cursor while it is listened to: one row is pulled for
  /// each element the consumer is ready for, so a slow consumer does not
  /// buffer the whole result. When the subscription ends - on exhaustion, on
  /// an error or because the consumer cancels - [close] runs, releasing the
  /// underlying result set. Implementations that already close in their own
  /// `finally` block may call [close] again; it is idempotent.
  ///
  /// ### Returns
  /// A stream of the remaining rows, in result order.
  /// {@endtemplate}
  Stream<Map<String, Object?>> rows();

  /// {@template jetleaf_row_cursor_close}
  /// Closes the cursor and releases its underlying resources.
  ///
  /// The call is idempotent: closing an already closed cursor is a no-op.
  /// After it completes the cursor yields no more rows.
  ///
  /// ### Returns
  /// A future that completes when the resources are released.
  /// {@endtemplate}
  Future<void> close();
}

/// {@template jetleaf_query_cursor}
/// [RowCursor] returned by `DatabaseClient.openCursor`.
///
/// It refines [RowCursor] as the cursor type produced by a database query, so
/// APIs can accept the general row-cursor contract while drivers return the
/// query-specific one. It adds no new operations; a driver that can stream a
/// query result implements it directly, and [MaterializedRowCursor] is the
/// ready-made implementation for drivers that cannot.
///
/// ### See Also
/// - [RowCursor]
/// - [MaterializedRowCursor]
/// {@endtemplate}
abstract interface class QueryCursor implements RowCursor {
  /// {@template jetleaf_query_cursor_class}
  /// Reflective [Class] handle for [QueryCursor].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the query-cursor contract to the
  /// container and reflection utilities.
  ///
  /// ### See Also
  /// - [QueryCursor]
  /// {@endtemplate}
  static final Class<QueryCursor> CLASS = Class<QueryCursor>(null, PackageNames.DATA);

  /// {@template jetleaf_query_cursor_from_rows}
  /// Creates a cursor over already-materialized [rows].
  ///
  /// This is the public entry point for drivers that have buffered their
  /// result set and want to expose it through the cursor contract without
  /// depending on the internal materialized implementation. It returns a
  /// [MaterializedRowCursor.fromRows], so the list is wrapped in an
  /// unmodifiable view and the cursor stops yielding once exhausted.
  ///
  /// ### Parameters
  /// - [rows]: the buffered result rows.
  ///
  /// ### Returns
  /// A closed-on-exhaustion cursor over [rows].
  ///
  /// ### See Also
  /// - [RowCursor.nextRow]
  /// - [MaterializedRowCursor]
  /// {@endtemplate}
  static QueryCursor fromRows(List<Map<String, Object?>> rows) =>
      MaterializedRowCursor.fromRows(rows);
}

/// {@template jetleaf_abstract_row_cursor}
/// Base [QueryCursor] that implements the shared cursor bookkeeping.
///
/// It tracks the closed flag and derives [rows] from [nextRow], leaving only
/// row production to subclasses. Implementations call [markClosed] or rely on
/// the inherited [close] when their resources are released.
///
/// ### Contract and invariants
/// - [nextRow] is the single extension point; [rows] consumes it in order.
/// - [isClosed] reports the flag set by [close] and is checked by
///   [MaterializedRowCursor] before returning a row.
///
/// ### See Also
/// - [RowCursor]
/// - [MaterializedRowCursor]
/// {@endtemplate}
abstract class AbstractRowCursor implements QueryCursor {
  /// {@template jetleaf_abstract_row_cursor_closed}
  /// Whether the cursor has been released.
  ///
  /// Starts as `false` and is set once by [markClosed], which [close] calls.
  /// [isClosed] exposes it, and subclasses such as [MaterializedRowCursor]
  /// consult it before producing another row, so a closed cursor never yields
  /// more data.
  /// {@endtemplate}
  bool _closed = false;

  /// {@template jetleaf_abstract_row_cursor_is_closed}
  /// Reports whether the cursor has been closed.
  ///
  /// ### Returns
  /// `true` once [close] has completed, `false` before.
  /// {@endtemplate}
  bool isClosed() => _closed;

  /// {@template jetleaf_abstract_row_cursor_mark_closed}
  /// Marks the cursor as closed without performing any I/O.
  ///
  /// Subclasses call it when their own release logic finishes; public callers
  /// should use [close] instead.
  /// {@endtemplate}
  void markClosed() {
    _closed = true;
  }

  @override
  Stream<Map<String, Object?>> rows() async* {
    try {
      while (true) {
        final row = await nextRow();
        if (row == null) {
          return;
        }
        yield row;
      }
    } finally {
      // Runs on exhaustion, on error and when the subscription is cancelled,
      // so a live result set is always released. close() is idempotent.
      await close();
    }
  }

  @override
  Future<void> close() async {
    markClosed();
  }
}

/// {@template jetleaf_materialized_row_cursor}
/// Default [QueryCursor] backed by an already materialized [QueryResult].
///
/// It is the cursor a driver gets for free: the rows were fetched by
/// `DatabaseClient.query`, and this class walks them with an index. Memory use
/// is therefore that of the full result set, but the cursor API is identical
/// to a streaming one, so callers can be written once and upgraded later.
///
/// ### Contract and invariants
/// - Rows are returned in their original order and never repeated.
/// - The backing row list is read-only; it is not copied by the
///   [MaterializedRowCursor.new] constructor.
/// - [nextRow] returns `null` after exhaustion or [close].
///
/// ### Usage Example
/// ```dart
/// final cursor = MaterializedRowCursor(result);
/// Map<String, Object?>? row;
/// while ((row = await cursor.nextRow()) != null) {
///   print(row);
/// }
/// ```
///
/// ### See Also
/// - [QueryCursor]
/// - [QueryResult]
/// {@endtemplate}
@internal
final class MaterializedRowCursor extends AbstractRowCursor {
  /// {@template jetleaf_materialized_row_cursor_class}
  /// Reflective [Class] handle for [MaterializedRowCursor].
  ///
  /// [Class] is Jetleaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the cursor to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<MaterializedRowCursor> CLASS = Class<MaterializedRowCursor>(null, PackageNames.DATA);

  /// {@template jetleaf_materialized_row_cursor_rows}
  /// The backing rows, in result order.
  ///
  /// Assigned by the constructors: [MaterializedRowCursor.new] keeps the list
  /// held by the [QueryResult] while [MaterializedRowCursor.fromRows] wraps the
  /// given list in an unmodifiable view. Never `null`, possibly empty.
  /// {@endtemplate}
  final List<Map<String, Object?>> _rows;

  /// {@template jetleaf_materialized_row_cursor_index}
  /// Zero-based position of the next row to return.
  ///
  /// Incremented by [nextRow] after each row is handed out, so it doubles as
  /// the consumed-row count exposed by [getPosition]. It never exceeds
  /// [getLength].
  /// {@endtemplate}
  int _index = 0;

  /// {@template jetleaf_materialized_row_cursor_constructor}
  /// Creates a cursor over the rows of [result].
  ///
  /// The rows are read from [QueryResult.getRows] and not copied, so the
  /// cursor reflects the list held by the result.
  ///
  /// ### Parameters
  /// - [result]: the materialized result to walk.
  /// {@endtemplate}
  MaterializedRowCursor(QueryResult result) : _rows = result.getRows();

  /// {@template jetleaf_materialized_row_cursor_from_rows}
  /// Creates a cursor over an explicit row [rows] list.
  ///
  /// The list is wrapped in an unmodifiable view, which suits adapters that
  /// already hold rows but have no [QueryResult].
  ///
  /// ### Parameters
  /// - [rows]: the rows to walk, in order.
  /// {@endtemplate}
  MaterializedRowCursor.fromRows(List<Map<String, Object?>> rows) : _rows = List.unmodifiable(rows);

  /// {@template jetleaf_materialized_row_cursor_get_position}
  /// Returns the zero-based index of the next row to be returned.
  ///
  /// It equals the number of rows already consumed and reaches
  /// [getLength] when the cursor is exhausted.
  ///
  /// ### Returns
  /// The number of consumed rows.
  /// {@endtemplate}
  int getPosition() => _index;

  /// {@template jetleaf_materialized_row_cursor_get_length}
  /// Returns the total number of rows held by this cursor.
  ///
  /// The value does not change as rows are consumed.
  ///
  /// ### Returns
  /// The backing row count.
  /// {@endtemplate}
  int getLength() => _rows.length;

  @override
  Future<Map<String, Object?>?> nextRow() async {
    if (isClosed() || _index >= _rows.length) {
      return null;
    }
    return _rows[_index++];
  }
}