// test/support/cursor_recording_client.dart
//
// A recording fake driver for cursor and capability-forwarding tests. Each
// instance keeps its own log, so a test can tell which underlying client
// received a cursor and when that cursor was closed.

import 'package:jetleaf_data/src/driver/client/query_result.dart';
import 'package:jetleaf_data/src/driver/execution/row_cursor.dart';
import 'package:jetleaf_data/src/driver/execution/statement_options.dart';

import 'fake_database_client.dart';

/// A [QueryCursor] that records how many rows were pulled and whether it was
/// closed.
///
/// Its [rows] stream deliberately does not close the cursor itself, so a test
/// observes the cleanup performed by the decorator under test rather than the
/// cursor's own.
final class RecordingCursor implements QueryCursor {
  final List<Map<String, Object?>> _rows;

  /// Rows pulled through [nextRow], including the final exhausted pull.
  int pulls = 0;

  /// Number of effective [close] calls; repeated closes are ignored.
  int closeCount = 0;

  bool _closed = false;

  /// Creates a cursor over [rows].
  RecordingCursor(this._rows);

  /// Reports whether [close] already ran.
  bool isClosed() => _closed;

  @override
  Future<Map<String, Object?>?> nextRow() async {
    if (_closed) {
      return null;
    }

    pulls++;
    final index = pulls - 1;
    return index < _rows.length ? _rows[index] : null;
  }

  @override
  Stream<Map<String, Object?>> rows() async* {
    while (true) {
      final row = await nextRow();
      if (row == null) {
        return;
      }
      yield row;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    closeCount++;
  }
}

/// A [FakeDatabaseClient] that advertises configurable streaming/transaction
/// capabilities and records every cursor it opens.
///
/// Cursors are returned as [RecordingCursor]s and are tracked in [cursors] and
/// [documentCursors], so a test can assert both which client received a cursor
/// and when that cursor was closed.
class CursorRecordingClient extends FakeDatabaseClient {
  /// Human-readable name used in failure messages.
  final String label;

  /// Value returned by [supportsStreaming].
  final bool streaming;

  /// Value returned by [supportsDocumentStreaming].
  final bool documentStreaming;

  /// Value returned by [hasTransactionSupport].
  final bool transactionSupport;

  /// SQL text of every cursor opened through [openCursor], in order.
  final List<String> openedCursors = [];

  /// Collections of every cursor opened through [openDocumentCursor].
  final List<String> openedDocumentCursors = [];

  /// Filters passed to [openDocumentCursor], in order.
  final List<Map<String, Object?>> documentFilters = [];

  /// Every cursor returned by [openCursor], in order.
  final List<RecordingCursor> cursors = [];

  /// Every cursor returned by [openDocumentCursor], in order.
  final List<RecordingCursor> documentCursors = [];

  /// Options received by [queryWithOptions], in order.
  final List<StatementOptions> queryOptions = [];

  /// Options received by [executeWithOptions], in order.
  final List<StatementOptions> executeOptions = [];

  /// Creates a recording client.
  CursorRecordingClient({
    this.label = 'client',
    this.streaming = true,
    this.documentStreaming = true,
    this.transactionSupport = true,
  });

  @override
  bool supportsStreaming() => streaming;

  @override
  bool supportsDocumentStreaming() => documentStreaming;

  @override
  bool hasTransactionSupport() => transactionSupport;

  @override
  Future<QueryResult> queryWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) {
    queryOptions.add(options);
    return query(sql, parameters: parameters);
  }

  @override
  Future<int> executeWithOptions(
    String sql, {
    List<Object?> parameters = const [],
    StatementOptions options = StatementOptions.defaults,
  }) {
    executeOptions.add(options);
    return execute(sql, parameters: parameters);
  }

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    openedCursors.add(sql);
    final cursor = RecordingCursor([
      {'sql': sql, 'parameters': parameters},
    ]);
    cursors.add(cursor);
    return cursor;
  }

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    openedDocumentCursors.add(collection);
    documentFilters.add(filter);
    final cursor = RecordingCursor([
      {
        'collection': collection,
        'filter': filter,
        'sort': sort,
        'limit': limit,
        'skip': skip,
      },
    ]);
    documentCursors.add(cursor);
    return cursor;
  }

  @override
  String toString() => 'CursorRecordingClient($label)';
}
