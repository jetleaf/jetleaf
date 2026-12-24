import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:jetleaf_web/jetleaf_web.dart' hide CorsConfiguration;
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

void main() {
  group('SecurityFilterChain & HttpSecurity', () {
    late JwtTokenProvider jwtProvider;
    late SecurityFilterChain chain;

    setUp(() {
      jwtProvider = JwtTokenProvider.hmac(
        secret: 'integration-test-secret-key-32-bytes!',
      );
      final authManager = ProviderManager([jwtProvider]);

      chain = (HttpSecurity()
            ..csrf((c) => c.disable())
            ..cors((c) => c.configuration(
                  const CorsConfiguration(
                    allowedOrigins: ['https://app.example.com'],
                  ),
                ))
            ..sessionManagement(
              (s) => s.sessionCreationPolicy(SessionCreationPolicy.stateless),
            )
            ..authenticationManager(authManager)
            ..exceptionHandling(
              (exceptions) => exceptions
                  .authenticationEntryPoint(const BearerAuthenticationEntryPoint()),
            )
            ..authorizeHttpRequests((auth) {
              auth.requestMatchers(['/health', '/api/auth/**']).permitAll();
              auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
              auth.anyRequest().authenticated();
            }))
          .build();
    });

    test('allows permitAll routes without authentication and sets security headers', () async {
      final req = MockServerHttpRequest(path: '/health');
      final res = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(req, res, next);

      expect(next.called, isTrue);
      expect(res.status, equals(HttpStatus.OK));
      expect(res.getHeaders().getFirst('X-Content-Type-Options'), equals('nosniff'));
      expect(res.getHeaders().getFirst('X-Frame-Options'), equals('DENY'));
    });

    test('returns 401 Unauthorized when accessing protected route without token', () async {
      final req = MockServerHttpRequest(path: '/api/orders');
      final res = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(req, res, next);

      expect(next.called, isFalse);
      expect(res.status, equals(HttpStatus.UNAUTHORIZED));
      expect(res.getHeaders().getFirst('WWW-Authenticate'), contains('Bearer'));
    });

    test('returns 403 Forbidden when authenticated user lacks required role', () async {
      final token = jwtProvider.generateAccessToken(
        subject: 'bob',
        roles: ['ROLE_USER'],
      );
      final req = MockServerHttpRequest(
        path: '/api/admin/users',
        headers: {'Authorization': 'Bearer $token'},
      );
      final res = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(req, res, next);

      expect(next.called, isFalse);
      expect(res.status, equals(HttpStatus.FORBIDDEN));
    });

    test('allows authorized request and clears SecurityContext after completion', () async {
      final token = jwtProvider.generateAccessToken(
        subject: 'alice',
        roles: ['ROLE_ADMIN'],
      );
      final req = MockServerHttpRequest(
        path: '/api/admin/users',
        headers: {'Authorization': 'Bearer $token'},
      );
      final res = MockServerHttpResponse();
      String? observedPrincipal;
      final next = RecordingFilterChain(
        onNext: (_, _) {
          observedPrincipal = SecurityContextHolder.obtainContext().authentication?.obtainName();
        },
      );

      await FilterChainProxy([chain]).doFilter(req, res, next);

      expect(next.called, isTrue);
      expect(observedPrincipal, equals('alice'));
      expect(SecurityContextHolder.obtainContext().authentication, isNull);
    });

    test('handles CORS preflight OPTIONS request', () async {
      final req = MockServerHttpRequest(
        method: HttpMethod.OPTIONS,
        path: '/api/orders',
        headers: {
          'Origin': 'https://app.example.com',
          'Access-Control-Request-Method': 'POST',
        },
      );
      final res = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(req, res, next);

      expect(next.called, isFalse);
      expect(res.status, equals(HttpStatus.NO_CONTENT));
      expect(
        res.getHeaders().getFirst('Access-Control-Allow-Origin'),
        equals('https://app.example.com'),
      );
    });
  });

  group('SecurityFilterChain dispatch semantics', () {
    test('runs when registered directly, without a proxy', () async {
      final counter = _CountingFilter();
      final chain = SecurityFilterChain(filters: [counter]);

      await chain.doFilter(
        MockServerHttpRequest(path: '/api/orders'),
        MockServerHttpResponse(),
        RecordingFilterChain(),
      );

      expect(counter.count, 1);
    });

    test('the first matching directly registered chain wins exclusively', () async {
      final first = _CountingFilter();
      final second = _CountingFilter();
      final firstChain = SecurityFilterChain(filters: [first], order: 0);
      final secondChain = SecurityFilterChain(filters: [second], order: 1);
      final request = MockServerHttpRequest(path: '/api/orders');

      await firstChain.doFilter(request, MockServerHttpResponse(), RecordingFilterChain());
      await secondChain.doFilter(request, MockServerHttpResponse(), RecordingFilterChain());

      expect(first.count, 1);
      expect(second.count, 0);
    });

    test('keeps registration order for filters with equal order', () {
      final first = _CountingFilter();
      final second = _CountingFilter();

      final forward = SecurityFilterChain(filters: [first, second]).filters;
      expect(forward[0], same(first));
      expect(forward[1], same(second));

      final reversed = SecurityFilterChain(filters: [second, first]).filters;
      expect(reversed[0], same(second));
      expect(reversed[1], same(first));
    });

    test('a nested dispatch does not re-enter the running chain', () async {
      final reentrant = _ReentrantFilter();
      final chain = SecurityFilterChain(filters: [reentrant]);
      reentrant.owner = chain;
      final request = MockServerHttpRequest(path: '/api/orders');

      await chain.doFilter(request, MockServerHttpResponse(), RecordingFilterChain());

      expect(reentrant.count, 1);
    });

    test('removes the once-per-request marker after completion', () async {
      final chain = SecurityFilterChain(filters: [_CountingFilter()]);
      final request = MockServerHttpRequest(path: '/api/orders');

      await chain.doFilter(request, MockServerHttpResponse(), RecordingFilterChain());

      expect(
        request.getAttributeNames().where((name) => name.contains('.ran.')),
        isEmpty,
      );
    });
  });
}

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

final class _ReentrantFilter extends SecurityFilter {
  SecurityFilterChain? owner;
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
    if (count == 1) {
      await owner!.doFilter(request, response, chain);
    }
    await chain.next(request, response);
  }
}