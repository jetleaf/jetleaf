import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

void main() {
  group('Production hardening', () {
    test('firewall rejects ambiguous paths before the chain', () async {
      final chain = (HttpSecurity()
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();
      final response = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(method: HttpMethod.GET, path: '/api//admin/stats'),
        response,
        next,
      );

      expect(next.called, isFalse);
      expect(response.status, HttpStatus.BAD_REQUEST);
    });

    test('anonymous requests get an anonymous token in the context', () async {
      final manager = ProviderManager([
        JwtTokenProvider.hmac(secret: 'regression-test-signing-secret-32-bytes!'),
      ]);
      final chain = (HttpSecurity()
            ..authenticationManager(manager)
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();
      Authentication? observed;
      final next = RecordingFilterChain(
        onNext: (_, _) => observed =
            SecurityContextHolder.getContext().authentication,
      );

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(path: '/api/public/health'),
        MockServerHttpResponse(),
        next,
      );

      expect(observed, isA<AnonymousAuthenticationToken>());
    });

    test('CSRF ignore prefixes match on segment boundaries', () async {
      final chain = (HttpSecurity()
            ..csrf((csrf) => csrf.ignoringRequestMatchers(['/api/webhook']))
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();
      final response = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(
          method: HttpMethod.POST,
          path: '/api/webhook_secret',
        ),
        response,
        next,
      );

      expect(next.called, isFalse);
      expect(response.status, HttpStatus.FORBIDDEN);
    });

    test('.access(...) rules use the configured role hierarchy', () async {
      final jwt = JwtTokenProvider.hmac(
        secret: 'access-rule-test-signing-secret-32-bytes!',
      );
      final chain = (HttpSecurity()
            ..sessionManagement(
              (session) =>
                  session.sessionCreationPolicy(SessionCreationPolicy.stateless),
            )
            ..authenticationManager(ProviderManager([jwt]))
            ..roleHierarchy(RoleHierarchy('ROLE_ADMIN > ROLE_USER'))
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().access("hasRole('USER')"),
            ))
          .build();
      final token = jwt.generateAccessToken(
        subject: 'admin',
        roles: const ['ROLE_ADMIN'],
      );
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(
          path: '/api/admin/stats',
          headers: {'Authorization': 'Bearer $token'},
        ),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isTrue);
    });

    test('firewall rejects encoded, double-encoded and control-byte paths', () async {
      final chain = (HttpSecurity()
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();

      for (final path in [
        '/api/%2fadmin',
        '/api/%5cadmin',
        '/api/%3badmin',
        '/api/%25admin',
        '/api/%00admin',
        '/api/%0aadmin',
        '/api/%252e%252e/admin',
      ]) {
        final response = MockServerHttpResponse();
        final next = RecordingFilterChain();

        await FilterChainProxy([chain]).doFilter(
          MockServerHttpRequest(path: path),
          response,
          next,
        );

        expect(next.called, isFalse, reason: path);
        expect(response.status, HttpStatus.BAD_REQUEST, reason: path);
      }
    });

    test('firewall ignores query-string data', () async {
      final chain = (HttpSecurity()
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(path: '/api/orders?redirect=%2e'),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isTrue);
    });

    test('exception translation sits inside context and outside authentication', () {
      final order = ExceptionTranslationFilter().order;

      expect(order, greaterThan(SecurityFilterOrders.securityContextHolder));
      expect(order, lessThan(SecurityFilterOrders.authentication));
    });

    test('an anonymous access denial becomes a 401 challenge', () async {
      final response = MockServerHttpResponse();
      final chain = SecurityFilterChain(filters: [
        ExceptionTranslationFilter(),
        _ThrowingFilter(AccessDeniedException()),
      ]);

      await SecurityContextHolder.runWithContext(
        () => chain.doFilter(
          MockServerHttpRequest(path: '/api/orders'),
          response,
          RecordingFilterChain(),
        ),
        SecurityContext(AnonymousAuthenticationToken()),
      );

      expect(response.status, HttpStatus.UNAUTHORIZED);
      expect(response.getHeaders().getFirst('WWW-Authenticate'), contains('Bearer'));
    });

    test('an authenticated access denial becomes 403', () async {
      final response = MockServerHttpResponse();
      final chain = SecurityFilterChain(filters: [
        ExceptionTranslationFilter(),
        _ThrowingFilter(AccessDeniedException()),
      ]);
      final authentication = UsernamePasswordAuthenticationToken.authenticated(
        principal: 'bob',
        authorities: {const SimpleGrantedAuthority('ROLE_USER')},
      );

      await SecurityContextHolder.runWithContext(
        () => chain.doFilter(
          MockServerHttpRequest(path: '/api/orders'),
          response,
          RecordingFilterChain(),
        ),
        SecurityContext(authentication),
      );

      expect(response.status, HttpStatus.FORBIDDEN);
    });

    test('a committed response is not rewritten', () async {
      final response = _CommittedResponse();
      final chain = SecurityFilterChain(filters: [
        ExceptionTranslationFilter(),
        _ThrowingFilter(AccessDeniedException()),
      ]);

      await expectLater(
        chain.doFilter(
          MockServerHttpRequest(path: '/api/orders'),
          response,
          RecordingFilterChain(),
        ),
        throwsA(isA<AccessDeniedException>()),
      );

      expect(response.status, HttpStatus.OK);
    });

    test('hasAnyRole rules use the configured role hierarchy', () async {
      final jwt = JwtTokenProvider.hmac(
        secret: 'any-role-hierarchy-secret-32-bytes!',
      );
      final chain = (HttpSecurity()
            ..sessionManagement(
              (session) =>
                  session.sessionCreationPolicy(SessionCreationPolicy.stateless),
            )
            ..authenticationManager(ProviderManager([jwt]))
            ..roleHierarchy(RoleHierarchy('ROLE_ADMIN > ROLE_USER'))
            ..authorizeHttpRequests(
              (auth) => auth.anyRequest().hasAnyRole(['USER']),
            ))
          .build();
      final token = jwt.generateAccessToken(
        subject: 'admin',
        roles: const ['ROLE_ADMIN'],
      );
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(
          path: '/api/admin/stats',
          headers: {'Authorization': 'Bearer $token'},
        ),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isTrue);
    });

    test('an unmatched request is denied when no anyRequest rule exists', () async {
      final chain = (HttpSecurity()
            ..exceptionHandling(
              (exceptions) => exceptions
                  .authenticationEntryPoint(const BearerAuthenticationEntryPoint()),
            )
            ..authorizeHttpRequests(
              (auth) => auth.requestMatcher('/public/**').permitAll(),
            ))
          .build();
      final response = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await FilterChainProxy([chain]).doFilter(
        MockServerHttpRequest(path: '/private/secret'),
        response,
        next,
      );

      expect(next.called, isFalse);
      expect(response.status, HttpStatus.UNAUTHORIZED);
    });

    test('the authorization filter is driven by a delegating manager', () {
      final chain = (HttpSecurity()
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();

      expect(
        chain.filters.whereType<AuthorizationFilter>().single.delegatingManager,
        isA<RequestMatcherDelegatingAuthorizationManager>(),
      );
    });

    test('positioned filters contribute their delegate to chain equality', () {
      SecurityFilterChain chainWith(String tag) => (HttpSecurity()
            ..addFilterAfter(_TaggedFilter(tag), AuthorizationFilter))
          .build();

      expect(chainWith('first'), isNot(equals(chainWith('second'))));
    });

    test('anonymous context does not create an HTTP session', () async {
      final request = MockServerHttpRequest();
      const repository = HttpSessionSecurityContextRepository();

      await repository.saveContext(
        SecurityContext(AnonymousAuthenticationToken()),
        request,
        MockServerHttpResponse(),
      );

      expect(request.session, isNull);
    });
  });
}

final class _ThrowingFilter extends SecurityFilter {
  final Object error;

  _ThrowingFilter(this.error);

  @override
  int get order => 0;

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) async {
    throw error;
  }
}

final class _CommittedResponse extends MockServerHttpResponse {
  @override
  bool isCommitted() => true;
}

final class _TaggedFilter extends SecurityFilter {
  final String tag;

  _TaggedFilter(this.tag);

  @override
  int get order => 0;

  @override
  List<Object?> equalizedProperties() => [runtimeType, order, tag];

  @override
  Future<void> doFilter(
    ServerHttpRequest request,
    ServerHttpResponse response,
    FilterChain chain,
  ) =>
      chain.next(request, response);
}