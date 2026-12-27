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

// test/postgrest/supabase_postgrest_gateway_rpc_test.dart
//
// Offline tests for the RPC surface of SupabasePostgrestGateway. A fake
// http.Client stands in for the network, so the tests assert the exact
// PostgREST request (method, URL, body, Prefer header) and how the JSON
// response is decoded, without any real HTTP.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';
import 'package:test/test.dart';

void main() {
  group('SupabasePostgrestGateway.rpc', () {
    late _FakeHttpClient transport;
    late PostgrestClient restClient;
    late SupabasePostgrestGateway gateway;

    void use(http.Response Function(http.BaseRequest request, String body) respond) {
      transport = _FakeHttpClient(respond);
      restClient = PostgrestClient(
        'https://demo.supabase.co/rest/v1',
        httpClient: transport,
      );
      gateway = SupabasePostgrestGateway(
        const SupabaseConfig(url: 'https://demo.supabase.co', anonKey: 'anon'),
        client: restClient,
      );
    }

    tearDown(() async {
      await gateway.close();
      await restClient.dispose();
    });

    test('posts a JSON body and returns a row result', () async {
      use((request, body) => _json({'id': 1, 'title': 'Write'}));

      final result = await gateway.rpc('add_todo', parameters: {'title': 'Write'});

      expect(result.getShape(), PostgrestRpcShape.row);
      expect(result.getRow(), {'id': 1, 'title': 'Write'});
      expect(result.getAffectedRows(), 1);

      final request = transport.requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(), 'https://demo.supabase.co/rest/v1/rpc/add_todo');
      expect(jsonDecode(transport.bodies.single), {'title': 'Write'});
    });

    test('decodes an empty body as an empty result', () async {
      use((request, body) => http.Response('', 204));

      final result = await gateway.rpc('noop');

      expect(result.getShape(), PostgrestRpcShape.empty);
      expect(result.isEmpty(), isTrue);
      expect(result.getAffectedRows(), 0);
    });

    test('decodes a list of rows', () async {
      use(
        (request, body) => _json([
          {'id': 1},
          {'id': 2},
        ]),
      );

      final result = await gateway.rpc('list_todos');

      expect(result.getShape(), PostgrestRpcShape.rows);
      expect(result.getRows(), [
        {'id': 1},
        {'id': 2},
      ]);
      expect(result.getAffectedRows(), 2);
    });

    test('decodes a scalar result', () async {
      use((request, body) => _json(42));

      final result = await gateway.rpc('answer');

      expect(result.getShape(), PostgrestRpcShape.scalar);
      expect(result.getScalar(), 42);
      expect(result.getAffectedRows(), 1);
    });

    test('decodes a list of scalar values', () async {
      use((request, body) => _json([1, 2, 3]));

      final result = await gateway.rpc('numbers');

      expect(result.getShape(), PostgrestRpcShape.valueList);
      expect(result.getValues(), [1, 2, 3]);
    });

    test('translates an error status into a Jetleaf exception', () async {
      use(
        (request, body) => _json(
          {'message': 'function boom() does not exist', 'code': 'PGRST202'},
          status: 404,
        ),
      );

      await expectLater(
        gateway.rpc('boom'),
        throwsA(isA<DataAccessException>()),
      );
    });

    test('exposes the count header when a count is requested', () async {
      use(
        (request, body) => _json(
          [
            {'id': 1},
          ],
          headers: {'content-range': '0-0/7'},
        ),
      );

      final result = await gateway.rpc('list_todos', count: true);

      expect(result.getCount(), 7);
      expect(result.getRows(), [
        {'id': 1},
      ]);
      expect(transport.requests.single.headers['Prefer'], contains('count=exact'));
    });

    test('planned count mode sends Prefer count=planned', () async {
      use(
        (request, body) => _json(
          [
            {'id': 1},
          ],
          headers: {'content-range': '0-0/3'},
        ),
      );

      final result = await gateway.rpc(
        'list_todos',
        countMode: PostgrestCountMode.planned,
      );

      expect(result.getCount(), 3);
      expect(transport.requests.single.headers['Prefer'], contains('count=planned'));
    });

    test('estimated count mode sends Prefer count=estimated', () async {
      use(
        (request, body) => _json(
          [
            {'id': 1},
          ],
          headers: {'content-range': '0-0/4'},
        ),
      );

      final result = await gateway.rpc(
        'list_todos',
        countMode: PostgrestCountMode.estimated,
      );

      expect(result.getCount(), 4);
      expect(transport.requests.single.headers['Prefer'], contains('count=estimated'));
    });

    test('sends no count header by default', () async {
      use(
        (request, body) => _json([
          {'id': 1},
        ]),
      );

      await gateway.rpc('list_todos');

      expect(transport.requests.single.headers['Prefer'], isNull);
    });

    test('head with a count mode reads the Content-Range header', () async {
      use(
        (request, body) => http.Response(
          '',
          200,
          headers: {'content-range': '0-0/9'},
        ),
      );

      final result = await gateway.rpc(
        'list_todos',
        countMode: PostgrestCountMode.exact,
        head: true,
      );

      expect(result.isEmpty(), isTrue);
      expect(result.getCount(), 9);

      final request = transport.requests.single;
      expect(request.method, 'HEAD');
      expect(request.headers['Prefer'], 'count=exact');
    });

    test('head with a count sends arguments as query parameters', () async {
      use(
        (request, body) => http.Response(
          '',
          200,
          headers: {'content-range': '*/2'},
        ),
      );

      final result = await gateway.rpc(
        'search_todos',
        parameters: {'term': 'a b'},
        countMode: PostgrestCountMode.planned,
        head: true,
      );

      expect(result.getCount(), 2);

      final request = transport.requests.single;
      expect(request.method, 'HEAD');
      expect(request.url.queryParameters['term'], 'a b');
      expect(request.headers['Prefer'], 'count=planned');
    });

    test('head count translates an error status', () async {
      use((request, body) => http.Response('', 404));

      await expectLater(
        gateway.rpc(
          'missing',
          countMode: PostgrestCountMode.exact,
          head: true,
        ),
        throwsA(isA<DataAccessException>()),
      );
    });

    test('read-only calls use GET with query parameters', () async {
      use(
        (request, body) => _json([
          {'id': 1},
        ]),
      );

      await gateway.rpc('search_todos', parameters: {'term': 'a b'}, readOnly: true);

      final request = transport.requests.single;
      expect(request.method, 'GET');
      expect(request.url.queryParameters['term'], 'a b');
    });

    test('head calls use HEAD and return an empty result', () async {
      use((request, body) => http.Response('', 200));

      final result = await gateway.rpc('noop', head: true);

      expect(result.isEmpty(), isTrue);
      expect(transport.requests.single.method, 'HEAD');
    });

    test('rejects a blank function name', () async {
      use((request, body) => _json(null));

      await expectLater(
        gateway.rpc('  '),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(transport.requests, isEmpty);
    });
  });

  group('PostgrestRpcResult', () {
    test('normalizes rows and exposes procedure values', () {
      final result = PostgrestRpcResult(
        data: [
          {'id': 1},
        ],
        count: 5,
      );

      expect(result.getShape(), PostgrestRpcShape.rows);
      expect(result.getProcedureValue(), [
        {'id': 1},
      ]);
      expect(result.getCount(), 5);
      expect(result, PostgrestRpcResult(data: [
        {'id': 1},
      ], count: 5));
    });

    test('typed accessors reject a mismatched shape', () {
      const result = PostgrestRpcResult(data: 7);

      expect(
        () => result.getRow(),
        throwsA(isA<IllegalStateException>()),
      );
      expect(
        () => result.getRows(),
        throwsA(isA<IllegalStateException>()),
      );
      expect(
        () => result.getValues(),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });
}

/// Encodes [body] as a JSON HTTP response.
http.Response _json(
  Object? body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json', ...headers},
);

/// An [http.Client] that records requests and answers from a callback.
final class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._respond);

  final http.Response Function(http.BaseRequest request, String body) _respond;
  final List<http.BaseRequest> requests = [];
  final List<String> bodies = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = request is http.Request ? request.body : '';
    requests.add(request);
    bodies.add(body);
    final response = _respond(request, body);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
      request: request,
    );
  }
}
