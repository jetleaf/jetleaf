import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

MockServerHttpRequest _request({String path = '/api/orders'}) =>
    MockServerHttpRequest(path: path);

void main() {
  group('SecurityHeadersFilter', () {
    test('does not write HSTS on plain HTTP', () async {
      final filter = SecurityHeadersFilter();
      final response = MockServerHttpResponse();

      await filter.doFilter(_request(), response, RecordingFilterChain());

      expect(response.getHeaders().getFirst('Strict-Transport-Security'), isNull);
    });

    test('writes HSTS on HTTPS', () async {
      final filter = SecurityHeadersFilter();
      final response = MockServerHttpResponse();

      await filter.doFilter(
        _request(path: 'https://example.com/api/orders'),
        response,
        RecordingFilterChain(),
      );

      expect(
        response.getHeaders().getFirst('Strict-Transport-Security'),
        'max-age=31536000; includeSubDomains',
      );
    });

    test('writes default no-cache headers', () async {
      final filter = SecurityHeadersFilter();
      final response = MockServerHttpResponse();

      await filter.doFilter(_request(), response, RecordingFilterChain());

      expect(
        response.getHeaders().get('Cache-Control')?.map((v) => v.trim()).join(', '),
        'no-cache, no-store, max-age=0, must-revalidate',
      );
      expect(response.getHeaders().getFirst('Pragma'), 'no-cache');
      expect(response.getHeaders().getFirst('Expires'), '0');
    });

    test('does not overwrite an application Cache-Control', () async {
      final filter = SecurityHeadersFilter();
      final response = MockServerHttpResponse();
      response.getHeaders().set('Cache-Control', 'public, max-age=600');

      await filter.doFilter(_request(), response, RecordingFilterChain());

      expect(response.getHeaders().get('Cache-Control')?.map((v) => v.trim()).join(', '), 'public, max-age=600');
    });

    test('does not overwrite an application header by default', () async {
      final filter = SecurityHeadersFilter();
      final response = MockServerHttpResponse();
      response.getHeaders().set('X-Frame-Options', 'SAMEORIGIN');

      await filter.doFilter(_request(), response, RecordingFilterChain());

      expect(response.getHeaders().getFirst('X-Frame-Options'), 'SAMEORIGIN');
    });

    test('does not overwrite an application HSTS value on HTTPS', () async {
      final filter = SecurityHeadersFilter();
      final response = MockServerHttpResponse();
      response.getHeaders().set('Strict-Transport-Security', 'max-age=60');

      await filter.doFilter(
        _request(path: 'https://example.com/'),
        response,
        RecordingFilterChain(),
      );

      expect(response.getHeaders().getFirst('Strict-Transport-Security'), 'max-age=60');
    });

    test('StaticHeaderWriter defaults to not overwriting', () async {
      final response = MockServerHttpResponse();
      response.getHeaders().set('X-Test', 'application');

      const StaticHeaderWriter('X-Test', 'security')
          .writeHeaders(_request(), response);

      expect(response.getHeaders().getFirst('X-Test'), 'application');
    });

    test('StaticHeaderWriter overwrites when configured', () async {
      final response = MockServerHttpResponse();
      response.getHeaders().set('X-Test', 'application');

      const StaticHeaderWriter('X-Test', 'security', overwrite: true)
          .writeHeaders(_request(), response);

      expect(response.getHeaders().getFirst('X-Test'), 'security');
    });

    test('custom writers replace the defaults', () async {
      final filter = SecurityHeadersFilter(
        const SecurityHeadersConfig(),
        [const StaticHeaderWriter('X-Custom', 'yes')],
      );
      final response = MockServerHttpResponse();

      await filter.doFilter(_request(), response, RecordingFilterChain());

      expect(response.getHeaders().getFirst('X-Custom'), 'yes');
      expect(response.getHeaders().getFirst('X-Frame-Options'), isNull);
    });

    test('null config values disable individual headers', () async {
      final filter = SecurityHeadersFilter(
        const SecurityHeadersConfig(
          strictTransportSecurity: null,
          contentTypeOptions: null,
          frameOptions: null,
          referrerPolicy: null,
          cacheControl: null,
          pragma: null,
          expires: null,
        ),
      );
      final response = MockServerHttpResponse();

      await filter.doFilter(_request(), response, RecordingFilterChain());

      final headers = response.getHeaders();
      expect(headers.getFirst('Strict-Transport-Security'), isNull);
      expect(headers.getFirst('X-Content-Type-Options'), isNull);
      expect(headers.getFirst('X-Frame-Options'), isNull);
      expect(headers.getFirst('Referrer-Policy'), isNull);
      expect(headers.getFirst('Cache-Control'), isNull);
      expect(headers.getFirst('Pragma'), isNull);
      expect(headers.getFirst('Expires'), isNull);
    });
  });
}
