// test/repository/streaming_cursor_test.dart
//
// Proves that Stream-returning repository methods are cursor-backed: no read
// happens before listen, rows are pulled one at a time, and the cursor is
// closed on completion, error and cancellation. A recording fake cursor stands
// in for a live driver result set, so no database is needed.

import 'dart:async';

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/repository.dart' as repo;
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';
import '../support/fake_database_client.dart';
import '../support/test_entities.dart';

/// A [QueryCursor] that records how many rows were pulled and whether it was
/// closed. Its [rows] stream deliberately does not close the cursor itself, so
/// the test observes the repository's own cleanup.
final class _RecordingCursor implements QueryCursor {
  final List<Map<String, Object?>> _rows;

  /// Rows pulled through [nextRow], including the final exhausted pull.
  int pulls = 0;

  /// Number of effective [close] calls; repeated closes are ignored.
  int closeCount = 0;

  /// Optional one-based pull that throws instead of returning a row.
  final int? failAtPull;

  bool _closed = false;

  _RecordingCursor(this._rows, {this.failAtPull});

  @override
  Future<Map<String, Object?>?> nextRow() async {
    if (_closed) {
      return null;
    }

    pulls++;
    if (failAtPull != null && pulls == failAtPull) {
      throw DataAccessException('cursor read failed');
    }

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

/// A [FakeDatabaseClient] that hands out [_RecordingCursor]s and records the
/// statements opened on it.
final class _CursorClient extends FakeDatabaseClient {
  final List<Map<String, Object?>> cursorRows;
  final int? failAtPull;

  final List<String> openedSql = [];
  final List<List<Object?>> openedParameters = [];
  final List<_RecordingCursor> cursors = [];

  _CursorClient(this.cursorRows, {this.failAtPull});

  _RecordingCursor? get lastCursor => cursors.isEmpty ? null : cursors.last;

  @override
  bool supportsStreaming() => true;

  @override
  Future<QueryCursor> openCursor(
    String sql, {
    List<Object?> parameters = const [],
    bool requireStreaming = false,
  }) async {
    openedSql.add(sql);
    openedParameters.add(List.unmodifiable(parameters));
    final cursor = _RecordingCursor(cursorRows, failAtPull: failAtPull);
    cursors.add(cursor);
    return cursor;
  }
}

/// Minimal repository used to exercise [Repository.queryStream] directly.
final class _StreamRepository extends repo.Repository<Object, int> {}

/// Executor that counts how often a stream is requested and emits fixed values.
final class _CountingExecutor extends repo.RepositoryExecutor {
  int calls = 0;

  @override
  Stream<T> executeStream<T>([repo.Repository<dynamic, dynamic>? repository]) async* {
    calls++;
    yield 'first' as T;
    yield 'second' as T;
  }
}

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadata<TestUser> users;

  setUpAll(() {
    users = EntityMetadataRegistry.instance.get<TestUser>();
  });

  Map<String, Object?> row(int id, {String lastName = 'Lovelace'}) => {
        'id': id,
        'email_address': 'ada$id@example.com',
        'first_name': 'Ada',
        'last_name': lastName,
        'user_age': 36,
        'is_active': 1,
        'created_at': '2024-01-01T00:00:00.000Z',
        'updated_at': '2024-01-02T00:00:00.000Z',
        'version': 1,
      };

  SimpleJetleafRepository<TestUser, int> repository(_CursorClient client) =>
      SimpleJetleafRepository<TestUser, int>(users, client, const SqliteDialect());

  group('Repository.queryStream', () {
    test('opens no work before listen and preserves the element type', () async {
      final repository = _StreamRepository()..executor = _CountingExecutor();
      final executor = repository.getExecutor() as _CountingExecutor;

      final stream = repository.queryStream<String>();
      expect(executor.calls, 0, reason: 'the stream is cold');

      final values = await stream.toList();
      expect(executor.calls, 1);
      expect(values, ['first', 'second']);
      expect(values, everyElement(isA<String>()));
    });

    test('returns an empty stream without an executor', () async {
      expect(await _StreamRepository().queryStream<String>().toList(), isEmpty);
    });
  });

  group('cursor-backed streams', () {
    test('reads nothing before listen', () {
      final client = _CursorClient([row(1)]);
      final stream = repository(client).streamAllRows();

      expect(stream, isA<Stream<TestUser>>());
      expect(client.openedSql, isEmpty);
      expect(client.lastCursor, isNull);
    });

    test('pulls rows incrementally and closes on completion', () async {
      final client = _CursorClient([row(1), row(2), row(3)]);
      final collected = await repository(client).streamAllRows().take(2).toList();

      expect(collected.map((user) => user.id), [1, 2]);
      expect(collected, everyElement(isA<TestUser>()));
      expect(client.lastCursor!.pulls, 2, reason: 'the third row is never pulled');
      expect(client.lastCursor!.closeCount, 1);
    });

    test('cancellation stops reads and closes the cursor', () async {
      final client = _CursorClient([row(1), row(2), row(3)]);
      final stream = repository(client).streamAllRows();

      final firstElement = Completer<void>();
      late StreamSubscription<TestUser> subscription;
      subscription = stream.listen(
        (element) {
          if (!firstElement.isCompleted) {
            firstElement.complete();
            subscription.cancel();
          }
        },
      );

      await firstElement.future;
      await Future<void>.delayed(Duration.zero);

      expect(client.lastCursor!.pulls, 1);
      expect(client.lastCursor!.closeCount, 1);
    });

    test('an error closes the cursor and is forwarded', () async {
      final client = _CursorClient([row(1), row(2)], failAtPull: 2);

      await expectLater(
        repository(client).streamAllRows(),
        emitsInOrder([isA<TestUser>(), emitsError(isA<DataAccessException>())]),
      );

      expect(client.lastCursor!.closeCount, 1);
    });

    test('a derived query stream is cursor-backed', () async {
      final client = _CursorClient([row(1), row(2)]);
      final tree = PartTree.parse('findByLastName', metadata: users);

      final collected = await repository(client).executeQueryStream(tree, ['Lovelace']).toList();

      expect(collected.map((user) => user.id), [1, 2]);
      expect(client.openedSql.single, contains('"last_name" = ?'));
      expect(client.openedParameters.single, ['Lovelace']);
      expect(client.lastCursor!.closeCount, 1);
    });

    test('a sorted stream keeps the ordering in the opened statement', () async {
      final client = _CursorClient([row(1)]);
      await repository(client)
          .streamAllSortedRows(Sort.by([SortOrder.asc('lastName')]))
          .toList();

      expect(client.openedSql.single, contains('ORDER BY'));
    });

    test('streaming by ids binds an IN predicate through a cursor', () async {
      final client = _CursorClient([row(1), row(2)]);

      final collected = await repository(client).streamByIds([1, 2]).toList();

      expect(collected.map((user) => user.id), [1, 2]);
      expect(client.openedSql.single, contains('IN'));
      expect(client.openedParameters.single, [1, 2]);
      expect(client.lastCursor!.closeCount, 1);
    });
  });
}
