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

class _CountingStrategy implements SessionAuthenticationStrategy {
  int calls = 0;

  @override
  Future<void> onAuthentication(
    Authentication authentication,
    ServerHttpRequest request,
    ServerHttpResponse response,
  ) async {
    calls++;
  }
}

/// A request whose transport hands out a new session once the previous one is
/// invalidated, mirroring what `dart:io` does after [HttpSession.invalidate].
class _RotatingRequest extends MockServerHttpRequest {
  _RotatingRequest(HttpSession previous) : _previous = previous, super(session: previous);

  final HttpSession _previous;
  HttpSession? _current;

  @override
  HttpSession? getSession([bool create = true]) {
    final current = _current ?? _previous;
    if (current.isValid()) {
      _current = current;
      return current;
    }
    if (!create) return null;
    return _current = HttpSession.create();
  }
}

void main() {
  group('Session management', () {
    test('fixation protection invalidates the real session and expires the cookie when rotation fails', () async {
      final previous = HttpSession.create();
      previous.setAttribute('cart', 'abc');
      final request = MockServerHttpRequest(session: previous);
      final response = MockServerHttpResponse();

      await const ChangeSessionIdAuthenticationStrategy()
          .onAuthentication(auth('alice'), request, response);

      expect(previous.isValid(), isFalse);
      final cookie = response.getHeaders().getFirst(HttpHeaders.SET_COOKIE);
      expect(cookie, contains('JSESSIONID='));
      expect(cookie, contains('Max-Age=0'));
    });

    test('fixation protection migrates attributes onto a rotated session', () async {
      final previous = HttpSession.create();
      previous.setAttribute('cart', 'abc');
      final request = _RotatingRequest(previous);
      final response = MockServerHttpResponse();

      await const ChangeSessionIdAuthenticationStrategy()
          .onAuthentication(auth('alice'), request, response);

      expect(previous.isValid(), isFalse);
      final fresh = request.getSession(false);
      expect(fresh, isNotNull);
      expect(fresh!.getId(), isNot(previous.getId()));
      expect(fresh.getAttribute('cart'), 'abc');
      expect(response.getHeaders().getFirst(HttpHeaders.SET_COOKIE), isNull);
    });

    test('fixation protection rotates the dart:io session identifier', () async {
      final server = await io.HttpServer.bind(io.InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var requests = 0;
      String? oldId;
      String? newId;
      String? rotatedCookie;
      final handled = Completer<void>();

      server.listen((native) async {
        final request = IoRequest(native);

        if (requests == 0) {
          final session = request.getSession(true)!;
          session.setAttribute('cart', 'abc');
          oldId = session.getId();
        } else {
          final before = request.getSession(false)!;
          expect(before.getId(), oldId);

          await const ChangeSessionIdAuthenticationStrategy(
            cookieName: HttpSession.DARTSESSID,
          ).onAuthentication(auth('alice'), request, MockServerHttpResponse());

          final after = request.getSession(false)!;
          newId = after.getId();
          expect(after.getAttribute('cart'), 'abc');
        }

        requests++;
        await native.response.close();
        if (requests == 2) handled.complete();
      });

      final client = io.HttpClient();
      addTearDown(() => client.close(force: true));
      final uri = Uri.parse('http://127.0.0.1:${server.port}/');

      final first = await (await client.getUrl(uri)).close();
      final firstCookie = (first.headers['set-cookie'] ?? const <String>[])
          .firstWhere((value) => value.startsWith(HttpSession.DARTSESSID))
          .split(';')
          .first;
      await first.drain();

      final secondRequest = await client.getUrl(uri);
      secondRequest.headers.set('cookie', firstCookie);
      final second = await secondRequest.close();
      final rotatedCookies = (second.headers['set-cookie'] ?? const <String>[])
          .where((value) => value.startsWith(HttpSession.DARTSESSID))
          .toList();
      rotatedCookie = rotatedCookies.isEmpty ? null : rotatedCookies.first;
      await second.drain();

      await handled.future;

      expect(newId, isNotNull);
      expect(newId, isNot(oldId));
      expect(rotatedCookie, isNotNull);
      expect(rotatedCookie, contains(HttpSession.DARTSESSID));
      expect(rotatedCookie, isNot(contains(oldId!)));
    });

    test('composite strategy runs every delegate in order', () async {
      final first = _CountingStrategy();
      final second = _CountingStrategy();
      final composite = CompositeSessionAuthenticationStrategy([first, second]);

      await composite.onAuthentication(
        auth('alice'),
        MockServerHttpRequest(),
        MockServerHttpResponse(),
      );

      expect(first.calls, 1);
      expect(second.calls, 1);
    });

    test('null strategy does nothing', () async {
      await const NullAuthenticatedSessionStrategy().onAuthentication(
        auth('alice'),
        MockServerHttpRequest(),
        MockServerHttpResponse(),
      );
    });

    test('session registry tracks and expires sessions', () {
      final registry = SessionRegistry();
      final info = registry.registerNewSession('session-1', 'alice');

      expect(registry.obtainSessionInformation('session-1'), same(info));
      expect(registry.obtainAllSessions('alice'), hasLength(1));

      info.expire();
      expect(registry.obtainAllSessions('alice', includeExpired: true), hasLength(1));
      expect(registry.obtainAllSessions('alice'), isEmpty);
      expect(registry.obtainAllSessions('alice', includeExpired: true), isEmpty);
    });

    test('session registry evicts the oldest session at the configured limit', () {
      final registry = SessionRegistry(maxSessions: 2);
      final first = registry.registerNewSession('session-1', 'alice');
      first.lastRequest = DateTime.utc(2000);
      registry.registerNewSession('session-2', 'alice');
      registry.registerNewSession('session-3', 'alice');

      expect(registry.obtainSessionInformation('session-1'), isNull);
      expect(registry.obtainSessionInformation('session-2'), isNotNull);
      expect(registry.obtainSessionInformation('session-3'), isNotNull);
    });

    test('anonymous filter installs a token only when none exists', () async {
      final filter = AnonymousAuthenticationFilter();
      final request = MockServerHttpRequest();
      final response = MockServerHttpResponse();
      Authentication? observed;
      final next = RecordingFilterChain(
        onNext: (_, _) => observed =
            SecurityContextHolder.obtainContext().authentication,
      );

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(request, response, next),
      );

      expect(next.called, isTrue);
      expect(observed, isA<AnonymousAuthenticationToken>());
    });
  });
}
