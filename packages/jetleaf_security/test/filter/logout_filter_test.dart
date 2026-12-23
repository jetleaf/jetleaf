import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/src/filter/authentication/logout_filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import './authentication_test_support.dart';

final class _RecordingHandler implements LogoutHandler {
  final String name;
  final List<String> log;

  _RecordingHandler(this.name, this.log);

  @override
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) async {
    log.add(name);
  }
}

final class _RecordingSuccessHandler implements LogoutSuccessHandler {
  final List<String> log;

  _RecordingSuccessHandler(this.log);

  @override
  Future<void> onLogoutSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) async {
    log.add('success');
  }
}

final class _RecordingRememberMeServices implements RememberMeServices {
  List<String>? log;

  @override
  Future<void> logout(ServerHttpRequest request, ServerHttpResponse response, Authentication? authentication) async {
    log?.add('remember-me');
  }

  @override
  Future<Authentication?> autoLogin(ServerHttpRequest request, ServerHttpResponse response) async => null;

  @override
  Future<void> loginFail(ServerHttpRequest request, ServerHttpResponse response) async {}

  @override
  Future<void> loginSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication successfulAuthentication) async {}
}

void main() {
  group('LogoutFilter', () {
    test('runs handlers in order and finishes with the success handler', () async {
      final log = <String>[];
      final filter = LogoutFilter(
        logoutHandlers: [_RecordingHandler('first', log), _RecordingHandler('second', log)],
        logoutSuccessHandler: _RecordingSuccessHandler(log),
      );
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          MockServerHttpRequest(method: HttpMethod.POST, path: '/logout'),
          RedirectingResponse(),
          chain,
        ),
      );

      expect(log, ['first', 'second', 'success']);
      expect(chain.called, isFalse);
    });

    test('passes non-matching requests down the chain', () async {
      final filter = LogoutFilter();
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          MockServerHttpRequest(method: HttpMethod.GET, path: '/logout'),
          RedirectingResponse(),
          chain,
        ),
      );

      expect(chain.called, isTrue);
    });

    test('SecurityContextLogoutHandler invalidates the session and clears the context', () async {
      final session = HttpSession.create();
      const handler = SecurityContextLogoutHandler();

      await SecurityContextHolder.runWithContext(() async {
        SecurityContextHolder.getContext().authentication =
            UsernamePasswordAuthenticationToken.authenticated(principal: 'alice', authorities: const {});
        await handler.logout(MockServerHttpRequest(session: session), RedirectingResponse(), null);
        expect(session.isValid(), isFalse);
        expect(SecurityContextHolder.getContext().authentication, isNull);
      });
    });

    test('CookieClearingLogoutHandler expires each cookie', () async {
      final response = RedirectingResponse();
      await CookieClearingLogoutHandler(['SESSION', 'remember-me'])
          .logout(MockServerHttpRequest(), response, null);

      final cookies = response.getHeaders().getValuesAsList(HttpHeaders.SET_COOKIE).join(' ');
      expect(cookies, contains('SESSION='));
      expect(cookies, contains('remember-me='));
      expect(cookies, contains('Max-Age=0'));
    });

    test('RememberMeLogoutHandler delegates to the services', () async {
      final services = _RecordingRememberMeServices()..log = [];
      await RememberMeLogoutHandler(services).logout(MockServerHttpRequest(), RedirectingResponse(), null);
      expect(services.log, ['remember-me']);
    });

    test('SimpleUrlLogoutSuccessHandler redirects to the configured url', () async {
      final response = RedirectingResponse();
      await SimpleUrlLogoutSuccessHandler('/signin?logout')
          .onLogoutSuccess(MockServerHttpRequest(), response, null);
      expect(response.redirectedTo, '/signin?logout');
    });
  });
}
