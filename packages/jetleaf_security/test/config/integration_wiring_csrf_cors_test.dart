import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

final class _FakeIntrospector implements OpaqueTokenIntrospector {
  @override
  Future<OAuth2TokenIntrospection> introspect(String token) async =>
      OAuth2TokenIntrospection(active: true, scopes: const {'read'});
}

void main() {
  group('CSRF DSL wiring', () {
    test('every CSRF option reaches the built configuration', () {
      final configurer = CsrfConfigurer()
        ..parameterName('_token')
        ..secure(true)
        ..cookiePath('/app')
        ..cookieDomain('example.com')
        ..cookieSameSite('Strict')
        ..cookieHttpOnly(true)
        ..cookieMaxAge(const Duration(hours: 1))
        ..ignoringRequestMatchers([
          PathPatternMatcher('/health'),
          '/legacy',
        ]);

      final config = configurer.build();

      expect(config.parameterName, '_token');
      expect(config.secure, isTrue);
      expect(config.cookiePath, '/app');
      expect(config.cookieDomain, 'example.com');
      expect(config.cookieSameSite, 'Strict');
      expect(config.cookieHttpOnly, isTrue);
      expect(config.cookieMaxAge, const Duration(hours: 1));
      expect(config.ignoringRequestPaths, ['/legacy']);
      expect(config.ignoringRequestMatchers, hasLength(1));
    });

    test('form login and logout exemptions survive a later csrf call', () {
      final http = HttpSecurity()
        ..formLogin()
        ..logout()
        ..csrf((_) {});

      final configurer = http.configurers.whereType<CsrfConfigurer>().single;
      final matchers = configurer.build().effectiveIgnoringMatchers;

      expect(matchers.any((m) => m.matches(MockServerHttpRequest(path: '/login'))), isTrue);
      expect(matchers.any((m) => m.matches(MockServerHttpRequest(path: '/logout'))), isTrue);
    });

    test('an explicit token repository and handler reach the CsrfFilter', () {
      final repository = SessionCsrfTokenRepository();
      final handler = XorCsrfTokenRequestHandler();
      final http = HttpSecurity()
        ..csrf((c) {
          c.tokenRepository(repository);
          c.requestHandler(handler);
        });

      final filter = http.build().filters.whereType<CsrfFilter>().single;

      expect(filter.tokenRepository, same(repository));
      expect(filter.requestHandler, same(handler));
    });
  });

  group('CORS DSL wiring', () {
    test('fluent setters rebuild the immutable policy', () {
      final configurer = CorsConfigurer()
        ..enable()
        ..allowedOrigins(['https://app.example.com'])
        ..allowedOriginPatterns(['https://*.example.com'])
        ..allowCredentials(true)
        ..exposedHeaders(['X-Total-Count'])
        ..maxAgeSeconds(60);

      final config = configurer.build();

      expect(config.allowedOrigins, ['https://app.example.com']);
      expect(config.allowedOriginPatterns, ['https://*.example.com']);
      expect(config.allowCredentials, isTrue);
      expect(config.exposedHeaders, ['X-Total-Count']);
      expect(config.maxAgeSeconds, 60);
      expect(config.resolveAllowedOrigin('https://deep.example.com'), 'https://deep.example.com');
    });
  });

  group('Headers DSL wiring', () {
    test('explicit writers reach the SecurityHeadersFilter', () {
      const writer = StaticHeaderWriter('X-Custom', 'value');
      final configurer = HeadersConfigurer()..headerWriter(writer);
      final builder = SecurityFilterChainBuilder()..headers(const SecurityHeadersConfig());

      configurer.configure(builder);

      final filter = builder.build().filters.whereType<SecurityHeadersFilter>().single;
      expect(filter.writers, [writer]);
    });
  });

  group('OAuth2 resource server DSL wiring', () {
    test('an opaque introspector installs its provider and converter', () {
      final http = HttpSecurity()
        ..oauth2ResourceServer((rs) => rs.opaqueToken(_FakeIntrospector()));

      final filter = http.build().filters.whereType<AuthenticationFilter>().single;
      final manager = filter.authenticationManager as ProviderManager;

      expect(manager.providers.whereType<OpaqueTokenAuthenticationProvider>(), hasLength(1));
      expect(filter.converters.first, isA<OpaqueTokenAuthenticationConverter>());
    });
  });
}
