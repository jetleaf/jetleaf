import 'dart:async';
import 'dart:io';

import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

/// Starts a server and runs [handler] for each incoming request.
Future<HttpServer> _serve(Future<void> Function(HttpRequest request) handler) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    await handler(request);
  });
  return server;
}

Uri _uri(HttpServer server) => Uri.parse('http://127.0.0.1:${server.port}/');

void main() {
  group('IoRequest sessions', () {
    test('getSession(false) does not create a session', () async {
      final seen = Completer<void>();
      final server = await _serve((native) async {
        final request = IoRequest(native);
        expect(request.getSession(false), isNull);
        await native.response.close();
        seen.complete();
      });
      addTearDown(() => server.close(force: true));

      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final response = await (await client.getUrl(_uri(server))).close();
      final cookies = response.headers['set-cookie'] ?? const <String>[];
      await response.drain();
      await seen.future;

      expect(cookies.where((cookie) => cookie.startsWith(HttpSession.DARTSESSID)), isEmpty);
    });

    test('attributes written through one wrapper are visible through the next', () async {
      final checked = Completer<void>();
      final server = await _serve((native) async {
        final request = IoRequest(native);

        final first = request.getSession(true);
        expect(first, isNotNull);
        first!.setAttribute('cart', 'abc');

        final second = request.getSession(true);
        expect(identical(first, second), isTrue);
        expect(second!.getAttribute('cart'), 'abc');

        // A brand-new wrapper over the same native session sees the value too.
        final independent = HttpSession.fromIoHttpSession(native.session);
        expect(independent.getAttribute('cart'), 'abc');
        independent.setAttribute('cart', 'xyz');
        expect(first.getAttribute('cart'), 'xyz');

        await native.response.close();
        checked.complete();
      });
      addTearDown(() => server.close(force: true));

      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final response = await (await client.getUrl(_uri(server))).close();
      await response.drain();
      await checked.future;
    });

    test('a session attribute survives into the next request via the native cookie', () async {
      final handled = Completer<void>();
      var requests = 0;
      final server = await _serve((native) async {
        final request = IoRequest(native);

        if (requests == 0) {
          expect(request.getSession(false), isNull);
          request.getSession(true)!.setAttribute('user', 'alice');
        } else {
          final session = request.getSession(false);
          expect(session, isNotNull);
          expect(session!.getAttribute('user'), 'alice');
          expect(request.getRemoteAddress(), '127.0.0.1');
        }

        requests++;
        await native.response.close();
        if (requests == 2) handled.complete();
      });
      addTearDown(() => server.close(force: true));

      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final first = await (await client.getUrl(_uri(server))).close();
      final setCookie = first.headers['set-cookie'];
      await first.drain();
      expect(setCookie, isNotNull);

      final cookie = setCookie!.firstWhere((value) => value.startsWith(HttpSession.DARTSESSID)).split(';').first;
      final secondRequest = await client.getUrl(_uri(server));
      secondRequest.headers.set('cookie', cookie);
      await (await secondRequest.close()).drain();

      await handled.future;
    });

    test('getRemoteAddress reports the direct peer', () async {
      final checked = Completer<void>();
      final server = await _serve((native) async {
        final request = IoRequest(native);
        expect(request.getRemoteAddress(), '127.0.0.1');
        expect(request.getConnection()?.remoteAddress.address, '127.0.0.1');
        await native.response.close();
        checked.complete();
      });
      addTearDown(() => server.close(force: true));

      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      await (await (await client.getUrl(_uri(server))).close()).drain();
      await checked.future;
    });
  });
}
