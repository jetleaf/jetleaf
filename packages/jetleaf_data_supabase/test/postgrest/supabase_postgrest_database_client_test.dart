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

// test/postgrest/supabase_postgrest_database_client_test.dart
//
// Offline tests for SupabasePostgrestDatabaseClient over a fake gateway. They
// assert how document operations map onto PostgREST clauses without any HTTP.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';
import 'package:test/test.dart';

void main() {
  group('SupabasePostgrestDatabaseClient', () {
    test('the compatibility constructor builds the default implementation', () {
      final client = SupabasePostgrestDatabaseClient(_FakeGateway());

      expect(client, isA<DefaultSupabasePostgrestDatabaseClient>());
    });

    test('a custom implementation replaces the default in the factory', () async {
      final client = _CustomPostgrestClient(_FakeGateway());
      final factory = SupabasePostgrestConnectionFactory(
        const SupabaseConfig(
          url: 'https://ref.supabase.co',
          anonKey: 'anon-key',
        ),
        client: client,
      );

      await factory.close();

      expect(client.closeCount, 1);
    });

    test('declares document support and no SQL support', () {
      final client = SupabasePostgrestDatabaseClient(_FakeGateway());

      expect(client.supportsDocuments(), isTrue);
      expect(client.supportsSql(), isFalse);
    });

    test(
      'findDocuments forwards table, filters, sort, limit and skip',
      () async {
        final gateway = _FakeGateway()
          ..selectRows = [
            {'id': 1, 'done': false},
          ];
        final client = SupabasePostgrestDatabaseClient(gateway);

        final rows = await client.findDocuments(
          'todos',
          {
            'done': false,
            'age': {r'$gte': 18},
          },
          sort: {'created_at': -1, 'name': 'asc'},
          limit: 5,
          skip: 10,
        );

        expect(rows, [
          {'id': 1, 'done': false},
        ]);
        expect(gateway.selectTable, 'todos');
        expect(gateway.selectFilters.map((filter) => filter.toQueryValue()), [
          'eq.false',
          'gte.18',
        ]);
        expect(gateway.selectOrder.map((sort) => sort.toQueryValue()), [
          'created_at.desc.nullslast',
          'name.asc.nullslast',
        ]);
        expect(gateway.selectLimit, 5);
        expect(gateway.selectOffset, 10);
      },
    );

    test('insertDocument returns the stored row', () async {
      final gateway = _FakeGateway()..insertedRow = {'id': 7, 'title': 'Write'};
      final client = SupabasePostgrestDatabaseClient(gateway);

      final row = await client.insertDocument('todos', {'title': 'Write'});

      expect(row, {'id': 7, 'title': 'Write'});
      expect(gateway.insertTable, 'todos');
      expect(gateway.insertDocument, {'title': 'Write'});
    });

    test('updateDocuments returns the number of echoed rows', () async {
      final gateway = _FakeGateway()
        ..updatedRows = [
          {'id': 1, 'done': true},
          {'id': 2, 'done': true},
        ];
      final client = SupabasePostgrestDatabaseClient(gateway);

      final count = await client.updateDocuments(
        'todos',
        {'done': false},
        {'done': true},
      );

      expect(count, 2);
      expect(gateway.updateValues, {'done': true});
      expect(gateway.updateFilters.single.toQueryValue(), 'eq.false');
    });

    test('deleteDocuments returns the number of echoed rows', () async {
      final gateway = _FakeGateway()
        ..deletedRows = [
          {'id': 1},
        ];
      final client = SupabasePostgrestDatabaseClient(gateway);

      final count = await client.deleteDocuments('todos', {'id': 1});

      expect(count, 1);
      expect(gateway.deleteFilters.single.toQueryValue(), 'eq.1');
    });

    test('countDocuments returns the gateway count', () async {
      final gateway = _FakeGateway()..countValue = 3;
      final client = SupabasePostgrestDatabaseClient(gateway);

      expect(await client.countDocuments('todos', {'done': false}), 3);
      expect(gateway.countFilters.single.toQueryValue(), 'eq.false');
    });

    test('rejects SQL statements', () async {
      final client = SupabasePostgrestDatabaseClient(_FakeGateway());

      await expectLater(
        client.query('SELECT 1'),
        throwsA(isA<UnsupportedOperationException>()),
      );
      await expectLater(
        client.execute('DELETE FROM todos'),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test(
      'rejects operations after close and closes the gateway once',
      () async {
        final gateway = _FakeGateway();
        final client = SupabasePostgrestDatabaseClient(gateway);

        await client.close();
        await client.close();

        expect(gateway.closeCount, 1);
        await expectLater(
          client.findDocuments('todos', const {}),
          throwsA(isA<IllegalStateException>()),
        );
      },
    );

    test('rejects a blank collection name', () async {
      final client = SupabasePostgrestDatabaseClient(_FakeGateway());

      await expectLater(
        client.findDocuments(' ', const {}),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rpc forwards the function, parameters and flags', () async {
      final gateway = _FakeGateway()
        ..rpcResult = const PostgrestRpcResult(data: {'id': 1}, count: 4);
      final client = SupabasePostgrestDatabaseClient(gateway);

      final result = await client.rpc(
        'add_todo',
        parameters: {'title': 'Write'},
        count: true,
        head: true,
        readOnly: true,
      );

      expect(result.getRow(), {'id': 1});
      expect(result.getCount(), 4);
      expect(gateway.rpcFunction, 'add_todo');
      expect(gateway.rpcParameters, {'title': 'Write'});
      expect(gateway.rpcCount, isTrue);
      expect(gateway.rpcHead, isTrue);
      expect(gateway.rpcReadOnly, isTrue);
    });

    test('rpc forwards a count mode', () async {
      final gateway = _FakeGateway()
        ..rpcResult = const PostgrestRpcResult(count: 9);
      final client = SupabasePostgrestDatabaseClient(gateway);

      final result = await client.rpc(
        'open_todos',
        countMode: PostgrestCountMode.planned,
      );

      expect(result.getCount(), 9);
      expect(gateway.rpcCountMode, PostgrestCountMode.planned);
    });

    test('count: true remains a shorthand', () async {
      final gateway = _FakeGateway();
      final client = SupabasePostgrestDatabaseClient(gateway);

      await client.rpc('open_todos', count: true);

      expect(gateway.rpcCount, isTrue);
      expect(gateway.rpcCountMode, PostgrestCountMode.none);
    });

    test('typed rpc helpers shape the result', () async {
      final gateway = _FakeGateway();
      final client = SupabasePostgrestDatabaseClient(gateway);

      gateway.rpcResult = const PostgrestRpcResult(data: 9);
      expect(await client.rpcScalar('answer'), 9);

      gateway.rpcResult = const PostgrestRpcResult(data: {'id': 3});
      expect(await client.rpcRow('one'), {'id': 3});

      gateway.rpcResult = const PostgrestRpcResult(
        data: [
          {'id': 4},
        ],
        count: 12,
      );
      expect(await client.rpcRows('many'), [
        {'id': 4},
      ]);
      expect(await client.rpcCount('many'), 12);
    });

    test('exposes procedure support through named parameters', () async {
      final gateway = _FakeGateway()
        ..rpcResult = const PostgrestRpcResult(data: {'total': 3});
      final client = SupabasePostgrestDatabaseClient(gateway);

      expect(client.supportsProcedures(), isTrue);
      final value = await client.executeProcedure(
        'sum_todos',
        namedParameters: {'done': false},
      );

      expect(value, {'total': 3});
      expect(gateway.rpcFunction, 'sum_todos');
      expect(gateway.rpcParameters, {'done': false});
    });

    test('rejects positional procedure parameters', () async {
      final gateway = _FakeGateway();
      final client = SupabasePostgrestDatabaseClient(gateway);

      await expectLater(
        client.executeProcedure('sum_todos', parameters: [1]),
        throwsA(isA<UnsupportedOperationException>()),
      );
      expect(gateway.rpcFunction, isNull);
    });

    test('rejects a blank rpc function name', () async {
      final client = SupabasePostgrestDatabaseClient(_FakeGateway());

      await expectLater(
        client.rpc(' '),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects rpc after close', () async {
      final client = SupabasePostgrestDatabaseClient(_FakeGateway());

      await client.close();

      await expectLater(
        client.rpc('anything'),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });
}

/// A [SupabasePostgrestDatabaseClient] that only implements the RPC surface.
///
/// It proves an application can replace the default client without changing
/// the connection factory.
final class _CustomPostgrestClient extends SupabasePostgrestDatabaseClient {
  _CustomPostgrestClient(this._gateway) : super.protected();

  final PostgrestGateway _gateway;

  int closeCount = 0;

  @override
  Future<PostgrestRpcResult> rpc(
    String function, {
    Map<String, Object?> parameters = const {},
    PostgrestCountMode countMode = PostgrestCountMode.none,
    bool count = false,
    bool head = false,
    bool readOnly = false,
  }) => _gateway.rpc(
    function,
    parameters: parameters,
    countMode: countMode,
    count: count,
    head: head,
    readOnly: readOnly,
  );

  @override
  Future<void> close() async {
    closeCount++;
  }
}

/// A [PostgrestGateway] that records calls and returns canned values.
final class _FakeGateway implements PostgrestGateway {
  String? selectTable;
  List<PostgrestFilter> selectFilters = const [];
  List<PostgrestSort> selectOrder = const [];
  int? selectLimit;
  int? selectOffset;
  List<Map<String, Object?>> selectRows = const [];

  String? insertTable;
  Map<String, Object?>? insertDocument;
  Map<String, Object?> insertedRow = const {};

  Map<String, Object?>? updateValues;
  List<PostgrestFilter> updateFilters = const [];
  List<Map<String, Object?>> updatedRows = const [];

  List<PostgrestFilter> deleteFilters = const [];
  List<Map<String, Object?>> deletedRows = const [];

  List<PostgrestFilter> countFilters = const [];
  int countValue = 0;

  String? rpcFunction;
  Map<String, Object?> rpcParameters = const {};
  PostgrestCountMode rpcCountMode = PostgrestCountMode.none;
  bool rpcCount = false;
  bool rpcHead = false;
  bool rpcReadOnly = false;
  PostgrestRpcResult rpcResult = PostgrestRpcResult.empty;

  int closeCount = 0;

  @override
  Future<List<Map<String, Object?>>> select(
    String table, {
    String columns = '*',
    List<PostgrestFilter> filters = const [],
    List<PostgrestSort> order = const [],
    int? limit,
    int? offset,
  }) async {
    selectTable = table;
    selectFilters = filters;
    selectOrder = order;
    selectLimit = limit;
    selectOffset = offset;
    return selectRows;
  }

  @override
  Future<Map<String, Object?>> insert(
    String table,
    Map<String, Object?> document,
  ) async {
    insertTable = table;
    insertDocument = document;
    return insertedRow;
  }

  @override
  Future<List<Map<String, Object?>>> update(
    String table,
    Map<String, Object?> values, {
    List<PostgrestFilter> filters = const [],
  }) async {
    updateValues = values;
    updateFilters = filters;
    return updatedRows;
  }

  @override
  Future<List<Map<String, Object?>>> delete(
    String table, {
    List<PostgrestFilter> filters = const [],
  }) async {
    deleteFilters = filters;
    return deletedRows;
  }

  @override
  Future<int> count(
    String table, {
    List<PostgrestFilter> filters = const [],
  }) async {
    countFilters = filters;
    return countValue;
  }

  @override
  Future<PostgrestRpcResult> rpc(
    String function, {
    Map<String, Object?> parameters = const {},
    PostgrestCountMode countMode = PostgrestCountMode.none,
    bool count = false,
    bool head = false,
    bool readOnly = false,
  }) async {
    rpcFunction = function;
    rpcParameters = parameters;
    rpcCountMode = countMode;
    rpcCount = count;
    rpcHead = head;
    rpcReadOnly = readOnly;
    return rpcResult;
  }

  @override
  Future<void> close() async {
    closeCount++;
  }
}
