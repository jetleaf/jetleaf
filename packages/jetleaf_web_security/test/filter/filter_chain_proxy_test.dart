import 'package:jetleaf_core/lang.dart' show IllegalStateException;
import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

final class _CountingFilter extends SecurityFilter {
  int count = 0;

  @override
  int get order => 0;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    count++;
    await chain.next(request, response);
  }
}

final class _ThrowingMatcher implements RequestMatcher {
  @override
  bool matches(ServerHttpRequest request) =>
      throw IllegalStateException('matcher failed');
}

void main() {
  group('FilterChainProxy', () {
    test('selects the first matching chain in order', () async {
      final first = SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/api/**'),
        filters: [],
        order: 0,
      );
      final second = SecurityFilterChain(
        requestMatcher: AnyRequestMatcher(),
        filters: [],
        order: 1,
      );
      final proxy = FilterChainProxy([second, first]);
      final next = RecordingFilterChain();

      await proxy.doFilter(
        MockServerHttpRequest(path: '/api/orders'),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isTrue);
      expect(proxy.chains.first, same(first));
    });

    test('denies when no chain matches', () async {
      final chain = SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/api/**'),
        filters: [],
      );
      final proxy = FilterChainProxy([chain]);
      final next = RecordingFilterChain();
      final response = MockServerHttpResponse();

      await proxy.doFilter(
        MockServerHttpRequest(path: '/health'),
        response,
        next,
      );

      expect(next.called, isFalse);
      expect(response.status, HttpStatus.FORBIDDEN);
    });

    test('keeps registration order for chains with equal order', () async {
      final first = SecurityFilterChain(requestMatcher: const AnyRequestMatcher(), filters: [], order: 5);
      final second = SecurityFilterChain(requestMatcher: const AnyRequestMatcher(), filters: [], order: 5);

      final forward = FilterChainProxy([first, second]).chains;
      expect(forward[0], same(first));
      expect(forward[1], same(second));

      final reversed = FilterChainProxy([second, first]).chains;
      expect(reversed[0], same(second));
      expect(reversed[1], same(first));
    });

    test('uses an external order distinct from the internal authentication slot', () {
      final proxy = FilterChainProxy([]);

      expect(proxy.order, SecurityFilterOrders.CHAIN_PROXY);
      expect(proxy.order, isNot(SecurityFilterOrders.AUTHENTICATION));
    });

    test('validates the request target before matching', () async {
      final chain = SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/health/**'),
        filters: [],
      );
      final proxy = FilterChainProxy([chain]);
      final next = RecordingFilterChain();
      final response = MockServerHttpResponse();

      await proxy.doFilter(
        MockServerHttpRequest(path: '/api//admin'),
        response,
        next,
      );

      expect(next.called, isFalse);
      expect(response.status, HttpStatus.BAD_REQUEST);
    });

    test('does not scan the query string for ambiguous segments', () async {
      final chain = SecurityFilterChain(filters: []);
      final proxy = FilterChainProxy([chain]);
      final next = RecordingFilterChain();

      await proxy.doFilter(
        MockServerHttpRequest(path: '/api/orders?redirect=%2e'),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isTrue);
    });

    test('runs a selected chain once per request', () async {
      final counter = _CountingFilter();
      final proxy = FilterChainProxy([
        SecurityFilterChain(filters: [counter]),
      ]);
      final request = MockServerHttpRequest(path: '/api/orders');

      await proxy.doFilter(request, MockServerHttpResponse(), RecordingFilterChain());
      await proxy.doFilter(request, MockServerHttpResponse(), RecordingFilterChain());

      expect(counter.count, 1);
    });

    test('clears the security context after a chain runs', () async {
      final chain = SecurityFilterChain(
        requestMatcher: const AnyRequestMatcher(),
        filters: [
          SecurityContextHolderFilter(),
        ],
      );
      final proxy = FilterChainProxy([chain]);

      await SecurityContextHolder.runWithContext(() async {
        await proxy.doFilter(
          MockServerHttpRequest(path: '/api/orders'),
          MockServerHttpResponse(),
          RecordingFilterChain(),
        );
        expect(SecurityContextHolder.obtainContext().authentication, isNull);
      });
    });

    test('clears the security context when a matcher throws', () async {
      final proxy = FilterChainProxy([
        SecurityFilterChain(requestMatcher: _ThrowingMatcher(), filters: []),
      ]);

      await SecurityContextHolder.runWithContext(() async {
        await expectLater(
          proxy.doFilter(
            MockServerHttpRequest(path: '/api/orders'),
            MockServerHttpResponse(),
            RecordingFilterChain(),
          ),
          throwsA(isA<IllegalStateException>()),
        );
        expect(SecurityContextHolder.obtainContext().authentication, isNull);
      }, SecurityContext(AnonymousAuthenticationToken()));
    });
  });
}
