import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:test/test.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

/// Minimal [AuthenticationManager] so [AuthenticationFilter],
/// [UsernamePasswordAuthenticationFilter] and [BasicAuthenticationFilter] can
/// be built without exercising any credential logic.
final class _StubAuthenticationManager implements AuthenticationManager {
  @override
  Future<Authentication> authenticate(Authentication authentication) async =>
      authentication;
}

/// Minimal [UserDetailsService] so [RememberMeAuthenticationFilter] can be
/// built without touching a user store.
final class _StubUserDetailsService implements UserDetailsService {
  @override
  Future<UserDetails> loadUserByUsername(String username) async =>
      throw UsernameNotFoundException(username);
}

void main() {
  // One entry per built-in filter that participates in the ordered chain, with
  // the constant that is supposed to define its position.
  final builtIns = <SecurityFilter, int>{
    SecurityRequestFirewall(): SecurityFilterOrders.REQUEST_FIREWALL,
    CorsFilter(const CorsConfiguration()): SecurityFilterOrders.CORS,
    RateLimitingFilter(): SecurityFilterOrders.RATE_LIMITING,
    SecurityHeadersFilter(): SecurityFilterOrders.HEADERS,
    CsrfFilter(): SecurityFilterOrders.CSRF,
    ExceptionTranslationFilter(): SecurityFilterOrders.EXCEPTION_TRANSLATION,
    SecurityContextHolderFilter(): SecurityFilterOrders.SECURITY_CONTEXT_HOLDER,
    RequestCacheAwareFilter(): SecurityFilterOrders.REQUEST_CACHE_AWARE,
    LogoutFilter(): SecurityFilterOrders.LOGOUT,
    DefaultLoginPageGeneratingFilter(): SecurityFilterOrders.LOGIN_PAGE,
    UsernamePasswordAuthenticationFilter(
      authenticationManager: _StubAuthenticationManager(),
    ): SecurityFilterOrders.FORM_LOGIN,
    BasicAuthenticationFilter(
      authenticationManager: _StubAuthenticationManager(),
    ): SecurityFilterOrders.BASIC,
    AuthenticationFilter(
      authenticationManager: _StubAuthenticationManager(),
    ): SecurityFilterOrders.AUTHENTICATION,
    RememberMeAuthenticationFilter(
      rememberMeServices: TokenBasedRememberMeServices(
        'test-key',
        _StubUserDetailsService(),
      ),
    ): SecurityFilterOrders.REMEMBER_ME,
    AnonymousAuthenticationFilter(): SecurityFilterOrders.ANONYMOUS,
    AuthorizationFilter(): SecurityFilterOrders.AUTHORIZATION,
  };

  group('SecurityFilterOrders', () {
    test('byType covers exactly the built-in filters', () {
      final registered = SecurityFilterOrders.BY_TYPE.keys.toSet();
      final concrete = builtIns.keys.map((filter) => filter.runtimeType).toSet();

      expect(registered, equals(concrete));
    });

    test('every built-in filter reads its order from the table', () {
      for (final entry in builtIns.entries) {
        final filter = entry.key;
        final expected = entry.value;

        expect(filter.order, equals(expected), reason: '$filter order');
        expect(
          SecurityFilterOrders.BY_TYPE[filter.runtimeType],
          equals(expected),
          reason: '$filter byType entry',
        );
      }
    });

    test('the table keeps distinct slots for the built-in filters', () {
      final orders = builtIns.values.toList();

      expect(orders.toSet(), hasLength(orders.length));
    });
  });
}
