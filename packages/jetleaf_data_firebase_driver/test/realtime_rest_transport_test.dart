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
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/realtime.dart';
import 'package:test/test.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Configuration pointing at the production-shaped default Realtime host.
const FirebaseConfig _config = FirebaseConfig(
  projectId: 'demo',
  databaseUrl: 'https://demo-default-rtdb.firebaseio.com',
);

void main() {
  group('RealtimeRestTransport REST', () {
    test('set PUTs JSON at the .json path with the auth token', () async {
      late http.Request request;
      final transport = _transport((incoming) async {
        request = incoming;
        return http.Response('{"name":"Ada"}', 200);
      }, token: 'token-1');

      await transport.set('users/ada', {'name': 'Ada'});

      expect(request.method, 'PUT');
      expect(
        request.url.toString(),
        'https://demo-default-rtdb.firebaseio.com/users/ada.json?auth=token-1',
      );
      expect(jsonDecode(request.body), {'name': 'Ada'});
    });

    test('set with null writes JSON null, which deletes', () async {
      late http.Request request;
      final transport = _transport((incoming) async {
        request = incoming;
        return http.Response('null', 200);
      });

      await transport.set('users/ada', null);

      expect(request.body, 'null');
    });

    test('get decodes the JSON body', () async {
      final transport = _transport(
        (request) async => http.Response('{"name":"Ada"}', 200),
      );

      expect(await transport.get('users/ada'), {'name': 'Ada'});
    });

    test('get returns null for an empty body', () async {
      final transport = _transport((request) async => http.Response('', 204));

      expect(await transport.get('users/ada'), isNull);
    });

    test('update PATCHes the child map', () async {
      late http.Request request;
      final transport = _transport((incoming) async {
        request = incoming;
        return http.Response('{"age":36}', 200);
      });

      await transport.update('users/ada', {'age': 36});

      expect(request.method, 'PATCH');
      expect(jsonDecode(request.body), {'age': 36});
    });

    test('push POSTs and returns the generated key', () async {
      late http.Request request;
      final transport = _transport((incoming) async {
        request = incoming;
        return http.Response('{"name":"-INoQ"}', 200);
      });

      final key = await transport.push('messages', {'text': 'hi'});

      expect(request.method, 'POST');
      expect(key, '-INoQ');
    });

    test('push rejects a response without a key', () async {
      final push = _transport((request) async => http.Response('{}', 200));

      await expectLater(
        push.push('messages', {'text': 'hi'}),
        throwsA(isA<DataAccessException>()),
      );
    });

    test('remove DELETEs the path', () async {
      late http.Request request;
      final transport = _transport((incoming) async {
        request = incoming;
        return http.Response('null', 200);
      });

      await transport.remove('users/ada');

      expect(request.method, 'DELETE');
      expect(request.url.path, '/users/ada.json');
    });

    test('non-success status is translated', () async {
      final transport = _transport(
        (request) async => http.Response('Permission denied', 401),
      );

      await expectLater(
        transport.get('users'),
        throwsA(isA<DataAccessException>()),
      );
    });

    test('unsupported JSON values are rejected', () async {
      final transport = _transport(
        (request) async => http.Response('null', 200),
      );

      await expectLater(
        transport.set('users/ada', Object()),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('emulator URI carries ns and uses the emulator host', () async {
      late http.Request request;
      final transport = RealtimeRestTransport(
        config: const FirebaseConfig(
          projectId: 'demo',
          databaseEmulatorHost: 'localhost:9000',
        ),
        client: MockClient((incoming) async {
          request = incoming;
          return http.Response('null', 200);
        }),
      );

      await transport.get('users');

      expect(
        request.url.toString(),
        'http://localhost:9000/users.json?ns=demo-default-rtdb',
      );
    });

    test(
      'a trailing slash in the database URL does not double the path',
      () async {
        late http.Request request;
        final transport = RealtimeRestTransport(
          config: const FirebaseConfig(
            projectId: 'demo',
            databaseUrl: 'https://demo-default-rtdb.firebaseio.com/',
          ),
          client: MockClient((incoming) async {
            request = incoming;
            return http.Response('null', 200);
          }),
        );

        await transport.get('users');

        expect(request.url.path, '/users.json');
      },
    );

    test('close rejects later operations', () async {
      final transport = _transport(
        (request) async => http.Response('null', 200),
      );

      await transport.close();

      expect(
        () => transport.get('users'),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });

  group('RealtimeRestTransport listen', () {
    test('onValue emits the initial snapshot and merges patches', () async {
      final channel = _FakeChannel();
      Uri? socketUri;
      final transport = _channelTransport(channel, (uri) => socketUri = uri);

      final events = <RealtimeEvent>[];
      final subscription = transport.onValue('users').listen(events.add);

      final listen = await channel.fakeSink.nextFrame();
      expect((listen['d'] as Map)['a'], 'q');
      expect(((listen['d'] as Map)['b'] as Map)['p'], '/users');
      expect(socketUri!.path, '/.ws');
      expect(socketUri!.queryParameters['v'], '5');

      channel.emit({
        't': 'd',
        'd': {
          'a': 'd',
          'b': {
            'p': '/users',
            'd': {
              'ada': {'name': 'Ada'},
            },
          },
        },
      });
      await pumpEventQueue();
      expect(events, hasLength(1));
      expect(events.last.getPath(), 'users');
      expect(events.last.getValue(), {
        'ada': {'name': 'Ada'},
      });

      channel.emit({
        't': 'd',
        'd': {
          'a': 'm',
          'b': {
            'p': '/users',
            'd': {
              'ada': {'age': 36},
            },
          },
        },
      });
      await pumpEventQueue();
      // A merge (the wire `m` action) replaces each named child shallowly,
      // exactly like Firebase's update().
      expect(events.last.getValue(), {
        'ada': {'age': 36},
      });

      await subscription.cancel();
      final unlisten = await channel.fakeSink.nextFrame();
      expect((unlisten['d'] as Map)['a'], 'n');
      expect(((unlisten['d'] as Map)['b'] as Map)['p'], '/users');
    });

    test('onChild emits added, changed and removed events', () async {
      final channel = _FakeChannel();
      final transport = _channelTransport(channel, (uri) {});

      final events = <RealtimeChildEvent>[];
      final subscription = transport.onChild('users').listen(events.add);
      await channel.fakeSink.nextFrame();

      channel.emit({
        't': 'd',
        'd': {
          'a': 'd',
          'b': {
            'p': '/users',
            'd': {'ada': 1, 'bob': 2},
          },
        },
      });
      await pumpEventQueue();
      expect(events.map((event) => event.getType()), [
        RealtimeChildEventType.added,
        RealtimeChildEventType.added,
      ]);

      events.clear();
      channel.emit({
        't': 'd',
        'd': {
          'a': 'm',
          'b': {
            'p': '/users',
            'd': {'ada': 3},
          },
        },
      });
      await pumpEventQueue();
      expect(events.single.getType(), RealtimeChildEventType.changed);
      expect(events.single.getKey(), 'ada');
      expect(events.single.getValue(), 3);

      events.clear();
      channel.emit({
        't': 'd',
        'd': {
          'a': 'd',
          'b': {'p': '/users', 'd': null},
        },
      });
      await pumpEventQueue();
      expect(
        events.every(
          (event) => event.getType() == RealtimeChildEventType.removed,
        ),
        isTrue,
      );

      await subscription.cancel();
    });

    test('a failed listen reports a DataAccessException', () async {
      final channel = _FakeChannel();
      final transport = _channelTransport(channel, (uri) {});

      final errors = <Object>[];
      transport.onValue('users').listen((event) {}, onError: errors.add);
      final listen = await channel.fakeSink.nextFrame();

      channel.emit({
        't': 'd',
        'd': {
          'r': (listen['d'] as Map)['r'],
          'b': {'s': 'permission_denied', 'd': 'Permission denied'},
        },
      });
      await pumpEventQueue();

      expect(errors.single, isA<DataAccessException>());
    });

    test('auth frame is sent when a token is available', () async {
      final channel = _FakeChannel();
      final transport = _channelTransport(channel, (uri) {}, token: 'token-1');

      final subscription = transport.onValue('users').listen((event) {});
      final auth = await channel.fakeSink.nextFrame();
      final listen = await channel.fakeSink.nextFrame();

      expect((auth['d'] as Map)['a'], 'auth');
      expect(((auth['d'] as Map)['b'] as Map)['cred'], 'token-1');
      expect((listen['d'] as Map)['a'], 'q');

      await subscription.cancel();
    });
  });
}

/// Builds a REST transport over a [MockClient].
RealtimeRestTransport _transport(
  Future<http.Response> Function(http.Request request) handler, {
  String? token,
}) => RealtimeRestTransport(
  config: _config,
  client: MockClient(handler),
  accessToken: token == null ? null : () async => token,
);

/// Builds a transport whose listeners use [channel] and report the socket URI
/// to [onUri].
RealtimeRestTransport _channelTransport(
  _FakeChannel channel,
  void Function(Uri uri) onUri, {
  String? token,
}) => RealtimeRestTransport(
  config: _config,
  client: MockClient((request) async => http.Response('null', 200)),
  accessToken: token == null ? null : () async => token,
  channelFactory: (uri) async {
    onUri(uri);
    return channel;
  },
);

/// In-memory [WebSocketChannel] used to drive the wire protocol in tests.
final class _FakeChannel
    with StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  final StreamController<dynamic> _incoming = StreamController<dynamic>();
  final _FakeSink fakeSink = _FakeSink();

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => fakeSink;

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  Future<void> get ready => Future<void>.value();

  /// Delivers a server frame as JSON text.
  void emit(Object frame) => _incoming.add(jsonEncode(frame));
}

/// In-memory [WebSocketSink] that records client frames and lets tests await
/// the next one.
final class _FakeSink implements WebSocketSink {
  final List<Map<String, Object?>> _sent = [];
  final List<Completer<Map<String, Object?>>> _waiters = [];
  final Completer<void> _done = Completer<void>();

  /// Waits for (or immediately returns) the next frame sent by the transport.
  Future<Map<String, Object?>> nextFrame() {
    if (_sent.isNotEmpty) return Future.value(_sent.removeAt(0));
    final completer = Completer<Map<String, Object?>>();
    _waiters.add(completer);
    return completer.future;
  }

  @override
  void add(dynamic data) {
    final frame = jsonDecode(data as String) as Map<String, Object?>;
    if (_waiters.isNotEmpty) {
      _waiters.removeAt(0).complete(frame);
    } else {
      _sent.add(frame);
    }
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<dynamic> stream) async {}

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> get done => _done.future;
}
