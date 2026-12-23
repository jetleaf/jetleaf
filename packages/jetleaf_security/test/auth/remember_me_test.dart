import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/src/filter/authentication/remember_me_authentication_filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import '../filter/authentication_test_support.dart';

String _cookieValue(ServerHttpResponse response, [String name = 'remember-me']) {
  final header = response.getHeaders().getValuesAsList(HttpHeaders.SET_COOKIE).firstWhere(
        (value) => value.startsWith('$name='),
      );
  return header.substring(name.length + 1).split(';').first;
}

void main() {
  final user = SecurityUser(
    username: 'alice',
    password: 'stored-hash',
    authorities: const {},
  );
  final users = InMemoryUserDetailsManager([user]);

  group('TokenBasedRememberMeServices', () {
    test('issues a cookie and restores the identity from it', () async {
      final services = TokenBasedRememberMeServices('a-long-key', users);
      final response = RedirectingResponse();
      final loginRequest = ParameterRequest(parameters: {
        'remember-me': ['true'],
      });

      await services.loginSuccess(
        loginRequest,
        response,
        UsernamePasswordAuthenticationToken.authenticated(principal: user, authorities: const {}),
      );

      final value = _cookieValue(response);
      final autoRequest = MockServerHttpRequest(cookies: [HttpCookie('remember-me', value)]);
      final authentication = await services.autoLogin(autoRequest, RedirectingResponse());

      expect(authentication, isA<RememberMeAuthenticationToken>());
      expect(authentication!.name, 'alice');
    });

    test('rejects a tampered cookie and clears it', () async {
      final services = TokenBasedRememberMeServices('a-long-key', users);
      final response = RedirectingResponse();
      await services.loginSuccess(
        ParameterRequest(parameters: {
          'remember-me': ['true'],
        }),
        response,
        UsernamePasswordAuthenticationToken.authenticated(principal: user, authorities: const {}),
      );

      final value = _cookieValue(response);
      final tampered = '${value.substring(0, value.length - 1)}x';
      final clearResponse = RedirectingResponse();
      final authentication = await services.autoLogin(
        MockServerHttpRequest(cookies: [HttpCookie('remember-me', tampered)]),
        clearResponse,
      );

      expect(authentication, isNull);
      expect(clearResponse.getHeaders().getValuesAsList(HttpHeaders.SET_COOKIE), isNotEmpty);
    });

    test('rejects an expired cookie', () async {
      final services = TokenBasedRememberMeServices(
        'a-long-key',
        users,
        tokenValidity: const Duration(milliseconds: -1),
      );
      final response = RedirectingResponse();
      await services.loginSuccess(
        ParameterRequest(parameters: {
          'remember-me': ['true'],
        }),
        response,
        UsernamePasswordAuthenticationToken.authenticated(principal: user, authorities: const {}),
      );

      final value = _cookieValue(response);
      expect(
        await services.autoLogin(
          MockServerHttpRequest(cookies: [HttpCookie('remember-me', value)]),
          RedirectingResponse(),
        ),
        isNull,
      );
    });

    test('clears the cookie when the user did not ask to be remembered', () async {
      final services = TokenBasedRememberMeServices('a-long-key', users);
      final response = RedirectingResponse();
      await services.loginSuccess(
        ParameterRequest(),
        response,
        UsernamePasswordAuthenticationToken.authenticated(principal: user, authorities: const {}),
      );
      expect(response.getHeaders().getValuesAsList(HttpHeaders.SET_COOKIE).join(' '), contains('Max-Age=0'));
    });
  });

  group('PersistentTokenBasedRememberMeServices', () {
    test('rotates the token so an old cookie stops working', () async {
      final repository = InMemoryTokenRepositoryImpl();
      final services = PersistentTokenBasedRememberMeServices('a-long-key', users, repository);
      final loginResponse = RedirectingResponse();

      await services.loginSuccess(
        ParameterRequest(parameters: {
          'remember-me': ['true'],
        }),
        loginResponse,
        UsernamePasswordAuthenticationToken.authenticated(principal: user, authorities: const {}),
      );

      final firstCookie = _cookieValue(loginResponse);
      final rotationResponse = RedirectingResponse();
      final firstLogin = await services.autoLogin(
        MockServerHttpRequest(cookies: [HttpCookie('remember-me', firstCookie)]),
        rotationResponse,
      );
      expect(firstLogin, isNotNull);

      final rotatedCookie = _cookieValue(rotationResponse);
      expect(rotatedCookie, isNot(firstCookie));

      expect(
        await services.autoLogin(
          MockServerHttpRequest(cookies: [HttpCookie('remember-me', firstCookie)]),
          RedirectingResponse(),
        ),
        isNull,
      );
      expect(
        await services.autoLogin(
          MockServerHttpRequest(cookies: [HttpCookie('remember-me', rotatedCookie)]),
          RedirectingResponse(),
        ),
        isNotNull,
      );
    });

    test('creates, rotates and removes records', () async {
      final repository = InMemoryTokenRepositoryImpl();
      final token = RememberMeToken(
        username: 'alice',
        series: 'series-1',
        tokenValue: 'token-1',
        date: DateTime.now(),
      );

      await repository.createNewToken(token);
      expect((await repository.getTokenForSeries('series-1'))?.tokenValue, 'token-1');

      await repository.updateToken('series-1', 'token-2', DateTime.now());
      expect((await repository.getTokenForSeries('series-1'))?.tokenValue, 'token-2');

      await repository.removeUserTokens('alice');
      expect(await repository.getTokenForSeries('series-1'), isNull);
    });
  });

  group('RememberMeAuthenticationFilter', () {
    test('installs the remembered identity and marks it as not fully authenticated', () async {
      final services = TokenBasedRememberMeServices('a-long-key', users);
      final response = RedirectingResponse();
      await services.loginSuccess(
        ParameterRequest(parameters: {
          'remember-me': ['true'],
        }),
        response,
        UsernamePasswordAuthenticationToken.authenticated(principal: user, authorities: const {}),
      );
      final value = _cookieValue(response);

      final filter = RememberMeAuthenticationFilter(rememberMeServices: services);
      final chain = RecordingFilterChain();
      await SecurityContextHolder.runWithContext(() async {
        await filter.doFilter(
          MockServerHttpRequest(cookies: [HttpCookie('remember-me', value)]),
          RedirectingResponse(),
          chain,
        );
        final authentication = SecurityContextHolder.getContext().authentication;
        expect(authentication, isA<RememberMeAuthenticationToken>());
        const resolver = AuthenticationTrustResolverImpl();
        expect(resolver.isRememberMe(authentication), isTrue);
        expect(resolver.isFullyAuthenticated(authentication), isFalse);
      });

      expect(chain.called, isTrue);
    });
  });
}
