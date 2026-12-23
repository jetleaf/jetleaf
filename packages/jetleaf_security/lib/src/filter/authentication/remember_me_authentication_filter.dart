import 'package:jetleaf_web/jetleaf_web.dart';

import '../../authentication/remember_me/remember_me_services.dart';
import '../../authentication/session/session_authentication_strategy.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/security_context_holder.dart';
import './authentication_filter_orders.dart';
import '../chain/security_filter.dart';

/// Restores an identity from a remember-me cookie when the request has none.
///
/// The filter runs after the interactive authentication mechanisms, so a real
/// login always wins over a remembered one. When the context is still
/// unauthenticated it asks the configured [rememberMeServices] to validate the
/// cookie and, on success, stores the result and runs the session strategy.
///
/// ### Contract and invariants
/// - An already authenticated context is never replaced.
/// - A cookie that fails validation clears the context and the cookie, and the
///   chain continues as an anonymous request.
/// - The chain is always advanced.
/// - It runs at [AuthenticationFilterOrders.rememberMe], after authentication
///   and before anonymous authentication.
///
/// ### Example
/// ```dart
/// final filter = RememberMeAuthenticationFilter(
///   rememberMeServices: TokenBasedRememberMeServices(key, userDetailsService),
/// );
/// ```
///
/// ### See also
/// - [RememberMeServices]
/// - `RememberMeAuthenticationToken`
class RememberMeAuthenticationFilter extends SecurityFilter {
  /// Services that read and rotate the remember-me cookie.
  final RememberMeServices rememberMeServices;

  /// Session policy applied after a successful auto-login.
  final SessionAuthenticationStrategy sessionAuthenticationStrategy;

  /// {@macro remember_me_authentication_filter}
  RememberMeAuthenticationFilter({
    required this.rememberMeServices,
    SessionAuthenticationStrategy? sessionAuthenticationStrategy,
  }) : sessionAuthenticationStrategy = sessionAuthenticationStrategy ?? const NullAuthenticatedSessionStrategy();

  @override
  int get order => AuthenticationFilterOrders.rememberMe;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    final context = SecurityContextHolder.getContext();
    final existing = context.authentication;
    if (existing == null || !existing.isAuthenticated) {
      try {
        final remembered = await rememberMeServices.autoLogin(request, response);
        if (remembered != null) {
          context.authentication = remembered;
          await sessionAuthenticationStrategy.onAuthentication(remembered, request, response);
        }
      } on AuthenticationException {
        await rememberMeServices.loginFail(request, response);
        SecurityContextHolder.clearContext();
      }
    }

    await chain.next(request, response);
  }
}
