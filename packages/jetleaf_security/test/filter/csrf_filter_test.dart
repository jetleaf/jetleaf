import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart' hide CorsConfiguration, CorsFilter, CsrfFilter, CsrfToken, CsrfTokenRepository;
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

/// Request fake that answers parameter lookups, which the shared mock does not
/// implement.
class _TestRequest extends MockServerHttpRequest {
  final Map<String, String> parameters;

  _TestRequest({
    super.method,
    super.path,
    super.headers,
    super.cookies,
    super.session,
    this.parameters = const {},
  });

  @override
  String? getParameter(String name) => parameters[name];
}

const CsrfToken _token = CsrfToken(
  token: 'secret-token',
  headerName: 'X-CSRF',
  parameterName: '_csrf',
);

String _cookieName(String setCookie) => setCookie.substring(0, setCookie.indexOf('='));

String _cookieValue(String setCookie) {
  final end = setCookie.indexOf(';');
  final pair = end == -1 ? setCookie : setCookie.substring(0, end);
  return pair.substring(pair.indexOf('=') + 1);
}

void main() {
  group('CsrfTokenRequestHandler masking', () {
    test('plain handler exposes and resolves the raw token', () async {
      const handler = PlainCsrfTokenRequestHandler();
      final request = _TestRequest();

      await handler.handle(request, MockServerHttpResponse(), _token, RecordingFilterChain());

      expect((request.getAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME) as CsrfToken).token, 'secret-token');
      expect(
        await handler.resolveCsrfTokenValue(_TestRequest(headers: {'X-CSRF': 'secret-token'}), _token),
        'secret-token',
      );
    });

    test('xor handler masks every request and resolves the mask back', () async {
      final handler = XorCsrfTokenRequestHandler();

      final first = _TestRequest();
      final second = _TestRequest();
      await handler.handle(first, MockServerHttpResponse(), _token, RecordingFilterChain());
      await handler.handle(second, MockServerHttpResponse(), _token, RecordingFilterChain());

      final firstValue = (first.getAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME) as CsrfToken).token;
      final secondValue = (second.getAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME) as CsrfToken).token;

      expect(firstValue, isNot('secret-token'));
      expect(firstValue, isNot(secondValue), reason: 'each request uses a fresh mask');
      expect(
        await handler.resolveCsrfTokenValue(_TestRequest(headers: {'X-CSRF': firstValue}), _token),
        'secret-token',
      );
      expect(
        await handler.resolveCsrfTokenValue(_TestRequest(headers: {'X-CSRF': 'secret-token'}), _token),
        'secret-token',
        reason: 'raw values stay accepted',
      );
    });

    test('xor handler returns malformed masked values unchanged', () async {
      final handler = XorCsrfTokenRequestHandler();
      expect(
        await handler.resolveCsrfTokenValue(_TestRequest(headers: {'X-CSRF': 'not.masked!!'}), _token),
        'not.masked!!',
      );
    });

    test('handlers fall back to the request parameter', () async {
      const handler = PlainCsrfTokenRequestHandler();
      final request = _TestRequest(parameters: {'_csrf': 'from-parameter'});
      expect(await handler.resolveCsrfTokenValue(request, _token), 'from-parameter');
    });
  });

  group('CsrfFilter validation', () {
    test('safe requests receive a token cookie with default attributes', () async {
      final filter = CsrfFilter();
      final response = MockServerHttpResponse();

      await filter.doFilter(_TestRequest(path: '/orders'), response, RecordingFilterChain());

      final cookie = response.getHeaders().getFirst('Set-Cookie')!;
      expect(_cookieName(cookie), 'XSRF-TOKEN');
      expect(cookie, contains('SameSite=Lax'));
      expect(cookie, isNot(contains('HttpOnly')));
      expect(cookie, isNot(contains('Secure')));
    });

    test('an https request receives a Secure cookie', () async {
      final filter = CsrfFilter();
      final response = MockServerHttpResponse();

      await filter.doFilter(_TestRequest(path: 'https://app.example.com/orders'), response, RecordingFilterChain());

      expect(response.getHeaders().getFirst('Set-Cookie'), contains('Secure'));
    });

    test('configured cookie attributes are honored', () async {
      final filter = CsrfFilter(
        configuration: const CsrfConfiguration(
          cookieSameSite: 'Strict',
          cookieHttpOnly: true,
          secure: true,
          cookiePath: '/app',
        ),
      );
      final response = MockServerHttpResponse();

      await filter.doFilter(_TestRequest(path: '/orders'), response, RecordingFilterChain());

      final cookie = response.getHeaders().getFirst('Set-Cookie')!;
      expect(cookie, contains('SameSite=Strict'));
      expect(cookie, contains('HttpOnly'));
      expect(cookie, contains('Secure'));
      expect(cookie, contains('Path=/app'));
    });

    test('unsafe requests without a token are denied', () async {
      final filter = CsrfFilter();
      final response = MockServerHttpResponse();
      final next = RecordingFilterChain();

      await filter.doFilter(_TestRequest(method: HttpMethod.POST, path: '/orders'), response, next);

      expect(next.called, isFalse);
      expect(response.status, HttpStatus.FORBIDDEN);
    });

    test('matching cookie and header tokens pass', () async {
      final filter = CsrfFilter();
      final next = RecordingFilterChain();

      await filter.doFilter(
        _TestRequest(
          method: HttpMethod.POST,
          path: '/orders',
          cookies: [HttpCookie('XSRF-TOKEN', 'abc123')],
          headers: {'X-XSRF-TOKEN': 'abc123'},
        ),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isTrue);
    });

    test('a masked header token passes', () async {
      final filter = CsrfFilter();
      final issueResponse = MockServerHttpResponse();
      final attributeRequest = _TestRequest();
      await filter.doFilter(attributeRequest, issueResponse, RecordingFilterChain());

      final raw = _cookieValue(issueResponse.getHeaders().getFirst('Set-Cookie')!);
      final masked = (attributeRequest.getAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME) as CsrfToken).token;

      final next = RecordingFilterChain();
      await filter.doFilter(
        _TestRequest(
          method: HttpMethod.POST,
          path: '/orders',
          cookies: [HttpCookie('XSRF-TOKEN', raw)],
          headers: {'X-XSRF-TOKEN': masked},
        ),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isTrue);
    });

    test('mismatched tokens are denied', () async {
      final filter = CsrfFilter();
      final next = RecordingFilterChain();

      await filter.doFilter(
        _TestRequest(
          method: HttpMethod.POST,
          path: '/orders',
          cookies: [HttpCookie('XSRF-TOKEN', 'abc123')],
          headers: {'X-XSRF-TOKEN': 'different'},
        ),
        MockServerHttpResponse(),
        next,
      );

      expect(next.called, isFalse);
    });

    test('disabled protection is a pass-through', () async {
      final filter = CsrfFilter(configuration: const CsrfConfiguration.disabled());
      final next = RecordingFilterChain();

      await filter.doFilter(_TestRequest(method: HttpMethod.POST), MockServerHttpResponse(), next);

      expect(next.called, isTrue);
    });
  });

  group('CsrfFilter exemptions', () {
    test('the root matcher exempts only the root path', () async {
      final filter = CsrfFilter(
        configuration: CsrfConfiguration(ignoringRequestMatchers: [PathPatternMatcher('/')]),
      );

      final root = RecordingFilterChain();
      await filter.doFilter(_TestRequest(method: HttpMethod.POST, path: '/'), MockServerHttpResponse(), root);
      expect(root.called, isTrue);

      final nested = RecordingFilterChain();
      await filter.doFilter(_TestRequest(method: HttpMethod.POST, path: '/api/orders'), MockServerHttpResponse(), nested);
      expect(nested.called, isFalse);
    });

    test('the legacy root prefix exempts only the root path', () async {
      final filter = CsrfFilter(
        configuration: const CsrfConfiguration(ignoringRequestPaths: ['/']),
      );

      final root = RecordingFilterChain();
      await filter.doFilter(_TestRequest(method: HttpMethod.POST, path: '/'), MockServerHttpResponse(), root);
      expect(root.called, isTrue);

      final nested = RecordingFilterChain();
      await filter.doFilter(_TestRequest(method: HttpMethod.POST, path: '/api/orders'), MockServerHttpResponse(), nested);
      expect(nested.called, isFalse);
    });

    test('legacy prefixes match on segment boundaries', () async {
      final filter = CsrfFilter(
        configuration: const CsrfConfiguration(ignoringRequestPaths: ['/api/webhook']),
      );

      for (final path in ['/api/webhook', '/api/webhook/events']) {
        final next = RecordingFilterChain();
        await filter.doFilter(_TestRequest(method: HttpMethod.POST, path: path), MockServerHttpResponse(), next);
        expect(next.called, isTrue, reason: path);
      }

      final secret = RecordingFilterChain();
      await filter.doFilter(_TestRequest(method: HttpMethod.POST, path: '/api/webhook_secret'), MockServerHttpResponse(), secret);
      expect(secret.called, isFalse);
    });

    test('an empty legacy prefix exempts nothing', () async {
      final filter = CsrfFilter(
        configuration: const CsrfConfiguration(ignoringRequestPaths: ['']),
      );
      final next = RecordingFilterChain();

      await filter.doFilter(_TestRequest(method: HttpMethod.POST, path: '/anything'), MockServerHttpResponse(), next);

      expect(next.called, isFalse);
    });
  });

  group('CsrfFilter double protection', () {
    test('a second CSRF filter is a no-op', () async {
      final filter = CsrfFilter();
      final response = MockServerHttpResponse();
      final inner = RecordingFilterChain();
      final outer = RecordingFilterChain(onNext: (request, response) => filter.doFilter(request, response, inner));

      await filter.doFilter(_TestRequest(path: '/orders'), response, outer);

      expect(inner.called, isTrue);
      expect(response.getHeaders().get('Set-Cookie'), hasLength(1));
    });

    test('a token from another CSRF implementation is left alone', () async {
      final filter = CsrfFilter();
      final request = _TestRequest(method: HttpMethod.POST, path: '/orders');
      request.setAttribute(CsrfToken.DEFAULT_ATTRIBUTE_NAME, 'foreign-token');
      final next = RecordingFilterChain();

      await filter.doFilter(request, MockServerHttpResponse(), next);

      expect(next.called, isTrue);
    });
  });

  group('CsrfTokenRepository', () {
    test('session repository saves, loads, rotates and clears', () async {
      final session = HttpSession.create();
      final repository = SessionCsrfTokenRepository();
      final request = _TestRequest(session: session);

      final token = repository.generateToken(request);
      await repository.saveToken(token, request, MockServerHttpResponse());
      expect((await repository.loadToken(request))?.token, token.token);

      final rotated = await repository.rotateToken(request, MockServerHttpResponse());
      expect(rotated!.token, isNot(token.token));
      expect((await repository.loadToken(request))?.token, rotated.token);

      await repository.clearToken(request, MockServerHttpResponse());
      expect(await repository.loadToken(request), isNull);
    });

    test('cookie repository signs tokens and rejects tampering', () async {
      final repository = CookieCsrfTokenRepository(
        signer: HmacCsrfTokenSigner('a-long-random-signing-secret'),
      );
      final saveResponse = MockServerHttpResponse();
      final token = repository.generateToken(_TestRequest());

      await repository.saveToken(token, _TestRequest(), saveResponse);

      final setCookie = saveResponse.getHeaders().getFirst('Set-Cookie')!;
      final value = _cookieValue(setCookie);
      expect(value, isNot(token.token));

      final loaded = await repository.loadToken(
        _TestRequest(cookies: [HttpCookie(_cookieName(setCookie), value)]),
      );
      expect(loaded?.token, token.token);

      final tampered = await repository.loadToken(
        _TestRequest(cookies: [HttpCookie(_cookieName(setCookie), '${token.token}.forged')]),
      );
      expect(tampered, isNull);
    });

    test('clearing a cookie expires it', () async {
      final repository = CookieCsrfTokenRepository();
      final response = MockServerHttpResponse();

      await repository.clearToken(_TestRequest(), response);

      final cookie = response.getHeaders().getFirst('Set-Cookie')!;
      expect(cookie, contains('Max-Age=0'));
    });

    test('rotation replaces the value a pre-authentication client holds', () async {
      final session = HttpSession.create();
      final repository = SessionCsrfTokenRepository();
      final request = _TestRequest(session: session);

      final preLogin = repository.generateToken(request);
      await repository.saveToken(preLogin, request, MockServerHttpResponse());
      await repository.rotateToken(request, MockServerHttpResponse());

      final loaded = await repository.loadToken(request);
      expect(loaded!.token, isNot(preLogin.token));
    });
  });
}
