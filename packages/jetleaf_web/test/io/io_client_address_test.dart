import 'dart:async';
import 'dart:io';

import 'package:jetleaf_web/io.dart';
import 'package:jetleaf_web/server.dart';
import 'package:test/test.dart';

import '../test_helpers.dart' show ensureTestAotRegisteredSync;

/// Binds a loopback server, sends one request and returns the server with the
/// [HttpRequest] captured by the handler.
///
/// The caller closes the server.
Future<(HttpServer, HttpRequest)> _capture({
  Map<String, String> headers = const {},
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final completer = Completer<HttpRequest>();

  server.listen((request) {
    if (!completer.isCompleted) completer.complete(request);
    request.drain().then((_) => request.response.close());
  });

  final client = HttpClient();
  final request = await client.openUrl(
    'GET',
    Uri.parse('http://127.0.0.1:${server.port}/'),
  );
  headers.forEach(request.headers.set);
  final response = await request.close();
  await response.drain();
  client.close();

  return (server, await completer.future);
}

void main() {
  ensureTestAotRegisteredSync();

  group('IoRequest client address', () {
    late HttpServer server;

    tearDown(() async {
      await server.close(force: true);
    });

    test('exposes the direct peer through ClientAddressAware', () async {
      final (s, request) = await _capture();
      server = s;

      final ioRequest = IoRequest(request);

      expect(ioRequest, isA<ClientAddressAware>());
      expect(ioRequest.getClientAddress(), equals('127.0.0.1'));
      expect(ioRequest.getRemoteAddress(), equals('127.0.0.1'));
    });

    test('Origin and X-Forwarded-For never change the peer', () async {
      final (s, request) = await _capture(headers: {
        'Origin': 'https://spoofed.example',
        'X-Forwarded-For': '10.0.0.1',
      });
      server = s;

      final ioRequest = IoRequest(request);

      expect(ioRequest.getOrigin(), equals('https://spoofed.example'));
      expect(ioRequest.getClientAddress(), equals('127.0.0.1'));
    });
  });
}
