import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:jetleaf_security/oauth2.dart';
import 'package:jetleaf_web/jetleaf_web.dart'
    hide CorsConfiguration, CorsFilter, CsrfFilter, CsrfToken, CsrfTokenRepository;
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

void main() {
  group('SecurityFilterOrders folding', () {
    test('the login family aliases still match the canonical table', () {
      expect(AuthenticationFilterOrders.requestCacheAware, SecurityFilterOrders.requestCacheAware);
      expect(AuthenticationFilterOrders.logout, SecurityFilterOrders.logout);
      expect(AuthenticationFilterOrders.loginPage, SecurityFilterOrders.loginPage);
      expect(AuthenticationFilterOrders.formLogin, SecurityFilterOrders.formLogin);
      expect(AuthenticationFilterOrders.basic, SecurityFilterOrders.basic);
      expect(AuthenticationFilterOrders.rememberMe, SecurityFilterOrders.rememberMe);
    });

    test('byType can anchor to the new filter types', () {
      expect(SecurityFilterOrders.byType[BasicAuthenticationFilter], SecurityFilterOrders.basic);
      expect(SecurityFilterOrders.byType[LogoutFilter], SecurityFilterOrders.logout);
      expect(SecurityFilterOrders.byType[RememberMeAuthenticationFilter], SecurityFilterOrders.rememberMe);
      expect(SecurityFilterOrders.byType[RequestCacheAwareFilter], SecurityFilterOrders.requestCacheAware);
      expect(SecurityFilterOrders.byType[UsernamePasswordAuthenticationFilter], SecurityFilterOrders.formLogin);
      expect(SecurityFilterOrders.byType[DefaultLoginPageGeneratingFilter], SecurityFilterOrders.loginPage);
    });

    test('addFilterBefore resolves a new anchor instead of throwing', () {
      final builder = SecurityFilterChainBuilder();
      final filter = _MarkerFilter();

      expect(() => builder.addFilterBefore(filter, LogoutFilter), returnsNormally);
      expect(() => builder.addFilterAfter(filter, BasicAuthenticationFilter), returnsNormally);
    });

    test('the configurer order table carries the login family', () {
      expect(SecurityConfigurerOrders.requestCache, 450);
      expect(SecurityConfigurerOrders.rememberMe, 470);
      expect(SecurityConfigurerOrders.formLogin, 620);
      expect(SecurityConfigurerOrders.httpBasic, 630);
      expect(SecurityConfigurerOrders.logout, 640);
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
        request.getAttribute(ContentSecurityPolicyHeaderWriter.nonceAttribute),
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
