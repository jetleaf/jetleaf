import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/src/filter/request/request_cache.dart';
import 'package:jetleaf_security/src/filter/request/request_cache_aware_filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import './authentication_test_support.dart';

void main() {
  group('SavedRequest', () {
    test('keeps parameters unmodifiable and compares by value', () {
      final first = SavedRequest(
        method: 'GET',
        requestUri: '/orders?page=2',
        parameters: {'page': ['2']},
      );
      final second = SavedRequest(
        method: 'GET',
        requestUri: '/orders?page=2',
        parameters: {'page': ['2']},
      );

      expect(first, second);
      expect(first.getParameterValues('page'), ['2']);
      expect(first.getParameterValues('missing'), isEmpty);
      expect(() => first.parameters['page'] = [], throwsUnsupportedError);
    });
  });

  group('HttpSessionRequestCache', () {
    test('saves, reads and removes a request from the session', () async {
      final session = HttpSession.create();
      final request = ParameterRequest(
        path: '/orders?page=2',
        session: session,
        parameters: {'page': ['2']},
      );
      const cache = HttpSessionRequestCache();

      await cache.saveRequest(request, RedirectingResponse());
      final saved = await cache.getRequest(request);
      expect(saved, isNotNull);
      expect(saved!.method, 'GET');
      expect(saved.requestUri, '/orders?page=2');
      expect(saved.getParameterValues('page'), ['2']);

      await cache.removeRequest(request);
      expect(await cache.getRequest(request), isNull);
    });

    test('does nothing without a session', () async {
      const cache = HttpSessionRequestCache();
      final request = MockServerHttpRequest();
      await cache.saveRequest(request, RedirectingResponse());
      expect(await cache.getRequest(request), isNull);
    });

    test('respects createSession: false', () async {
      const cache = HttpSessionRequestCache(createSession: false);
      final request = MockServerHttpRequest(session: null);
      await cache.saveRequest(request, RedirectingResponse());
      expect(await cache.getRequest(request), isNull);
    });
  });

  group('NullRequestCache', () {
    test('stores nothing', () async {
      const cache = NullRequestCache();
      final request = MockServerHttpRequest(session: HttpSession.create());
      await cache.saveRequest(request, RedirectingResponse());
      expect(await cache.getRequest(request), isNull);
    });
  });

  group('RequestCacheAwareFilter', () {
    test('exposes the saved request as an attribute and continues', () async {
      final session = HttpSession.create();
      final request = ParameterRequest(path: '/login', session: session);
      const cache = HttpSessionRequestCache();
      await cache.saveRequest(request, RedirectingResponse());

      final chain = RecordingFilterChain();
      await RequestCacheAwareFilter(requestCache: cache)
          .doFilter(request, RedirectingResponse(), chain);

      expect(request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE), isA<SavedRequest>());
      expect(chain.called, isTrue);
    });

    test('writes no attribute when nothing is cached', () async {
      final request = MockServerHttpRequest();
      final chain = RecordingFilterChain();
      await RequestCacheAwareFilter().doFilter(request, RedirectingResponse(), chain);
      expect(request.getAttribute(RequestCache.SAVED_REQUEST_ATTRIBUTE), isNull);
      expect(chain.called, isTrue);
    });
  });

  group('LoginUrlAuthenticationEntryPoint', () {
    test('saves the request and redirects to the login page', () async {
      final session = HttpSession.create();
      final request = ParameterRequest(path: '/orders', session: session);
      final response = RedirectingResponse();
      final entryPoint = LoginUrlAuthenticationEntryPoint(
        '/login',
        requestCache: const HttpSessionRequestCache(),
      );

      await entryPoint.commence(request, response, AuthenticationException('nope'));

      expect(response.redirectedTo, '/login');
      expect(
        await const HttpSessionRequestCache().getRequest(request),
        isA<SavedRequest>(),
      );
    });
  });
}
