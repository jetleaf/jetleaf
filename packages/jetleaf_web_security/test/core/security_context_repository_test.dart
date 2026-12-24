import 'dart:async';
import 'dart:io' as io;

import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

Authentication auth(String name) => UsernamePasswordAuthenticationToken.authenticated(
      principal: name,
    );

class _TrackingRequest extends MockServerHttpRequest {
  _TrackingRequest({super.session});

  final List<bool> createFlags = [];

  @override
  HttpSession? getSession([bool create = true]) {
    createFlags.add(create);
    return session;
  }
}

void main() {
  group('SecurityContextRepository', () {
    test('null repository never touches a session', () async {
      const repository = NullSecurityContextRepository();
      final request = MockServerHttpRequest();
      final response = MockServerHttpResponse();

      final loaded = await repository.loadDeferredContext(request).get();
      expect(loaded.authentication, isNull);

      await repository.saveContext(SecurityContext(auth('alice')), request, response);
      expect(request.session, isNull);
    });

    test('http session repository saves and loads a context', () async {
      final session = HttpSession.create();
      final request = MockServerHttpRequest(
        session: session,
        cookies: [HttpCookie(HttpSession.JSESSIONID, 'test-session')],
      );
      final response = MockServerHttpResponse();
      const repository = HttpSessionSecurityContextRepository();

      await repository.saveContext(SecurityContext(auth('alice')), request, response);

      expect(
        session.getAttribute(HttpSessionSecurityContextRepository.SECURITY_CONTEXT_KEY),
        isA<SecurityContext>(),
      );
      final loaded = await repository.loadDeferredContext(request).get();
      expect(loaded.authentication?.obtainName(), 'alice');
    });

    test('saving an empty context removes the session attribute', () async {
      final session = HttpSession.create();
      final request = MockServerHttpRequest(
        session: session,
        cookies: [HttpCookie(HttpSession.JSESSIONID, 'test-session')],
      );
      const repository = HttpSessionSecurityContextRepository();

      await repository.saveContext(SecurityContext(auth('alice')), request, MockServerHttpResponse());
      await repository.saveContext(SecurityContext(), request, MockServerHttpResponse());

      final loaded = await repository.loadDeferredContext(request).get();
      expect(loaded.authentication, isNull);
    });

    test('allowSessionCreation false never asks for a new session', () async {
      final request = _TrackingRequest();
      const repository = HttpSessionSecurityContextRepository(allowSessionCreation: false);

      await repository.saveContext(SecurityContext(auth('alice')), request, MockServerHttpResponse());

      expect(request.createFlags, [false]);
      expect(request.session, isNull);
    });

    test('allowSessionCreation false still writes to an existing session', () async {
      final session = HttpSession.create();
      final request = _TrackingRequest(session: session);
      const repository = HttpSessionSecurityContextRepository(allowSessionCreation: false);

      await repository.saveContext(SecurityContext(auth('alice')), request, MockServerHttpResponse());

      expect(request.createFlags, [false]);
      expect(
        session.getAttribute(HttpSessionSecurityContextRepository.SECURITY_CONTEXT_KEY),
        isA<SecurityContext>(),
      );
    });

    test('clearing an empty context does not create a session', () async {
      final request = _TrackingRequest();
      const repository = HttpSessionSecurityContextRepository();

      await repository.saveContext(SecurityContext(), request, MockServerHttpResponse());

      expect(request.createFlags, [false]);
      expect(request.session, isNull);
    });

    test('deferred context loads at most once', () async {
      var loads = 0;
      final deferred = DeferredSecurityContext(() async {
        loads++;
        return SecurityContext(auth('alice'));
      });

      await deferred.get();
      await deferred.get();

      expect(loads, 1);
      expect(deferred.isLoaded(), isTrue);
    });

    test('deferred context loads at most once under concurrent access', () async {
      var loads = 0;
      final gate = Completer<void>();
      final deferred = DeferredSecurityContext(() async {
        loads++;
        await gate.future;
        return SecurityContext(auth('alice'));
      });

      final first = deferred.get();
      final second = deferred.get();
      gate.complete();
      final results = await Future.wait([first, second]);

      expect(loads, 1);
      expect(identical(results[0], results[1]), isTrue);
    });

    test('a context saved through IoRequest is loaded on the next request', () async {
      final server = await io.HttpServer.bind(io.InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      const repository = HttpSessionSecurityContextRepository();
      final observed = <String?>[];
      final handled = Completer<void>();
      var requests = 0;

      server.listen((native) async {
        final request = IoRequest(native);
        final context = await repository.loadDeferredContext(request).get();
        observed.add(context.authentication?.obtainName());

        if (requests == 0) {
          expect(request.getSession(false), isNull);
          await repository.saveContext(
            SecurityContext(auth('alice')),
            request,
            MockServerHttpResponse(),
          );
        }

        requests++;
        await native.response.close();
        if (requests == 2) handled.complete();
      });

      final client = io.HttpClient();
      addTearDown(() => client.close(force: true));
      final uri = Uri.parse('http://127.0.0.1:${server.port}/');

      final firstResponse = await (await client.getUrl(uri)).close();
      final setCookie = firstResponse.headers[io.HttpHeaders.setCookieHeader];
      await firstResponse.drain();
      expect(setCookie, isNotNull);

      final sessionCookie = setCookie!.first.split(';').first;
      final secondRequest = await client.getUrl(uri);
      secondRequest.headers.set(io.HttpHeaders.cookieHeader, sessionCookie);
      final secondResponse = await secondRequest.close();
      await secondResponse.drain();

      await handled.future;

      expect(observed, [null, 'alice']);
    });
  });
}
