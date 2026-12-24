import 'package:jetleaf_web_security/jetleaf_web_security.dart';
import 'package:test/test.dart';

void main() {
  group('Web security configuration values', () {
    test('configuration objects compare by value', () {
      const first = CorsConfiguration(allowedOrigins: ['https://app.example.com']);
      const second = CorsConfiguration(allowedOrigins: ['https://app.example.com']);

      expect(first, equals(second));
      expect(first.hashCode, equals(second.hashCode));
    });

  });
}
