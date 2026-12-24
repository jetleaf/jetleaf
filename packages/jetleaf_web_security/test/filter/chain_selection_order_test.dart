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

void main() {
  group('SecurityFilterChain selection order', () {
    test('a specific chain is ordered before a matcher-less fallback regardless of registration order', () {
      final fallback = SecurityFilterChain(filters: const []);
      final specific = SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/api/**'),
        filters: const [],
      );

      final fallbackFirst = FilterChainProxy([fallback, specific]).chains;
      expect(fallbackFirst[0], same(specific));
      expect(fallbackFirst[1], same(fallback));

      final specificFirst = FilterChainProxy([specific, fallback]).chains;
      expect(specificFirst[0], same(specific));
      expect(specificFirst[1], same(fallback));
    });

    test('an explicit order still outranks matcher specificity', () {
      final fallback = SecurityFilterChain(filters: const [], order: 0);
      final specific = SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/api/**'),
        filters: const [],
        order: 1,
      );

      expect(FilterChainProxy([specific, fallback]).chains.first, same(fallback));
    });

    test('equal-order specific chains keep registration order', () {
      final first = SecurityFilterChain(requestMatcher: PathPatternMatcher('/a/**'), filters: const []);
      final second = SecurityFilterChain(requestMatcher: PathPatternMatcher('/b/**'), filters: const []);

      final forward = FilterChainProxy([first, second]).chains;
      expect(forward[0], same(first));
      expect(forward[1], same(second));

      final reversed = FilterChainProxy([second, first]).chains;
      expect(reversed[0], same(second));
      expect(reversed[1], same(first));
    });

    test('equal-order fallback chains keep registration order', () {
      final first = SecurityFilterChain(filters: const []);
      final second = SecurityFilterChain(filters: const []);

      final forward = FilterChainProxy([first, second]).chains;
      expect(forward[0], same(first));
      expect(forward[1], same(second));

      final reversed = FilterChainProxy([second, first]).chains;
      expect(reversed[0], same(second));
      expect(reversed[1], same(first));
    });

    test('a fallback registered first does not shadow a later specific chain at request time', () async {
      final fallbackFilter = _CountingFilter();
      final specificFilter = _CountingFilter();
      final fallback = SecurityFilterChain(filters: [fallbackFilter]);
      final specific = SecurityFilterChain(
        requestMatcher: PathPatternMatcher('/api/**'),
        filters: [specificFilter],
      );
      final proxy = FilterChainProxy([fallback, specific]);

      await proxy.doFilter(
        MockServerHttpRequest(path: '/api/orders'),
        MockServerHttpResponse(),
        RecordingFilterChain(),
      );

      expect(specificFilter.count, 1);
      expect(fallbackFilter.count, 0);
    });

    test('isFallback reflects whether the chain declares a matcher', () {
      expect(SecurityFilterChain(filters: const []).isFallback(), isTrue);
      expect(
        SecurityFilterChain(requestMatcher: PathPatternMatcher('/api/**'), filters: const []).isFallback(),
        isFalse,
      );
    });
  });
}
