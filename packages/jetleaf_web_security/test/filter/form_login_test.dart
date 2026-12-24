import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import './authentication_test_support.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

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

/// Resolves the framework login template from the package resources.
///
/// Plain unit tests run without the AOT asset registry, so the default
/// asset builder cannot find `resources/security/login.html`; this builder
/// serves the resource file directly, mirroring the in-memory builders used
/// by the JTL tests.
final class _LoginPageAssetBuilder implements AssetBuilder {
  static const List<String> _CANDIDATES = [
    'resources/security/login.html',
    'packages/jetleaf_web_security/resources/security/login.html',
  ];

  @override
  AssetPathResource build(String template) {
    for (final candidate in _CANDIDATES) {
      if (File(candidate).existsSync()) {
        return AssetPathResource.file(candidate);
      }
    }
    return AssetPathResource.file(_CANDIDATES.first);
  }

  @override
  List<Object?> equalizedProperties() => [_LoginPageAssetBuilder];
}

DefaultLoginPageGeneratingFilter _loginFilter({
  bool includeRememberMe = false,
  String usernameParameter = 'username',
}) =>
    DefaultLoginPageGeneratingFilter(
      jtl: JtlFactory(assetBuilder: _LoginPageAssetBuilder()),
      template: JtlTemplate.create(),
      includeRememberMe: includeRememberMe,
      usernameParameter: usernameParameter,
    );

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
        expect(SecurityContextHolder.obtainContext().authentication, isNotNull);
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
        expect(SecurityContextHolder.obtainContext().authentication, isNull);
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
        () => _loginFilter().doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login'),
          response,
          chain,
        ),
      );

      expect(chain.called, isFalse);
      expect(response.status, HttpStatus.OK);
      expect(response.getHeaders().getContentType()?.toString(), contains('text/html'));
      expect(response.obtainBodyAsString(), contains('action="/login"'));
      expect(response.obtainBodyAsString(), contains('name="username"'));
      expect(response.obtainBodyAsString(), contains('name="password"'));
    });

    test('passes through an authenticated request', () async {
      final chain = RecordingFilterChain();
      await SecurityContextHolder.runWithContext(() async {
        SecurityContextHolder.obtainContext().authentication =
            UsernamePasswordAuthenticationToken.authenticated(principal: 'alice', authorities: const {});
        await _loginFilter().doFilter(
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
        () => _loginFilter().doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login', parameters: {
            'error': ['1'],
          }),
          response,
          RecordingFilterChain(),
        ),
      );
      expect(response.obtainBodyAsString(), contains('Invalid credentials'));
    });

    test('shows the signed-out notice when the logout parameter is present', () async {
      final response = RedirectingResponse();
      await SecurityContextHolder.runWithContext(
        () => _loginFilter().doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login', parameters: {
            'logout': ['1'],
          }),
          response,
          RecordingFilterChain(),
        ),
      );
      expect(response.obtainBodyAsString(), contains('You have been signed out.'));
      expect(response.obtainBodyAsString(), isNot(contains('Invalid credentials')));
    });

    test('renders the remember-me checkbox only when requested', () async {
      final withRememberMe = RedirectingResponse();
      await SecurityContextHolder.runWithContext(
        () => _loginFilter(includeRememberMe: true).doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login'),
          withRememberMe,
          RecordingFilterChain(),
        ),
      );
      expect(withRememberMe.obtainBodyAsString(), contains('name="remember-me"'));

      final withoutRememberMe = RedirectingResponse();
      await SecurityContextHolder.runWithContext(
        () => _loginFilter().doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login'),
          withoutRememberMe,
          RecordingFilterChain(),
        ),
      );
      expect(withoutRememberMe.obtainBodyAsString(), isNot(contains('name="remember-me"')));
    });

    test('escapes field names echoed into the page', () async {
      final response = RedirectingResponse();
      await SecurityContextHolder.runWithContext(
        () => _loginFilter(usernameParameter: 'x"><script>alert(1)</script>').doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login'),
          response,
          RecordingFilterChain(),
        ),
      );
      expect(response.obtainBodyAsString(), contains('&lt;script&gt;'));
      expect(response.obtainBodyAsString(), isNot(contains('<script>alert(1)</script>')));
    });

    test('re-renders per request instead of serving the first render', () async {
      final filter = _loginFilter();
      final errorResponse = RedirectingResponse();
      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login', parameters: {
            'error': ['1'],
          }),
          errorResponse,
          RecordingFilterChain(),
        ),
      );
      expect(errorResponse.obtainBodyAsString(), contains('Invalid credentials'));

      final plainResponse = RedirectingResponse();
      await SecurityContextHolder.runWithContext(
        () => filter.doFilter(
          ParameterRequest(method: HttpMethod.GET, path: '/login'),
          plainResponse,
          RecordingFilterChain(),
        ),
      );
      expect(plainResponse.obtainBodyAsString(), isNot(contains('Invalid credentials')));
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
