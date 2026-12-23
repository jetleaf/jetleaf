// test/driver/pooled_connection_test.dart
//
// Lease capability forwarding and the cleanup performed by PooledConnection
// when a connection is returned to its pool: only session state that was
// actually changed is reset, and failures are reported instead of swallowed.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_data/src/driver/client/pooled_connection.dart';
import 'package:jetleaf_data/src/driver/execution/row_cursor.dart';
import 'package:jetleaf_data/src/exception/data_access_exception.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

/// A client that advertises streaming and transactions and records which
/// cursor methods the lease actually reached.
final class _StreamingClient extends FakeDatabaseClient {
  int openCursorCalls = 0;
  int openDocumentCursorCalls = 0;
  int findDocumentCalls = 0;

  @override
  bool hasTransactionSupport() => true;

  @override
  bool supportsStreaming() => true;

  @override
  bool supportsDocumentStreaming() => true;

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    openCursorCalls++;
    return QueryCursor.fromRows([
      {'sql': sql, 'parameters': parameters},
    ]);
  }

  @override
  Future<QueryCursor> openDocumentCursor(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) async {
    openDocumentCursorCalls++;
    return QueryCursor.fromRows([
      {'collection': collection, 'filter': filter},
    ]);
  }

  @override
  Future<List<Map<String, Object?>>> findDocuments(
    String collection,
    Map<String, Object?> filter, {
    Map<String, Object?>? sort,
    int? limit,
    int? skip,
  }) {
    findDocumentCalls++;
    return super.findDocuments(collection, filter, sort: sort, limit: limit, skip: skip);
  }
}

/// A client that rejects every read-only hint, like a driver whose engine has
/// no such session setting.
final class _ReadOnlyRejectingClient extends FakeDatabaseClient {
  int readOnlyCalls = 0;
  int resetCalls = 0;

  @override
  Future<void> setReadOnly(bool readOnly) async {
    readOnlyCalls++;
    throw UnsupportedOperationException('read-only hints are not supported');
  }

  @override
  Future<void> resetTransactionState() async {
    resetCalls++;
    await super.resetTransactionState();
  }
}

/// A client that accepts read-only hints and counts the pool reset.
final class _ReadOnlySupportingClient extends FakeDatabaseClient {
  int resetCalls = 0;

  @override
  Future<void> resetTransactionState() async {
    resetCalls++;
    await super.resetTransactionState();
  }
}

/// A client whose read-only hint succeeds but whose pool reset fails.
final class _FailingResetClient extends FakeDatabaseClient {
  @override
  Future<void> resetTransactionState() async {
    throw DataAccessException('session reset failed');
  }
}

/// Captures log entries so a test can prove a failure was reported.
final class _CapturingListener extends LoggingListener {
  final List<(LogLevel, Object?)> entries = [];

  _CapturingListener() : super(level: LogLevel.TRACE);

  @override
  void onLog(
    LogLevel level,
    dynamic message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    entries.add((level, message));
  }
}

void main() {
  group('capability forwarding', () {
    test('probes and cursors reach the delegate instead of the base defaults', () async {
      final client = _StreamingClient();
      final lease = PooledConnection(client);

      expect(lease.hasTransactionSupport(), isTrue);
      expect(lease.supportsStreaming(), isTrue);
      expect(lease.supportsDocumentStreaming(), isTrue);

      await lease.openCursor('SELECT 1');
      await lease.openDocumentCursor('users', {'active': true});

      expect(client.openCursorCalls, 1);
      expect(client.openDocumentCursorCalls, 1);
      expect(client.findDocumentCalls, 0, reason: 'the lease must not materialize a native document cursor');
    });

    test('a pristine lease does not push a read-only hint into the delegate', () async {
      final client = _ReadOnlyRejectingClient();
      final lease = PooledConnection(client);

      await lease.close();

      expect(client.readOnlyCalls, 0);
      expect(client.resetCalls, 0);
      expect(lease.isClosed(), isTrue);
    });
  });

  group('close cleanup', () {
    test('a supporting client resets the read-only state it was given', () async {
      final client = _ReadOnlySupportingClient();
      var returned = false;
      final lease = PooledConnection(client, onClose: (_, _) => returned = true);

      await lease.setReadOnly(true);
      expect(client.readOnlyFlag, isTrue);

      await lease.close();

      expect(client.resetCalls, 1);
      expect(client.readOnlyHistory, [true, false]);
      expect(client.readOnlyFlag, isFalse);
      expect(returned, isTrue);
    });

    test('a rejecting client is not reset when the hint never succeeded', () async {
      final client = _ReadOnlyRejectingClient();
      var returned = false;
      final lease = PooledConnection(client, onClose: (_, _) => returned = true);

      await expectLater(
        lease.setReadOnly(true),
        throwsA(isA<UnsupportedOperationException>()),
      );

      await lease.close();

      expect(client.resetCalls, 0);
      expect(client.readOnlyCalls, 1, reason: 'only the rejected attempt was made');
      expect(returned, isTrue);
      expect(lease.isClosed(), isTrue);
    });

    test('a failing reset is reported and the lease is still returned', () async {
      final listener = _CapturingListener();
      LogFactory.setGlobalLoggingListener(listener);
      addTearDown(LogFactory.clearGlobalLoggingListener);

      final client = _FailingResetClient();
      var returned = false;
      final lease = PooledConnection(client, onClose: (_, _) => returned = true);

      await lease.setReadOnly(true);
      await lease.close();

      expect(returned, isTrue);
      expect(lease.isClosed(), isTrue);
      expect(
        listener.entries,
        contains(
          predicate<(LogLevel, Object?)>(
            (entry) => entry.$1 == LogLevel.WARN && entry.$2.toString().contains('reset transaction state'),
          ),
        ),
      );
    });

    test('a failing rollback is reported and the lease is still returned', () async {
      final listener = _CapturingListener();
      LogFactory.setGlobalLoggingListener(listener);
      addTearDown(LogFactory.clearGlobalLoggingListener);

      final client = _RollbackFailingClient();
      var returned = false;
      final lease = PooledConnection(client, onClose: (_, _) => returned = true);

      await lease.beginTransaction();
      await lease.close();

      expect(returned, isTrue);
      expect(lease.isClosed(), isTrue);
      expect(
        listener.entries,
        contains(
          predicate<(LogLevel, Object?)>(
            (entry) => entry.$1 == LogLevel.WARN && entry.$2.toString().contains('roll back'),
          ),
        ),
      );
    });
  });
}

/// A client whose rollback fails, leaving the lease to clean up.
final class _RollbackFailingClient extends FakeDatabaseClient {
  @override
  Future<void> rollbackTransaction() async {
    throw DataAccessException('rollback failed');
  }
}
