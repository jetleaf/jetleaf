import 'package:jetleaf_web/jetleaf_web.dart';

import '../../authentication/core/authentication_manager.dart';
import '../../authentication/remember_me/remember_me_services.dart';
import '../../authentication/session/session_authentication_strategy.dart';
import '../../authentication/core/username_password_authentication_token.dart';
import '../../core/shared/exceptions.dart';
import '../../core/identity/security_context_holder.dart';
import './authentication_filter_orders.dart';
import './authentication_handlers.dart';
import '../chain/security_filter.dart';
import '../chain/security_filter_chain.dart';

/// Authenticates a submitted login form.
///
/// The filter watches one request (by default `POST /login`), reads the
/// username and password parameters, verifies them through
/// [authenticationManager] and hands the result to a success handler. A
/// rejected attempt clears the context and goes to the failure handler.
///
/// ### Contract and invariants
/// - Requests that do not match [requiresAuthenticationRequestMatcher] pass
///   through untouched.
/// - A request without a username or password is not an authentication attempt;
///   it continues down the chain so the application can render its own error.
/// - On success the context is populated and the session strategy runs before
///   the success handler.
/// - On failure the context is cleared before the failure handler runs.
/// - It runs at [AuthenticationFilterOrders.formLogin], after the login page
///   filter and before HTTP Basic.
///
/// ### Example
/// ```dart
/// final filter = UsernamePasswordAuthenticationFilter(
///   authenticationManager: manager,
///   successHandler: SavedRequestAwareAuthenticationSuccessHandler(defaultTargetUrl: '/'),
///   failureHandler: SimpleUrlAuthenticationFailureHandler('/login?error'),
/// );
/// ```
///
/// ### See also
/// - `DefaultLoginPageGeneratingFilter`
/// - [AuthenticationSuccessHandler]
/// - [AuthenticationFailureHandler]
class UsernamePasswordAuthenticationFilter extends SecurityFilter {
  /// Manager that verifies the submitted credentials.
  final AuthenticationManager authenticationManager;

  /// Matcher selecting the request that carries the login form.
  final RequestMatcher requiresAuthenticationRequestMatcher;

  /// Name of the username parameter.
  final String usernameParameter;

  /// Name of the password parameter.
  final String passwordParameter;

  /// Handler invoked after a successful login.
  final AuthenticationSuccessHandler successHandler;

  /// Handler invoked after a rejected login.
  final AuthenticationFailureHandler failureHandler;

  /// Session policy applied after a successful login.
  final SessionAuthenticationStrategy sessionAuthenticationStrategy;

  /// Optional remember-me services notified of the outcome.
  final RememberMeServices? rememberMeServices;

  /// {@macro username_password_authentication_filter}
  UsernamePasswordAuthenticationFilter({
    required this.authenticationManager,
    RequestMatcher? requiresAuthenticationRequestMatcher,
    this.usernameParameter = 'username',
    this.passwordParameter = 'password',
    AuthenticationSuccessHandler? successHandler,
    AuthenticationFailureHandler? failureHandler,
    SessionAuthenticationStrategy? sessionAuthenticationStrategy,
    this.rememberMeServices,
  })  : requiresAuthenticationRequestMatcher =
            requiresAuthenticationRequestMatcher ?? PathPatternMatcher('/login', method: 'POST'),
        successHandler = successHandler ?? SavedRequestAwareAuthenticationSuccessHandler(),
        failureHandler = failureHandler ?? SimpleUrlAuthenticationFailureHandler('/login?error'),
        sessionAuthenticationStrategy = sessionAuthenticationStrategy ?? const NullAuthenticatedSessionStrategy();

  @override
  int get order => AuthenticationFilterOrders.formLogin;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    if (!requiresAuthenticationRequestMatcher.matches(request)) {
      await chain.next(request, response);
      return;
    }

    final username = request.getParameter(usernameParameter);
    final password = request.getParameter(passwordParameter);
    if (username == null || username.isEmpty || password == null) {
      await chain.next(request, response);
      return;
    }

    final token = UsernamePasswordAuthenticationToken.unauthenticated(
      principal: username,
      credentials: password,
    );

    try {
      final authenticated = await authenticationManager.authenticate(token);
      SecurityContextHolder.getContext().authentication = authenticated;
      await sessionAuthenticationStrategy.onAuthentication(authenticated, request, response);
      await rememberMeServices?.loginSuccess(request, response, authenticated);
      await successHandler.onAuthenticationSuccess(request, response, authenticated);
    } on AuthenticationException catch (exception) {
      SecurityContextHolder.clearContext();
      await rememberMeServices?.loginFail(request, response);
      await failureHandler.onAuthenticationFailure(request, response, exception);
    }
  }
}
