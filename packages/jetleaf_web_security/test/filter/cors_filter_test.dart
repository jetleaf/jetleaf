import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_web/jetleaf_web.dart' hide CorsConfiguration, CorsFilter, CsrfFilter;
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

MockServerHttpRequest _request({
  HttpMethod? method,
  Map<String, String> headers = const {},
  String path = '/api/orders',
}) =>
    MockServerHttpRequest(method: method, path: path, headers: headers);

void main() {
  group('CorsFilter', () {
    test('rejects a simple request from a disallowed origin with 403', () async {
      final filter = CorsFilter(
        const CorsConfiguration(allowedOrigins: ['https://app.example.com']),
      );
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(headers: {'Origin': 'https://evil.example'}),
        response,
        chain,
      );

      expect(chain.called, isFalse);
      expect(response.status, HttpStatus.FORBIDDEN);
    });

    test('rejects a preflight from a disallowed origin with 403', () async {
      final filter = CorsFilter(
        const CorsConfiguration(allowedOrigins: ['https://app.example.com']),
      );
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(
          method: HttpMethod.OPTIONS,
          headers: {
            'Origin': 'https://evil.example',
            'Access-Control-Request-Method': 'GET',
          },
        ),
        response,
        chain,
      );

      expect(chain.called, isFalse);
      expect(response.status, HttpStatus.FORBIDDEN);
    });

    test('rejects wildcard origins combined with credentials', () {
      expect(
        () => CorsFilter(
          const CorsConfiguration(allowedOrigins: ['*'], allowCredentials: true),
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('wildcard without credentials answers with *', () async {
      final filter = CorsFilter(const CorsConfiguration());
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(headers: {'Origin': 'https://any.example'}),
        response,
        chain,
      );

      expect(chain.called, isTrue);
      expect(response.getHeaders().getFirst('Access-Control-Allow-Origin'), '*');
      expect(response.getHeaders().getFirst('Vary'), isNull);
    });

    test('allowed origin continues the chain and echoes the origin', () async {
      final filter = CorsFilter(
        const CorsConfiguration(allowedOrigins: ['https://app.example.com']),
      );
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(headers: {'Origin': 'https://app.example.com'}),
        response,
        chain,
      );

      expect(chain.called, isTrue);
      expect(
        response.getHeaders().getFirst('Access-Control-Allow-Origin'),
        'https://app.example.com',
      );
      expect(response.getHeaders().getFirst('Vary'), 'Origin');
    });

    test('appends to an existing Vary instead of replacing it', () async {
      final filter = CorsFilter(
        const CorsConfiguration(allowedOrigins: ['https://app.example.com']),
      );
      final response = MockServerHttpResponse();
      response.getHeaders().set('Vary', 'Accept-Encoding');
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(headers: {'Origin': 'https://app.example.com'}),
        response,
        chain,
      );

      final vary = response.getHeaders().get('Vary') ?? const [];
      expect(vary, contains('Accept-Encoding'));
      expect(vary, contains('Origin'));
    });

    test('does not duplicate an existing Vary token', () async {
      final filter = CorsFilter(
        const CorsConfiguration(allowedOrigins: ['https://app.example.com']),
      );
      final response = MockServerHttpResponse();
      response.getHeaders().set('Vary', 'Origin');
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(headers: {'Origin': 'https://app.example.com'}),
        response,
        chain,
      );

      final vary = response.getHeaders().get('Vary') ?? const [];
      expect(vary.where((token) => token.toLowerCase() == 'origin'), hasLength(1));
    });

    test('preflight varies on the requested method and headers', () async {
      final filter = CorsFilter(
        const CorsConfiguration(allowedOrigins: ['https://app.example.com']),
      );
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(
          method: HttpMethod.OPTIONS,
          headers: {
            'Origin': 'https://app.example.com',
            'Access-Control-Request-Method': 'GET',
          },
        ),
        response,
        chain,
      );

      final vary = response.getHeaders().get('Vary') ?? const [];
      expect(vary, contains('Origin'));
      expect(vary, contains('Access-Control-Request-Method'));
      expect(vary, contains('Access-Control-Request-Headers'));
      expect(chain.called, isFalse);
      expect(response.status, HttpStatus.NO_CONTENT);
    });

    test('allowed preflight is answered with 204 and never reaches the chain', () async {
      final filter = CorsFilter(
        const CorsConfiguration(
          allowedOrigins: ['https://app.example.com'],
          allowedMethods: ['GET'],
          allowedHeaders: ['Content-Type'],
        ),
      );
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(
          method: HttpMethod.OPTIONS,
          headers: {
            'Origin': 'https://app.example.com',
            'Access-Control-Request-Method': 'GET',
            'Access-Control-Request-Headers': 'Content-Type',
          },
        ),
        response,
        chain,
      );

      expect(chain.called, isFalse);
      expect(response.status, HttpStatus.NO_CONTENT);
      expect(response.getHeaders().getFirst('Access-Control-Allow-Methods'), 'GET');
      expect(response.getHeaders().getFirst('Access-Control-Allow-Headers'), 'Content-Type');
    });

    test('rejects a preflight for a disallowed method with 403', () async {
      final filter = CorsFilter(
        const CorsConfiguration(
          allowedOrigins: ['https://app.example.com'],
          allowedMethods: ['GET'],
        ),
      );
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(
          method: HttpMethod.OPTIONS,
          headers: {
            'Origin': 'https://app.example.com',
            'Access-Control-Request-Method': 'DELETE',
          },
        ),
        response,
        chain,
      );

      expect(chain.called, isFalse);
      expect(response.status, HttpStatus.FORBIDDEN);
    });

    test('allows an origin matched by a configured pattern', () async {
      final filter = CorsFilter(
        const CorsConfiguration(
          allowedOrigins: [],
          allowedOriginPatterns: ['https://*.example.com'],
        ),
      );
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(
        _request(headers: {'Origin': 'https://app.example.com'}),
        response,
        chain,
      );

      expect(chain.called, isTrue);
      expect(
        response.getHeaders().getFirst('Access-Control-Allow-Origin'),
        'https://app.example.com',
      );
    });

    test('requests without an Origin are not treated as CORS', () async {
      final filter = CorsFilter(
        const CorsConfiguration(allowedOrigins: ['https://app.example.com']),
      );
      final response = MockServerHttpResponse();
      final chain = RecordingFilterChain();

      await filter.doFilter(_request(), response, chain);

      expect(chain.called, isTrue);
      expect(response.getHeaders().getFirst('Access-Control-Allow-Origin'), isNull);
    });
  });
}
