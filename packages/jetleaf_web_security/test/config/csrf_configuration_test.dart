import 'package:jetleaf_web/jetleaf_web.dart' hide CorsConfiguration, CorsFilter, CsrfFilter, CsrfToken, CsrfTokenRepository;
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

void main() {
  group('CsrfConfiguration', () {
    test('defaults describe the double-submit policy', () {
      const config = CsrfConfiguration();

      expect(config.enabled, isTrue);
      expect(config.cookieName, 'XSRF-TOKEN');
      expect(config.headerName, 'X-XSRF-TOKEN');
      expect(config.parameterName, '_csrf');
      expect(config.ignoringRequestPaths, isEmpty);
      expect(config.ignoringRequestMatchers, isEmpty);
      expect(config.secure, isFalse);
      expect(config.cookiePath, '/');
      expect(config.cookieDomain, isNull);
      expect(config.cookieSameSite, 'Lax');
      expect(config.cookieHttpOnly, isFalse);
      expect(config.cookieMaxAge.isNegative, isTrue);
    });

    test('the disabled preset turns protection off', () {
      const config = CsrfConfiguration.disabled();
      expect(config.enabled, isFalse);
      expect(config.obtainEffectiveIgnoringMatchers(), isEmpty);
    });

    test('value equality covers policy fields', () {
      const a = CsrfConfiguration(cookieSameSite: 'Strict', secure: true);
      const b = CsrfConfiguration(cookieSameSite: 'Strict', secure: true);
      const c = CsrfConfiguration(cookieSameSite: 'Lax', secure: true);

      expect(a, equals(b));
      expect(a, isNot(equals(c)));
    });
  });

  group('effectiveIgnoringMatchers', () {
    test('an empty legacy prefix exempts nothing', () {
      const config = CsrfConfiguration(ignoringRequestPaths: ['']);
      expect(config.obtainEffectiveIgnoringMatchers(), isEmpty);
    });

    test('the root path matches only the root request', () {
      const config = CsrfConfiguration(ignoringRequestPaths: ['/']);
      final matchers = config.obtainEffectiveIgnoringMatchers();

      expect(matchers.any((m) => m.matches(MockServerHttpRequest(path: '/'))), isTrue);
      expect(matchers.any((m) => m.matches(MockServerHttpRequest(path: '/api/orders'))), isFalse);
    });

    test('legacy prefixes cover the exact path and subtree only', () {
      const config = CsrfConfiguration(ignoringRequestPaths: ['/api/webhook/']);
      final matchers = config.obtainEffectiveIgnoringMatchers();

      expect(matchers.any((m) => m.matches(MockServerHttpRequest(path: '/api/webhook'))), isTrue);
      expect(matchers.any((m) => m.matches(MockServerHttpRequest(path: '/api/webhook/events'))), isTrue);
      expect(matchers.any((m) => m.matches(MockServerHttpRequest(path: '/api/webhook_secret'))), isFalse);
    });

    test('explicit matchers keep their own semantics', () {
      final config = CsrfConfiguration(
        ignoringRequestMatchers: [PathPatternMatcher('/health'), PathPatternMatcher('/api/**', method: 'POST')],
      );
      final matchers = config.obtainEffectiveIgnoringMatchers();

      expect(matchers.any((m) => m.matches(MockServerHttpRequest(path: '/health'))), isTrue);
      expect(
        matchers.any((m) => m.matches(MockServerHttpRequest(method: HttpMethod.POST, path: '/api/orders'))),
        isTrue,
      );
      expect(
        matchers.any((m) => m.matches(MockServerHttpRequest(method: HttpMethod.GET, path: '/api/orders'))),
        isFalse,
      );
    });
  });
}
