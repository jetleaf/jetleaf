import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/src/filter/authentication/authentication_handlers.dart';
import 'package:jetleaf_security/src/filter/authentication/default_login_page_generating_filter.dart';
import 'package:jetleaf_security/src/filter/request/request_cache.dart';
import 'package:jetleaf_security/src/filter/authentication/username_password_authentication_filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import './authentication_test_support.dart';

final class _RecordingSuccessHandler implements AuthenticationSuccessHandler {
  Authentication? authentication;

  @override
  Future<void> onAuthenticationSuccess(ServerHttpRequest request, ServerHttpResponse response, Authentication authentication) async {
    this.authentication = authentication;
  }
}

final class _RecordingFailureHandler implements AuthenticationFailureHandler {
  AuthenticationException? exception;

  @override
  Future<void> onAuthenticationFailure(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) async {
    this.exception = exception;
  }
}

void main() {
  group('UsernamePasswordAuthenticationFilter', () {
    ParameterRequest login({String username = 'alice', String password = 'secret'}) => ParameterRequest(
          method: HttpMethod.POST,
          path: '/login',
          parameters: {
            'username': [username],
            'password': [password],
          },
        );

    test('authenticates a posted form and runs the success handler', () async {
      final manager = AcceptingAuthenticationManager();
      final success = _RecordingSuccessHandler();
      final filter = UsernamePasswordAuthenticationFilter(
        authenticationManager: manager,
        successHandler: success,
      );
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(() async {
        await filter.doFilter(login(), RedirectingResponse(), chain);
        expect(SecurityContextHolder.getContext().authentication, isNotNull);
      });

      expect(manager.calls, 1);
      expect(success.authentication, isNotNull);
      expect(chain.called, isFalse);
    });

    test('reports a rejection to the failure handler and clears the context', () async {
      final failure = _RecordingFailureHandler();
      final filter = UsernamePasswordAuthenticationFilter(
        authenticationManager: RejectingAuthenticationManager(),
        failureHandler: failure,
      );
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(() async {
        await filter.doFilter(login(), RedirectingResponse(), chain);
        expect(SecurityContextHolder.getContext().authentication, isNull);
      });

      expect(failure.exception, isA<BadCredentialsException>());
      expect(chain.called, isFalse);
    });

    test('passes a non-login request down the chain', () async {
      final manager = AcceptingAuthenticationManager();
      final filter = UsernamePasswordAuthenticationFilter(authenticationManager: manager);
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          MockServerHttpRequest(method: HttpMethod.GET, path: '/login'),
          RedirectingResponse(),
          chain,
        ),
      );

      expect(manager.calls, 0);
      expect(chain.called, isTrue);
    });

    test('passes a form without a password down the chain', () async {
      final manager = AcceptingAuthenticationManager();
      final filter = UsernamePasswordAuthenticationFilter(authenticationManager: manager);
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          ParameterRequest(method: HttpMethod.POST, path: '/login', parameters: {
            'username': ['alice'],
          }),
          RedirectingResponse(),
          chain,
        ),
      );

      expect(manager.calls, 0);
      expect(chain.called, isTrue);
    });
  });

  group('DefaultLoginPageGeneratingFilter', () {
    test('renders a form and terminates the chain', () async {
      final response = RedirectingResponse();
      final chain = RecordingFilterChain();

      await SecurityContextHolder.runWithContext(
        () => DefaultLoginPageGeneratingFilter().doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login'),
          response,
          chain,
        ),
      );

      expect(chain.called, isFalse);
      expect(response.status, HttpStatus.OK);
      expect(response.getHeaders().getContentType()?.toString(), contains('text/html'));
      expect(response.bodyAsString, contains('action="/login"'));
      expect(response.bodyAsString, contains('name="username"'));
      expect(response.bodyAsString, contains('name="password"'));
    });

    test('passes through an authenticated request', () async {
      final chain = RecordingFilterChain();
      await SecurityContextHolder.runWithContext(() async {
        SecurityContextHolder.getContext().authentication =
            UsernamePasswordAuthenticationToken.authenticated(principal: 'alice', authorities: const {});
        await DefaultLoginPageGeneratingFilter().doFilter(
          MockServerHttpRequest(method: HttpMethod.GET, path: '/login'),
          RedirectingResponse(),
          chain,
        );
      });
      expect(chain.called, isTrue);
    });

    test('shows an error notice when the error parameter is present', () async {
      final response = RedirectingResponse();
      await SecurityContextHolder.runWithContext(
        () => DefaultLoginPageGeneratingFilter().doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login', parameters: {
            'error': ['1'],
          }),
          response,
          RecordingFilterChain(),
        ),
      );
      expect(response.bodyAsString, contains('Invalid credentials'));
    });
  });

  group('SavedRequestAwareAuthenticationSuccessHandler', () {
    test('redirects to the saved request and clears it', () async {
      final request = MockServerHttpRequest(path: '/login');
      request.setAttribute(
        RequestCache.SAVED_REQUEST_ATTRIBUTE,
        SavedRequest(method: 'GET', requestUri: '/orders?page=2'),
      );
      final response = RedirectingResponse();
      final handler = SavedRequestAwareAuthenticationSuccessHandler(defaultTargetUrl: '/home');

      await handler.onAuthenticationSuccess(
        request,
        response,
        UsernamePasswordAuthenticationToken.authenticated(principal: 'alice', authorities: const {}),
      );

      expect(response.redirectedTo, '/orders?page=2');
      expect(request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE), isNull);
    });

    test('falls back to the default target', () async {
      final response = RedirectingResponse();
      await SavedRequestAwareAuthenticationSuccessHandler(defaultTargetUrl: '/home').onAuthenticationSuccess(
        MockServerHttpRequest(),
        response,
        UsernamePasswordAuthenticationToken.authenticated(principal: 'alice', authorities: const {}),
      );
      expect(response.redirectedTo, '/home');
    });
  });
}
