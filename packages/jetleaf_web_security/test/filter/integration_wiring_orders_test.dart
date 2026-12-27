import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web/jetleaf_web.dart'
    hide CorsConfiguration, CorsFilter, CsrfFilter, CsrfToken, CsrfTokenRepository;
import 'package:test/test.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

void main() {
  group('SecurityFilterOrders folding', () {
    test('the login family aliases still match the canonical table', () {
      expect(AuthenticationFilterOrders.REQUEST_CACHE_AWARE, SecurityFilterOrders.REQUEST_CACHE_AWARE);
      expect(AuthenticationFilterOrders.LOGOUT, SecurityFilterOrders.LOGOUT);
      expect(AuthenticationFilterOrders.LOGIN_PAGE, SecurityFilterOrders.LOGIN_PAGE);
      expect(AuthenticationFilterOrders.FORM_LOGIN, SecurityFilterOrders.FORM_LOGIN);
      expect(AuthenticationFilterOrders.BASIC, SecurityFilterOrders.BASIC);
      expect(AuthenticationFilterOrders.REMEMBER_ME, SecurityFilterOrders.REMEMBER_ME);
    });

    test('byType can anchor to the new filter types', () {
      expect(SecurityFilterOrders.BY_TYPE[BasicAuthenticationFilter], SecurityFilterOrders.BASIC);
      expect(SecurityFilterOrders.BY_TYPE[LogoutFilter], SecurityFilterOrders.LOGOUT);
      expect(SecurityFilterOrders.BY_TYPE[RememberMeAuthenticationFilter], SecurityFilterOrders.REMEMBER_ME);
      expect(SecurityFilterOrders.BY_TYPE[RequestCacheAwareFilter], SecurityFilterOrders.REQUEST_CACHE_AWARE);
      expect(SecurityFilterOrders.BY_TYPE[UsernamePasswordAuthenticationFilter], SecurityFilterOrders.FORM_LOGIN);
      expect(SecurityFilterOrders.BY_TYPE[DefaultLoginPageGeneratingFilter], SecurityFilterOrders.LOGIN_PAGE);
    });

    test('addFilterBefore resolves a new anchor instead of throwing', () {
      final builder = SecurityFilterChainBuilder();
      final filter = _MarkerFilter();

      expect(() => builder.addFilterBefore(filter, LogoutFilter), returnsNormally);
      expect(() => builder.addFilterAfter(filter, BasicAuthenticationFilter), returnsNormally);
    });

    test('the configurer order table carries the login family', () {
      expect(SecurityConfigurerOrders.REQUEST_CACHE, 450);
      expect(SecurityConfigurerOrders.REMEMBER_ME, 470);
      expect(SecurityConfigurerOrders.FORM_LOGIN, 620);
      expect(SecurityConfigurerOrders.HTTP_BASIC, 630);
      expect(SecurityConfigurerOrders.LOGOUT, 640);
    });
  });

  group('OpaqueTokenAuthenticationConverter', () {
    const converter = OpaqueTokenAuthenticationConverter();

    test('converts a non-JWT bearer value into an opaque token', () async {
      final request = MockServerHttpRequest(headers: {'Authorization': 'Bearer opaque-value'});

      final token = await converter.convert(request);

      expect(token, isA<OpaqueTokenAuthenticationToken>());
      expect((token as OpaqueTokenAuthenticationToken).token, 'opaque-value');
    });

    test('leaves a compact JWT to the JWT converter', () async {
      final request = MockServerHttpRequest(headers: {'Authorization': 'Bearer a.b.c'});

      expect(await converter.convert(request), isNull);
    });

    test('ignores another scheme and an empty value', () async {
      expect(
        await converter.convert(MockServerHttpRequest(headers: {'Authorization': 'Basic abc'})),
        isNull,
      );
      expect(
        await converter.convert(MockServerHttpRequest(headers: {'Authorization': 'Bearer   '})),
        isNull,
      );
    });
  });

  group('ContentSecurityPolicyHeaderWriter', () {
    test('substitutes the nonce and exposes it on the request', () {
      final writer = ContentSecurityPolicyHeaderWriter(
        "default-src 'self'; script-src 'nonce-{nonce}'",
        nonceGenerator: () => 'fixed-nonce',
      );
      final request = MockServerHttpRequest();
      final response = MockServerHttpResponse();

      writer.writeHeaders(request, response);

      expect(
        response.getHeaders().getFirst('Content-Security-Policy'),
        "default-src 'self'; script-src 'nonce-fixed-nonce'",
      );
      expect(
        request.getAttribute(ContentSecurityPolicyHeaderWriter.NONCE_ATTRIBUTE),
        'fixed-nonce',
      );
    });

    test('does not overwrite an application policy by default', () {
      final writer = ContentSecurityPolicyHeaderWriter(
        "default-src 'none'",
        nonceGenerator: () => 'n',
      );
      final request = MockServerHttpRequest();
      final response = MockServerHttpResponse();
      response.getHeaders().set('Content-Security-Policy', "default-src 'self'");

      writer.writeHeaders(request, response);

      expect(response.getHeaders().getFirst('Content-Security-Policy'), "default-src 'self'");
    });
  });
}

final class _MarkerFilter extends SecurityFilter {
  @override
  int get order => 0;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) =>
      chain.next(request, response);
}
