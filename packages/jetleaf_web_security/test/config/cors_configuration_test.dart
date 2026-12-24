import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:test/test.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

void main() {
  group('CorsConfiguration', () {
    test('validate rejects wildcard origins with credentials', () {
      const config = CorsConfiguration(allowedOrigins: ['*'], allowCredentials: true);

      expect(config.validate, throwsA(isA<IllegalArgumentException>()));
    });

    test('validate accepts explicit origins with credentials', () {
      const config = CorsConfiguration(
        allowedOrigins: ['https://app.example.com'],
        allowCredentials: true,
      );

      expect(config.validate, returnsNormally);
    });

    test('validate accepts wildcard origins without credentials', () {
      const config = CorsConfiguration(allowedOrigins: ['*']);

      expect(config.validate, returnsNormally);
    });

    test('resolveAllowedOrigin matches exactly', () {
      const config = CorsConfiguration(allowedOrigins: ['https://app.example.com']);

      expect(config.resolveAllowedOrigin('https://app.example.com'), 'https://app.example.com');
      expect(config.resolveAllowedOrigin('https://evil.example'), isNull);
    });

    test('resolveAllowedOrigin echoes the origin for credentialed wildcards', () {
      // Resolving directly does not validate; the filter refuses this config.
      const config = CorsConfiguration(allowedOrigins: ['*'], allowCredentials: true);

      expect(config.resolveAllowedOrigin('https://any.example'), 'https://any.example');
    });

    test('resolveAllowedOrigin supports shell-style patterns', () {
      const config = CorsConfiguration(
        allowedOrigins: [],
        allowedOriginPatterns: ['https://*.example.com', 'http://localhost:?'],
      );

      expect(config.resolveAllowedOrigin('https://app.example.com'), 'https://app.example.com');
      expect(config.resolveAllowedOrigin('https://deep.app.example.com'), 'https://deep.app.example.com');
      expect(config.resolveAllowedOrigin('http://localhost:8'), 'http://localhost:8');
      expect(config.resolveAllowedOrigin('http://localhost:80'), isNull);
      expect(config.resolveAllowedOrigin('https://evil.test'), isNull);
    });

    test('resolveAllowedOrigin delegates to a custom matcher', () {
      const config = CorsConfiguration(
        allowedOrigins: ['https://tenant-a.example'],
        originMatcher: _TenantMatcher(),
      );

      expect(config.resolveAllowedOrigin('https://tenant-a.example'), 'https://tenant-a.example');
      expect(config.resolveAllowedOrigin('https://tenant-b.example'), 'https://tenant-b.example');
      expect(config.resolveAllowedOrigin('https://other.example'), isNull);
    });

    test('equality includes origin patterns and the matcher', () {
      const base = CorsConfiguration(allowedOrigins: ['https://app.example.com']);
      const withPattern = CorsConfiguration(
        allowedOrigins: ['https://app.example.com'],
        allowedOriginPatterns: ['https://*.example.com'],
      );
      const withMatcher = CorsConfiguration(
        allowedOrigins: ['https://app.example.com'],
        originMatcher: _TenantMatcher(),
      );

      expect(base, equals(const CorsConfiguration(allowedOrigins: ['https://app.example.com'])));
      expect(base, isNot(equals(withPattern)));
      expect(base, isNot(equals(withMatcher)));
    });
  });
}

final class _TenantMatcher implements CorsOriginMatcher {
  const _TenantMatcher();

  @override
  bool matches(String origin, CorsConfiguration configuration) =>
      origin.startsWith('https://tenant-') || configuration.allowedOrigins.contains(origin);
}
