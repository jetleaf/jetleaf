import 'package:jetleaf_security/jetleaf_security.dart';
import 'package:test/test.dart';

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
    SecurityRequestFirewall(): SecurityFilterOrders.requestFirewall,
    CorsFilter(const CorsConfiguration()): SecurityFilterOrders.cors,
    RateLimitingFilter(): SecurityFilterOrders.rateLimiting,
    SecurityHeadersFilter(): SecurityFilterOrders.headers,
    CsrfFilter(): SecurityFilterOrders.csrf,
    ExceptionTranslationFilter(): SecurityFilterOrders.exceptionTranslation,
    SecurityContextHolderFilter(): SecurityFilterOrders.securityContextHolder,
    RequestCacheAwareFilter(): SecurityFilterOrders.requestCacheAware,
    LogoutFilter(): SecurityFilterOrders.logout,
    DefaultLoginPageGeneratingFilter(): SecurityFilterOrders.loginPage,
    UsernamePasswordAuthenticationFilter(
      authenticationManager: _StubAuthenticationManager(),
    ): SecurityFilterOrders.formLogin,
    BasicAuthenticationFilter(
      authenticationManager: _StubAuthenticationManager(),
    ): SecurityFilterOrders.basic,
    AuthenticationFilter(
      authenticationManager: _StubAuthenticationManager(),
    ): SecurityFilterOrders.authentication,
    RememberMeAuthenticationFilter(
      rememberMeServices: TokenBasedRememberMeServices(
        'test-key',
        _StubUserDetailsService(),
      ),
    ): SecurityFilterOrders.rememberMe,
    AnonymousAuthenticationFilter(): SecurityFilterOrders.anonymous,
    AuthorizationFilter(): SecurityFilterOrders.authorization,
  };

  group('SecurityFilterOrders', () {
    test('byType covers exactly the built-in filters', () {
      final registered = SecurityFilterOrders.byType.keys.toSet();
      final concrete = builtIns.keys.map((filter) => filter.runtimeType).toSet();

      expect(registered, equals(concrete));
    });

    test('every built-in filter reads its order from the table', () {
      for (final entry in builtIns.entries) {
        final filter = entry.key;
        final expected = entry.value;

        expect(filter.order, equals(expected), reason: '$filter order');
        expect(
          SecurityFilterOrders.byType[filter.runtimeType],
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
