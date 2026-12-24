import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

Authentication _auth(String name) =>
    UsernamePasswordAuthenticationToken.authenticated(principal: name);

final class _StubAuthenticationManager implements AuthenticationManager {
  @override
  Future<Authentication> authenticate(Authentication authentication) async =>
      authentication;
}

void main() {
  group('Session registry strategies', () {
    test('register records the authenticated session by principal name', () async {
      final registry = SessionRegistry();
      final session = HttpSession.create();
      addTearDown(session.invalidate);

      await RegisterSessionAuthenticationStrategy(registry).onAuthentication(
        _auth('alice'),
        MockServerHttpRequest(session: session),
        MockServerHttpResponse(),
      );

      final information = registry.obtainSessionInformation(session.getId());
      expect(information, isNotNull);
      expect(information!.principal, 'alice');
    });

    test('register ignores a request without a session', () async {
      final registry = SessionRegistry();

      await RegisterSessionAuthenticationStrategy(registry).onAuthentication(
        _auth('alice'),
        MockServerHttpRequest(),
        MockServerHttpResponse(),
      );

      expect(registry.obtainAllSessions('alice', includeExpired: true), isEmpty);
    });

    test('concurrency control expires the oldest session beyond the maximum', () async {
      final registry = SessionRegistry();
      final first = registry.registerNewSession('s1', 'alice')
        ..lastRequest = DateTime.utc(2000);
      final second = registry.registerNewSession('s2', 'alice')
        ..lastRequest = DateTime.utc(2001);
      final current = HttpSession.create();
      addTearDown(current.invalidate);

      await ConcurrentSessionControlAuthenticationStrategy(registry, maximumSessions: 2)
          .onAuthentication(_auth('alice'), MockServerHttpRequest(session: current), MockServerHttpResponse());

      expect(first.isExpired(), isTrue);
      expect(second.isExpired(), isFalse);
    });

    test('concurrency control is unlimited by default', () async {
      final registry = SessionRegistry();
      final first = registry.registerNewSession('s1', 'alice')
        ..lastRequest = DateTime.utc(2000);
      final second = registry.registerNewSession('s2', 'alice')
        ..lastRequest = DateTime.utc(2001);
      final current = HttpSession.create();
      addTearDown(current.invalidate);

      await ConcurrentSessionControlAuthenticationStrategy(registry)
          .onAuthentication(_auth('alice'), MockServerHttpRequest(session: current), MockServerHttpResponse());

      expect(first.isExpired(), isFalse);
      expect(second.isExpired(), isFalse);
    });

    test('concurrency control never expires the current session', () async {
      final registry = SessionRegistry();
      final current = HttpSession.create();
      addTearDown(current.invalidate);
      final tracked = registry.registerNewSession(current.getId(), 'alice');

      await ConcurrentSessionControlAuthenticationStrategy(registry, maximumSessions: 1)
          .onAuthentication(_auth('alice'), MockServerHttpRequest(session: current), MockServerHttpResponse());

      expect(tracked.isExpired(), isFalse);
    });
  });

  group('Session management filter', () {
    test('records the session of an authenticated request', () async {
      final registry = SessionRegistry();
      final session = HttpSession.create();
      addTearDown(session.invalidate);
      final filter = SessionManagementFilter(sessionRegistry: registry);
      final next = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(MockServerHttpRequest(session: session), MockServerHttpResponse(), next),
        SecurityContext(_auth('alice')),
      );

      expect(next.called, isTrue);
      expect(registry.obtainSessionInformation(session.getId())?.principal, 'alice');
    });

    test('touches an existing record instead of replacing it', () async {
      final registry = SessionRegistry();
      final session = HttpSession.create();
      addTearDown(session.invalidate);
      final tracked = registry.registerNewSession(session.getId(), 'alice')
        ..lastRequest = DateTime.utc(2000);
      final filter = SessionManagementFilter(sessionRegistry: registry);

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(MockServerHttpRequest(session: session), MockServerHttpResponse(), RecordingFilterChain()),
        SecurityContext(_auth('alice')),
      );

      expect(registry.obtainSessionInformation(session.getId()), same(tracked));
      expect(tracked.lastRequest.isAfter(DateTime.utc(2000)), isTrue);
    });

    test('invalidates an HTTP session whose registry record expired', () async {
      final registry = SessionRegistry();
      final session = HttpSession.create();
      final tracked = registry.registerNewSession(session.getId(), 'alice')..expire();
      final filter = SessionManagementFilter(sessionRegistry: registry);

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(MockServerHttpRequest(session: session), MockServerHttpResponse(), RecordingFilterChain()),
        SecurityContext(_auth('alice')),
      );

      expect(tracked.isExpired(), isTrue);
      expect(session.isValid(), isFalse);
      expect(registry.obtainSessionInformation(session.getId()), isNull);
    });

    test('ignores anonymous requests', () async {
      final registry = SessionRegistry();
      final session = HttpSession.create();
      addTearDown(session.invalidate);
      final filter = SessionManagementFilter(sessionRegistry: registry);

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(MockServerHttpRequest(session: session), MockServerHttpResponse(), RecordingFilterChain()),
        SecurityContext(AnonymousAuthenticationToken()),
      );

      expect(registry.obtainAllSessions('anonymous', includeExpired: true), isEmpty);
      expect(session.isValid(), isTrue);
    });
  });

  group('HttpSecurity session management DSL', () {
    test('maximumSessions configures concurrency control on the authentication filter', () {
      final chain = (HttpSecurity()
            ..sessionManagement((session) => session.maximumSessions(2))
            ..authenticationManager(_StubAuthenticationManager())
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();

      final filter = chain.filters.whereType<AuthenticationFilter>().single;
      final composite = filter.sessionAuthenticationStrategy;
      expect(composite, isA<CompositeSessionAuthenticationStrategy>());

      final concurrency = (composite as CompositeSessionAuthenticationStrategy)
          .delegates
          .whereType<ConcurrentSessionControlAuthenticationStrategy>()
          .single;
      expect(concurrency.maximumSessions, 2);
    });

    test('a stateful chain installs the session management filter; stateless does not', () {
      final stateful = (HttpSecurity()
            ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.ifRequired)))
          .build();
      final stateless = (HttpSecurity()
            ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.stateless)))
          .build();

      expect(stateful.filters.whereType<SessionManagementFilter>(), hasLength(1));
      expect(stateless.filters.whereType<SessionManagementFilter>(), isEmpty);
    });

    test('a shared SessionRegistry replaces the builder default', () {
      final shared = SessionRegistry(maxSessions: 5);
      final chain = (HttpSecurity()
            ..setSharedObject<SessionRegistry>(shared)
            ..sessionManagement((session) => session.sessionCreationPolicy(SessionCreationPolicy.ifRequired)))
          .build();

      final filter = chain.filters.whereType<SessionManagementFilter>().single;
      expect(filter.sessionRegistry, same(shared));
    });
  });
}
